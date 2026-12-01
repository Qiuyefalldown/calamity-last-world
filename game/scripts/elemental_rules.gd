extends RefCounted
## Battlefield rules for elemental traits. All state and randomness belong to the caller.

const CardTraits = preload("res://scripts/card_traits.gd")
const FusionStacks = preload("res://scripts/fusion_stacks.gd")
const EARTH_TRAIT := "大地护身"
const CLOUD_TRAIT := "来去无踪"
const TIDAL_TRAIT := "涌潮悲歌"
const SANDSTORM_TRAIT := "沙尘暴"
const FADING_STORM_TRAIT := "尘声渐稀"
const HEART_ELEMENTAL_IDS := ["token_temp_earth_elemental", "token_temp_cloud_elemental", "token_temp_anahita", "token_temp_brimstone_elemental", "token_temp_oasis_elemental", "token_temp_sand_elemental"]
const TEMPORARY_UNIT_TURNS := 3

static func can_cast_heart(owner, spell_still_in_hand: bool = true) -> bool:
	var battle: Dictionary = owner.state.get("battle", {})
	if battle.is_empty():
		return false
	var free_hand_slots: int = FusionStacks.hand_capacity_available(battle)
	if spell_still_in_hand:
		if battle.get("hand", []).is_empty():
			return false
		free_hand_slots += 1
	return free_hand_slots >= HEART_ELEMENTAL_IDS.size()

static func cast_heart(owner) -> Array:
	# The caller pays for and removes the spell only after can_cast_heart passes.
	if not can_cast_heart(owner, false):
		return []
	return HEART_ELEMENTAL_IDS.duplicate()

static func on_entry(owner, side: String, lane: int) -> void:
	if side not in ["board", "enemy"]:
		return
	var battle: Dictionary = owner.state.get("battle", {})
	var actor := _unit_at(battle, side, lane)
	if bool(actor.get("temporary", false)) and not actor.has("temp_rounds_left"):
		actor["temp_rounds_left"] = TEMPORARY_UNIT_TURNS
	if actor.is_empty() or not _is_sand_elemental(actor) or not _has_trait(actor, SANDSTORM_TRAIT):
		return
	var opposing := "enemy" if side == "board" else "board"
	var units: Array = battle.get(opposing, [])
	if lane < 0 or lane >= units.size() or units[lane] != null:
		return
	var storm: Dictionary = owner.unit("token_sandstorm", opposing == "board")
	if storm.is_empty():
		return
	units[lane] = storm
	owner.apply_entry(opposing, lane)

static func redirect_attack(owner, target_side: String, lane: int, amount: int, source_side: String, source_lane: int) -> bool:
	if target_side not in ["board", "enemy"] or source_side not in ["board", "enemy"]:
		return false
	var battle: Dictionary = owner.state.get("battle", {})
	var target := _unit_at(battle, target_side, lane)
	var source := _unit_at(battle, source_side, source_lane)
	if target.is_empty() or source.is_empty():
		return false
	if str(target.get("id", "")) != "token_sandstorm" or not _has_trait(target, FADING_STORM_TRAIT):
		return false
	if not _is_sand_elemental(source) or not _has_trait(source, SANDSTORM_TRAIT):
		return false
	if amount > 0:
		if target_side == "board": owner.damage_player(amount)
		else: owner.damage_enemy(amount)
	return true

static func incoming_attack(owner, side: String, lane: int, amount: int) -> int:
	if amount <= 0:
		return amount
	var battle: Dictionary = owner.state.get("battle", {})
	var card := _unit_at(battle, side, lane)
	if card.is_empty():
		return amount
	if _has_trait(card, EARTH_TRAIT) and not bool(card.get("earth_shield_used", false)):
		card["earth_shield_used"] = true
		return 0
	if _has_trait(card, CLOUD_TRAIT) and owner.rng.randi_range(1, 3) == 1:
		owner.note("「%s」借云气轻盈闪开了攻击。" % str(card.get("name", "元素生物")))
		return 0
	return amount

static func sync_field(owner) -> void:
	var battle: Dictionary = owner.state.get("battle", {})
	if battle.is_empty():
		return
	for side in ["board", "enemy"]:
		var units: Array = battle.get(side, [])
		var leviathan_present := false
		for unit in units:
			if unit is Dictionary and str(unit.get("id", "")) == "leviathan":
				leviathan_present = true
				break
		for unit in units:
			if not unit is Dictionary:
				continue
			if _has_trait(unit, EARTH_TRAIT) and not unit.has("earth_shield_used"):
				unit["earth_shield_used"] = false
			if not _has_trait(unit, TIDAL_TRAIT):
				continue
			var was_active := bool(unit.get("tidal_active", false))
			if leviathan_present and not was_active:
				var new_max := int(unit.get("max_hp", unit.get("hp", 1))) + 3
				unit["max_hp"] = new_max
				unit["hp"] = mini(new_max, int(unit.get("hp", 0)) + 3)
				unit["tidal_active"] = true
			elif not leviathan_present and was_active:
				var new_max := maxi(1, int(unit.get("max_hp", 1)) - 3)
				unit["max_hp"] = new_max
				unit["hp"] = mini(new_max, int(unit.get("hp", 0)))
				unit["tidal_active"] = false

static func end_round(owner) -> void:
	var battle: Dictionary = owner.state.get("battle", {})
	if battle.is_empty():
		return
	for side in ["board", "enemy"]:
		var units: Array = battle.get(side, [])
		var storms: Array = []
		for card in units:
			if card is Dictionary and _has_trait(card, FADING_STORM_TRAIT) and not _contains_identity(storms, card):
				storms.append(card)
		for storm in storms:
			var storm_lane := _find_identity(units, storm)
			if storm_lane >= 0:
				owner.damage_unit_direct(side, storm_lane, 1, side, storm_lane)
		# Decay runs before deterministic cloud movement. Snapshot identities above
		# ensure a prior death cannot transfer the tick to a replacement unit.
		if units.size() < 2:
			continue
		var clouds: Array = []
		for card in units:
			if card is Dictionary and _has_trait(card, CLOUD_TRAIT) and not _contains_identity(clouds, card):
				clouds.append(card)
		for cloud in clouds:
			var from_lane := _find_identity(units, cloud)
			if from_lane < 0:
				continue
			var pick: int = owner.rng.randi_range(0, units.size() - 2)
			var to_lane: int = pick if pick < from_lane else pick + 1
			var displaced: Variant = units[to_lane]
			units[to_lane] = cloud
			units[from_lane] = displaced
	# Heart-summoned units expire without death callbacks, drops, or capture.
	var allied_units: Array = battle.get("board", [])
	var expired_lanes: Array[int] = []
	var expired_names: Array[String] = []
	for lane in range(allied_units.size()):
		var card: Variant = allied_units[lane]
		if not card is Dictionary or not bool(card.get("temporary", false)):
			continue
		if not card.has("temp_rounds_left"):
			card["temp_rounds_left"] = TEMPORARY_UNIT_TURNS
		card["temp_rounds_left"] = maxi(0, int(card.temp_rounds_left) - 1)
		if int(card.temp_rounds_left) == 0:
			expired_lanes.append(lane)
			expired_names.append(str(card.get("name", "元素之灵")))
	for index in range(expired_lanes.size()):
		var lane: int = expired_lanes[index]
		allied_units[lane] = null
		owner.note("「%s」的借来形体归于寂静。" % expired_names[index])
	if not expired_lanes.is_empty():
		sync_field(owner)

static func attack_bonus(battle: Dictionary, side: String, card: Dictionary) -> int:
	if not _has_trait(card, TIDAL_TRAIT) or side not in ["board", "enemy"]:
		return 0
	for ally in battle.get(side, []):
		if ally is Dictionary and str(ally.get("id", "")) == "leviathan":
			return 2
	return 0

static func after_attack(owner, side: String, lane: int) -> void:
	if side not in ["board", "enemy"]:
		return
	var battle: Dictionary = owner.state.get("battle", {})
	var units: Array = battle.get(side, [])
	if lane < 0 or lane >= units.size():
		return
	var actor: Variant = units[lane]
	if not actor is Dictionary or not _has_trait(actor, TIDAL_TRAIT):
		return
	var leviathan_lane := -1
	for index in range(units.size()):
		var unit: Variant = units[index]
		if unit is Dictionary and str(unit.get("id", "")) == "leviathan":
			leviathan_lane = index
			break
	if leviathan_lane < 0:
		return
	owner.heal_unit(side, lane, 1, side, lane)
	owner.heal_unit(side, leviathan_lane, 1, side, lane)

static func _unit_at(battle: Dictionary, side: String, lane: int) -> Dictionary:
	if side not in ["board", "enemy"]:
		return {}
	var units: Array = battle.get(side, [])
	if lane < 0 or lane >= units.size() or not units[lane] is Dictionary:
		return {}
	return units[lane]

static func _contains_identity(values: Array, sought: Variant) -> bool:
	for value in values:
		if is_same(value, sought):
			return true
	return false

static func _find_identity(values: Array, sought: Variant) -> int:
	for index in range(values.size()):
		if is_same(values[index], sought):
			return index
	return -1

static func _has_trait(card: Dictionary, trait_name: String) -> bool:
	return CardTraits.has_trait(card, trait_name)

static func _is_sand_elemental(card: Dictionary) -> bool:
	return str(card.get("id", "")) == "sand_elemental" or str(card.get("source_id", "")) == "sand_elemental"

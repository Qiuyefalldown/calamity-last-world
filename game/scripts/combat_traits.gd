extends RefCounted
## Multi-trait attack riders and Bloodline's one-time summon.

const CardTraits = preload("res://scripts/card_traits.gd")
const Afflictions = preload("res://scripts/combat_afflictions.gd")
const Elemental = preload("res://scripts/elemental_rules.gd")

static func after_attack(owner, side: String, lane: int, target_lane: int, main_target: Dictionary, main_damage: int) -> void:
	if side not in ["board", "enemy"]:
		return
	var battle: Dictionary = owner.state.battle
	var attacker: Variant = battle[side][lane]
	if not attacker is Dictionary:
		return
	var other_side := "enemy" if side == "board" else "board"
	if CardTraits.has_trait(attacker, "硫火"):
		if main_damage > 0 and not main_target.is_empty() and main_target.get("hp", 0) > 0 and is_same(battle[other_side][target_lane], main_target):
			Afflictions.apply_unit(owner, other_side, target_lane, "sulfur_burn")
		_splash_other_units(owner, side, lane, other_side, target_lane)
	if CardTraits.has_trait(attacker, "狱火"):
		_splash_other_units(owner, side, lane, other_side, target_lane)
	if CardTraits.has_trait(attacker, "孱弱巫咒"):
		for victim_lane in range(owner.battle_lane_count()):
			var victim: Variant = battle[other_side][victim_lane]
			if not victim is Dictionary:
				continue
			var dealt: int = owner.damage_unit(other_side, victim_lane, 1, side, lane, true)
			if dealt > 0 and is_same(battle[other_side][victim_lane], victim) and victim.get("hp", 0) > 0:
				Afflictions.apply_unit(owner, other_side, victim_lane, "weak_hex")
	if is_same(battle[side][lane], attacker):
		Elemental.after_attack(owner, side, lane)

static func _splash_other_units(owner, source_side: String, source_lane: int, target_side: String, main_lane: int) -> void:
	for lane in range(owner.battle_lane_count()):
		if lane != main_lane:
			owner.damage_unit(target_side, lane, 1, source_side, source_lane, true)

static func on_unit_damage(owner, side: String, lane: int, target: Dictionary) -> void:
	if side not in ["board", "enemy"] or target.is_empty() or int(target.get("hp", 0)) <= 0:
		return
	if not CardTraits.has_trait(target, "血脉相连") or bool(target.get("bloodline_triggered", false)):
		return
	var maximum := int(target.get("max_hp", 0))
	if maximum <= 0 or int(target.hp) * 2 > maximum:
		return
	# Mark first so replacing occupied lanes or nested damage cannot retrigger it.
	target["bloodline_triggered"] = true
	var battle: Dictionary = owner.state.battle
	var field_token: Dictionary = owner._begin_field_effect(side, lane, "bloodline")
	for offset in [-1, 1]:
		if not is_same(battle[side][lane], target) or int(target.get("hp", 0)) <= 0:
			break
		var summon_lane: int = lane + offset
		if summon_lane < 0 or summon_lane >= owner.battle_lane_count():
			_brother_burst(owner, side, lane)
			continue
		if battle[side][summon_lane] != null:
			owner.kill_unit(side, summon_lane)
			if not is_same(battle[side][lane], target) or int(target.get("hp", 0)) <= 0:
				break
		var token_id := "token_cataclysm" if offset < 0 else "token_catastrophe"
		var brother: Dictionary = owner.unit(token_id, side == "board")
		if brother.is_empty():
			break
		brother["bloodline_source_uid"] = int(target.get("unit_uid", -1))
		battle[side][summon_lane] = brother
		owner.apply_entry(side, summon_lane)
	owner._finish_field_effect(field_token)

static func has_bloodline_protection(battle: Dictionary, side: String, target: Dictionary) -> bool:
	if side not in ["board", "enemy"] or target.is_empty() or int(target.get("hp", 0)) <= 0:
		return false
	if not CardTraits.has_trait(target, "血脉相连") or not bool(target.get("bloodline_triggered", false)):
		return false
	var source_uid := int(target.get("unit_uid", -1))
	if source_uid <= 0:
		return false
	for unit in battle.get(side, []):
		if not unit is Dictionary or int(unit.get("hp", 0)) <= 0:
			continue
		if unit.get("id", "") not in ["token_cataclysm", "token_catastrophe"]:
			continue
		if int(unit.get("bloodline_source_uid", -1)) == source_uid:
			return true
	return false

static func _brother_burst(owner, side: String, source_lane: int) -> void:
	var battle: Dictionary = owner.state.battle
	var target_side := "enemy" if side == "board" else "board"
	for lane in range(owner.battle_lane_count()):
		var target: Variant = battle[target_side][lane]
		if not target is Dictionary:
			continue
		var dealt: int = owner.damage_unit(target_side, lane, 1, side, source_lane, true)
		if dealt > 0 and is_same(battle[target_side][lane], target) and int(target.get("hp", 0)) > 0:
			Afflictions.apply_unit(owner, target_side, lane, "weak_hex")
	var before := int(owner.state.hp) if target_side == "board" else int(battle.enemy_hp)
	if target_side == "board":
		owner.damage_player(1)
	else:
		owner.damage_enemy(1)
	var after := int(owner.state.hp) if target_side == "board" else int(battle.enemy_hp)
	if after < before:
		Afflictions.apply_owner(owner, target_side, "weak_hex")

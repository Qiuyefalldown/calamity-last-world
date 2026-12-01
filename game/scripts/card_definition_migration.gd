extends RefCounted
## Validates and upgrades only recognized pre-current card definitions in saves.

const Catalog = preload("res://scripts/catalog.gd")
const CardTraits = preload("res://scripts/card_traits.gd")
const CombatAfflictions = preload("res://scripts/combat_afflictions.gd")
const MAX_UNIT_STAT := 1000000
const MAX_UNIT_UID := 2147483647
const MAX_BATTLE_TURNS := 1000000
const LEGACY_SIGILS := {"slimegod":"双生", "imp":"硫火", "calamitas":"硫火"}
const LEGACY_TEXT := {
	"slimegod":"入场时，在空位召唤两个小史莱姆。",
	"imp":"攻击后，对其他敌方单位各造成 1 点伤害。",
	"calamitas":"攻击后，对其他敌方单位各造成 1 点伤害。"
}

static func migrate_legacy_definitions(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var work: Dictionary = data.duplicate(true)
	if not _migrate_data_in_place(work):
		return false
	data.clear()
	data.merge(work, true)
	return true

static func _migrate_data_in_place(data: Dictionary) -> bool:
	var legacy_version := not data.has("card_rules_version")
	if not legacy_version and not _integer_in_range(data.get("card_rules_version"), 2, 2):
		return false
	var battle_value: Variant = data.get("battle", null)
	if not battle_value is Dictionary:
		if legacy_version and not _migrate_inheritance_metadata(data): return false
		if legacy_version: data["card_rules_version"] = 2
		return true
	var battle: Dictionary = battle_value
	for side in ["board", "enemy", "enemy_queue"]:
		var units: Variant = battle.get(side, null)
		if not units is Array:
			continue
		for unit_value in units:
			if not unit_value is Dictionary:
				continue
			if not _migrate_unit(unit_value, data, side, legacy_version):
				return false
	if legacy_version and not _migrate_inheritance_metadata(data):
		return false
	if not _assign_unit_uids(battle, legacy_version):
		return false
	if legacy_version and not battle.has("owner_statuses"):
		battle["owner_statuses"] = {"board": {}, "enemy": {}}
	if legacy_version: data["card_rules_version"] = 2
	return true

static func _migrate_unit(unit: Dictionary, data: Dictionary, side: String, allow_legacy: bool) -> bool:
	var id_value: Variant = unit.get("id", null)
	if not id_value is String or not Catalog.CARDS.has(id_value):
		return true
	var id: String = id_value
	var current: Dictionary = Catalog.card(id)
	var original_sigil: Variant = unit.get("sigil", null)
	if LEGACY_SIGILS.has(id) and original_sigil == LEGACY_SIGILS[id]:
		if not allow_legacy:
			return false
		if not _valid_legacy_identity(unit, id):
			return false
		if id == "slimegod":
			if not _migrate_legacy_slimegod(unit, data, side):
				return false
		else:
			var old_text: String = str(LEGACY_TEXT[id])
			if not str(unit.text).begins_with(old_text):
				return false
			unit.text = current.text + str(unit.text).substr(old_text.length())
			unit.sigil = current.sigil
			unit.traits = current.traits.duplicate(true)
		return _migrate_unit_auxiliary(unit)

	if original_sigil == current.get("sigil", "") and _matches_static_identity(unit, current):
		if not allow_legacy:
			return true
		if unit.has("traits"):
			if not _valid_traits(unit.get("traits"), current):
				return false
		else:
			unit["traits"] = current.get("traits", []).duplicate(true)
		return _migrate_unit_auxiliary(unit)
	return true

static func _valid_legacy_identity(unit: Dictionary, id: String) -> bool:
	var current: Dictionary = Catalog.CARDS[id]
	for key in ["id", "name", "sigil", "text", "color", "cost", "atk", "hp", "max_hp"]:
		if not unit.has(key):
			return false
	if unit.get("name") != current.get("name") or unit.get("color") != current.get("color"):
		return false
	if not unit.get("text") is String or not unit.get("sigil") is String:
		return false
	if not unit.get("boss", false) is bool or bool(unit.get("boss", false)) != bool(current.get("boss", false)):
		return false
	if not _integer_in_range(unit.get("cost"), 0, 10):
		return false
	if not _integer_in_range(unit.get("atk"), 0, MAX_UNIT_STAT):
		return false
	if not _integer_in_range(unit.get("hp"), 1, MAX_UNIT_STAT):
		return false
	if not _integer_in_range(unit.get("max_hp"), 1, MAX_UNIT_STAT) or float(unit.hp) > float(unit.max_hp):
		return false
	if unit.has("traits") and (not unit.traits is Array or unit.traits != [LEGACY_SIGILS[id]]):
		return false
	for key in ["token", "collapse", "drop", "entry", "aura", "auto_summon", "tags", "canonical_name"]:
		if current.has(key):
			if unit.has(key) and unit.get(key) != current[key]:
				return false
		elif unit.has(key):
			return false
	if unit.has("effect") and (not unit.effect is String or unit.effect != str(current.get("effect", ""))):
		return false
	if unit.has("form") and (not unit.form is String or not unit.form in ["契约", "战利品"]):
		return false
	if unit.has("life_cost") and not _integer_in_range(unit.life_cost, 0, 100):
		return false
	if unit.has("netted") and not unit.netted is bool:
		return false
	if unit.has("inherited") and not unit.inherited is bool:
		return false
	if unit.has("base_atk") and not _integer_in_range(unit.base_atk, 0, MAX_UNIT_STAT):
		return false
	if unit.has("collapse_turn") and (not current.get("collapse", false) or not _integer_in_range(unit.collapse_turn, 1, MAX_BATTLE_TURNS + 1)):
		return false
	# The legacy Slime God had no entry metadata. Never bless an injected current field.
	if id == "slimegod" and unit.has("entry"):
		return false
	return valid_unit_auxiliary(unit, id)

static func _matches_static_identity(unit: Dictionary, definition: Dictionary) -> bool:
	if unit.get("name", null) != definition.get("name", null):
		return false
	if unit.get("color", null) != definition.get("color", null):
		return false
	if unit.has("boss") and (not unit.boss is bool or bool(unit.boss) != bool(definition.get("boss", false))):
		return false
	return true

static func _valid_traits(value: Variant, definition: Dictionary) -> bool:
	if not value is Array:
		return false
	var seen: Dictionary = {}
	for trait_value in value:
		if not trait_value is String or not CardTraits.KNOWN_TRAITS.has(trait_value) or seen.has(trait_value):
			return false
		seen[trait_value] = true
	return value == definition.get("traits", [])

static func _migrate_unit_auxiliary(unit: Dictionary) -> bool:
	var id: String = str(unit.get("id", ""))
	if not valid_unit_auxiliary(unit, id):
		return false
	if not unit.has("statuses"):
		unit["statuses"] = {}
	return true

static func _migrate_inheritance_metadata(data: Dictionary) -> bool:
	var inherited_value: Variant = data.get("inheritance", {})
	if not inherited_value is Dictionary or inherited_value.is_empty() or inherited_value.get("id", "") != "slimegod":
		return true
	if inherited_value.size() != 7:
		return false
	for key in ["attack", "health", "deck_index"]:
		if not _integer_in_range(inherited_value.get(key, null), 0, MAX_UNIT_STAT): return false
	if not inherited_value.get("form", "") is String or inherited_value.form not in ["", "contract", "trophy"]:
		return false
	if inherited_value.get("effect", null) != "" or inherited_value.get("spell", null) != false:
		return false
	if int(inherited_value.attack) < 2 or int(inherited_value.health) < 9:
		return false
	inherited_value.attack = 6 + maxi(0, int(inherited_value.attack) - 2)
	inherited_value.health = 6 + maxi(0, int(inherited_value.health) - 9)
	return true

static func migrate_legacy_inheritance_option(option: Variant) -> bool:
	if not option is Dictionary or not option.has("id") or option.id != "slimegod":
		return true
	if option.size() != 8:
		return false
	for key in ["attack", "health", "upgrade_attack", "upgrade_health"]:
		if not _integer_in_range(option.get(key, null), 0, MAX_UNIT_STAT): return false
	if not option.get("form", "") is String or option.form not in ["", "contract", "trophy"]:
		return false
	if option.get("effect", null) != "" or option.get("spell", null) != false:
		return false
	var old_signature := int(option.attack) == 2 + int(option.upgrade_attack) and int(option.health) == 9 + int(option.upgrade_health) * 2
	var current_signature := int(option.attack) == 6 + int(option.upgrade_attack) and int(option.health) == 6 + int(option.upgrade_health) * 2
	if old_signature:
		option.attack = 6 + int(option.upgrade_attack)
		option.health = 6 + int(option.upgrade_health) * 2
		return true
	return current_signature

static func migrate_legacy_run_record(record: Variant) -> bool:
	if not record is Dictionary:
		return true
	var inheritance_value: Variant = record.get("inheritance", null)
	if not inheritance_value is Array:
		return true
	for option in inheritance_value:
		if not migrate_legacy_inheritance_option(option):
			return false
	return true

static func valid_unit_auxiliary(unit: Dictionary, id: String) -> bool:
	if unit.has("statuses") and not CombatAfflictions.valid_statuses(unit.get("statuses")):
		return false
	var definition: Dictionary = Catalog.card(id)
	for pair in [["earth_shield_used", "大地护身"], ["bloodline_triggered", "血脉相连"]]:
		var key: String = pair[0]
		if not unit.has(key):
			continue
		if not unit.get(key) is bool or not CardTraits.has_trait(definition, str(pair[1])):
			return false
	if unit.has("tidal_active"):
		if not unit.get("tidal_active") is bool or not CardTraits.has_trait(definition, "涌潮悲歌"):
			return false
	return true

static func _migrate_legacy_slimegod(unit: Dictionary, data: Dictionary, side: String) -> bool:
	var baseline := _slimegod_baselines(unit, data, side)
	if baseline.is_empty():
		return false
	var old_attack: int = int(baseline.old_attack)
	var old_health: int = int(baseline.old_health)
	var new_attack: int = int(baseline.new_attack)
	var new_health: int = int(baseline.new_health)
	var old_cost: int = int(baseline.old_cost)
	if int(unit.cost) != old_cost:
		return false
	if unit.has("base_atk") and int(unit.base_atk) != old_attack:
		return false
	var attack_delta: int = int(unit.atk) - old_attack
	var base_delta: int = int(unit.get("base_atk", old_attack)) - old_attack
	var max_hp_delta: int = int(unit.max_hp) - old_health
	var damage_taken: int = int(unit.max_hp) - int(unit.hp)
	var mapped_max_hp: int = new_health + max_hp_delta
	var mapped_hp: int = maxi(1, mapped_max_hp - damage_taken)
	var mapped_atk: int = new_attack + attack_delta
	var mapped_base_atk: int = new_attack + base_delta
	if mapped_max_hp < 1 or mapped_max_hp > MAX_UNIT_STAT or mapped_hp > mapped_max_hp:
		return false
	if mapped_atk < 0 or mapped_atk > MAX_UNIT_STAT or mapped_base_atk < 0 or mapped_base_atk > MAX_UNIT_STAT:
		return false
	var current: Dictionary = Catalog.card("slimegod")
	var old_text: String = LEGACY_TEXT["slimegod"]
	unit.cost = 5 if baseline.form == "契约" else 6
	unit.atk = mapped_atk
	unit.base_atk = mapped_base_atk
	unit.max_hp = mapped_max_hp
	unit.hp = mapped_hp
	unit.sigil = current.sigil
	unit.traits = current.traits.duplicate(true)
	unit.text = current.text + str(unit.text).substr(old_text.length())
	unit.entry = current.entry
	if baseline.form != "":
		unit.form = baseline.form
	if baseline.form == "战利品":
		unit.life_cost = 2
	return true

static func _slimegod_baselines(unit: Dictionary, data: Dictionary, side: String) -> Dictionary:
	var attack_upgrade := 0
	var health_upgrade := 0
	if side == "board":
		var upgrades_value: Variant = data.get("upgrades", {})
		if not upgrades_value is Dictionary:
			return {}
		if upgrades_value.has("slimegod"):
			var level: Variant = upgrades_value["slimegod"]
			if not level is Dictionary or not _integer_in_range(level.get("attack", null), 0, 10000) or not _integer_in_range(level.get("health", null), 0, 10000):
				return {}
			if int(level.attack) + int(level.health) > 10000: return {}
			attack_upgrade = int(level.attack)
			health_upgrade = int(level.health)
	var form: String = str(unit.get("form", ""))
	if form.is_empty() and side == "board":
		var forms_value: Variant = data.get("boss_forms", {})
		if forms_value is Dictionary:
			var saved_form: Variant = forms_value.get("slimegod", "")
			if saved_form == "contract": form = "契约"
			elif saved_form == "trophy": form = "战利品"
	var inherited_value: Variant = data.get("inheritance", {})
	var inherited_bonus_attack := 0
	var inherited_bonus_health := 0
	if bool(unit.get("inherited", false)):
		if side != "board" or not inherited_value is Dictionary or inherited_value.get("id", "") != "slimegod":
			return {}
		if not _integer_in_range(inherited_value.get("attack", null), 0, MAX_UNIT_STAT) or not _integer_in_range(inherited_value.get("health", null), 0, MAX_UNIT_STAT):
			return {}
		inherited_bonus_attack = maxi(0, int(inherited_value.attack) - 2)
		inherited_bonus_health = maxi(0, int(inherited_value.health) - 9)
		if form.is_empty():
			var carried_form: Variant = inherited_value.get("form", "")
			if carried_form == "contract": form = "契约"
			elif carried_form == "trophy": form = "战利品"
	if not form in ["", "契约", "战利品"]:
		return {}
	if unit.has("life_cost"):
		if form != "战利品" or not _integer_in_range(unit.life_cost, 0, 100) or int(unit.life_cost) != 2:
			return {}
	elif form == "战利品":
		return {}
	if form != "战利品" and unit.get("life_cost", null) != null:
		return {}
	var old_attack: int = 2 + attack_upgrade + inherited_bonus_attack
	var new_attack: int = 6 + attack_upgrade + inherited_bonus_attack
	if form == "契约":
		old_attack -= 1
		new_attack -= 1
	elif form == "战利品":
		old_attack += 1
		new_attack += 1
	var old_health: int = 9 + health_upgrade * 2 + inherited_bonus_health
	var new_health: int = 6 + health_upgrade * 2 + inherited_bonus_health
	if bool(unit.get("inherited", false)):
		var flags_value: Variant = data.get("flags", {})
		var defeated_value: Variant = data.get("defeated", [])
		if not flags_value is Dictionary or not flags_value.get("hardmode", false) is bool or not defeated_value is Array:
			return {}
		var wall_cleared: bool = bool(flags_value.get("hardmode", false)) or defeated_value.has("wall")
		if not wall_cleared:
			if old_attack > 0: old_attack = maxi(1, int(ceil(float(old_attack) / 2.0)))
			if new_attack > 0: new_attack = maxi(1, int(ceil(float(new_attack) / 2.0)))
			old_health = maxi(1, int(ceil(float(old_health) / 2.0)))
			new_health = maxi(1, int(ceil(float(new_health) / 2.0)))
	return {"old_attack":old_attack, "new_attack":new_attack, "old_health":old_health,
		"new_health":new_health, "old_cost":3 if form == "契约" else 4, "form":form}

static func _assign_unit_uids(battle: Dictionary, allow_missing: bool) -> bool:
	var existing: Dictionary = {}
	var missing: Array[Dictionary] = []
	var maximum_existing := 0
	for side in ["board", "enemy", "enemy_queue"]:
		var units: Variant = battle.get(side, null)
		if not units is Array:
			continue
		for unit_value in units:
			if not unit_value is Dictionary:
				continue
			var unit: Dictionary = unit_value
			if not unit.has("unit_uid"):
				if not allow_missing: return false
				missing.append(unit)
				continue
			if not _integer_in_range(unit.unit_uid, 1, MAX_UNIT_UID):
				return false
			var uid := int(unit.unit_uid)
			if existing.has(uid):
				return false
			existing[uid] = true
			maximum_existing = maxi(maximum_existing, uid)
	var next_value: Variant = battle.get("next_unit_uid", null)
	var next_uid := maxi(1, maximum_existing + 1)
	if battle.has("next_unit_uid"):
		if not _integer_in_range(next_value, 1, MAX_UNIT_UID + 1):
			return false
		next_uid = int(next_value)
		if next_uid <= maximum_existing:
			return false
	for unit in missing:
		while existing.has(next_uid) and next_uid <= MAX_UNIT_UID:
			next_uid += 1
		if next_uid > MAX_UNIT_UID:
			return false
		unit["unit_uid"] = next_uid
		existing[next_uid] = true
		maximum_existing = maxi(maximum_existing, next_uid)
		next_uid += 1
	var minimum_next := maxi(1, maximum_existing + 1)
	if next_uid < minimum_next:
		next_uid = minimum_next
	if next_uid > MAX_UNIT_UID + 1:
		return false
	battle["next_unit_uid"] = next_uid
	return true

static func _integer_in_range(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float):
		return false
	var number := float(value)
	return is_finite(number) and floor(number) == number and number >= minimum and number <= maximum

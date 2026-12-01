extends RefCounted
## One-time, transactional migration for the balance revision. This module only
## touches persisted card identities and static unit snapshots; it never draws.

const Catalog = preload("res://scripts/catalog.gd")
const Expedition = preload("res://scripts/expedition.gd")
const MAX_COUNT := 1000000
const LEGACY_BASES := {
	"turtle":{"atk":1,"hp":7}, "skeleton":{"atk":2,"hp":2}, "crab":{"atk":2,"hp":5},
	"hornet":{"atk":2,"hp":3}, "imp":{"atk":3,"hp":3}, "pixie":{"atk":1,"hp":3},
	"brimstone_elemental":{"atk":3,"hp":5}, "wall":{"atk":4,"hp":10},
	"ravager":{"atk":3,"hp":12}, "polter":{"atk":3,"hp":8}, "calamitas":{"atk":5,"hp":9},
	"slime":{"atk":1,"hp":4}
}

static func migrate(data: Variant) -> bool:
	if not data is Dictionary: return false
	if data.has("balance_version"):
		return _integer_in_range(data.balance_version, 1, 1)
	var work: Dictionary = data.duplicate(true)
	if not _migrate_run(work): return false
	work["balance_version"] = 1
	data.clear()
	data.merge(work, true)
	return true

static func _migrate_run(data: Dictionary) -> bool:
	for key in ["deck", "rewards"]:
		if data.get(key) is Array: _map_array(data[key])
	if data.get("upgrades") is Dictionary and not _migrate_upgrades(data.upgrades): return false
	if data.get("inheritance") is Dictionary and not _migrate_inheritance(data.inheritance): return false
	if data.get("stats") is Dictionary and not _map_stats(data.stats): return false
	if data.get("battle") is Dictionary:
		var battle: Dictionary = data.battle
		for key in ["hand", "draw", "discard", "exiled", "enemy_draw"]:
			if battle.get(key) is Array: _map_array(battle[key])
		for side in ["board", "enemy", "enemy_queue"]:
			if battle.get(side) is Array:
				for unit in battle[side]:
					if unit is Dictionary and not _migrate_unit(unit, int(battle.get("turn", 1))): return false
		_migrate_old_bloodline(battle)
		if battle.get("fusion_stacks") is Array:
			for stack in battle.fusion_stacks:
				if not stack is Array: continue
				for entry in stack:
					if not entry is Dictionary: continue
					if entry.get("id") == "slime": entry.id = "blue_slime"
					if entry.get("source") == "board" and entry.get("unit") is Dictionary:
						if not _migrate_unit(entry.unit, int(battle.get("turn", 1))): return false
	return true

static func _migrate_unit(unit: Dictionary, turn: int) -> bool:
	if unit.get("id") == "slime":
		var def: Dictionary = Catalog.card("blue_slime")
		unit.id = "blue_slime"
		for key in ["name", "cost", "sigil", "text", "color", "drop", "collapse", "tags"]:
			if def.has(key): unit[key] = def[key].duplicate(true) if def[key] is Array or def[key] is Dictionary else def[key]
			else: unit.erase(key)
		unit["traits"] = Catalog.card("blue_slime").get("traits", []).duplicate(true)
		unit["boss"] = false
		unit["collapse_turn"] = turn + 1
	if unit.get("id") == "brimstone_elemental": unit["boss"] = true
	if unit.get("id") == "token_temp_brimstone_elemental": unit.erase("boss")
	return true

static func _migrate_old_bloodline(battle: Dictionary) -> void:
	for side in ["board", "enemy"]:
		var witches: Array = []
		for unit in battle.get(side, []):
			if unit is Dictionary and unit.get("id") == "calamitas" and bool(unit.get("bloodline_triggered", false)):
				witches.append(unit)
		if witches.size() != 1: continue
		var source: Dictionary = witches[0]
		if not _integer_in_range(source.get("unit_uid"), 1, 2147483647): continue
		for unit in battle.get(side, []):
			if unit is Dictionary and unit.get("id") in ["token_cataclysm", "token_catastrophe"] and not unit.has("bloodline_source_uid"):
				unit["bloodline_source_uid"] = int(source.unit_uid)

static func _migrate_upgrades(value: Dictionary) -> bool:
	if not value.has("slime"): return true
	var old: Variant = value.slime
	if not old is Dictionary or not _level_pair(old): return false
	var current: Variant = value.get("blue_slime", {"attack":0,"health":0})
	if not current is Dictionary or not _level_pair(current): return false
	var attack := int(old.attack) + int(current.attack)
	var health := int(old.health) + int(current.health)
	if attack > Expedition.MAX_CARD_UPGRADE_LEVELS or health > Expedition.MAX_CARD_UPGRADE_LEVELS or attack + health > Expedition.MAX_CARD_UPGRADE_LEVELS: return false
	value["blue_slime"] = {"attack":attack,"health":health}
	value.erase("slime")
	return true

static func _level_pair(v: Dictionary) -> bool:
	return v.size() == 2 and _integer_in_range(v.get("attack"), 0, Expedition.MAX_CARD_UPGRADE_LEVELS) and _integer_in_range(v.get("health"), 0, Expedition.MAX_CARD_UPGRADE_LEVELS) and int(v.attack) + int(v.health) <= Expedition.MAX_CARD_UPGRADE_LEVELS

static func _map_stats(stats: Dictionary) -> bool:
	for category in ["played", "upgraded", "acquired", "discarded"]:
		var counts: Variant = stats.get(category)
		if not counts is Dictionary: continue
		if counts.has("slime"):
			var old: Variant = counts.slime
			var current: Variant = counts.get("blue_slime", 0)
			if not _integer_in_range(old, 0, MAX_COUNT) or not _integer_in_range(current, 0, MAX_COUNT) or int(old) + int(current) > MAX_COUNT: return false
			counts["blue_slime"] = int(old) + int(current)
			counts.erase("slime")
	return true

static func migrate_record(record: Variant) -> bool:
	return record is Dictionary and _migrate_record(record)

static func _migrate_record(record: Dictionary) -> bool:
	for key in ["most_played_card", "most_upgraded_card"]:
		if record.get(key) == "slime": record[key] = "blue_slime"
	if record.get("defeated_bosses") is Array: _map_array(record.defeated_bosses)
	if record.get("card_counts") is Dictionary and not _map_stats(record.card_counts): return false
	if record.get("inheritance") is Array:
		for option in record.inheritance:
			if option is Dictionary and not _migrate_inheritance_option(option): return false
	return true

static func _migrate_inheritance(value: Dictionary) -> bool:
	var old_id: String = str(value.get("id", ""))
	if not LEGACY_BASES.has(old_id): return true
	var attack: Variant = value.get("attack", null)
	var health: Variant = value.get("health", null)
	if not _integer_in_range(attack, 0, MAX_COUNT) or not _integer_in_range(health, 0, MAX_COUNT): return false
	var id := "blue_slime" if old_id == "slime" else old_id
	var current: Dictionary = Catalog.CARDS.get(id, {})
	if current.is_empty(): return false
	var new_attack := int(current.atk) + (int(attack) - int(LEGACY_BASES[old_id].atk))
	var new_health := int(current.hp) + (int(health) - int(LEGACY_BASES[old_id].hp))
	if new_attack < 0 or new_health < 0 or new_attack > MAX_COUNT or new_health > MAX_COUNT: return false
	value["id"] = id
	value["attack"] = new_attack
	value["health"] = new_health
	return true

static func _migrate_inheritance_option(value: Dictionary) -> bool:
	var old_id: String = str(value.get("id", ""))
	if not LEGACY_BASES.has(old_id): return true
	for key in ["upgrade_attack", "upgrade_health"]:
		if not _integer_in_range(value.get(key, null), 0, MAX_COUNT): return false
	var id := "blue_slime" if old_id == "slime" else old_id
	var current: Dictionary = Catalog.CARDS.get(id, {})
	if current.is_empty(): return false
	var attack := int(current.atk) + int(value.upgrade_attack)
	var health := int(current.hp) + int(value.upgrade_health) * 2
	if attack > MAX_COUNT or health > MAX_COUNT: return false
	value["id"] = id
	value["attack"] = attack
	value["health"] = health
	return true

static func _map_array(values: Array) -> void:
	for i in range(values.size()):
		if values[i] == "slime": values[i] = "blue_slime"

static func _integer_in_range(value: Variant, low: int, high: int) -> bool:
	if not (value is int or value is float): return false
	var n := float(value)
	return is_finite(n) and floor(n) == n and n >= low and n <= high

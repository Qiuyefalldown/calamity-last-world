extends RefCounted
## Centralized expedition difficulty values and one-time save migration.

const VERSION := 1
const PLAYER_BASE_HP := 20
const ORDINARY_ENEMY_HP := 25
const BOSS_HEALTH_MODE := 1
const OLD_PLAYER_BASE_HP := 36
const MAX_HP := 10000

static func boss_entity_hp(boss_id: String, catalog_cards: Dictionary) -> int:
	return int(catalog_cards.get(boss_id, {}).get("hp", 0)) * 2

static func migrate_save(data: Dictionary) -> bool:
	if data.has("difficulty_version"):
		return _integer_in_range(data.difficulty_version, VERSION, VERSION)
	if not _integer_in_range(data.get("hp", null), 0, MAX_HP): return false
	if not _integer_in_range(data.get("max_hp", null), 1, MAX_HP): return false
	if int(data.hp) > int(data.max_hp): return false
	var active := str(data.get("phase", "")) != "ending"
	var old_max := int(data.get("max_hp", OLD_PLAYER_BASE_HP))
	var new_max := old_max
	if active:
		new_max = maxi(1, old_max - (OLD_PLAYER_BASE_HP - PLAYER_BASE_HP))
		data["max_hp"] = new_max
		data["hp"] = mini(int(data.get("hp", new_max)), new_max)
	data["difficulty_version"] = VERSION
	return true

static func _integer_in_range(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float): return false
	var number := float(value)
	return is_finite(number) and floor(number) == number and number >= minimum and number <= maximum

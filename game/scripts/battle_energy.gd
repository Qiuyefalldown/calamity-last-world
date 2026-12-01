extends RefCounted
## All energy gains pass through the current ceiling. Raising the ceiling is
## separate from refilling it, so future ramp cards need no turn-rule changes.

const MAX_CAP := 6
const BASE_CAP := 2
const LEGACY_MAX_CAP := 1000000

static func initialize(battle: Dictionary, starting_bonus: int = 0) -> void:
	var opening := starting_ceiling(starting_bonus)
	battle["energy_cap"] = opening
	battle.energy = opening

static func starting_ceiling(starting_bonus: int = 0) -> int:
	return clampi(BASE_CAP + starting_bonus, BASE_CAP, MAX_CAP)

static func ceiling(battle: Dictionary) -> int:
	return mini(MAX_CAP, int(battle.get("energy_cap", maxi(int(battle.get("energy", 2)), int(battle.get("turn", 1)) + 1))))

static func gain(battle: Dictionary, amount: int) -> void:
	battle.energy = clampi(int(battle.energy) + amount, 0, ceiling(battle))

static func raise_cap(battle: Dictionary, amount: int, grant_difference: bool = false) -> bool:
	var current := ceiling(battle)
	if amount <= 0 or current >= MAX_CAP: return false
	var increase := mini(amount, MAX_CAP - current)
	battle["energy_cap"] = current + increase
	if grant_difference: gain(battle, increase)
	return true

static func next_turn(battle: Dictionary) -> void:
	if ceiling(battle) < MAX_CAP: raise_cap(battle, 1)
	battle.energy = ceiling(battle)

static func normalize(battle: Dictionary) -> void:
	var normalized_cap := clampi(ceiling(battle), 2, MAX_CAP)
	battle["energy_cap"] = normalized_cap
	battle["energy"] = clampi(int(battle.get("energy", normalized_cap)), 0, normalized_cap)

## Validates old saves against their historical range, then canonicalizes them
## for the current six-point rules. Mutates only after every old value passes.
static func prepare_for_load(value: Variant) -> bool:
	if not value is Dictionary: return true
	var battle: Dictionary = value.duplicate(true)
	if not battle.has("energy"): return not battle.has("energy_cap")
	var raw_energy: Variant = battle.get("energy", null)
	if not _legacy_integer(raw_energy, 0, LEGACY_MAX_CAP): return false
	if battle.has("energy_cap"):
		var raw_cap: Variant = battle.energy_cap
		if not _legacy_integer(raw_cap, 2, LEGACY_MAX_CAP) or int(raw_energy) > int(raw_cap): return false
	else:
		var raw_turn: Variant = battle.get("turn", null)
		if not _legacy_integer(raw_turn, 1, 1000000): return false
		battle["energy_cap"] = maxi(2, maxi(int(raw_energy), int(raw_turn) + 1))
	normalize(battle)
	value.clear()
	value.merge(battle, true)
	return true

static func _legacy_integer(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float) or not is_finite(float(value)): return false
	return floor(float(value)) == float(value) and float(value) >= minimum and float(value) <= maximum

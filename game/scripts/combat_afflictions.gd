extends RefCounted
## Persistent per-unit and per-owner combat afflictions.

const MAX_TICK := 1000001
const MAX_TURN := 1000000
const STATUS_ORDER := ["sulfur_burn", "weak_hex"]

static func valid_statuses(value: Variant) -> bool:
	if not value is Dictionary or value.size() > STATUS_ORDER.size():
		return false
	for status_id in value:
		if not status_id is String or status_id not in STATUS_ORDER:
			return false
		var status: Variant = value[status_id]
		if not status is Dictionary or status.size() != 1 or not status.has("next_tick"):
			return false
		if not _integer_in_range(status.next_tick, 1, MAX_TICK):
			return false
	return true

static func valid_owner_statuses(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 2 or not value.has("board") or not value.has("enemy"):
		return false
	for side in value:
		if not side is String or side not in ["board", "enemy"] or not valid_statuses(value[side]):
			return false
	return true

static func normalize_statuses(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not value is Dictionary:
		return result
	for status_id in STATUS_ORDER:
		var status: Variant = value.get(status_id)
		if not status is Dictionary:
			continue
		var next_tick: Variant = status.get("next_tick")
		if _integer_in_range(next_tick, 1, MAX_TICK):
			result[status_id] = {"next_tick": int(next_tick)}
	return result

static func normalize_owner_statuses(value: Variant) -> Dictionary:
	var result := {"board": {}, "enemy": {}}
	if not value is Dictionary:
		return result
	for side in ["board", "enemy"]:
		result[side] = normalize_statuses(value.get(side, {}))
	return result

static func _integer_in_range(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float) or not is_finite(float(value)):
		return false
	return floor(float(value)) == float(value) and float(value) >= minimum and float(value) <= maximum

static func initialize_battle(battle: Dictionary) -> void:
	battle["owner_statuses"] = {"board": {}, "enemy": {}}
	for side in ["board", "enemy"]:
		for unit in battle.get(side, []):
			if unit is Dictionary:
				unit["statuses"] = {}

static func ensure_unit(unit: Dictionary) -> void:
	var statuses: Variant = unit.get("statuses")
	if not unit.has("statuses") or not statuses is Dictionary:
		unit["statuses"] = {}

static func apply_unit(owner, side: String, lane: int, status_id: String) -> bool:
	if side not in ["board", "enemy"] or status_id not in STATUS_ORDER:
		return false
	var units: Array = owner.state.get("battle", {}).get(side, [])
	if lane < 0 or lane >= units.size() or not units[lane] is Dictionary:
		return false
	var unit: Dictionary = units[lane]
	ensure_unit(unit)
	var statuses: Dictionary = unit.statuses
	if statuses.has(status_id):
		return false
	statuses[status_id] = {"next_tick": _next_tick(owner)}
	return true

static func apply_owner(owner, side: String, status_id: String) -> bool:
	if side not in ["board", "enemy"] or status_id not in STATUS_ORDER:
		return false
	var battle: Dictionary = owner.state.get("battle", {})
	var statuses: Variant = battle.get("owner_statuses")
	if not battle.has("owner_statuses") or not statuses is Dictionary:
		statuses = {}
		battle["owner_statuses"] = statuses
	var side_statuses: Variant = statuses.get(side, {})
	if not statuses.has(side) or not side_statuses is Dictionary:
		side_statuses = {}
		statuses[side] = side_statuses
	if side_statuses.has(status_id):
		return false
	side_statuses[status_id] = {"next_tick": _next_tick(owner)}
	return true

static func start_turn(owner, side: String) -> void:
	if side not in ["board", "enemy"]:
		return
	var battle: Dictionary = owner.state.get("battle", {})
	if battle.is_empty():
		return
	var field_token: Dictionary = owner._begin_field_effect(side, -1, "affliction_tick")
	_tick_owner(owner, side, battle)
	_tick_units(owner, side, battle)
	owner._finish_field_effect(field_token)

static func _tick_owner(owner, side: String, battle: Dictionary) -> void:
	var all_statuses: Variant = battle.get("owner_statuses", {})
	if not all_statuses is Dictionary:
		return
	var statuses: Variant = all_statuses.get(side, {})
	if not statuses is Dictionary:
		return
	var current_turn := _current_turn(battle)
	for status_id in STATUS_ORDER:
		var status: Variant = statuses.get(status_id)
		if not status is Dictionary or int(status.get("next_tick", MAX_TICK)) > current_turn:
			continue
		status["next_tick"] = _next_tick(owner)
		owner.damage_owner_direct(side, _damage_per_tick(status_id))

static func _tick_units(owner, side: String, battle: Dictionary) -> void:
	var units: Array = battle.get(side, [])
	var unit_uids: Array[int] = []
	for unit in units:
		if unit is Dictionary:
			unit_uids.append(int(unit.get("unit_uid", -1)))
	for uid in unit_uids:
		var lane := _lane_for_uid(battle.get(side, []), uid)
		if lane < 0:
			continue
		var card: Dictionary = battle[side][lane]
		ensure_unit(card)
		var current_turn := _current_turn(battle)
		for status_id in STATUS_ORDER:
			lane = _lane_for_uid(battle.get(side, []), uid)
			if lane < 0:
				break
			card = battle[side][lane]
			var statuses: Dictionary = card.get("statuses", {})
			var status: Variant = statuses.get(status_id)
			if not status is Dictionary or int(status.get("next_tick", MAX_TICK)) > current_turn:
				continue
			status["next_tick"] = _next_tick(owner)
			owner.damage_unit_direct(side, lane, _damage_per_tick(status_id), "", -1)

static func _lane_for_uid(units: Array, sought_uid: int) -> int:
	for lane in range(units.size()):
		var unit: Variant = units[lane]
		if unit is Dictionary and int(unit.get("unit_uid", -1)) == sought_uid:
			return lane
	return -1

static func _damage_per_tick(status_id: String) -> int:
	return 1 if status_id == "sulfur_burn" else 2

static func _current_turn(battle: Dictionary) -> int:
	return clampi(int(battle.get("turn", 1)), 1, MAX_TURN)

static func _next_tick(owner) -> int:
	var battle: Dictionary = owner.state.get("battle", {})
	return mini(MAX_TICK, _current_turn(battle) + 1)

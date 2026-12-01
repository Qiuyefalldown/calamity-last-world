extends RefCounted
## Lane-count rules and lane-sized board construction for combat state.

const SUPPORTED_LANE_COUNTS := [4, 5]
const DEFAULT_LANE_COUNT := 4

static func valid_lane_count(value: Variant) -> bool:
	if not (value is int or value is float): return false
	var number := float(value)
	if not is_finite(number) or floor(number) != number: return false
	return int(number) in SUPPORTED_LANE_COUNTS

static func empty_slots(lane_count: int = DEFAULT_LANE_COUNT) -> Array:
	if not valid_lane_count(lane_count): return []
	var slots: Array = []
	slots.resize(lane_count)
	return slots

static func count_for_battle(battle: Dictionary) -> int:
	var value: Variant = battle.get("lane_count", DEFAULT_LANE_COUNT)
	return int(value) if valid_lane_count(value) else 0

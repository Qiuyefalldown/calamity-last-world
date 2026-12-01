extends RefCounted
## Fixed regional enemy pools and two turn-count patterns per region.

const POOLS := [
	["skeleton", "skeleton", "granite", "yellow_slime", "yellow_slime", "sand_elemental"],
	["blue_slime", "blue_slime", "yellow_slime", "yellow_slime", "ebonian_blight_slime", "crimulan_blight_slime", "spider"],
	["imp", "imp", "red_slime", "red_slime", "zombie", "granite"],
	["hornet", "hornet", "spider", "spider", "turtle", "drone"],
	["skeleton", "skeleton", "spider", "spider", "granite", "flinx"],
	["eye", "eye", "pixie", "pixie", "crystal", "cloud_elemental"],
	["wulfrum", "wulfrum", "drone", "drone", "crystal", "granite"],
	["imp", "red_slime", "red_slime", "hornet", "crystal"]
]

const PATTERNS := [
	[[1, 0, 2, 1, 0, 1], [1, 1, 0, 2, 1, 0]],
	[[1, 2, 1, 0, 2, 0], [1, 0, 2, 1, 1, 0]],
	[[1, 0, 1, 2, 0, 1], [1, 1, 0, 1, 2, 0]],
	[[2, 1, 0, 1, 2, 0], [1, 2, 0, 1, 1, 0]],
	[[1, 1, 0, 2, 0, 1], [1, 0, 1, 2, 1, 0]],
	[[0, 2, 1, 0, 2, 1], [1, 0, 2, 0, 1, 2]],
	[[1, 2, 0, 1, 2, 0], [1, 0, 2, 1, 0, 2]],
	[[1, 2, 1, 0, 2, 0], [1, 0, 2, 1, 0, 2]]
]

static func cards(stage: int) -> Array:
	if stage < 0 or stage >= POOLS.size(): return []
	return POOLS[stage].duplicate()

static func pattern(stage: int, index: int) -> Array:
	if stage < 0 or stage >= PATTERNS.size() or index < 0 or index >= PATTERNS[stage].size(): return []
	return PATTERNS[stage][index].duplicate()

static func pattern_count(stage: int) -> int:
	return PATTERNS[stage].size() if stage >= 0 and stage < PATTERNS.size() else 0

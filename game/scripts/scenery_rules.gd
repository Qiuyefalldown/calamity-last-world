extends RefCounted
## Opening forest obstacles. The caller owns the battle RNG and death lifecycle.

const CardTraits = preload("res://scripts/card_traits.gd")
const EMPTY_TEMPLATE := ""
const NONEMPTY_CHANCE_PERCENT := 25
const FOREST_TEMPLATES := ["forest_edge", "old_growth", "fallen_path", "rocky_glade"]

static func populate(owner, _biome_id: String = "grassland", is_boss: bool = false) -> Array:
	var battle: Dictionary = owner.state.get("battle", {})
	if battle.is_empty():
		return []
	# Persist even the blank result so rendering and loading never redraw scenery.
	battle["scenery_template"] = EMPTY_TEMPLATE
	battle["scenery_units"] = []
	if is_boss or bool(battle.get("boss", false)):
		return []
	var roll: int = owner.rng.randi_range(0, 99)
	owner.state["rng"] = owner.rng.state
	if roll >= NONEMPTY_CHANCE_PERCENT:
		return []
	var template_index: int = mini(FOREST_TEMPLATES.size() - 1, roll * FOREST_TEMPLATES.size() / NONEMPTY_CHANCE_PERCENT)
	var template_id: String = FOREST_TEMPLATES[template_index]
	var lanes: int = clampi(int(battle.get("lane_count", 4)), 4, 5)
	var placements := _placements(template_id, lanes)
	var enemy: Array = battle.get("enemy", [])
	var placed: Array = []
	for placement in placements:
		var lane: int = int(placement.lane)
		if lane < 0 or lane >= enemy.size() or enemy[lane] != null:
			continue
		var id: String = str(placement.id)
		var unit: Dictionary = owner.unit(id, false)
		if unit.is_empty():
			continue
		# Scenery is a normal attack target, but has no entry/death summon effect.
		unit["scenery"] = true
		enemy[lane] = unit
		placed.append({"lane": lane, "id": id})
	battle["scenery_template"] = template_id
	battle["scenery_units"] = placed.duplicate(true)
	return placed.duplicate(true)

static func on_death(owner, dead_unit: Dictionary) -> int:
	if not bool(dead_unit.get("scenery", false)):
		return 0
	var reward := maxi(0, int(dead_unit.get("ore_on_death", 0)))
	if reward <= 0:
		return 0
	owner.state["ore"] = maxi(0, int(owner.state.get("ore", 0))) + reward
	owner.note("「%s」崩塌，拾得 %d 矿。" % [str(dead_unit.get("name", "场景")), reward])
	return reward

static func blocks_flying(card: Dictionary) -> bool:
	return bool(card.get("scenery", false)) or CardTraits.has_trait(card, "阻挡飞行")

static func _placements(template_id: String, lane_count: int) -> Array:
	var center := lane_count / 2
	match template_id:
		"forest_edge":
			return [{"lane": 0, "id": "scenery_tree"}, {"lane": lane_count - 1, "id": "scenery_stone"}]
		"old_growth":
			return [{"lane": maxi(0, center - 1), "id": "scenery_tree"}, {"lane": mini(lane_count - 1, center + 1), "id": "scenery_tree"}]
		"fallen_path":
			return [{"lane": center, "id": "scenery_stone"}, {"lane": mini(lane_count - 1, center + 1), "id": "scenery_tree"}]
		"rocky_glade":
			return [{"lane": 0, "id": "scenery_stone"}, {"lane": center, "id": "scenery_stone"}]
	return []

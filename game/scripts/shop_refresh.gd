extends RefCounted
## Deterministic stock generation for a single paid refresh per shop visit.

const Catalog = preload("res://scripts/catalog.gd")
const CardPacks = preload("res://scripts/card_packs.gd")

const REFRESH_CARD_COUNT := 3
const REFRESH_PACK_COUNT := 2

static func package_pool() -> Array:
	var ids: Array = []
	for definition in CardPacks.all_packs():
		var id := str(definition.get("id", ""))
		if not id.is_empty() and CardPacks.valid_definition(definition) and not ids.has(id):
			ids.append(id)
	return ids

static func valid_package_pool(value: Variant) -> bool:
	if not value is Array or value.is_empty() or value.size() > 1000:
		return false
	var seen: Dictionary = {}
	for id in value:
		if not id is String or seen.has(id) or CardPacks.catalog(id).is_empty():
			return false
		seen[id] = true
	return true

static func packages_for_region(stage: int, pool: Array) -> Array:
	if stage < 0 or stage >= Catalog.BOSSES.size():
		return []
	var region := str(Catalog.BOSSES[stage].get("biome", ""))
	var offers: Array = []
	for id in pool:
		var definition: Dictionary = CardPacks.catalog(str(id))
		if not definition.is_empty() and str(definition.get("region", "")) == region:
			offers.append(str(id))
	return offers

static func refresh_cards(seed_value: Variant, stage: int, pool: Array, excluded: Array) -> Array:
	var candidates: Array = []
	for id in pool:
		if not id is String or not Catalog.is_collectible(id) or Catalog.CARDS[id].get("boss", false) or id in excluded:
			continue
		if not candidates.has(id):
			candidates.append(id)
	return _draw(seed_value, stage, "cards", candidates, REFRESH_CARD_COUNT)

static func refresh_packages(seed_value: Variant, stage: int, pool: Array, excluded: Array) -> Array:
	var candidates: Array = []
	for id in pool:
		if not id is String or CardPacks.catalog(id).is_empty() or id in excluded:
			continue
		if not candidates.has(id):
			candidates.append(id)
	return _draw(seed_value, stage, "packages", candidates, REFRESH_PACK_COUNT)

static func _draw(seed_value: Variant, stage: int, shelf: String, candidates: Array, count: int) -> Array:
	if stage < 0 or stage >= Catalog.BOSSES.size() or candidates.size() < count:
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("merchant-refresh:%s:%d:1:%s" % [str(seed_value), stage, shelf])
	var result: Array = []
	while result.size() < count:
		var index := rng.randi_range(0, candidates.size() - 1)
		result.append(candidates[index])
		candidates.remove_at(index)
	return result

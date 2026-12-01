extends RefCounted
## Data-backed expedition pack catalog. Definitions live in game/content/packs.json.

const Catalog = preload("res://scripts/catalog.gd")
const CardTraits = preload("res://scripts/card_traits.gd")
const PACKS_PATH := "res://content/packs.json"
const RARITIES := ["common", "spell", "rare", "boss"]
const DRAW_COUNTS := [3, 5]
const DEFAULT_RARITY_WEIGHTS := {"common": 1.0, "rare": 0.75, "spell": 0.5, "boss": 0.09}

static var _cached: Array = []
static var _rarity_weights: Dictionary = DEFAULT_RARITY_WEIGHTS.duplicate(true)
static var _defeated_boss_pool_enabled := false

static func valid_rarity_weights(value: Variant) -> bool:
	if not value is Dictionary or value.size() != RARITIES.size(): return false
	for rarity in RARITIES:
		if not value.has(rarity): return false
		var weight: Variant = value[rarity]
		if not (weight is int or weight is float): return false
		var number := float(weight)
		if not is_finite(number) or number <= 0.0 or number > 1000.0: return false
	return true

static func rarity_weights(pack_id: String = "") -> Dictionary:
	if _cached.is_empty(): _load_catalog()
	var definition := catalog(pack_id) if not pack_id.is_empty() else {}
	var weights: Dictionary = definition.get("rarity_weights", _rarity_weights)
	return weights.duplicate(true)

static func list_packs() -> Array:
	# Kept as the original eight-region catalog surface for older callers.
	var all := all_packs()
	var regions: Array = []
	for definition in all:
		if definition.get("id", "") in ["desert", "slimegod", "wall", "ravager", "polter", "dog", "exo", "calamitas"]:
			regions.append(definition)
	return regions

static func all_packs() -> Array:
	if _cached.is_empty(): _load_catalog()
	return _cached.duplicate(true)

static func catalog(pack_id: String) -> Dictionary:
	for definition in all_packs():
		if definition.get("id", "") == pack_id: return definition
	return {}

static func register_pack(definition: Dictionary, replace_existing: bool = false) -> bool:
	if not valid_definition(definition): return false
	if _cached.is_empty(): _load_catalog()
	for index in range(_cached.size()):
		if _cached[index].id != definition.id: continue
		if not replace_existing: return false
		_cached[index] = _normalized_definition(definition)
		return true
	_cached.append(_normalized_definition(definition))
	return true

static func reset_catalog() -> void:
	_cached.clear()
	_load_catalog()

static func valid_definition(value: Variant) -> bool:
	if not value is Dictionary: return false
	for key in ["id", "name", "region", "theme", "allowed_rarities", "draw_count", "choose_count", "ore_price"]:
		if not value.has(key): return false
	if not value.id is String or value.id.is_empty() or not value.name is String or value.name.is_empty(): return false
	if not value.region is String or value.region.is_empty() or not value.theme is String or value.theme.is_empty(): return false
	if value.has("biome") and (not value.biome is String or value.biome.is_empty()): return false
	if value.has("fallback_non_boss") and not value.fallback_non_boss is bool: return false
	if value.has("defeated_boss_pool") and not value.defeated_boss_pool is bool: return false
	if value.has("rarity_weights") and not valid_rarity_weights(value.rarity_weights): return false
	if not value.allowed_rarities is Array or value.allowed_rarities.is_empty(): return false
	var seen_rarities := {}
	for rarity in value.allowed_rarities:
		if not rarity is String or not rarity in RARITIES or seen_rarities.has(rarity): return false
		seen_rarities[rarity] = true
	if not _valid_integer(value.draw_count, 3, 5) or not int(value.draw_count) in DRAW_COUNTS: return false
	if not _valid_integer(value.choose_count, 1, 1): return false
	if not _valid_integer(value.ore_price, 0, 1000000): return false
	if value.has("card_ids"):
		if not value.card_ids is Array: return false
		var seen_ids := {}
		for id in value.card_ids:
			if not id is String or not Catalog.is_collectible(id) or seen_ids.has(id): return false
			seen_ids[id] = true
	if value.has("tags"):
		if not value.tags is Array: return false
		for tag in value.tags:
			if not tag is String or tag.is_empty(): return false
	if not value.has("card_ids") and not value.has("tags"): return false
	return true

static func pool(state: Dictionary, pack_id: String, include_defeated_boss_pool: bool = true) -> Array:
	var definition := catalog(pack_id)
	if definition.is_empty(): return []
	var defeated: Array = state.get("defeated", []) if state.get("defeated", []) is Array else []
	var result: Array = []
	var ids: Array = definition.get("card_ids", [])
	for id in ids:
		if _card_allowed(id, definition, defeated): result.append(id)
	# A pack can name tags instead of individual IDs. Supported tags are stable
	# catalog attributes so content authors can add cards without code changes.
	for id in Catalog.CARDS:
		if id in result or not Catalog.is_collectible(id) or not _has_pack_tag(definition, id): continue
		if _card_allowed(id, definition, defeated): result.append(id)
	var share_defeated_bosses := include_defeated_boss_pool and bool(definition.get("defeated_boss_pool", _defeated_boss_pool_enabled))
	if share_defeated_bosses and definition.allowed_rarities.has("boss"):
		for id in defeated:
			if id is String and Catalog.CARDS.has(id) and Catalog.CARDS[id].get("boss", false) and not result.has(id):
				result.append(id)
	return result

static func open_pack(_state: Dictionary, _pack_id: String, _opening_index: int = 0) -> Array:
	# Legacy interface deliberately disabled. Real openings require Run's paid
	# shop transaction and are now managed by PackRewards.
	return []

static func _card_allowed(id: String, definition: Dictionary, defeated: Array) -> bool:
	if not Catalog.is_collectible(id): return false
	if not definition.allowed_rarities.has(Catalog.rarity(id)): return false
	return not Catalog.requires_boss_defeat(id) or defeated.has(id)

static func _has_pack_tag(definition: Dictionary, id: String) -> bool:
	var tags: Array = definition.get("tags", [])
	if tags.is_empty(): return false
	var card: Dictionary = Catalog.CARDS[id]
	if tags.has(Catalog.rarity(id)) or tags.has(Catalog.family(id).to_lower()) or tags.has(str(card.get("effect", ""))): return true
	for trait_value in CardTraits.all_traits(card):
		if tags.has(str(trait_value).to_lower()): return true
	return false

static func _load_catalog() -> void:
	_cached.clear()
	_rarity_weights = DEFAULT_RARITY_WEIGHTS.duplicate(true)
	_defeated_boss_pool_enabled = false
	if not FileAccess.file_exists(PACKS_PATH): return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PACKS_PATH))
	if not parsed is Dictionary or not parsed.get("packs") is Array: return
	if parsed.has("rarity_weights"):
		if not valid_rarity_weights(parsed.rarity_weights): return
		_rarity_weights = parsed.rarity_weights.duplicate(true)
	if parsed.has("defeated_boss_pool"):
		if not parsed.defeated_boss_pool is bool: return
		_defeated_boss_pool_enabled = parsed.defeated_boss_pool
	var seen := {}
	var fallback_non_boss := parsed.get("fallback_non_boss", false) is bool and bool(parsed.get("fallback_non_boss", false))
	for definition in parsed.packs:
		if not valid_definition(definition) or seen.has(definition.id): continue
		seen[definition.id] = true
		var normalized := _normalized_definition(definition)
		if not normalized.has("fallback_non_boss"): normalized.fallback_non_boss = fallback_non_boss
		_cached.append(normalized)

static func _valid_integer(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float): return false
	var number := float(value)
	return is_finite(number) and floor(number) == number and number >= minimum and number <= maximum

static func _normalized_definition(value: Dictionary) -> Dictionary:
	var result := value.duplicate(true)
	for key in ["draw_count", "choose_count", "ore_price"]: result[key] = int(result[key])
	return result


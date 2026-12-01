extends RefCounted
## Read-only package filter data shared by the gallery view.

const CardPacks = preload("res://scripts/card_packs.gd")
const Catalog = preload("res://scripts/catalog.gd")

static func package_filters() -> Array:
	var result: Array = []
	for definition in CardPacks.all_packs():
		var ids := _cards_from_definition(definition)
		result.append({"id": str(definition.get("id", "")), "name": str(definition.get("name", "")), "card_ids": ids})
	return result

static func cards_for_package(pack_id: String) -> Array:
	var definition: Dictionary = CardPacks.catalog(pack_id)
	if definition.is_empty():
		return []
	return _cards_from_definition(definition)

static func _cards_from_definition(definition: Dictionary) -> Array:
	var ids: Array = []
	var defeated_bosses: Array = []
	for boss in Catalog.BOSSES:
		defeated_bosses.append(str(boss.get("id", "")))
	var preview_state := {"defeated": defeated_bosses}
	var pool: Array = CardPacks.pool(preview_state, str(definition.get("id", "")), true)
	for id in pool:
		if id is String and Catalog.is_collectible(id) and not ids.has(id):
			ids.append(id)
	# This deliberately supplies a static all-defeated preview state. CardPacks
	# owns rarity/tag/shared-Boss membership; the current expedition never hides
	# catalog contents here. The shop still receives its real run state.
	return ids

static func is_package_filter(filter_id: String) -> bool:
	for package in package_filters():
		if str(package.id) == filter_id:
			return true
	return false

extends RefCounted
## Pack opening and claiming rules. Mutations are kept separate from presentation.

const Catalog = preload("res://scripts/catalog.gd")
const CardPacks = preload("res://scripts/card_packs.gd")
const LEGACY_EXCLUDED_IDS := ["sand_elemental", "elemental_heart"]

static func make_pending(state: Dictionary, pack_id: String, opening_index: int) -> Dictionary:
	var definition := CardPacks.catalog(pack_id)
	if definition.is_empty() or opening_index < 0: return {}
	var source_pool := _eligible_pool(state, pack_id, CardPacks.pool(state, pack_id, true))
	if source_pool.size() < int(definition.get("draw_count", 0)): return {}
	var source_rarities := {}
	for id in source_pool: source_rarities[id] = Catalog.rarity(id)
	var candidates := _draw_from_pool(state, pack_id, opening_index, source_pool, 2, source_rarities)
	if candidates.size() != int(definition.get("draw_count", 0)): return {}
	return {"pack_id":pack_id, "candidates":candidates, "opening_index":opening_index,
		"stage":int(state.get("stage", -1)), "draw_version":4, "source_pool":source_pool,
		"source_rarities":source_rarities}

static func draw_candidates(state: Dictionary, pack_id: String, opening_index: int, draw_version: int = 2, excluded_ids: Array = []) -> Array:
	var definition := CardPacks.catalog(pack_id)
	if definition.is_empty() or opening_index < 0 or not draw_version in [1, 2]: return []
	var source := CardPacks.pool(state, pack_id, draw_version == 2)
	if pack_id in ["grass", "slimegod"]:
		for index in range(source.size()):
			if source[index] == "blue_slime": source[index] = "slime"
	var filtered := _eligible_pool(state, pack_id, source, excluded_ids)
	return _draw_from_pool(state, pack_id, opening_index, filtered, draw_version)

static func _eligible_pool(state: Dictionary, pack_id: String, source: Array, excluded_ids: Array = []) -> Array:
	var definition := CardPacks.catalog(pack_id)
	if definition.is_empty(): return []
	var deck: Array = state.get("deck", []) if state.get("deck", []) is Array else []
	var filtered: Array = []
	for id in source:
		if not id is String or not Catalog.CARDS.has(id) or (Catalog.is_legacy_alias(id) and not id == "slime") or id in excluded_ids: continue
		if Catalog.CARDS[id].get("boss", false) and deck.has(id): continue
		if not filtered.has(id): filtered.append(id)
	var count := int(definition.get("draw_count", 0))
	if filtered.size() < count and bool(definition.get("fallback_non_boss", false)):
		# The fallback is deliberately non-Boss and cannot add an undefeated Boss.
		# Shared defeated Bosses come only from the explicit pool.
		for id in Catalog.CARDS:
			if id in excluded_ids or not Catalog.is_collectible(id) or Catalog.CARDS[id].get("boss", false) or id in filtered: continue
			if not Catalog.rarity(id) in ["common", "spell", "rare"]: continue
			filtered.append(id)
	return filtered

static func _draw_from_pool(state: Dictionary, pack_id: String, opening_index: int, source: Array, draw_version: int, saved_rarities: Dictionary = {}) -> Array:
	var definition := CardPacks.catalog(pack_id)
	if definition.is_empty() or opening_index < 0 or not draw_version in [1, 2] or source.size() < int(definition.get("draw_count", 0)): return []
	var filtered := source.duplicate()
	var count := int(definition.get("draw_count", 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("card-pack:%s:%s:%d" % [str(state.get("seed", "0")), str(definition.region), opening_index])
	var result: Array = []
	if draw_version == 1:
		while result.size() < count:
			var selected := rng.randi_range(0, filtered.size() - 1)
			result.append(filtered[selected])
			filtered.remove_at(selected)
		return result
	var weights := CardPacks.rarity_weights(pack_id)
	while result.size() < count:
		var groups := {}
		for id in filtered:
			var rarity: String = str(saved_rarities.get(id, "rare" if id == "brimstone_elemental" else ("common" if id == "slime" else Catalog.rarity(id))))
			if not groups.has(rarity): groups[rarity] = []
			groups[rarity].append(id)
		var total_weight := 0.0
		for rarity in groups: total_weight += float(weights[rarity])
		var roll := rng.randf() * total_weight
		var chosen_rarity := ""
		for rarity in groups:
			roll -= float(weights[rarity])
			if roll < 0.0:
				chosen_rarity = rarity
				break
		if chosen_rarity.is_empty(): chosen_rarity = groups.keys().back()
		var candidates: Array = groups[chosen_rarity]
		var picked_id: String = candidates[rng.randi_range(0, candidates.size() - 1)]
		result.append(picked_id)
		filtered.erase(picked_id)
	return result

static func valid_pending(pending: Variant, state: Dictionary) -> bool:
	if not pending is Dictionary or pending.size() not in [4, 5, 6, 7]: return false
	var draw_version := 1
	if pending.size() == 5:
		if not pending.has("draw_version") or not _integer_in_range(pending.draw_version, 2, 2): return false
		draw_version = 2
	elif pending.size() == 6:
		if (not pending.has("draw_version") or not _integer_in_range(pending.draw_version, 3, 3)
			or not pending.has("source_pool") or not pending.source_pool is Array): return false
		draw_version = 3
	elif pending.size() == 7:
		if (not pending.has("draw_version") or not _integer_in_range(pending.draw_version, 4, 4)
			or not pending.has("source_pool") or not pending.source_pool is Array
			or not pending.has("source_rarities") or not pending.source_rarities is Dictionary): return false
		draw_version = 4
	for key in ["pack_id", "candidates", "opening_index", "stage"]:
		if not pending.has(key): return false
	if not pending.pack_id is String or not pending.candidates is Array: return false
	var definition := CardPacks.catalog(pending.pack_id)
	if definition.is_empty(): return false
	if not _integer_in_range(pending.opening_index, 0, 1000000) or not _integer_in_range(pending.stage, 0, Catalog.BOSSES.size() - 1): return false
	if int(pending.stage) != int(state.get("stage", -1)): return false
	if pending.candidates.size() != int(definition.get("draw_count", -1)): return false
	var seen := {}
	for id in pending.candidates:
		if not id is String or not _legal_pool_card(definition, id, draw_version <= 3) or seen.has(id): return false
		var legacy_rare_boss: bool = draw_version == 3 and id == "brimstone_elemental"
		if Catalog.CARDS[id].get("boss", false) and not legacy_rare_boss and state.get("deck", []).has(id): return false
		if Catalog.requires_boss_defeat(id) and not legacy_rare_boss and not state.get("defeated", []).has(id): return false
		seen[id] = true
	if draw_version in [3, 4]:
		var source_seen := {}
		var current_source := _eligible_pool(state, pending.pack_id, CardPacks.pool(state, pending.pack_id, true))
		var raw_source := CardPacks.pool(state, pending.pack_id, true)
		if pending.source_pool.size() < int(definition.get("draw_count", 0)): return false
		for id in pending.source_pool:
			if not id is String or not _legal_pool_card(definition, id, draw_version == 3) or source_seen.has(id): return false
			if id == "slime" and draw_version == 3:
				if not raw_source.has(str(Catalog.canonical_id(id))): return false
			elif id == "brimstone_elemental" and draw_version == 3:
				if not raw_source.has(id): return false
			elif not current_source.has(id): return false
			if Catalog.CARDS[id].get("boss", false) and id != "brimstone_elemental":
				if not state.get("defeated", []).has(id) or state.get("deck", []).has(id): return false
			source_seen[id] = true
		if draw_version == 3:
			return _draw_from_pool(state, pending.pack_id, int(pending.opening_index), pending.source_pool, 2) == pending.candidates
		var rarity_map: Dictionary = pending.source_rarities
		if rarity_map.size() != source_seen.size(): return false
		for id in source_seen:
			if not rarity_map.has(id) or not rarity_map[id] is String or not CardPacks.RARITIES.has(rarity_map[id]): return false
			if rarity_map[id] != Catalog.rarity(id): return false
		return _draw_from_pool(state, pending.pack_id, int(pending.opening_index), pending.source_pool, 2, rarity_map) == pending.candidates
	return draw_candidates(state, pending.pack_id, int(pending.opening_index), draw_version, LEGACY_EXCLUDED_IDS) == pending.candidates

static func can_claim(state: Dictionary, card_index: int, replacement_index: int = -1) -> bool:
	var pending = state.get("pending_pack", {})
	if not valid_pending(pending, state) or card_index < 0 or card_index >= pending.candidates.size(): return false
	var id: String = str(Catalog.canonical_id(pending.candidates[card_index]))
	var deck: Array = state.get("deck", [])
	var boss := bool(Catalog.CARDS[id].get("boss", false))
	if replacement_index != -1: return false
	return not boss or not deck.has(id)

static func apply_claim(state: Dictionary, card_index: int, replacement_index: int = -1) -> Dictionary:
	if not can_claim(state, card_index, replacement_index): return {}
	var id: String = str(Catalog.canonical_id(state.pending_pack.candidates[card_index]))
	state.deck.append(id)
	state.erase("pending_pack")
	return {"id": id, "removed": ""}

static func _integer_in_range(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float): return false
	var number := float(value)
	return is_finite(number) and floor(number) == number and number >= minimum and number <= maximum

static func _legal_pool_card(definition: Dictionary, id: String, legacy: bool = false) -> bool:
	if not Catalog.is_collectible(id) and not (legacy and id == "slime" and Catalog.is_legacy_alias(id)): return false
	var rarity := Catalog.rarity(id)
	if legacy and id == "slime": rarity = "common"
	if legacy and id == "brimstone_elemental": rarity = "rare"
	if definition.allowed_rarities.has(rarity): return true
	return bool(definition.get("fallback_non_boss", false)) and not Catalog.CARDS[id].get("boss", false) and rarity in ["common", "spell", "rare"]

extends RefCounted
## Staged fusion materials for the player's occupied battlefield lanes.

const Catalog = preload("res://scripts/catalog.gd")
const Energy = preload("res://scripts/battle_energy.gd")
const Inheritance = preload("res://scripts/inheritance.gd")
const Battlefield = preload("res://scripts/battlefield.gd")
const HAND_LIMIT := 8
const PILE_LIMIT := 1000
const MAX_UNIT_UID := 2147483647

static func initialize(battle: Dictionary) -> void:
	battle["fusion_stacks"] = _empty_stacks(int(battle.get("lane_count", 4)))

static func _empty_stacks(lane_count: int) -> Array:
	var result: Array = []
	for _lane in range(lane_count): result.append([])
	return result

static func ensure(battle: Dictionary) -> void:
	var raw_count: Variant = battle.get("lane_count", 4)
	var board: Variant = battle.get("board", [])
	if not battle.has("lane_count") and board is Array: raw_count = board.size()
	if not Battlefield.valid_lane_count(raw_count): return
	var count := int(raw_count)
	var stacks: Variant = battle.get("fusion_stacks")
	if not stacks is Array or stacks.size() != count:
		battle["fusion_stacks"] = _empty_stacks(count)

static func migrate_battle(value: Variant) -> void:
	if not value is Dictionary or value.has("fusion_stacks"): return
	var raw_count: Variant = value.get("lane_count", 4)
	var board: Variant = value.get("board", [])
	if not value.has("lane_count") and board is Array: raw_count = board.size()
	if not Battlefield.valid_lane_count(raw_count): return
	value["fusion_stacks"] = _empty_stacks(int(raw_count))

static func overlay_count(battle: Dictionary) -> int:
	var total := 0
	var stacks: Variant = battle.get("fusion_stacks", [])
	if not stacks is Array: return 0
	for stack in stacks:
		if stack is Array: total += stack.size()
	return total

static func max_stack_size() -> int:
	var maximum := 0
	for recipe in Catalog.fusion_recipes(): maximum = maxi(maximum, maxi(0, recipe.slots.size() - 1))
	return maximum

static func hand_capacity_available(battle: Dictionary) -> int:
	return maxi(0, HAND_LIMIT - overlay_count(battle) - battle.get("hand", []).size())

static func is_lane_stacked(battle: Dictionary, lane: int) -> bool:
	var stacks: Variant = battle.get("fusion_stacks", [])
	return stacks is Array and lane >= 0 and lane < stacks.size() and stacks[lane] is Array and not stacks[lane].is_empty()

static func snapshot(battle: Dictionary, lane: int) -> Dictionary:
	var result := {"lane": lane, "base": {}, "overlays": [], "candidates": []}
	if lane < 0 or lane >= battle.get("board", []).size(): return result
	var base: Variant = battle.board[lane]
	if base is Dictionary: result.base = base.duplicate(true)
	var stacks: Variant = battle.get("fusion_stacks", [])
	if stacks is Array and lane < stacks.size() and stacks[lane] is Array:
		result.overlays = stacks[lane].duplicate(true)
	var ids := _ingredient_ids(battle, lane, result.overlays)
	result.candidates = _candidate_recipes(ids)
	var complete := _complete_recipes(ids)
	result.choice_required = complete.size() > 1
	if result.choice_required: result.candidates = complete
	return result

static func is_valid_partial_stack(battle: Dictionary, lane: int) -> bool:
	if lane < 0 or lane >= battle.get("board", []).size() or not battle.board[lane] is Dictionary: return false
	var stacks: Variant = battle.get("fusion_stacks", [])
	if not stacks is Array or lane >= stacks.size() or not stacks[lane] is Array or stacks[lane].is_empty(): return false
	var ids := _ingredient_ids(battle, lane, stacks[lane])
	var complete := _complete_recipes(ids)
	if complete.size() > 1: return true
	var match := _recipe_match(ids)
	return not match.is_empty() and not bool(match.complete)

static func drop_hand(owner, lane: int, hand_index: int) -> Dictionary:
	var battle: Dictionary = owner.state.get("battle", {})
	ensure(battle)
	if lane < 0 or lane >= battle.board.size(): return _failure("invalid_lane")
	if not battle.board[lane] is Dictionary: return _failure("empty_base")
	if hand_index < 0 or hand_index >= battle.hand.size(): return _failure("invalid_hand_index")
	var id: String = str(battle.hand[hand_index])
	var inherited := Inheritance.is_hand_instance(battle, hand_index)
	var definition: Dictionary = owner.card_definition(id, "", inherited)
	var paid_energy := int(definition.get("cost", 0))
	var entry := {"id": id, "inherited": inherited, "paid_energy": paid_energy, "source": "hand", "origin_lane": -1, "unit": {}}
	var next_entries: Array = battle.fusion_stacks[lane].duplicate(true)
	next_entries.append(entry)
	var ingredients := _ingredient_ids(battle, lane, next_entries)
	var match := _recipe_match(ingredients)
	if match.is_empty(): return _failure("not_candidate")
	var complete := _complete_recipes(ingredients)
	if int(battle.energy) < paid_energy: return _failure("not_enough_energy")
	if battle.exiled.size() + ingredients.size() > PILE_LIMIT: return _failure("exile_full")
	if not complete.is_empty() and int(battle.get("next_unit_uid", 1)) > MAX_UNIT_UID: return _failure("unit_uid_exhausted")
	if complete.size() != 1 and battle.hand.size() + overlay_count(battle) > HAND_LIMIT: return _failure("hand_reservation")
	battle.energy -= paid_energy
	battle.hand.remove_at(hand_index)
	battle.hand_inherited.remove_at(hand_index)
	battle.fusion_stacks[lane].append(entry)
	if complete.size() == 1:
		_complete(owner, lane, complete[0])
		return {"success": true, "kind": "fused", "paid_energy": paid_energy, "output_id": str(complete[0].id)}
	if complete.size() > 1:
		return {"success": true, "kind": "choose", "paid_energy": paid_energy, "candidates": _candidate_ids(complete)}
	return {"success": true, "kind": "stacked", "paid_energy": paid_energy, "output_id": ""}

static func drop_unit(owner, source_lane: int, target_lane: int) -> Dictionary:
	var battle: Dictionary = owner.state.get("battle", {})
	ensure(battle)
	if source_lane < 0 or source_lane >= battle.board.size() or target_lane < 0 or target_lane >= battle.board.size(): return _failure("invalid_lane")
	if source_lane == target_lane: return _failure("same_lane")
	if not battle.board[target_lane] is Dictionary: return _failure("empty_base")
	if is_lane_stacked(battle, source_lane): return _failure("source_lane_stacked")
	if not battle.board[source_lane] is Dictionary: return _failure("empty_source")
	var source: Dictionary = battle.board[source_lane]
	var entry := {"id": str(source.get("id", "")), "inherited": bool(source.get("inherited", false)), "paid_energy": 0, "source": "board", "origin_lane": source_lane, "unit": source.duplicate(true)}
	var next_entries: Array = battle.fusion_stacks[target_lane].duplicate(true)
	next_entries.append(entry)
	var ingredients := _ingredient_ids(battle, target_lane, next_entries)
	var match := _recipe_match(ingredients)
	if match.is_empty():
		return {"success": false, "reason": "not_candidate", "fallback_move": not is_lane_stacked(battle, target_lane)}
	if battle.exiled.size() + ingredients.size() > PILE_LIMIT: return _failure("exile_full")
	var complete := _complete_recipes(ingredients)
	if not complete.is_empty() and int(battle.get("next_unit_uid", 1)) > MAX_UNIT_UID: return _failure("unit_uid_exhausted")
	if complete.size() != 1 and battle.hand.size() + overlay_count(battle) + 1 > HAND_LIMIT: return _failure("hand_reservation")
	battle.board[source_lane] = null
	battle.fusion_stacks[target_lane].append(entry)
	if complete.size() == 1:
		_complete(owner, target_lane, complete[0])
		return {"success": true, "kind": "fused", "paid_energy": 0, "output_id": str(complete[0].id)}
	if complete.size() > 1:
		return {"success": true, "kind": "choose", "paid_energy": 0, "candidates": _candidate_ids(complete)}
	return {"success": true, "kind": "stacked", "paid_energy": 0, "output_id": ""}

static func choose(owner, lane: int, id: String) -> Dictionary:
	var battle: Dictionary = owner.state.get("battle", {})
	ensure(battle)
	if lane < 0 or lane >= battle.get("board", []).size(): return _failure("invalid_lane")
	if not battle.board[lane] is Dictionary or not is_lane_stacked(battle, lane): return _failure("no_pending_choice")
	var candidates := _complete_recipes(_ingredient_ids(battle, lane, battle.fusion_stacks[lane]))
	if candidates.size() < 2: return _failure("no_pending_choice")
	for recipe in candidates:
		if str(recipe.id) == id:
			var ingredient_count: int = battle.fusion_stacks[lane].size() + 1
			if battle.exiled.size() + ingredient_count > PILE_LIMIT: return _failure("exile_full")
			if int(battle.get("next_unit_uid", 1)) > MAX_UNIT_UID: return _failure("unit_uid_exhausted")
			_complete(owner, lane, recipe)
			return {"success": true, "kind": "fused", "paid_energy": 0, "output_id": id}
	return _failure("invalid_choice")

static func remove_to_hand(owner, lane: int, stack_index: int) -> Dictionary:
	var battle: Dictionary = owner.state.get("battle", {})
	ensure(battle)
	if lane < 0 or lane >= battle.fusion_stacks.size(): return _failure("invalid_lane")
	var stack: Array = battle.fusion_stacks[lane]
	if stack_index < 0 or stack_index >= stack.size(): return _failure("invalid_stack_index")
	var entry: Dictionary = stack[stack_index]
	if battle.hand.size() + overlay_count(battle) > HAND_LIMIT: return _failure("hand_reservation")
	stack.remove_at(stack_index)
	battle.hand.append(str(entry.id))
	battle.hand_inherited.append(bool(entry.inherited))
	var refund := mini(int(entry.get("paid_energy", 0)), maxi(0, Energy.ceiling(battle) - int(battle.energy)))
	if refund > 0: Energy.gain(battle, refund)
	return {"success": true, "id": str(entry.id), "inherited": bool(entry.inherited), "source": str(entry.source), "paid_energy": int(entry.paid_energy), "energy_refund": refund, "returned_to": "hand", "unit": entry.get("unit", {}).duplicate(true)}

static func return_all(owner) -> void:
	var battle: Dictionary = owner.state.get("battle", {})
	ensure(battle)
	for lane in range(battle.fusion_stacks.size()):
		return_lane(owner, lane)

static func return_lane(owner, lane: int) -> void:
	var battle: Dictionary = owner.state.get("battle", {})
	ensure(battle)
	if lane < 0 or lane >= battle.fusion_stacks.size(): return
	var stack: Array = battle.fusion_stacks[lane]
	for entry in stack:
		battle.hand.append(str(entry.id))
		battle.hand_inherited.append(bool(entry.inherited))
	stack.clear()

static func _complete(owner, lane: int, recipe: Dictionary) -> void:
	var battle: Dictionary = owner.state.battle
	var base: Dictionary = battle.board[lane]
	var entries: Array = battle.fusion_stacks[lane]
	var ingredients: Array = [base]
	for entry in entries:
		if entry.source == "board": ingredients.append(entry.unit)
		else: ingredients.append(entry)
	for ingredient in ingredients:
		battle.exiled.append(str(ingredient.get("id", "")))
		battle.exiled_inherited.append(bool(ingredient.get("inherited", false)))
	battle.fusion_stacks[lane] = []
	battle.board[lane] = owner.unit(str(recipe.id))
	owner.apply_entry("board", lane)
	battle.fused_this_turn = true
	owner.note("融合「%s」：材料已放逐，不消耗额外行动资源。" % Catalog.CARDS[str(recipe.id)].name)

static func _ingredient_ids(battle: Dictionary, lane: int, entries: Array) -> Array:
	var result: Array = []
	var base: Variant = battle.board[lane]
	if base is Dictionary: result.append(str(base.get("id", "")))
	for entry in entries:
		if entry is Dictionary: result.append(str(entry.get("id", "")))
	return result

static func _candidate_recipes(ids: Array) -> Array:
	var result: Array = []
	for recipe in Catalog.fusion_recipes():
		if recipe.id in ids or ids.size() >= recipe.slots.size(): continue
		if _assign_ingredients(ids, recipe, 0, [], {}):
			result.append({"id": str(recipe.id), "description": str(recipe.get("description", "")), "matched": ids.size(), "required": recipe.slots.size(), "remaining": recipe.slots.size() - ids.size()})
	return result

static func _complete_recipes(ids: Array) -> Array:
	var result: Array = []
	if ids.is_empty(): return result
	for recipe in Catalog.fusion_recipes():
		if recipe.id in ids or ids.size() != recipe.slots.size(): continue
		if _assign_ingredients(ids, recipe, 0, [], {}): result.append(recipe)
	return result

static func _candidate_ids(recipes: Array) -> Array:
	var ids: Array = []
	for recipe in recipes:
		ids.append({"id": str(recipe.id), "description": str(recipe.get("description", "")), "matched": recipe.slots.size(), "required": recipe.slots.size(), "remaining": 0})
	return ids

static func _recipe_match(ids: Array) -> Dictionary:
	if ids.is_empty(): return {}
	var partial: Dictionary = {}
	for recipe in Catalog.fusion_recipes():
		if recipe.id in ids or ids.size() > recipe.slots.size(): continue
		if _assign_ingredients(ids, recipe, 0, [], {}):
			if ids.size() == recipe.slots.size(): return {"recipe": recipe, "complete": true}
			if partial.is_empty(): partial = {"recipe": recipe, "complete": false}
	return partial

static func _assign_ingredients(ids: Array, recipe: Dictionary, item_index: int, used_slots: Array, names: Dictionary) -> bool:
	if item_index >= ids.size(): return true
	var id := str(ids[item_index])
	var canonical := Catalog.canonical_name(id)
	if recipe.get("distinct_names", false) and names.has(canonical): return false
	for slot_index in range(recipe.slots.size()):
		if slot_index in used_slots or id == str(recipe.id): continue
		var slot: Dictionary = recipe.slots[slot_index]
		if slot.has("id") and id != str(slot.id): continue
		if slot.has("tag") and not Catalog.has_tag(id, str(slot.tag)): continue
		var next_slots := used_slots.duplicate()
		next_slots.append(slot_index)
		var next_names: Dictionary = names.duplicate()
		next_names[canonical] = true
		if _assign_ingredients(ids, recipe, item_index + 1, next_slots, next_names): return true
	return false

static func _failure(reason: String) -> Dictionary:
	return {"success": false, "reason": reason, "fallback_move": false}

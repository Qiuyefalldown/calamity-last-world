extends RefCounted
## Converts one card from the previous expedition into a safe, run-local inheritance.

const Catalog = preload("res://scripts/catalog.gd")

static func snapshot(state: Dictionary) -> Array:
	var options: Array = []
	var seen := {}
	for id in state.get("deck", []):
		if not id is String or not Catalog.is_collectible(id) or seen.has(id): continue
		seen[id] = true
		var base: Dictionary = Catalog.CARDS[id]
		var levels: Dictionary = state.get("upgrades", {}).get(id, {"attack": 0, "health": 0})
		var carried: Dictionary = state.get("inheritance", {})
		var form := str(state.get("boss_forms", {}).get(id, carried.get("form", "") if carried.get("id", "") == id else ""))
		var prior_attack_bonus := maxi(0, int(carried.get("attack", base.atk)) - int(base.atk)) if carried.get("id", "") == id else 0
		var prior_health_bonus := maxi(0, int(carried.get("health", base.hp)) - int(base.hp)) if carried.get("id", "") == id else 0
		options.append({"id": id, "attack": int(base.atk) + int(levels.get("attack", 0)) + prior_attack_bonus, "health": int(base.hp) + int(levels.get("health", 0)) * 2 + prior_health_bonus, "upgrade_attack": int(levels.get("attack", 0)) + prior_attack_bonus, "upgrade_health": int(levels.get("health", 0)) + int(prior_health_bonus / 2), "form": form, "effect": str(base.get("effect", "")), "spell": base.get("effect", "") != ""})
	return options

static func apply(state: Dictionary, previous_snapshot: Array, id: String) -> bool:
	if not state.has("deck") or not previous_snapshot is Array: return false
	for card in previous_snapshot:
		if not card is Dictionary or card.get("id", "") != id or not Catalog.is_collectible(id): continue
		var base: Dictionary = Catalog.CARDS[id]
		var atk := int(card.get("attack", base.atk))
		var hp := int(card.get("health", base.hp))
		if atk < 0 or hp < 0: return false
		state["inheritance"] = {"id": id, "attack": atk, "health": hp, "form": str(card.get("form", "")), "effect": str(card.get("effect", base.get("effect", ""))), "spell": base.get("effect", "") != "", "deck_index": state.deck.size()}
		return true
	return false

static func apply_to_card(card: Dictionary, inherited: Dictionary, wall_cleared: bool = false) -> Dictionary:
	var result := card.duplicate(true)
	if inherited.is_empty() or inherited.get("id", "") != result.get("id", ""): return result
	var base: Dictionary = Catalog.CARDS.get(result.id, {})
	if base.is_empty(): return result
	var bonus_attack := maxi(0, int(inherited.get("attack", base.atk)) - int(base.atk))
	var bonus_health := maxi(0, int(inherited.get("health", base.hp)) - int(base.hp))
	if base.get("effect", "") == "":
		result.atk = int(result.get("atk", base.atk)) + bonus_attack
		result.max_hp = int(result.get("max_hp", result.get("hp", base.hp))) + bonus_health
		result.hp = result.max_hp
		if not wall_cleared:
			if int(result.atk) > 0: result.atk = maxi(1, int(ceil(float(result.atk) / 2.0)))
			result.max_hp = maxi(1, int(ceil(float(result.max_hp) / 2.0)))
			result.hp = mini(int(result.get("hp", result.max_hp)), result.max_hp)
	else:
		# Spells have no combat stats; their catalog effect remains intact.
		result.effect = str(inherited.get("effect", base.get("effect", "")))
	if result.get("form", "") == "" and inherited.get("form", "") in ["contract", "trophy"]:
		result.form = inherited.form
	return result

static func initialize_battle_tracking(state: Dictionary, deck: Array, rng: RandomNumberGenerator) -> Dictionary:
	var marks: Array[bool] = []
	for i in range(deck.size()): marks.append(state.get("inheritance", {}).get("deck_index", -1) == i)
	shuffle_with_marks(deck, marks, rng)
	state.rng = rng.state
	return {"draw_inherited": marks, "hand_inherited": [], "discard_inherited": []}

static func shuffle_with_marks(cards: Array, marks: Array, rng: RandomNumberGenerator) -> void:
	if cards.size() != marks.size(): return
	for i in range(cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var card = cards[i]; cards[i] = cards[j]; cards[j] = card
		var mark = marks[i]; marks[i] = marks[j]; marks[j] = mark

static func is_hand_instance(battle: Dictionary, index: int) -> bool:
	var marks: Variant = battle.get("hand_inherited", [])
	return marks is Array and index >= 0 and index < marks.size() and marks[index] is bool and marks[index]

static func valid_instance_tracking(state: Dictionary) -> bool:
	var inherited: Variant = state.get("inheritance", {})
	if not inherited is Dictionary: return false
	if inherited.is_empty():
		return _no_markers(state.get("battle", {}))
	if inherited.size() != 7: return false
	var id: Variant = inherited.get("id")
	if not id is String or not Catalog.CARDS.has(id): return false
	if not state.get("deck") is Array: return false
	if not is_integer(inherited.get("deck_index")) or inherited.deck_index < 0 or inherited.deck_index >= state.deck.size() or state.deck[inherited.deck_index] != id: return false
	var base: Dictionary = Catalog.CARDS[id]
	if not is_integer(inherited.get("attack")) or not is_integer(inherited.get("health")) or inherited.attack < 0 or inherited.health < 0 or inherited.attack > 1000000 or inherited.health > 1000000: return false
	if not inherited.get("form", "") is String or not inherited.form in ["", "contract", "trophy"]: return false
	if not base.get("boss", false) and inherited.form != "": return false
	if not inherited.get("effect", "") is String or inherited.effect != str(base.get("effect", "")): return false
	if not inherited.get("spell", false) is bool or inherited.spell != (base.get("effect", "") != ""): return false
	if inherited.spell and (inherited.attack != 0 or inherited.health != 0 or inherited.form != ""): return false
	return _valid_battle_markers(state.get("battle", {}), id, state.get("phase", "") == "battle")

static func _valid_battle_markers(battle: Variant, id: String, active: bool) -> bool:
	if not battle is Dictionary: return true
	var marked := 0
	for pair in [["draw", "draw_inherited"], ["hand", "hand_inherited"], ["discard", "discard_inherited"], ["exiled", "exiled_inherited"]]:
		var cards: Variant = battle.get(pair[0], [])
		var marks: Variant = battle.get(pair[1], [])
		if not cards is Array or not marks is Array or cards.size() != marks.size(): return false
		for i in range(marks.size()):
			if not marks[i] is bool: return false
			if marks[i]:
				if cards[i] != id: return false
				marked += 1
	var board: Variant = battle.get("board", [])
	if not board is Array: return false
	for unit in board:
		if unit is Dictionary:
			if unit.has("inherited") and not unit.inherited is bool: return false
			if unit.get("inherited", false):
				if unit.get("id", "") != id: return false
				marked += 1
	var fusion_stacks: Variant = battle.get("fusion_stacks", [])
	if not fusion_stacks is Array: return false
	for stack in fusion_stacks:
		if not stack is Array: return false
		for entry in stack:
			if not entry is Dictionary or not entry.get("inherited", false) is bool: return false
			if entry.get("inherited", false):
				if entry.get("id", "") != id: return false
				marked += 1
	var enemy: Variant = battle.get("enemy", [])
	if not enemy is Array: return false
	for unit in enemy:
		if unit is Dictionary and unit.has("inherited") and (not unit.inherited is bool or unit.inherited): return false
	return marked == 1 if active else marked <= 1

static func normalize_state(state: Dictionary) -> void:
	if not state.get("inheritance") is Dictionary: state["inheritance"] = {}
	if not state.get("battle") is Dictionary: return
	var battle: Dictionary = state.battle
	for pair in [["draw", "draw_inherited"], ["hand", "hand_inherited"], ["discard", "discard_inherited"], ["exiled", "exiled_inherited"]]:
		if not battle.has(pair[1]) and battle.get(pair[0], []) is Array:
			var flags: Array[bool] = []
			for _i in range(battle[pair[0]].size()): flags.append(false)
			battle[pair[1]] = flags

static func _no_markers(battle: Variant) -> bool:
	if not battle is Dictionary: return true
	var has_marker_schema: bool = battle.has("draw_inherited") or battle.has("hand_inherited") or battle.has("discard_inherited") or battle.has("exiled_inherited")
	if not has_marker_schema:
		for side in ["board", "enemy"]:
			for unit in battle.get(side, []):
				if unit is Dictionary and unit.has("inherited") and (not unit.inherited is bool or unit.inherited): return false
		for stack in battle.get("fusion_stacks", []):
			if not stack is Array: return false
			for entry in stack:
				if not entry is Dictionary or bool(entry.get("inherited", false)): return false
				if entry.get("unit", {}) is Dictionary and bool(entry.get("unit", {}).get("inherited", false)): return false
		return true
	for pair in [["draw", "draw_inherited"], ["hand", "hand_inherited"], ["discard", "discard_inherited"], ["exiled", "exiled_inherited"]]:
		var cards: Variant = battle.get(pair[0], [])
		var marks: Variant = battle.get(pair[1], [])
		if not cards is Array or not marks is Array or cards.size() != marks.size(): return false
		if not marks is Array: return false
		for mark in marks:
			if not mark is bool or mark: return false
	for side in ["board", "enemy"]:
		for unit in battle.get(side, []):
			if unit is Dictionary and unit.has("inherited") and (not unit.inherited is bool or unit.inherited): return false
	for stack in battle.get("fusion_stacks", []):
		if not stack is Array: return false
		for entry in stack:
			if not entry is Dictionary or bool(entry.get("inherited", false)): return false
			if entry.get("unit", {}) is Dictionary and bool(entry.get("unit", {}).get("inherited", false)): return false
	return true

static func is_integer(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and floor(float(value)) == float(value)

static func on_deck_removed(state: Dictionary, removed_index: int) -> void:
	var inherited: Dictionary = state.get("inheritance", {})
	if inherited.is_empty(): return
	var selected := int(inherited.get("deck_index", -1))
	if selected == removed_index:
		state["inheritance"] = {}
		_clear_stale_markers(state)
	elif removed_index >= 0 and selected > removed_index:
		inherited.deck_index = selected - 1

static func on_deck_replaced(state: Dictionary, replaced_index: int) -> void:
	var inherited: Dictionary = state.get("inheritance", {})
	if not inherited.is_empty() and int(inherited.get("deck_index", -1)) == replaced_index:
		state["inheritance"] = {}
		_clear_stale_markers(state)

static func _clear_stale_markers(state: Dictionary) -> void:
	if state.get("phase", "") == "battle" or not state.get("battle") is Dictionary: return
	var battle: Dictionary = state.battle
	for pair in [["draw", "draw_inherited"], ["hand", "hand_inherited"], ["discard", "discard_inherited"], ["exiled", "exiled_inherited"]]:
		var cards: Variant = battle.get(pair[0], [])
		var flags: Array[bool] = []
		if cards is Array:
			for _i in range(cards.size()): flags.append(false)
		battle[pair[1]] = flags
	for unit in battle.get("board", []):
		if unit is Dictionary and unit.get("inherited", false): unit["inherited"] = false
	for stack in battle.get("fusion_stacks", []):
		if not stack is Array: continue
		for entry in stack:
			if not entry is Dictionary: continue
			entry["inherited"] = false
			if entry.get("unit", {}) is Dictionary: entry.unit["inherited"] = false

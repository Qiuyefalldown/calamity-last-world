extends RefCounted
## Rules for the one-time route altar. This module only mutates supplied state.

const Catalog = preload("res://scripts/catalog.gd")
const CardTraits = preload("res://scripts/card_traits.gd")
const BattleEnergy = preload("res://scripts/battle_energy.gd")
const MIN_DECK_SIZE := 8

static func gain_for(card: Dictionary) -> int:
	return 2 if CardTraits.has_trait(card, "蓄能") else 1

static func current_bonus(state: Dictionary) -> int:
	var value: Variant = state.get("stellar_energy_bonus", 0)
	if not _valid_bonus(value): return 0
	return int(value)

static func actual_gain(state: Dictionary, card: Dictionary) -> int:
	return mini(gain_for(card), BattleEnergy.MAX_CAP - BattleEnergy.starting_ceiling(current_bonus(state)))

static func can_sacrifice(state: Dictionary, deck_index: int) -> bool:
	if state.get("phase", "") != "camp" or state.get("route_destination", "") != "stellar_altar": return false
	var used_value: Variant = state.get("stellar_altar_used", false)
	if not used_value is bool or used_value or not state.get("route_history", []) is Array: return false
	if not state.get("deck", []) is Array or state.deck.size() <= MIN_DECK_SIZE: return false
	if deck_index < 0 or deck_index >= state.deck.size(): return false
	var card_id := str(state.deck[deck_index])
	if not Catalog.is_collectible(card_id): return false
	if not _valid_bonus(state.get("stellar_energy_bonus", 0)): return false
	return actual_gain(state, Catalog.CARDS[card_id]) > 0

static func apply(state: Dictionary, deck_index: int) -> Dictionary:
	if not can_sacrifice(state, deck_index): return {}
	var card_id := str(state.deck[deck_index])
	var card: Dictionary = Catalog.CARDS[card_id]
	var gain := actual_gain(state, card)
	state.stellar_energy_bonus = current_bonus(state) + gain
	state.stellar_altar_used = true
	state.deck.remove_at(deck_index)
	return {"id": card_id, "gain": gain, "bonus": int(state.stellar_energy_bonus), "deck_index": deck_index}

static func _valid_bonus(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and floor(float(value)) == float(value) and value >= 0 and value <= BattleEnergy.MAX_CAP - BattleEnergy.BASE_CAP

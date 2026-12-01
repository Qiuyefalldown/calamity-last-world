extends SceneTree

const EnemyReinforcements = preload("res://scripts/enemy_reinforcements.gd")
const Catalog = preload("res://scripts/catalog.gd")
var failures := 0
var checks := 0

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)

func _initialize() -> void:
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 890123
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 890123
	var a := _battle(3)
	var b := _battle(3)
	a.enemy_encounter = {"version":1,"stage":0,"pattern":1,"planned_turn":0}
	b.enemy_encounter = a.enemy_encounter.duplicate()
	EnemyReinforcements.initialize_deck(a, rng_a, 0)
	EnemyReinforcements.initialize_deck(b, rng_b, 0)
	check(a.enemy_draw == b.enemy_draw and a.enemy_draw.size() == 6, "Same RNG produces a shuffled finite regional deck")
	var initial_size: int = a.enemy_draw.size()
	check(EnemyReinforcements.plan_next(a, rng_a, 0, Callable(self, "_make_unit")), "Can preview one reinforcement")
	check(a.enemy_draw.size() == initial_size - 1 and _pending_count(a) == 1, "Planning consumes exactly one card into one queue slot")
	var preview_ids := _queue_ids(a)
	check(EnemyReinforcements.insert_cards(a, ["baby"], rng_a), "Existing ordinary unit can be inserted into the draw pile")
	check(_queue_ids(a) == preview_ids, "Insertion does not change an already announced card")
	check(a.enemy_draw.has("baby"), "Inserted token is present in the draw pile")
	
	var full := _battle(2)
	full.enemy_encounter = {"version":1,"stage":0,"pattern":1,"planned_turn":0}
	full.enemy = [_make_unit("slime", false), _make_unit("zombie", false)]
	var full_rng := RandomNumberGenerator.new()
	full_rng.seed = 99
	EnemyReinforcements.initialize_deck(full, full_rng, 0)
	check(EnemyReinforcements.plan_next(full, full_rng, 0, Callable(self, "_make_unit")), "Full field can forecast a waiting reinforcement")
	check(_pending_count(full) == 1 and full.enemy_draw.size() == 5, "Full field waits with one consumed card in queue")
	check(not EnemyReinforcements.resolve_then_plan(full, full_rng, 0, Callable(self, "_make_unit"), Callable(self, "_apply_entry")), "Blocked queued reinforcement stays waiting")
	check(_pending_count(full) == 1, "Blocked queue is unchanged")

	var temp := _battle(1)
	var temp_rng := RandomNumberGenerator.new()
	temp_rng.seed = 12
	EnemyReinforcements.initialize_deck(temp, temp_rng, 0)
	check(EnemyReinforcements.insert_cards(temp, ["baby"], temp_rng), "Can add a temporary unit to the finite pile")
	var drew_baby := false
	for i in range(7):
		var drawn_id := EnemyReinforcements._draw_enemy_id(temp, temp_rng, 0)
		drew_baby = drew_baby or drawn_id == "baby"
	check(drew_baby, "Temporary inserted card can be drawn")
	check(temp.enemy_draw.is_empty(), "The finite pile stays empty after its last card is consumed")
	var replacement_id := EnemyReinforcements._draw_enemy_id(temp, temp_rng, 0)
	check(replacement_id in EnemyReinforcements.Encounters.cards(0) and temp.enemy_draw.size() == 5 and not temp.enemy_draw.has("baby"), "Next draw rebuilds only the same region base deck")
	
	var invalid := _battle(1)
	var invalid_rng := RandomNumberGenerator.new()
	invalid_rng.seed = 33
	EnemyReinforcements.initialize_deck(invalid, invalid_rng, 0)
	var old_draw: Array = invalid.enemy_draw.duplicate()
	var old_rng_state: int = invalid_rng.state
	check(not EnemyReinforcements.insert_cards(invalid, ["slime", "heal"], invalid_rng), "Spell in insertion batch is rejected")
	check(invalid.enemy_draw == old_draw and invalid_rng.state == old_rng_state, "Invalid batch has no state or RNG side effects")
	check(not EnemyReinforcements.insert_cards(invalid, ["missing"], invalid_rng), "Unknown card is rejected")
	check(not EnemyReinforcements.insert_cards(invalid, _many_ids(1001), invalid_rng), "Insertion over 1000 cards is rejected")
	check(invalid.enemy_draw == old_draw and invalid_rng.state == old_rng_state, "All invalid insertions remain atomic")
	check(not EnemyReinforcements.insert_cards(invalid, _many_ids(995), invalid_rng), "Existing base cards count toward aggregate pile bound")
	check(invalid.enemy_draw == old_draw and invalid_rng.state == old_rng_state, "Aggregate limit rejection preserves RNG and pile")
	var missing := _battle(4)
	old_rng_state = invalid_rng.state
	check(not EnemyReinforcements.insert_cards(missing, _many_ids(995), invalid_rng), "Missing pile's initial base deck counts toward bound")
	check(not missing.has("enemy_draw") and invalid_rng.state == old_rng_state, "Rejected initialization never creates a pile or consumes RNG")

	print("slime_enemy_pile_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _battle(lanes: int) -> Dictionary:
	return {"lane_count": lanes, "stage": 0, "turn": 1, "enemy": _empty_slots(lanes), "enemy_queue": _empty_slots(lanes)}

func _empty_slots(count: int) -> Array:
	var slots: Array = []
	for i in range(count): slots.append(null)
	return slots

func _make_unit(id: String, _player_side: bool) -> Dictionary:
	return Catalog.card(id)

func _apply_entry(_side: String, _lane: int) -> void:
	pass

func _pending_count(battle: Dictionary) -> int:
	var count := 0
	for pending in battle.enemy_queue:
		if pending != null: count += 1
	return count

func _queue_ids(battle: Dictionary) -> Array:
	var ids: Array = []
	for pending in battle.enemy_queue:
		ids.append(null if pending == null else pending.id)
	return ids

func _many_ids(count: int) -> Array:
	var ids: Array = []
	for i in range(count): ids.append("slime")
	return ids

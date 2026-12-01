extends SceneTree

const Run = preload("res://scripts/run.gd")
const Catalog = preload("res://scripts/catalog.gd")
const SaveValidation = preload("res://scripts/save_validation.gd")
const Profile = preload("res://scripts/profile.gd")
const RouteGraph = preload("res://scripts/route_graph.gd")

var checks := 0
var failures := 0
var path = "user://save_validation_fixture.json"

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(description)

func write_state(data: Dictionary) -> void:
	var file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

func defeat_boss_entity(run: RefCounted) -> void:
	var battle: Dictionary = run.state.battle
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.boss_entity_uid = 0
	var draw_index: int = battle.enemy_draw.find(str(battle.boss_id))
	if draw_index >= 0: battle.enemy_draw.remove_at(draw_index)
	var boss: Dictionary = run._enemy_unit(str(battle.boss_id), false)
	battle.enemy[0] = boss
	run.damage_unit_direct("enemy", 0, int(boss.hp))

func fixture() -> Dictionary:
	var source = Run.new()
	source.new_run(909)
	var result = source.state.duplicate(true)
	result.seed = str(source.rng.seed)
	result.rng = str(source.rng.state)
	return result

func check_rejection_preserves_state(data: Dictionary, label: String) -> void:
	var current = Run.new()
	current.new_run(1234)
	current.state.ore = 77
	current.state.log.append("keep-current")
	var before = current.state.duplicate(true)
	write_state(data)
	check(not current.load_from(path), label + " is rejected")
	check(current.state == before, "Rejected " + label + " does not replace the active state")

func _initialize() -> void:
	check_normal_roundtrips()
	check_legacy_defaults()
	check_stale_battles()
	check_corrupt_base_fields()
	check_corrupt_route_history()
	check_corrupt_battles()
	check_save_guard()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SAVE VALIDATION TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check_normal_roundtrips() -> void:
	var many_bosses = Run.new()
	many_bosses.new_run(99)
	for _index in range(3):
		many_bosses.start_battle(true)
		defeat_boss_entity(many_bosses)
		many_bosses.check_result()
		check(many_bosses.claim_boss(false), "Boss rewards can add a third unique Boss before the deck is full")
	check(many_bosses.boss_count() == 3 and many_bosses.state.deck.size() == 15, "Three different Bosses are retained without a deck-size cap")
	check(many_bosses.save_to(path), "A deck with more than two Bosses saves")
	var many_bosses_loaded = Run.new()
	check(many_bosses_loaded.load_from(path) and many_bosses_loaded.boss_count() == 3,
		"A saved deck with more than two Bosses reloads")
	while many_bosses_loaded.state.deck.size() < 1024: many_bosses_loaded.state.deck.append("blue_slime")
	check(many_bosses_loaded.save_to(path), "A 1024-card permanent deck saves without a hidden gameplay cap")
	var large_deck_loaded = Run.new()
	check(large_deck_loaded.load_from(path) and large_deck_loaded.state.deck.size() == 1024,
		"A 1024-card permanent deck round-trips unchanged")
	check(large_deck_loaded.start_battle(false), "A deck above 1000 cards can enter battle")
	check(large_deck_loaded.save_to(path), "A battle draw pile above 1000 cards saves")
	var large_battle_loaded = Run.new()
	check(large_battle_loaded.load_from(path) and large_battle_loaded.state.battle.draw.size() > 1000,
		"Player draw piles above 1000 cards round-trip unchanged")

	var camp = Run.new()
	camp.new_run(100)
	var first_route_node: Dictionary = camp.route_graph().layers[0][0]
	camp.state.route_version = 3
	camp.state.materials = {"wood": 4, "crystal": 2, "scrap": 3}
	camp.state.route_step = 1
	camp.state.route_history = [{"stage": 0, "step": 0, "choice": first_route_node.type, "node_id": first_route_node.id, "route_version": 3}]
	camp.state.upgrades = {"blue_slime": {"attack": 1, "health": 0}}
	camp.state.flags.lab_discovered = true
	camp.state.room.clues = ["window", "cards"]
	camp.state.room.symbols = ["wave", "moon", "flame"]
	check(camp.save_to(path), "Valid campaign state saves")
	var loaded = Run.new()
	check(loaded.load_from(path), "Valid campaign state reloads")
	check(loaded.state.materials.wood is int and loaded.state.route_history[0].step is int, "JSON numeric fields normalize to integers")
	check(loaded.state.room.symbols == ["wave", "moon", "flame"], "Room symbols survive save/load")

	var battle = Run.new()
	battle.new_run(101)
	battle.start_battle(true)
	var unit = battle.unit("zombie")
	unit.hp -= 1
	battle.state.battle.board[0] = unit
	check(battle.save_to(path), "Valid Boss battle saves")
	var battle_loaded = Run.new()
	check(battle_loaded.load_from(path), "Valid Boss battle reloads")
	check(battle_loaded.state.battle.board[0].hp == unit.hp and battle_loaded.state.battle.boss_id == "desert", "Boss battle units and target identity survive")

	var reward = Run.new()
	reward.new_run(102)
	reward.start_battle(false)
	reward.state.battle.enemy_hp = 0
	check(reward.check_result() and reward.state.phase == "card_reward", "Victory reaches card reward phase")
	check(reward.save_to(path), "Valid card reward state saves")
	var reward_loaded = Run.new()
	check(reward_loaded.load_from(path) and reward_loaded.state.rewards.size() == 3, "Card reward state reloads")

	var boss_reward = Run.new()
	boss_reward.new_run(103)
	boss_reward.start_battle(true)
	defeat_boss_entity(boss_reward)
	boss_reward.check_result()
	check(boss_reward.save_to(path), "Valid Boss reward state saves")
	var boss_reward_loaded = Run.new()
	check(boss_reward_loaded.load_from(path) and boss_reward_loaded.state.phase == "boss_reward", "Boss reward state reloads")

	var ending = Run.new()
	ending.new_run(104)
	ending.start_battle(false)
	ending.damage_player(100)
	ending.check_result()
	check(ending.state.phase == "ending" and ending.save_to(path), "Valid failure ending state saves")
	var ending_loaded = Run.new()
	check(ending_loaded.load_from(path) and ending_loaded.state.ending == "烛火熄灭", "Ending state reloads")

func check_legacy_defaults() -> void:
	var old = fixture()
	old.erase("boss_forms")
	old.materials = {"wood": 2, "crystal": 0, "scrap": 0}
	old.room = {"clues": [], "opened": false, "claimed": []}
	old.phase = "battle"
	var source = Run.new()
	source.new_run(105)
	source.start_battle(false)
	old.battle = source.state.battle.duplicate(true)
	old.battle.erase("ward")
	old.battle.erase("battery_used")
	old.battle.erase("spare_offered")
	write_state(old)
	var restored = Run.new()
	check(restored.load_from(path), "Legacy v1 save with optional campaign and battle fields loads")
	check(restored.state.boss_forms is Dictionary and restored.state.room.symbols == ["moon", "moon", "moon"], "Legacy optional fields receive safe defaults")
	check(restored.state.battle.ward == 0 and not restored.state.battle.battery_used and not restored.state.battle.spare_offered, "Legacy battle receives optional action defaults")

func check_stale_battles() -> void:
	var camp = Run.new()
	camp.new_run(109)
	camp.start_battle(true)
	defeat_boss_entity(camp)
	camp.check_result()
	check(_claim_contract_with_replacement(camp), "Boss claim adds its reward without replacing a card")
	check(camp.state.phase == "camp" and camp.state.stage == 1 and camp.state.battle.boss_id == "desert", "Boss claim leaves its completed battle in the camp save")
	check(camp.save_to(path), "Completed Boss battle in camp can be saved")
	var camp_loaded = Run.new()
	check(camp_loaded.load_from(path) and camp_loaded.state.battle.boss_id == "desert", "Camp reload preserves the previous Boss battle even though stage advanced")
	var profile = Profile.new()
	profile.record_run(camp_loaded.state)
	check(profile.data.owned.has("desert"), "Profile collection scan safely reads stale camp battle slots")

	var camp_bad = camp_loaded.state.duplicate(true)
	camp_bad.seed = str(camp_loaded.rng.seed)
	camp_bad.rng = str(camp_loaded.rng.state)
	camp_bad.battle = {}
	check_rejection_preserves_state(camp_bad, "empty stale camp battle")
	camp_bad = camp_loaded.state.duplicate(true)
	camp_bad.seed = str(camp_loaded.rng.seed)
	camp_bad.rng = str(camp_loaded.rng.state)
	camp_bad.battle.board[0] = {"id": "blue_slime"}
	check_rejection_preserves_state(camp_bad, "stale camp battle with malformed unit")

	var finale = Run.new()
	finale.new_run(110)
	for _stage in range(8):
		finale.start_battle(true)
		defeat_boss_entity(finale)
		finale.check_result()
		check(_claim_contract_with_replacement(finale), "Each stage adds its Boss reward without replacing a card")
	finale.state.battle.enemy[0] = finale.unit("zombie", false)
	check(finale.state.stage == 8 and finale.state.phase == "ending", "Eight Boss rewards reach the normal terminal campaign state")
	check(finale.save_to(path), "Normal eight-stage ending with stale battle can be saved")
	var finale_loaded = Run.new()
	check(finale_loaded.load_from(path), "Normal eight-stage ending reloads")
	check(finale_loaded.state.stage == 8 and finale_loaded.state.battle.boss_id == "calamitas", "Final stale Boss battle is retained after stage reaches eight")
	var persisted_enemy = null
	for unit in finale_loaded.state.battle.enemy:
		if unit != null: persisted_enemy = unit; break
	check(finale_loaded.state.battle.enemy_hp is int and persisted_enemy != null and persisted_enemy.hp is int, "Stale battle numbers normalize in a terminal save")
	var ending_bad = finale_loaded.state.duplicate(true)
	ending_bad.seed = str(finale_loaded.rng.seed)
	ending_bad.rng = str(finale_loaded.rng.state)
	ending_bad.battle = {"board": [null, null, null, null]}
	check_rejection_preserves_state(ending_bad, "damaged stale ending battle")

func check_corrupt_base_fields() -> void:
	var base = fixture()
	var broken = base.duplicate(true)
	broken.stage = 1.5
	check_rejection_preserves_state(broken, "fractional stage")
	broken = base.duplicate(true)
	broken.stage = 99
	check_rejection_preserves_state(broken, "out-of-range stage")
	broken = base.duplicate(true)
	broken.hp = -1
	check_rejection_preserves_state(broken, "negative player HP")
	broken = base.duplicate(true)
	broken.hp = broken.max_hp + 1
	check_rejection_preserves_state(broken, "HP above maximum")
	broken = base.duplicate(true)
	broken.ore = INF
	check(not SaveValidation.valid_state(broken), "Infinite ore is rejected before JSON normalization")
	broken = base.duplicate(true)
	broken.ore = 1000000001.0
	check_rejection_preserves_state(broken, "oversized finite ore")
	broken = base.duplicate(true)
	broken.materials.wood = 1000000001.0
	check_rejection_preserves_state(broken, "oversized finite material count")
	broken = base.duplicate(true)
	broken.materials.wood = 1e30
	check(not SaveValidation.valid_state(broken), "Material count overflowing int64 normalization is rejected before casting")
	broken = base.duplicate(true)
	broken.seed = "9223372036854775808"
	check_rejection_preserves_state(broken, "overflowing RNG seed")
	broken = base.duplicate(true)
	broken.stage = 8
	check_rejection_preserves_state(broken, "unfinished stage index past final Boss")

func check_corrupt_route_history() -> void:
	var base := fixture()
	var broken := base.duplicate(true)
	broken.route_version = {"version": 2}
	check_rejection_preserves_state(broken, "dictionary route version")
	broken = base.duplicate(true)
	broken.route_version = [2]
	check_rejection_preserves_state(broken, "array route version")

	broken = base.duplicate(true)
	broken.route_version = 3
	broken.route_step = 1
	broken.route_history = [{"stage": 0, "step": 0, "choice": "mine"}]
	check_rejection_preserves_state(broken, "current-stage record without a node ID")

	broken = base.duplicate(true)
	broken.route_graph_snapshot = "not a graph"
	check_rejection_preserves_state(broken, "route snapshot with the wrong container type")
	broken = base.duplicate(true)
	broken.route_graph_snapshot.stage = 2
	check_rejection_preserves_state(broken, "route snapshot for a different stage")
	broken = base.duplicate(true)
	var first_snapshot_id: String = broken.route_graph_snapshot.layers[0][0].id
	broken.route_graph_snapshot.edges[first_snapshot_id].append("l4-c99")
	check_rejection_preserves_state(broken, "route snapshot edge to a missing node")
	broken = base.duplicate(true)
	var invalid_snapshot_node: Dictionary = broken.route_graph_snapshot.layers[0][0]
	invalid_snapshot_node.type = "invented_event"
	broken.route_graph_snapshot.nodes[invalid_snapshot_node.id].type = "invented_event"
	check_rejection_preserves_state(broken, "route snapshot with an unknown node type")
	broken = base.duplicate(true)
	broken.route_graph_snapshot.layers[0].append({"id": "l0-c99", "layer": 0, "column": 3, "type": "mine"})
	check_rejection_preserves_state(broken, "route snapshot exceeding the node-column bound")

	var graph: Dictionary = RouteGraph.generate(base.seed, int(base.stage))
	var first: Dictionary = {}
	var second: Dictionary = {}
	for source in graph.layers[0]:
		for destination_id in graph.edges[source.id]:
			var destination: Dictionary = graph.nodes[destination_id]
			if source.type != "hunt" and destination.type != "hunt":
				first = source
				second = destination
				break
		if not first.is_empty(): break
	check(not first.is_empty() and not second.is_empty(), "Route fixture has two adjacent non-combat nodes")
	if not first.is_empty() and not second.is_empty():
		broken = base.duplicate(true)
		broken.route_version = 2
		broken.route_step = 2
		broken.route_history = [
			{"stage": 0, "step": 0, "choice": first.type, "node_id": first.id},
			{"stage": 0, "step": 1, "choice": second.type, "node_id": second.id},
			{"stage": 0, "step": [], "choice": "mine"},
		]
		check_rejection_preserves_state(broken, "malformed later route record")

func check_corrupt_battles() -> void:
	var source = Run.new()
	source.new_run(106)
	source.start_battle(true)
	var base = source.state.duplicate(true)
	base.seed = str(source.rng.seed)
	base.rng = str(source.rng.state)
	var broken = base.duplicate(true)
	broken.battle.erase("energy")
	check_rejection_preserves_state(broken, "battle missing a required resource field")
	broken = base.duplicate(true)
	broken.battle.moved = 1
	check_rejection_preserves_state(broken, "battle flag with a non-boolean value")
	broken = base.duplicate(true)
	broken.battle.boss_id = "not_a_boss"
	check_rejection_preserves_state(broken, "unknown Boss target ID")
	broken = base.duplicate(true)
	broken.battle.board[0] = {"id": "blue_slime", "hp": 2, "max_hp": 4}
	check_rejection_preserves_state(broken, "unit missing runtime fields")
	broken = base.duplicate(true)
	var malformed_unit = source.unit("blue_slime")
	malformed_unit.erase("atk")
	broken.battle.board[0] = malformed_unit
	check_rejection_preserves_state(broken, "unit missing attack value")
	broken = base.duplicate(true)
	var invalid_hp = source.unit("blue_slime")
	invalid_hp.hp = invalid_hp.max_hp + 1
	broken.battle.board[0] = invalid_hp
	check_rejection_preserves_state(broken, "unit HP above its maximum")
	broken = base.duplicate(true)
	broken.battle.enemy = [null, null]
	check_rejection_preserves_state(broken, "battle with malformed lane count")
	broken = base.duplicate(true)
	broken.battle.hand = ["unknown_card"]
	broken.battle.hand_inherited = [false]
	check_rejection_preserves_state(broken, "unknown card target ID")

func check_save_guard() -> void:
	var game = Run.new()
	game.new_run(107)
	game.state.max_hp = 0
	check(not game.save_to(path), "save_to refuses malformed in-memory state")
	game.new_run(108)
	game.start_battle(false)
	game.state.battle.board[0] = {"id": "blue_slime", "hp": 2, "max_hp": 4}
	check(not game.save_to(path), "save_to refuses a unit missing required runtime fields")

func _claim_contract_with_replacement(run) -> bool:
	return run.claim_boss(true)

extends SceneTree

const Run = preload("res://scripts/run.gd")
const Catalog = preload("res://scripts/catalog.gd")

var checks := 0
var failures := 0

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(description)

func open_drawer(game: RefCounted) -> void:
	game.inspect_room("window")
	game.inspect_room("cards")
	game.inspect_room("candle")
	check(game.unlock_drawer(["wave", "moon", "flame"]), "Room actions open the drawer and claim its evidence")

func prepare_boss_entity(game: RefCounted) -> Dictionary:
	var battle: Dictionary = game.state.battle
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.boss_entity_uid = 0
	var draw_index: int = battle.enemy_draw.find(str(battle.boss_id))
	if draw_index >= 0: battle.enemy_draw.remove_at(draw_index)
	var boss: Dictionary = game._enemy_unit(str(battle.boss_id), false)
	battle.enemy[0] = boss
	return boss

func defeat_boss_entity(game: RefCounted) -> void:
	var boss := prepare_boss_entity(game)
	game.damage_unit_direct("enemy", 0, int(boss.hp))

func win_boss(game: RefCounted, contract: bool, spare: bool = false) -> void:
	check(game.start_battle(true), "Current stage can start its Boss encounter")
	var battle = game.state.battle
	if spare:
		var boss := prepare_boss_entity(game)
		game.damage_unit_direct("enemy", 0, int(boss.hp) - 10)
		check(game.end_turn() and battle.can_spare, "Calamitas offers a truce after its threshold is reached")
		check(game.spare_final(), "Accepting the truce resolves the Boss reward")
	else:
		defeat_boss_entity(game)
		check(game.check_result() and game.state.phase == "boss_reward", "Boss defeat enters the reward phase")
		check(game.claim_boss(contract), "Boss reward advances the campaign without replacing a deck card")

func legacy_route(game: RefCounted, choice: String) -> bool:
	game.state.route_version = 1
	return game.route_action(choice)

func enter_map_event(game: RefCounted, event_type: String) -> bool:
	var graph: Dictionary = game.route_graph()
	var path: Array = []
	for node in graph.layers[0]:
		path = _path_to_event(graph, node.id, event_type)
		if not path.is_empty(): break
	if path.is_empty(): return false
	for node_id in path:
		check(game.choose_route_node(node_id), "Reachable map event %s can be selected" % event_type)
		if game.state.phase == "battle":
			game.state.battle.enemy.fill(null)
			game.state.battle.enemy_queue.fill(null)
			game.state.battle.enemy_hp = 0
			check(game.check_result() and game.claim_card(), "Route fight can be resolved while reaching %s" % event_type)
			game.clear_route_destination()
		elif game.route_destination() != "map" and node_id != path[-1]:
			game.clear_route_destination()
	return game.route_destination() == event_type

func _path_to_event(graph: Dictionary, node_id: String, event_type: String) -> Array:
	var node: Dictionary = graph.nodes[node_id]
	if node.type == event_type: return [node_id]
	for next_id in graph.edges[node_id]:
		var suffix := _path_to_event(graph, next_id, event_type)
		if not suffix.is_empty():
			var result := [node_id]
			result.append_array(suffix)
			return result
	return []

func complete_campaign(game: RefCounted, contract: bool, spare_final: bool = false) -> void:
	for stage in range(8):
		if game.state.phase == "ending": break
		check(game.state.stage == stage and game.state.phase == "camp", "Campaign reaches the expected camp before stage %d" % (stage + 1))
		win_boss(game, contract, spare_final and stage == 7)

func new_campaign(seed_value: int) -> RefCounted:
	var game = Run.new()
	game.new_run(seed_value)
	game.state.route_version = 1 # These story-path fixtures intentionally use legacy route commands.
	return game

func _initialize() -> void:
	check_world_ending()
	check_experiment_ending()
	check_house_ending()
	check_inheritor_ending()
	check_neutral_ending()
	check_early_leave_and_death()
	print("CAMPAIGN ENDINGS TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check_world_ending() -> void:
	var game = new_campaign(2101)
	open_drawer(game)
	check(game.camp_action("home"), "First home can be built from starting supplies")
	check(legacy_route(game, "ruins"), "Ruins route discovers the experiment lab")
	win_boss(game, true)
	game.state.ore = 3 # Ensure the second-house ending predicate is tested independently of later shop costs.
	check(game.camp_action("home"), "Boss reward funds the second home")
	win_boss(game, true)
	win_boss(game, true)
	check(game.state.flags.hardmode, "Defeating the Wall changes the world state")
	check(game.inspect_room("map").contains("村庄") and game.state.evidence == 2, "Hardmode map provides the second evidence")
	check(enter_map_event(game, "lab"), "A reachable map lab event is entered before installing the protocol")
	game.state.ore = 100
	check(game.upgrade_experiment() and game.state.experiment == 1, "One experiment tier unlocks the terminal record")
	check(game.inspect_room("terminal").contains("终端的记录") and game.state.evidence == 3, "Terminal provides the third evidence")
	for _stage in range(3, 8): win_boss(game, true)
	check(game.state.phase == "ending" and game.state.ending == "未被写完的世界", "Evidence, homes, and mercy reach the shared-world ending through campaign progression")
	check(game.state.stage == 8 and game.state.mercy >= 5 and game.state.homes >= 2, "World-ending run completed all eight Boss stages")

func check_experiment_ending() -> void:
	var game = new_campaign(2102)
	check(legacy_route(game, "ruins"), "Initial ruins route supplies experiment part one")
	for _stage in range(3): win_boss(game, false)
	check(enter_map_event(game, "lab"), "Stage four reaches a connected lab map event")
	game.state.ore = 100
	check(game.upgrade_experiment(), "Stage four route unlocks the first protocol")
	win_boss(game, false)
	check(enter_map_event(game, "lab"), "Stage five reaches a connected lab map event")
	game.state.ore = 100
	check(game.upgrade_experiment(), "Stage five route unlocks the second protocol")
	win_boss(game, false)
	check(enter_map_event(game, "lab"), "Stage six reaches a connected lab map event")
	game.state.ore = 100
	check(game.upgrade_experiment(), "Stage six route unlocks the final protocol")
	for _stage in range(5, 8): win_boss(game, false)
	check(game.state.phase == "ending" and game.state.experiment == 3 and game.state.ending == "无瑕的实验", "Three installed protocols reach their own ending after the final Boss")

func check_house_ending() -> void:
	var game = new_campaign(2103)
	check(game.camp_action("home"), "A resident home is established before the campaign")
	for stage in range(7): win_boss(game, true)
	win_boss(game, true, true)
	check(game.state.spared and game.state.ending == "灰烬里的房子", "Spared Calamitas and one home reach the house ending")

func check_inheritor_ending() -> void:
	var game = new_campaign(2104)
	complete_campaign(game, false)
	check(game.state.power >= 5 and game.state.ending == "金色继承人", "Trophy rewards accumulate power toward the inheritor ending")

func check_neutral_ending() -> void:
	var game = new_campaign(2105)
	complete_campaign(game, true)
	check(game.state.ending == "残页守望者", "Completing the campaign without evidence, homes, or trophies reaches the neutral ending")

func check_early_leave_and_death() -> void:
	var leaver = new_campaign(2106)
	open_drawer(leaver)
	check(leaver.camp_action("leave") and leaver.state.ending == "旅人离席", "Collected evidence enables the early-leave ending")
	var fallen = new_campaign(2107)
	check(fallen.start_battle(), "Ordinary battle starts for the death branch")
	fallen.damage_player(99)
	check(fallen.check_result() and fallen.state.ending == "烛火熄灭", "Battle damage resolves the failure ending")

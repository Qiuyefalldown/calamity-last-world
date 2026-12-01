extends SceneTree

const Run = preload("res://scripts/run.gd")
const RouteGraph = preload("res://scripts/route_graph.gd")
const RouteSnapshot = preload("res://scripts/route_snapshot.gd")
const Expedition = preload("res://scripts/expedition.gd")
const RouteMap = preload("res://scripts/route_map.gd")
const Economy = preload("res://scripts/expedition_economy.gd")
const SAVE_PATH := "user://random_route_roundtrip.json"
var checks := 0
var failures := 0

func _initialize() -> void:
	check_graphs()
	check_command_paths()
	check_node_actions()
	check_save_and_migration()
	check_v2_to_v3_stage_migration()
	check_complete_route()
	print("RANDOM ROUTE TESTS: %d checks, %d failures" % [checks, failures])
	_remove(SAVE_PATH)
	quit(1 if failures else 0)

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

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

func check_graphs() -> void:
	check(RouteGraph._compatible_layers([[0, 1], [0, 1], [0, 1], [0, 1], [0, 1]]), "Fallback route columns retain a valid sparse noncrossing path")
	for seed_value in range(1, 101):
		var path_history: Array = []
		for layer_index in range(4):
			path_history.append({"stage": 0, "step": layer_index, "choice": "mine", "node_id": "l%d-c%d" % [layer_index, layer_index], "route_version": 3})
		var migrated_graph := RouteSnapshot.migrate_visited_history(RouteGraph.generate(seed_value, 0), path_history, 0, 4)
		check(RouteSnapshot.validate_snapshot(migrated_graph, 0, 4, path_history, 3), "Legacy path columns 0→1→2→3 remain connected after map migration")
	for seed_value in range(100):
		for stage in range(8):
			var graph: Dictionary = RouteGraph.generate(seed_value, stage)
			check(graph == RouteGraph.generate(seed_value, stage), "Same run seed and stage rebuild the same graph")
			check(graph.version == 3 and graph.layers.size() == 5, "New route has five layers")
			for layer_index in range(graph.layers.size()):
				var layer: Array = graph.layers[layer_index]
				check(layer.size() >= 2 and layer.size() <= (4 if layer_index == 4 else 3), "Every route layer has a bounded number of nodes")
				if layer_index == 4:
					for node in layer: check(node.type in ["rest", "forge"], "Boss approach row only contains rest or forge")
			var reachable := {}
			for node in graph.layers[0]: reachable[node.id] = true
			for layer_index in range(4):
				var sources: Array = graph.layers[layer_index]
				var destinations: Array = graph.layers[layer_index + 1]
				var branch := false
				var merge := false
				var candidate_edges := 0
				var edge_count := 0
				var selected_edges: Array = []
				for source in sources:
					var edges: Array = graph.edges[source.id]
					check(not edges.is_empty(), "Every node has a forward exit")
					if edges.size() > 1: branch = true
					edge_count += edges.size()
					for destination_id in edges:
						var destination: Dictionary = graph.nodes[destination_id]
						check(absi(source.column - destination.column) <= 1, "Connections only follow adjacent columns")
						selected_edges.append({"source": source, "destination": destination})
					for destination in destinations:
						if absi(source.column - destination.column) <= 1:
							candidate_edges += 1
							if edges.has(destination.id) and reachable.has(source.id): reachable[destination.id] = true
				for destination in destinations:
					var indegree := 0
					for source in sources:
						if graph.edges[source.id].has(destination.id): indegree += 1
					check(indegree > 0, "Every node is reachable from the previous layer")
					if indegree > 1: merge = true
					check(reachable.has(destination.id), "Every generated node is reachable from a first-layer choice")
				check(merge and branch, "Each layer transition has a branch and a merge")
				check(edge_count < candidate_edges, "Route connections remain sparse instead of fully connected")
				for first_edge_index in range(selected_edges.size()):
					for second_edge_index in range(first_edge_index + 1, selected_edges.size()):
						var first_edge: Dictionary = selected_edges[first_edge_index]
						var second_edge: Dictionary = selected_edges[second_edge_index]
						var same_source: bool = first_edge.source.id == second_edge.source.id
						var same_destination: bool = first_edge.destination.id == second_edge.destination.id
						var crosses := not same_source and not same_destination and int(first_edge.source.column) < int(second_edge.source.column) and int(first_edge.destination.column) > int(second_edge.destination.column)
						check(not crosses, "Generated route edges do not cross unless they share an endpoint")
	var run = Run.new()
	run.new_run(9801)
	var rng_state = run.rng.state
	var saved_rng = run.state.rng
	run.route_graph()
	run.available_route_nodes()
	check(run.rng.state == rng_state and run.state.rng == saved_rng, "Building and querying routes never consumes battle RNG")
	var cached_graph: Dictionary = RouteGraph.generate(8675309, 7)
	var canonical_graph: Dictionary = RouteGraph.generate(8675309, 7)
	var exposed_graph: Dictionary = RouteGraph.generate(8675309, 7)
	var exposed_first: Dictionary = exposed_graph.layers[0][0]
	exposed_first.type = "corrupted"
	exposed_graph.edges[exposed_first.id].append("corrupted-edge")
	check(RouteGraph.generate(8675309, 7) == canonical_graph and cached_graph == canonical_graph,
		"Mutating a returned cached route graph cannot corrupt the private cache")

func check_command_paths() -> void:
	var run = Run.new()
	run.new_run(6241)
	var graph: Dictionary = run.route_graph()
	check(run.state.route_version == 3 and graph.version == 3, "New runs use the current route snapshot protocol")
	var future: Dictionary = graph.layers[1][0]
	check(not run.choose_route_node(future.id), "Future-layer node IDs are rejected")
	var first: Dictionary = graph.layers[0][0]
	var first_edges: Array = graph.edges[first.id]
	check(run.choose_route_node(first.id), "A current starting node can be selected")
	check(run.state.route_step == 1 and run.state.route_history[0].node_id == first.id, "Selection records a node ID and advances exactly one layer")
	check(not run.choose_route_node(first.id), "A previously chosen node cannot be selected again")
	# The first seeded node may now be a hunt or a facility event. Finish it before moving.
	if run.state.phase == "battle":
		run.state.battle.enemy_hp = 0
		check(run.check_result() and run.claim_card(""), "A first-node hunt can be resolved before route continuation")
	run.clear_route_destination()
	var available: Array = run.available_route_nodes()
	var available_ids: Array = []
	for node in available: available_ids.append(node.id)
	check(available_ids == first_edges, "Next options are exactly the selected node's outgoing edges")
	var disconnected := ""
	for node in graph.layers[1]:
		if not first_edges.has(node.id): disconnected = node.id
	if disconnected != "": check(not run.choose_route_node(disconnected), "A disconnected node in the current layer is rejected")
	var possible := available.duplicate()
	var next_choice: Dictionary = possible[0] if not possible.is_empty() else {}
	for node in possible:
		if node.type != "hunt":
			next_choice = node
			break
	if not next_choice.is_empty():
		check(run.choose_route_node(next_choice.id), "An adjacent next-layer node can be chosen")
	check(run.state.route_step == 2 and run.state.route_history.size() == 2, "Repeated valid selections advance one layer each")

func check_node_actions() -> void:
	var found := {}
	var selected_seeds := {}
	for seed_value in range(1, 10001):
		var graph: Dictionary = RouteGraph.generate(seed_value, 0)
		for node in graph.layers[0]:
			if not found.has(node.type):
				found[node.type] = node
				selected_seeds[node.type] = seed_value
		if found.size() == RouteGraph.NODE_TYPES.size(): break
	check(found.size() == RouteGraph.NODE_TYPES.size(), "Seeded maps expose every current route node type")
	for kind in found:
		if not found.has(kind): continue
		var run = Run.new()
		run.new_run(int(selected_seeds[kind]))
		var node: Dictionary = found[kind]
		match kind:
			"rest": run.state.hp = run.state.max_hp - 1
			"home": run.state.ore = 3
			"hunt", "mine", "forge", "lab", "monument": pass
		var ore_before: int = run.state.ore
		var hp_before: int = run.state.hp
		var max_hp_before: int = run.state.max_hp
		var deck_before: Array = run.state.deck.duplicate()
		check(run.choose_route_node(node.id), "Route node %s can be traversed" % kind)
		match kind:
			"mine": check(run.state.ore == ore_before + 3 and run.state.materials.wood == 3 and run.state.materials.crystal == 1 and run.state.hp == hp_before - 2, "Mine reuses its existing costs and rewards")
			"hunt": check(run.state.phase == "battle" and run.route_destination() == "game", "Hunt starts the regular encounter")
			"rest": check(run.state.ore == ore_before and run.state.hp == run.state.max_hp and run.state.node_free_uses.has("0:%s" % node.id), "Rest node's first successful use is free and recorded")
			"home": check(run.state.homes == 1 and run.state.max_hp == max_hp_before + 2 and run.state.ore == ore_before and run.state.node_free_uses.has("0:%s" % node.id), "Home node's first successful use is free and recorded")
			"forge": check(run.route_destination() == "forge" and run.state.ore == ore_before and run.state.deck == deck_before and run.state.active_forge_node == node.id, "Forge node opens the workbench with the active node recorded")
			"lab": check(run.route_destination() == "lab" and run.state.flags.lab_discovered and run.state.materials.scrap == 1, "Lab node unlocks the terminal and provides a component")
			"monument": check(run.route_destination() == "monument" and run.state.ore == ore_before, "Monument opens the Boss-card event")
	var failed_service := _find_first_node("rest")
	if not failed_service.is_empty():
		var rest_run = Run.new()
		rest_run.new_run(int(failed_service.seed))
		rest_run.state.ore = 0
		var step_before: int = rest_run.state.route_step
		check(rest_run.choose_route_node(failed_service.node.id), "An unavailable rest node can still be traversed")
		check(rest_run.state.route_step == step_before + 1 and rest_run.state.ore == 0 and rest_run.state.log[-1].contains("路线继续前进"), "Unavailable rest reports the reason without route soft-lock or charge")
		check(rest_run.state.node_free_uses.is_empty(), "A failed rest does not consume the node's free use")
	var failed_home := _find_first_node("home")
	if not failed_home.is_empty():
		var home_run = Run.new()
		home_run.new_run(int(failed_home.seed))
		home_run.state.homes = 4
		home_run.state.ore = 0
		check(home_run.choose_route_node(failed_home.node.id), "A full-home node can still be traversed")
		check(home_run.state.homes == 4 and home_run.state.route_step == 1 and home_run.state.log[-1].contains("路线继续前进"), "A capped home reports its limit without locking route progress")
		check(home_run.state.node_free_uses.is_empty(), "A failed home does not consume the node's free use")

func _find_first_node(kind: String) -> Dictionary:
	for seed_value in range(1, 2001):
		for node in RouteGraph.generate(seed_value, 0).layers[0]:
			if node.type == kind: return {"seed": seed_value, "node": node}
	return {}

func check_save_and_migration() -> void:
	var run = Run.new()
	run.new_run(8842)
	run.state.ore = 100
	var node: Dictionary = run.available_route_nodes()[0]
	check(run.choose_route_node(node.id), "Can take a first route branch before saving")
	var expected_options: Array = run.available_route_nodes()
	check(run.save_to(SAVE_PATH), "Current route progress saves with its complete graph")
	var restored = Run.new()
	check(restored.load_from(SAVE_PATH), "Current route progress reloads")
	check(restored.route_graph() == run.route_graph(), "Reload restores the saved route graph snapshot")
	check(restored.available_route_nodes() == expected_options, "Reload preserves only the connected next choices")
	var corrupt: Dictionary = run.state.duplicate(true)
	corrupt.route_history[0].node_id = "l4-c3"
	check(not _can_load_fixture(corrupt), "A route history pointing to another graph node is rejected")

	var legacy = Run.new()
	legacy.new_run(8843)
	legacy.state.route_version = 1
	legacy.state.route_step = 1
	legacy.state.route_history = [{"stage": 0, "step": 0, "choice": "mine"}]
	legacy.state.erase("route_graph_snapshot")
	var raw: Dictionary = legacy.state.duplicate(true)
	raw.seed = str(legacy.state.seed)
	raw.rng = str(legacy.state.rng)
	raw.erase("route_version")
	raw.erase("route_destination")
	raw.erase("route_graph_snapshot")
	_write_fixture(raw)
	var migrated = Run.new()
	check(migrated.load_from(SAVE_PATH), "Old save without route-version fields loads")
	check(migrated.state.route_version == 3 and migrated.state.route_step == 1 and migrated.state.route_history[0].choice == "mine", "A no-snapshot legacy save migrates its walked step onto the current map")
	check(migrated.state.route_graph_snapshot.version == 3 and migrated.state.route_history[0].has("node_id"), "Legacy migration stores a complete current graph and visited node identity")
	var continuation: Dictionary = {}
	for option in migrated.available_route_nodes():
		if option.type != "hunt": continuation = option; break
	check(not continuation.is_empty() and migrated.choose_route_node(continuation.id), "Migrated route continues through the new unvisited map")
	check(migrated.start_battle(true), "Legacy run can proceed to a stage transition")
	defeat_boss_entity(migrated)
	check(migrated.check_result() and migrated.claim_boss(true), "Boss reward advances the legacy save")
	check(migrated.state.route_version == 3 and migrated.state.route_step == 0 and migrated.route_graph().version == 3, "The next stage starts with a new current route graph")

func _can_load_fixture(data: Dictionary) -> bool:
	var path := SAVE_PATH + ".bad"
	var file := FileAccess.open(path, FileAccess.WRITE)
	var stored=data.duplicate(true)
	stored.seed=str(stored.seed)
	stored.rng=str(stored.rng)
	file.store_string(JSON.stringify(stored))
	file.close()
	var result: bool = Run.new().load_from(path)
	_remove(path)
	return result

func _write_fixture(data: Dictionary) -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

func check_complete_route() -> void:
	var run=Run.new()
	run.new_run(6241)
	run.state.ore=100
	var original_graph: Dictionary=run.route_graph()
	for layer in range(RouteGraph.LAYER_COUNT):
		var options: Array=run.available_route_nodes()
		check(not options.is_empty(),"A traversable route remains at each layer")
		if options.is_empty():return
		check(run.choose_route_node(options[0].id),"The next reachable node advances the full route")
		if run.state.phase=="battle":
			run.state.battle.enemy_hp=0
			check(run.check_result() and run.claim_card(),"A completed hunt returns to route progression")
		run.clear_route_destination()
		check(run.save_to(SAVE_PATH),"Each full-route checkpoint saves")
		var restored=Run.new()
		check(restored.load_from(SAVE_PATH),"Each full-route checkpoint reloads")
		check(restored.route_graph()==original_graph,"Reload during a full route preserves its topology")
		run=restored
	check(run.available_route_nodes().is_empty(),"The completed route has no repeatable event nodes")
	check(run.start_route_boss(),"The completed route unlocks its Boss seal")
	check(not run.start_route_boss(),"The Boss seal cannot start a second encounter")
	defeat_boss_entity(run)
	check(run.check_result() and run.claim_boss(true),"The route Boss reward advances to the next act")
	check(run.state.stage==1 and run.state.route_step==0 and run.state.route_version==3,"The new act resets route progress and uses route v3")
	check(run.save_to(SAVE_PATH),"The next act saves with the previous route history intact")
	var next_act=Run.new()
	check(next_act.load_from(SAVE_PATH) and next_act.route_graph().stage==1,"Next-act reload preserves both history and the new map")

func check_v2_to_v3_stage_migration() -> void:
	var run = Run.new()
	run.new_run(93241)
	var old_graph := _make_v2_snapshot(0)
	var old_node: Dictionary = old_graph.layers[0][0]
	run.state.route_version = 2
	run.state.route_step = 1
	run.state.route_destination = "map"
	run.state.route_graph_snapshot = old_graph
	run.state.route_history = [{"stage": 0, "step": 0, "choice": old_node.type, "node_id": old_node.id}]
	check(run.save_to(SAVE_PATH), "A complete old v2 graph snapshot can be saved")
	var restored = Run.new()
	check(restored.load_from(SAVE_PATH) and restored.state.route_version == 2 and restored.route_graph() == old_graph,
		"A saved v2 graph is restored exactly and continues until the next Boss")
	check(str(restored.state.seed) == str(run.state.seed) and restored.rng.state == run.rng.state, "Loading a legacy snapshot preserves seed and battle RNG")
	var old_available: Array = restored.available_route_nodes()
	var old_choice: Dictionary = {}
	for candidate in old_available:
		if candidate.type != "hunt": old_choice = candidate; break
	check(not old_choice.is_empty() and restored.choose_route_node(old_choice.id), "The old snapshot remains playable after load")
	check(restored.save_to(SAVE_PATH), "Progress on an old snapshot saves again")
	var reloaded = Run.new()
	check(reloaded.load_from(SAVE_PATH) and reloaded.route_graph() == old_graph, "Saving again keeps the exact old map topology")

	var completed := Run.new()
	completed.new_run(93242)
	var completed_graph := _make_v2_snapshot(0)
	var completed_history: Array = []
	for layer_index in range(5):
		var selected: Dictionary = completed_graph.nodes["l%d-c0" % layer_index]
		completed_history.append({"stage": 0, "step": layer_index, "choice": selected.type, "node_id": selected.id})
	completed.state.route_version = 2
	completed.state.route_step = 5
	completed.state.route_destination = "boss"
	completed.state.route_history = completed_history
	completed.state.route_graph_snapshot = completed_graph
	check(completed.save_to(SAVE_PATH), "A completed old v2 map with historical event types in its last row remains valid")
	var completed_restore = Run.new()
	check(completed_restore.load_from(SAVE_PATH) and completed_restore.route_graph() == completed_graph,
		"Completed legacy maps keep their last-row history without new-map restrictions")

	var old_v1 := Run.new()
	old_v1.new_run(93243)
	var v1_graph := _make_v1_snapshot(0)
	old_v1.state.route_version = 1
	old_v1.state.route_step = 1
	old_v1.state.route_graph_snapshot = v1_graph
	old_v1.state.route_history = [{"stage": 0, "step": 0, "choice": "mine"}]
	check(old_v1.save_to(SAVE_PATH), "An old v1 full-map snapshot with three fully connected rows saves")
	var v1_restore = Run.new()
	check(v1_restore.load_from(SAVE_PATH) and v1_restore.route_graph() == v1_graph and v1_restore.state.route_version == 1,
		"A full v1 snapshot remains playable as saved data")

	var no_snapshot := Run.new()
	no_snapshot.new_run(93244)
	no_snapshot.state.route_version = 2
	no_snapshot.state.route_step = 1
	no_snapshot.state.route_history = [{"stage": 0, "step": 0, "choice": "mine", "node_id": "l0-c0"}]
	no_snapshot.state.route_destination = "map"
	no_snapshot.state.erase("route_graph_snapshot")
	var raw: Dictionary = no_snapshot.state.duplicate(true)
	raw.seed = str(no_snapshot.state.seed)
	raw.rng = str(no_snapshot.state.rng)
	_write_fixture(raw)
	var migrated = Run.new()
	check(migrated.load_from(SAVE_PATH) and migrated.state.route_version == 3 and migrated.route_graph().version == 3,
		"An old seed-only partial v2 map migrates to the current graph")
	check(migrated.state.route_history[0].node_id == "l0-c0" and not migrated.available_route_nodes().is_empty(),
		"Seed-only migration keeps the walked node and a reachable next layer")
	for facility in ["forge", "lab", "monument", "shop"]:
		var facility_run = Run.new()
		facility_run.new_run(94000 + facility.length())
		if facility == "lab": facility_run.state.stage = 3
		facility_run.state.route_version = 2
		facility_run.state.route_step = 1
		facility_run.state.route_destination = facility
		facility_run.state.ore = 17
		facility_run.state.materials = {"wood": 7, "crystal": 2, "scrap": 5}
		var walked_choice := "mine"
		if facility in ["forge", "lab", "monument"]: walked_choice = facility
		facility_run.state.route_history = [{"stage": facility_run.state.stage, "step": 0, "choice": walked_choice, "node_id": "l0-c0"}]
		facility_run.state.erase("route_graph_snapshot")
		if facility == "forge":
			facility_run.state.active_forge_node = "l0-c0"
			facility_run.state.forge_node_uses = 1
		if facility == "lab": facility_run.state.flags.lab_discovered = true
		if facility == "monument": facility_run.state.monument_event_used = true
		if facility == "shop":
			facility_run.state.homes = 2
			facility_run.state.shop_stages = [facility_run.state.stage]
			facility_run.state.shop_offer_version = 2
			facility_run.state.shop_offer_pool = []
			facility_run.state.shop_offers = Economy.offers_for(str(facility_run.state.seed), int(facility_run.state.stage), 2)
		var facility_raw: Dictionary = facility_run.state.duplicate(true)
		if facility == "shop":
			for key in ["shop_pack_pool", "shop_pack_offers", "shop_refresh_card_pool", "shop_refresh_used"]:
				facility_raw.erase(key)
		facility_raw.seed = str(facility_run.state.seed)
		facility_raw.rng = str(facility_run.state.rng)
		_write_fixture(facility_raw)
		var migrated_facility = Run.new()
		var loaded_facility: bool = migrated_facility.load_from(SAVE_PATH)
		check(loaded_facility and migrated_facility.route_destination() == facility, "Seed-only migration preserves an active %s destination" % facility)
		check(loaded_facility and migrated_facility.state.ore == 17 and migrated_facility.state.materials == {"wood": 7, "crystal": 2, "scrap": 5},
			"Seed-only %s migration preserves paid resources without repeating charges" % facility)
		if facility == "forge":
			check(migrated_facility.state.active_forge_node == "l0-c0" and migrated_facility.state.forge_node_uses == 1,
				"Forge migration preserves its exact node and remaining uses")

	var v1_ready := Run.new()
	v1_ready.new_run(93245)
	v1_ready.state.route_version = 1
	v1_ready.state.route_step = 3
	v1_ready.state.route_destination = "boss"
	v1_ready.state.route_history = [
		{"stage": 0, "step": 0, "choice": "mine"},
		{"stage": 0, "step": 1, "choice": "ruins"},
		{"stage": 0, "step": 2, "choice": "hunt"},
	]
	v1_ready.state.erase("route_graph_snapshot")
	var ready_raw: Dictionary = v1_ready.state.duplicate(true)
	ready_raw.seed = str(v1_ready.state.seed)
	ready_raw.rng = str(v1_ready.state.rng)
	_write_fixture(ready_raw)
	var ready_restore = Run.new()
	check(ready_restore.load_from(SAVE_PATH) and ready_restore.route_boss_ready() and ready_restore.state.route_step == 3,
		"A completed seed-only v1 map stays Boss-ready without invented route steps")
	var ready_map := RouteMap.new()
	ready_map.configure(ready_restore.route_graph(), [], [], 3, false, ready_restore.route_boss_ready())
	check(ready_map.boss_reachable, "The migrated Boss-ready route exposes the top Boss seal")
	ready_map.free()
	check(ready_restore.start_route_boss(), "A completed v1 route can immediately enter its Boss after migration")
	if FileAccess.file_exists(SAVE_PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

func _make_v2_snapshot(stage: int) -> Dictionary:
	var graph := {"version": 2, "stage": stage, "layers": [], "nodes": {}, "edges": {}}
	var types := ["mine", "ruins", "hunt", "rest", "forge", "home", "lab"]
	for layer_index in range(5):
		var layer: Array = []
		for column in range(2):
			var node := {"id": "l%d-c%d" % [layer_index, column], "layer": layer_index, "column": column, "type": types[(layer_index + column) % types.size()]}
			if layer_index == 0 and column == 0: node.type = "mine"
			layer.append(node)
			graph.nodes[node.id] = node
			graph.edges[node.id] = []
		graph.layers.append(layer)
	for layer_index in range(4):
		for source in graph.layers[layer_index]:
			for destination in graph.layers[layer_index + 1]: graph.edges[source.id].append(destination.id)
	return graph

func _make_v1_snapshot(stage: int) -> Dictionary:
	var graph := {"version": 1, "stage": stage, "layers": [], "nodes": {}, "edges": {}}
	var types := ["mine", "ruins", "hunt"]
	for layer_index in range(3):
		var layer: Array = []
		for column in range(3):
			var node := {"id": "l%d-c%d" % [layer_index, column], "layer": layer_index, "column": column, "type": types[column]}
			layer.append(node)
			graph.nodes[node.id] = node
			graph.edges[node.id] = []
		graph.layers.append(layer)
	for layer_index in range(2):
		for source in graph.layers[layer_index]:
			for destination in graph.layers[layer_index + 1]: graph.edges[source.id].append(destination.id)
	return graph

func _remove(path: String) -> void:
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


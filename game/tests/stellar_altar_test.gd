extends SceneTree

const Run = preload("res://scripts/run.gd")
const RouteGraph = preload("res://scripts/route_graph.gd")
const Expedition = preload("res://scripts/expedition.gd")
const BattleEnergy = preload("res://scripts/battle_energy.gd")
const StellarAltar = preload("res://scripts/stellar_altar.gd")
const Catalog = preload("res://scripts/catalog.gd")

const SAVE_PATH := "user://stellar_altar_test.json"
var checks := 0
var failures := 0

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(description)

func _initialize() -> void:
	check(RouteGraph.WEIGHTS.stellar_altar == RouteGraph.WEIGHTS.monument, "Altar has monument weight")
	var altar_generated := false
	var boss_approaches_valid := true
	for seed in range(300):
		var graph := RouteGraph.generate("altar-%d" % seed, 0)
		for layer_index in range(graph.layers.size()):
			for node in graph.layers[layer_index]:
				if layer_index == RouteGraph.LAYER_COUNT - 1:
					if not node.type in ["rest", "forge"]: boss_approaches_valid = false
				else:
					if node.type == "stellar_altar": altar_generated = true
	check(altar_generated, "Generated route includes stellar altar")
	check(boss_approaches_valid, "Boss approach remains restricted to rest or forge")
	_check_route_activation()
	_check_rules_and_physical_identity()
	_check_energy_and_save()
	print("STELLAR ALTAR TEST: %d checks, %d failures" % [checks, failures])
	_remove_fixture()
	quit(1 if failures else 0)

func _check_rules_and_physical_identity() -> void:
	var run := Run.new()
	run.new_run(811)
	run.state.route_destination = "stellar_altar"
	var original_deck: Array = run.state.deck.duplicate()
	var ordinary_index := -1
	var charged_index := -1
	for index in range(run.state.deck.size()):
		var card_id := str(run.state.deck[index])
		if card_id == "wulfrum": charged_index = index
		elif ordinary_index < 0: ordinary_index = index
	check(StellarAltar.gain_for(Catalog.CARDS["blue_slime"]) == 1, "Ordinary sacrifice grants one")
	check(StellarAltar.gain_for(Catalog.CARDS["wulfrum"]) == 2, "蓄能 sacrifice grants two")
	check(run.can_sacrifice_at_stellar_altar(ordinary_index), "Ordinary card can be selected")
	var selected_id := str(run.state.deck[ordinary_index])
	run.state.upgrades[selected_id] = {"attack": 1, "health": 0}
	run.state.inheritance = {"deck_index": ordinary_index + 2}
	var result := run.sacrifice_at_stellar_altar(ordinary_index)
	check(result.id == selected_id and result.gain == 1, "Sacrifice result matches selected physical card")
	check(run.state.deck.size() == original_deck.size() - 1 and run.state.deck[ordinary_index] == original_deck[ordinary_index + 1], "Only selected deck copy is removed")
	check(run.state.inheritance.deck_index == ordinary_index + 1, "Inheritance index shifts when another physical card is removed")
	check(run.state.stats.discarded.get(selected_id, 0) == 1, "Sacrifice increments discarded statistics exactly once")
	check(run.state.stellar_altar_used and not run.can_sacrifice_at_stellar_altar(charged_index), "Altar cannot be used twice")
	check(run.state.upgrades.has(selected_id), "Removing one copy preserves same-name upgrade records")

	var inherited_run := Run.new()
	inherited_run.new_run(812)
	inherited_run.state.route_destination = "stellar_altar"
	inherited_run.state.inheritance = {"deck_index": charged_index}
	var inherited_id := str(inherited_run.state.deck[charged_index])
	var inherited_result := inherited_run.sacrifice_at_stellar_altar(charged_index)
	check(inherited_result.id == inherited_id and inherited_result.gain == 2, "蓄能 inherited copy can be sacrificed for two")
	check(inherited_run.state.inheritance.is_empty(), "Sacrificing inherited physical copy removes its inheritance identity")
	var clipped := Run.new()
	clipped.new_run(815)
	clipped.state.route_destination = "stellar_altar"
	clipped.state.stellar_energy_bonus = 3
	var clipped_index: int = clipped.state.deck.find("wulfrum")
	var clipped_result := clipped.sacrifice_at_stellar_altar(clipped_index)
	check(clipped_result.gain == 1 and clipped.state.stellar_energy_bonus == 4, "蓄能 sacrifice clips at cap five to a real gain of one")
	check(not clipped.can_sacrifice_at_stellar_altar(0), "After clipped gain reaches six, a second sacrifice is refused")

	var invalid := Run.new()
	invalid.new_run(813)
	invalid.state.route_destination = "map"
	var before: Array = invalid.state.deck.duplicate()
	check(not invalid.can_sacrifice_at_stellar_altar(0) and invalid.sacrifice_at_stellar_altar(0).is_empty() and invalid.state.deck == before, "Wrong route destination is refused without mutation")
	invalid.state.route_destination = "stellar_altar"
	invalid.state.phase = "battle"
	check(not invalid.can_sacrifice_at_stellar_altar(0), "Non-camp phase is refused")
	invalid.state.phase = "camp"
	invalid.state.deck.resize(9)
	invalid.state.deck[0] = "blue_slime"
	invalid.state.stellar_energy_bonus = 4
	check(not invalid.can_sacrifice_at_stellar_altar(0) and invalid.state.deck.size() == 9, "Full opening cap refuses a no-benefit sacrifice")
	invalid.state.stellar_energy_bonus = 0
	invalid.state.deck.resize(8)
	check(not invalid.can_sacrifice_at_stellar_altar(0), "Minimum deck size refuses sacrifice")
	invalid.state.deck.resize(9)
	invalid.state.stellar_energy_bonus = 1.5
	check(not invalid.can_sacrifice_at_stellar_altar(0), "Fractional bonus is rejected")
	invalid.state.stellar_energy_bonus = 0
	invalid.state.stellar_altar_used = "invalid"
	check(not invalid.can_sacrifice_at_stellar_altar(0), "Non-boolean used flag is rejected")

func _check_energy_and_save() -> void:
	var run := Run.new()
	run.new_run(814)
	check(run.start_battle(false), "Initial battle can start")
	var existing_snapshot: Dictionary = run.state.battle.duplicate(true)
	run.state.stellar_energy_bonus = 2
	check(run.state.battle == existing_snapshot, "Changing persistent altar bonus leaves loaded battle snapshot unchanged")
	check(run.state.battle.energy == 2 and run.state.battle.energy_cap == 2, "Current battle retains its original opening energy")
	run.state.phase = "camp"
	check(run.start_battle(false) and run.state.battle.energy == 4 and run.state.battle.energy_cap == 4, "Run passes bonus into the next battle")
	var next_snapshot: Dictionary = run.state.battle.duplicate(true)
	run.state.phase = "battle"
	run.state.route_destination = "game"
	run.state.stellar_altar_used = true
	check(run.save_to(SAVE_PATH), "Used altar state saves successfully")
	var reloaded := Run.new()
	check(reloaded.load_from(SAVE_PATH), "Used altar save loads")
	check(reloaded.state.stellar_altar_used and reloaded.state.stellar_energy_bonus == 2, "Used state and bonus survive a second load")
	check(reloaded.state.battle == next_snapshot, "JSON reload preserves active battle energy snapshot")
	var ramp := {"energy": 4, "energy_cap": 4, "turn": 1}
	BattleEnergy.next_turn(ramp)
	check(ramp.energy == 5 and ramp.energy_cap == 5, "Bonus opening continues existing next-turn ramp and refill")
	var old_data: Dictionary = reloaded.state.duplicate(true)
	old_data.erase("stellar_energy_bonus")
	old_data.erase("stellar_altar_used")
	Expedition.ensure_campaign_data(old_data)
	check(old_data.stellar_energy_bonus == 0 and old_data.stellar_altar_used == false, "Older saves receive safe altar defaults")
	var invalid_data: Dictionary = old_data.duplicate(true)
	invalid_data.stellar_energy_bonus = 4.5
	check(not Expedition.valid_campaign_data(invalid_data), "Fractional persisted bonus is rejected")
	invalid_data.stellar_energy_bonus = 5
	check(not Expedition.valid_campaign_data(invalid_data), "Out-of-range persisted bonus is rejected")
	invalid_data.stellar_energy_bonus = 0
	invalid_data.stellar_altar_used = 1
	check(not Expedition.valid_campaign_data(invalid_data), "Invalid persisted used flag is rejected")

func _remove_fixture() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _check_route_activation() -> void:
	var final_facility := {"phase": "camp", "route_version": 3, "route_step": RouteGraph.LAYER_COUNT, "route_boss_ready": true, "route_destination": "stellar_altar"}
	check(Expedition.route_destination(final_facility) == "stellar_altar", "Boss-ready route keeps an active altar destination visible")
	for seed in range(10000, 11000):
		var route_run := Run.new()
		route_run.new_run(seed)
		for node in route_run.available_route_nodes():
			if str(node.type) != "stellar_altar": continue
			route_run.state.stellar_altar_used = true
			check(route_run.choose_route_node(str(node.id)), "Route accepts generated reachable altar node")
			check(route_run.state.route_destination == "stellar_altar" and not route_run.state.stellar_altar_used, "Entering altar sets its destination and opens one use")
			route_run.clear_route_destination()
			check(route_run.state.route_destination == "map" and route_run.state.stellar_altar_used == false and not route_run.choose_route_node(str(node.id)), "Leaving altar returns to map and the same node cannot be reopened")
			return
	check(false, "Found a generated first-layer altar for route activation")

extends SceneTree
const Run = preload("res://scripts/run.gd")
const Rules = preload("res://scripts/devil_contract.gd")
const Expedition = preload("res://scripts/expedition.gd")
const RouteGraph = preload("res://scripts/route_graph.gd")
const SAVE := "user://devil-contract-test-save.json"
var checks := 0
var failures := 0
func _initialize() -> void:
	check(RouteGraph.WEIGHTS.devil_contract == RouteGraph.WEIGHTS.monument, "Contract weight matches monument")
	var generated := false
	for i in range(250):
		var g := RouteGraph.generate("devil-%d" % i, 0)
		for n in g.layers[0]:
			if n.type == "devil_contract": generated = true
	check(generated, "New route generation includes the event type")
	var old := {"stage": 0, "route_version": 3}
	check(Expedition.valid_campaign_data(old), "Old save fields migrate safely")
	Expedition.ensure_campaign_data(old)
	check(old.devil_contract_id == "" and old.devil_contract_stage == -1, "Old save receives empty defaults")
	var malformed := old.duplicate(true)
	malformed.devil_contract_id = "bogus"
	check(not Expedition.valid_campaign_data(malformed), "Invalid contract ID is rejected")
	malformed = old.duplicate(true)
	malformed.devil_contract_stage = 0.5
	check(not Expedition.valid_campaign_data(malformed), "Fractional contract stage is rejected")
	malformed = old.duplicate(true)
	malformed.devil_contract_node_used = {"0:l0-c0": 1}
	check(not Expedition.valid_campaign_data(malformed), "Non-boolean used-node entry is rejected")
	malformed = old.duplicate(true)
	malformed.devil_contract_node_used = {"0:wrong": true}
	check(not Expedition.valid_campaign_data(malformed), "Used-node record must match contract route history")
	_check_signing_and_effects()
	_check_battle_effects_and_roundtrip()
	print("DEVIL CONTRACT TEST: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
func _check_signing_and_effects() -> void:
	var run := Run.new()
	run.new_run(414)
	run.state.route_destination = "devil_contract"
	run.state.route_step = 1
	run.state.route_history = [{"stage": 0, "step": 0, "choice": "devil_contract", "node_id": "l0-c0", "route_version": 3}]
	var initial_ore: int = run.state.ore
	check(run.sign_devil_contract("thin_hand"), "Valid event signs once")
	check(run.state.ore == initial_ore + 8, "Immediate reward is granted once")
	check(not run.sign_devil_contract("blood_tithe"), "A second contract cannot overwrite the active contract")
	check(not Rules.sign(run.state, "blood_tithe", "l0-c0"), "Same node cannot be signed twice")
	check(not Rules.sign(run.state, "blood_tithe", "l0-c1"), "Non-current route node cannot sign")
	var hand_state := run.state.duplicate(true)
	check(Rules.active(hand_state), "Contract is active for current region")
	var blood_run := Run.new()
	blood_run.new_run(415)
	blood_run.state.devil_contract_id = "blood_tithe"
	blood_run.state.devil_contract_stage = 0
	blood_run.state.hp = 2
	check(blood_run.start_battle(false), "Battle starts under blood tithe")
	check(blood_run.state.hp == 1, "Blood tithe preserves at least one current health")
	var boss_run := Run.new()
	boss_run.new_run(416)
	boss_run.state.devil_contract_id = "sealed_net"
	boss_run.state.devil_contract_stage = 0
	boss_run.start_battle(true)
	var boss_battle: Dictionary = boss_run.state.battle
	boss_battle.enemy.fill(null)
	boss_battle.enemy_queue.fill(null)
	boss_battle.boss_entity_uid = 0
	var draw_index: int = boss_battle.enemy_draw.find(str(boss_battle.boss_id))
	if draw_index >= 0: boss_battle.enemy_draw.remove_at(draw_index)
	var boss_entity: Dictionary = boss_run._enemy_unit(str(boss_battle.boss_id), false)
	boss_battle.enemy[0] = boss_entity
	boss_run.damage_unit_direct("enemy", 0, int(boss_entity.hp))
	boss_run.check_result()
	check(boss_run.state.devil_contract_id == "", "Defeating a boss immediately clears contract")
	var state := run.state.duplicate(true)
	check(Rules.prepare(state), "Signed save validates")
	state.devil_contract_stage = 1
	check(not Rules.prepare(state), "Contract for the wrong region is rejected")
	state = run.state.duplicate(true)
	state.devil_contract_node_used["invalid"] = true
	check(not Rules.prepare(state), "Malformed used-node key is rejected")
	check(Rules.CONTRACTS.sealed_net.reward == 10 and Rules.CONTRACTS.blood_tithe.reward == 12, "All fixed rewards are defined")

func _check_battle_effects_and_roundtrip() -> void:
	var thin := Run.new()
	thin.new_run(417)
	thin.state.devil_contract_id = "thin_hand"
	thin.state.devil_contract_stage = 0
	check(thin.start_battle(false) and thin.state.battle.hand.size() == 3, "Thin-hand contract removes one opening card")
	var sealed := Run.new()
	sealed.new_run(418)
	sealed.state.devil_contract_id = "sealed_net"
	sealed.state.devil_contract_stage = 0
	sealed.start_battle(false)
	var enemy: Dictionary = sealed.unit("zombie", false)
	enemy.hp = 1
	sealed.state.battle.enemy[0] = enemy
	var energy_before: int = sealed.state.battle.energy
	var deck_before: int = sealed.state.deck.size()
	check(not sealed.capture(0) and sealed.state.battle.energy == energy_before and sealed.state.deck.size() == deck_before, "Sealed-net contract blocks capture without spending or adding a card")
	var blood := Run.new()
	blood.new_run(419)
	_bless(blood, "blood_tithe")
	blood.clear_route_destination()
	blood.state.hp = blood.state.max_hp
	blood.start_battle(false)
	check(blood.state.hp == 17 and blood.state.max_hp == 20, "Blood tithe lowers current health only from the new expedition baseline")
	check(blood.save_to(SAVE), "Contract and ongoing battle save")
	var loaded := Run.new()
	var did_load := loaded.load_from(SAVE)
	check(did_load, "Saved battle loads")
	if did_load: check(loaded.state.hp == 17, "Loading does not apply blood tithe again")
	var fresh := Run.new()
	fresh.new_run(420)
	fresh.state.devil_contract_id = "thin_hand"
	fresh.new_run(421)
	check(fresh.state.devil_contract_id == "", "New run clears contract")
	var capped := Run.new()
	capped.new_run(422)
	capped.state.route_destination = "devil_contract"
	capped.state.route_step = 1
	capped.state.route_history = [{"stage":0,"step":0,"choice":"devil_contract","node_id":"l0-c0","route_version":3}]
	capped.state.ore = 1000000000
	check(not capped.sign_devil_contract("blood_tithe"), "Ore cap refuses overflowing reward")
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		var path := ProjectSettings.globalize_path(SAVE + suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)

func _bless(run: Run, contract_id: String) -> void:
	for seed in range(500, 1500):
		run.new_run(seed)
		var event_id := ""
		for node in run.available_route_nodes():
			if str(node.type) == "devil_contract": event_id = str(node.id)
		if event_id != "":
			run.choose_route_node(event_id)
			break
	run.sign_devil_contract(contract_id)
func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

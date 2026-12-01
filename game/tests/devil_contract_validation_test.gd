extends SceneTree
## Malformed nested saves must fail without mutating a bargain or crashing the loader.
const Rules = preload("res://scripts/devil_contract.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	var valid := {
		"stage": 0, "phase": "camp", "route_version": 3, "route_step": 1,
		"route_destination": "devil_contract", "ore": 7,
		"route_history": [{"stage": 0, "step": 0, "choice": "devil_contract", "node_id": "l0-c1"}],
	}
	check(Rules.prepare(valid), "Old save without contract fields remains valid")
	for bad in [null, [], "signed", true, 1]:
		var state := valid.duplicate(true)
		state.devil_contract_node_used = bad
		check(not Rules.prepare(state), "Used-node map rejects wrong container type")
	for bad in [null, {}, "0", 0.5, NAN, INF, 8]:
		var state := valid.duplicate(true)
		state.devil_contract_id = "thin_hand"
		state.devil_contract_stage = bad
		check(not Rules.prepare(state), "Active contract rejects invalid region")
	for bad in [false, 1, {}, "true"]:
		var state := valid.duplicate(true)
		state.devil_contract_node_used = {"0:l0-c1": bad}
		check(not Rules.prepare(state), "Used-node values must be literal true")
	for bad in [null, {}, "0", NAN]:
		var state := valid.duplicate(true)
		state.devil_contract_node_used = {"0:l0-c1": true}
		state.route_history[0].stage = bad
		check(not Rules.prepare(state), "Malformed nested history fails without integer conversion errors")
	for key in ["00:l0-c1", "0:l0-c1:extra", "-1:l0-c1", "0:l0-c4", "0:"]:
		var state := valid.duplicate(true)
		state.devil_contract_node_used = {key: true}
		check(not Rules.prepare(state), "Used-node keys must be canonical recorded locations")
	var state := valid.duplicate(true)
	var before := state.duplicate(true)
	check(not Rules.sign(state, "thin_hand", "l0-c0") and state == before, "Wrong physical node cannot grant ore or mutate state")
	state.route_step = 2
	before = state.duplicate(true)
	check(not Rules.sign(state, "thin_hand", "l0-c1") and state == before, "Earlier node cannot be signed after advancing")
	state = valid.duplicate(true)
	state.ore = Rules.MAX_ORE - 8
	check(Rules.sign(state, "thin_hand", "l0-c1") and state.ore == Rules.MAX_ORE, "Reward can reach the exact ore limit")
	check(Rules.prepare(JSON.parse_string(JSON.stringify(state))), "Signed contract survives JSON numeric conversion")
	var second := {"stage": 0, "step": 1, "choice": "devil_contract", "node_id": "l1-c1"}
	state.route_history.append(second)
	state.devil_contract_node_used["0:l1-c1"] = true
	check(not Rules.prepare(state), "Save cannot contain two signed nodes in one region")
	print("DEVIL CONTRACT VALIDATION: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

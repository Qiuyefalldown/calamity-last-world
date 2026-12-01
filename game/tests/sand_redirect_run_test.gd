extends SceneTree

const Run = preload("res://scripts/run.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	var run := Run.new()
	run.new_run(9410)
	run.start_battle(false, 4)
	var battle: Dictionary = run.state.battle
	battle.board.fill(null)
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.ward = 2
	var storm: Dictionary = run.unit("token_sandstorm")
	var sand: Dictionary = run.unit("sand_elemental", false)
	battle.board[0] = storm
	battle.enemy[0] = sand
	var board_hp := int(run.state.hp)
	run._recording_action = true
	var redirected := run.damage_unit("board", 0, 3, "enemy", 0, true)
	run._recording_action = false
	check(redirected == 0 and storm.hp == 4 and run.state.hp == board_hp - 1 and battle.ward == 0,
		"A real redirected attack routes post-ward damage to its owner and leaves the storm unharmed")
	var events: Array = run.action_sequence()
	var owner_steps := 0
	var unit_steps := 0
	for event in events:
		owner_steps += event.get("vital_steps", []).size()
		unit_steps += event.get("unit_vital_steps", []).size()
	check(owner_steps == 1 and unit_steps == 0, "Attack playback records redirected owner damage without a false storm hit")
	var hp_after_redirect := int(run.state.hp)
	run.damage_unit("board", 0, 2, "enemy", 0, false)
	check(storm.hp == 2 and run.state.hp == hp_after_redirect,
		"Direct damage and end-of-round effects do not redirect into the storm owner")
	var storm_hp := int(storm.hp)
	var player_hp := int(run.state.hp)
	check(run.damage_unit("board", 0, 0, "enemy", 0, true) == 0 and storm.hp == storm_hp and run.state.hp == player_hp,
		"A zero-damage attack neither damages the storm nor its owner")
	print("SAND REDIRECT RUN: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

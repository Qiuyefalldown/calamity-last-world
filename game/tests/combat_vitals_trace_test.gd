extends SceneTree

const Run = preload("res://scripts/run.gd")
var checks := 0
var failures := 0

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func _initialize() -> void:
	var run = Run.new()
	run.new_run(21046)
	run.start_battle()
	var b: Dictionary = run.state.battle
	b.board.fill(null)
	b.enemy.fill(null)
	b.enemy_queue.fill(null)
	b.enemy_hp = 50
	b.enemy_max_hp = 100
	run.state.max_hp = 36 # This trace needs room to show a heal above the new 20-HP baseline.
	run.state.hp = 20
	b.board[0] = run.unit("zombie")
	b.board[1] = run.unit("mushroom")
	b.enemy[0] = run.unit("mushroom", false)
	b.enemy[0].atk = 0
	# Zombie attacks the empty second lane, then both sides' passive healers act.
	b.board[1] = b.board[0]
	b.board[0] = run.unit("mushroom")
	check(run.end_turn(), "A turn with both healing sides resolves")
	var events: Array = run.attack_sequence()
	var steps: Array = []
	for event in events:
		steps.append_array(event.get("vital_steps", []))
	check(steps.size() == 3, "Only three actual owner-health changes are recorded")
	check(steps.map(func(s): return s.owner) == ["board", "enemy", "enemy"], "Healing and damage retain actual lane resolution order")
	check(steps.map(func(s): return s.kind) == ["heal", "damage", "heal"], "Friendly mushroom, next attacker and enemy mushroom produce ordered steps")
	check(steps.map(func(s): return s.after) == [22, 48, 50], "Each step contains intermediate health, not just the final total")
	check(steps[0].source_side == "board" and steps[0].source_lane == 0 and steps[2].source_side == "enemy", "Healing identifies the actual owner and card position")
	check(run.state.hp == 22 and b.enemy_hp == 50, "Trace capture does not change healing or damage totals")
	var copy: Array = run.attack_sequence()
	var healing_index := -1
	for index in range(copy.size()):
		if not copy[index].get("vital_steps", []).is_empty():
			healing_index = index
			break
	if healing_index >= 0: copy[healing_index].vital_steps.clear()
	check(healing_index >= 0 and not run.attack_sequence()[healing_index].vital_steps.is_empty(), "Presentation cannot mutate authoritative event records")
	b.hand = ["heal"]
	b.hand_inherited = [false]
	check(run.play(0, 0), "Potion casts through the shared healing command")
	var action: Array = run.action_sequence()
	check(action.size() == 1 and action[0].kind == "vitals" and action[0].vital_steps[0].kind == "heal", "A healing spell exposes the same generic presentation event")
	check(action[0].vital_steps[0].before == 22 and action[0].vital_steps[0].after == 29 and action[0].vital_steps[0].source_side == "hand", "Potion event identifies its hand source and exact healing")
	run.state.hp = run.state.max_hp
	b.hand = ["heal"]
	b.hand_inherited = [false]
	b.energy = b.energy_cap
	check(run.play(0, 0) and run.action_sequence().is_empty(), "Overhealing creates no fake number change or particles")
	var path := "user://combat-vitals-trace-isolated.json"
	check(run.save_to(path), "Final resolved model saves independently of presentation")
	var stored := FileAccess.get_file_as_string(path)
	check(not stored.contains("vital_steps") and not stored.contains("_active_strike"), "Playback traces and target references are not serialized into player state")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("COMBAT VITALS TRACE: %d checks / %d failures" % [checks, failures])
	quit(1 if failures else 0)

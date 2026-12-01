extends SceneTree
const Run = preload("res://scripts/run.gd")
var checks := 0
var failures := 0

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value: failures += 1; push_error(detail)

func _initialize() -> void:
	for attacker_id in ["eye", "zombie"]:
		for defender_id in ["flinx", "granite"]:
			var run = Run.new()
			run.new_run(7036)
			run.start_battle()
			var b: Dictionary = run.state.battle
			b.board.fill(null)
			b.enemy.fill(null)
			b.enemy_queue.fill(null)
			b.enemy_hp = 50
			b.enemy_max_hp = 50
			b.board[0] = run.unit(attacker_id)
			b.enemy[0] = run.unit(defender_id, false)
			run.apply_entry("enemy", 0)
			var unit_before: int = b.enemy[0].hp
			var attack_before: int = b.board[0].atk
			run.end_turn()
			if attacker_id == "eye":
				check(b.enemy[0].hp == unit_before and b.enemy_hp == 50 - attack_before, "Flying eye bypasses " + defender_id + " and damages enemy owner")
			else:
				check(b.enemy[0].hp == unit_before - attack_before and b.enemy_hp == 50, "Zombie actually damages opposing " + defender_id)
			if defender_id == "flinx": check(attack_before == (2 if attacker_id == "eye" else 1), "Ice breath decreases the opposing attacker once")
	var run = Run.new()
	run.new_run(7037)
	run.start_battle()
	var b: Dictionary = run.state.battle
	b.board.fill(null)
	b.enemy.fill(null)
	b.board[0] = run.unit("zombie")
	b.enemy[0] = run.unit("flinx", false)
	run.apply_entry("enemy", 0)
	check(b.board[0].base_atk == 2 and b.board[0].atk == 1, "Attack baseline survives debuffs")
	b.board[1] = run.unit("crystal")
	run.apply_entry("board", 1)
	check(b.board[0].base_atk == 2 and b.board[0].atk == 2, "Resonance changes attack but preserves baseline")
	var path := "user://attack-baseline-isolated.json"
	check(run.save_to(path), "Baseline schema saves")
	var stored := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
	stored.battle.board[0].erase("base_atk")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(stored))
	file.close()
	var restored = Run.new()
	check(restored.load_from(path) and restored.state.battle.board[0].base_atk == 2, "Old fields migrate their unmodified definition baseline")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("ATTACK TARGET RULES: %d checks / %d failures" % [checks, failures])
	quit(1 if failures else 0)

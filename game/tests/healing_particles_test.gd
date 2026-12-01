extends SceneTree

const Run = preload("res://scripts/run.gd")
const HealingParticles = preload("res://scripts/healing_particles.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("exercise")

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(description)

func exercise() -> void:
	root.size = Vector2i(720, 1280)
	var run := Run.new()
	run.new_run(86120)
	var rng_before: int = run.rng.state
	var source := Rect2(Vector2(80, 300), Vector2(220, 260))
	var destination := Vector2(560, 100)
	var board := HealingParticles.new()
	root.add_child(board)
	board.start(source, destination, "board", 472)
	check(board.get_child_count() >= 3 and board.get_child_count() <= 6, "Healing shower creates three to six plus signs")
	var board_direction_ok := true
	for index in range(board.start_points.size()):
		board_direction_ok = board_direction_ok and source.has_point(board.start_points[index])
		board_direction_ok = board_direction_ok and board.path_control_points[index].y < (board.start_points[index].y + destination.y) * 0.5
	check(board_direction_ok, "Player healing starts within the card and bends upward")
	check(run.rng.state == rng_before, "Visual particle randomness never advances the Run RNG")

	var enemy := HealingParticles.new()
	root.add_child(enemy)
	enemy.start(source, Vector2(560, 1000), "enemy", 847)
	var enemy_direction_ok := true
	for index in range(enemy.start_points.size()):
		enemy_direction_ok = enemy_direction_ok and source.has_point(enemy.start_points[index])
		enemy_direction_ok = enemy_direction_ok and enemy.path_control_points[index].y > (enemy.start_points[index].y + enemy.destination.y) * 0.5
	check(enemy_direction_ok, "Enemy healing starts within the card and bends downward")

	var arrived := [false]
	board.arrived.connect(func(): arrived[0] = true)
	board.cancel()
	await process_frame
	await process_frame
	check(arrived[0] and not is_instance_valid(board), "Cancel removes the complete particle shower and releases its waiter")
	enemy.cancel()
	await process_frame
	await process_frame
	check(not is_instance_valid(enemy), "Cancel removes enemy healing FX too")
	print("HEALING PARTICLES: %d checks / %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

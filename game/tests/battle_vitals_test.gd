extends SceneTree

const BattleVitals = preload("res://scripts/battle_vitals.gd")
const Run = preload("res://scripts/run.gd")

var checks := 0
var failures := 0
var settled_count := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(720, 1280)
	var run := Run.new()
	run.new_run(503)
	assert(run.start_battle())
	var state_before: Dictionary = run.state.duplicate(true)
	var vitals := BattleVitals.new()
	vitals.position = Vector2(20, 280)
	vitals.custom_minimum_size = Vector2(680, 72)
	vitals.size = vitals.custom_minimum_size
	root.add_child(vitals)
	vitals.settled.connect(func() -> void: settled_count += 1)
	vitals.setup(null, run.state.hp, run.state.max_hp, run.state.battle.enemy_hp, run.state.battle.enemy_max_hp)
	await process_frame
	check(vitals.find_child("BoardValue", true, false).text == "我方生命 %d/%d" % [run.state.hp, run.state.max_hp],
		"Player life label starts with the exact value")
	check(vitals.find_child("EnemyValue", true, false).text == "敌方生命 %d/%d" % [run.state.battle.enemy_hp, run.state.battle.enemy_max_hp],
		"Enemy life label starts with the exact value")
	var enemy_anchor := vitals.anchor_for("enemy")
	var board_anchor := vitals.anchor_for("board")
	var control_rect := vitals.get_global_rect()
	check(control_rect.has_point(enemy_anchor) and control_rect.has_point(board_anchor),
		"Both health anchors stay inside the central vitals panel")
	check(enemy_anchor.y < board_anchor.y,
		"Enemy bar is above player bar for downward and upward flight cues")

	var player_before := float((vitals.find_child("BoardBar", true, false) as ProgressBar).value)
	var enemy_before := float((vitals.find_child("EnemyBar", true, false) as ProgressBar).value)
	var player_target := maxi(0, run.state.hp - 10)
	vitals.show_values(player_target, 0, true)
	await create_timer(0.055).timeout
	var player_mid := float((vitals.find_child("BoardBar", true, false) as ProgressBar).value)
	var enemy_mid := float((vitals.find_child("EnemyBar", true, false) as ProgressBar).value)
	check(player_mid < player_before and player_mid > float(player_target),
		"Player bar moves smoothly through an intermediate value")
	check(enemy_mid < enemy_before and enemy_mid > 0.0,
		"Enemy bar moves smoothly through an intermediate value")
	var player_label_mid := str(vitals.find_child("BoardValue", true, false).text)
	check(player_label_mid != "我方生命 %d/%d" % [run.state.hp, run.state.max_hp] and
		player_label_mid != "我方生命 %d/%d" % [player_target, run.state.max_hp],
		"Player number follows the in-flight bar")
	var shown_before_second_hit := player_mid
	var comparison_delta := 0.016
	var previous_target_step := absf(BattleVitals._chase_step(player_mid, float(player_target), comparison_delta) - player_mid)
	var retargeted_step := absf(BattleVitals._chase_step(player_mid, 0.0, comparison_delta) - player_mid)
	vitals.set_vital_owner("board", 0, true)
	var shown_immediately_after_retarget := float((vitals.find_child("BoardBar", true, false) as ProgressBar).value)
	check(is_equal_approx(shown_immediately_after_retarget, shown_before_second_hit),
		"Changing the target during motion does not jump the displayed value")
	await create_timer(0.055).timeout
	var shown_after_second_hit := float((vitals.find_child("BoardBar", true, false) as ProgressBar).value)
	check(shown_after_second_hit < shown_before_second_hit,
		"The bar continues moving toward the new target")
	check(retargeted_step > previous_target_step,
		"A larger gap to the new target naturally increases the chase speed")
	check(not vitals.is_settled(), "Vitals remain unsettled while values are still moving")
	await create_timer(1.6).timeout
	check(vitals.is_settled(), "Displayed values eventually settle on their targets")
	check(is_equal_approx((vitals.find_child("BoardBar", true, false) as ProgressBar).value, 0.0) and
		is_equal_approx((vitals.find_child("EnemyBar", true, false) as ProgressBar).value, 0.0),
		"Both bars finish at the exact targets")
	check(vitals.find_child("BoardValue", true, false).text == "我方生命 0/%d" % run.state.max_hp and
		vitals.find_child("EnemyValue", true, false).text == "敌方生命 0/%d" % run.state.battle.enemy_max_hp,
		"Both labels finish at the exact values")
	check(settled_count == 1, "A continuous multi-target update emits one settled signal")
	check(run.state == state_before, "Health display animation does not mutate Run state")
	print("BATTLE VITALS TESTS: %d checks, %d failures" % [checks, failures])
	vitals.queue_free()
	await process_frame
	quit(1 if failures else 0)

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)






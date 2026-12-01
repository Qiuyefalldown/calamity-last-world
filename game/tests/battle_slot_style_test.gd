extends SceneTree

const SAVE := "user://battle_slot_style_test_20261104.json"
var checks := 0
var failures := 0
var app: Control

func _initialize() -> void:
	call_deferred("exercise")

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func exercise() -> void:
	root.size = Vector2i(720, 1280)
	app = load("res://main.tscn").instantiate()
	app.save_path = SAVE
	root.add_child(app)
	await process_frame
	app.run.new_run(88041)
	app.run.start_battle(false, 5)
	var battle: Dictionary = app.run.state.battle
	battle.hand = ["blue_slime"]
	battle.hand_inherited = [false]
	battle.board.fill(null)
	battle.enemy.fill(null)
	app.page = "game"
	app.mode = "play"
	app.render()
	await process_frame
	var empty: Button = app.ally_slots[2]
	var empty_surface: Control = empty.get_node("SlotSurface")
	var empty_style: StyleBoxFlat = empty.get_theme_stylebox("normal", "Button")
	check(empty.text.is_empty() and empty.find_child("LaneNumber", false, false) is Label, "Empty slots use a small lane Label instead of the large empty text")
	check(empty_style.bg_color.a < 0.1 and empty_style.border_width_left == 0, "Empty normal slots keep a transparent surface and no full frame")
	check(empty_surface.mouse_filter == Control.MOUSE_FILTER_IGNORE and empty.mouse_filter == Control.MOUSE_FILTER_STOP, "Decoration ignores input while the full slot remains clickable")
	check(empty.size.x > 80 and empty.size.y >= 150, "Empty slot retains the established full touch target")
	var clone := empty.duplicate(0) as Button
	app.fx.add_child(clone)
	var clone_surface := clone.get_node_or_null("SlotSurface") as Control
	check(clone_surface != null and clone_surface.mouse_filter == Control.MOUSE_FILTER_IGNORE and clone_surface.get_child_count() >= 11, "Duplicated empty slots retain their passive corner and direction marks")
	clone.queue_free()

	var hand: Control = app.find_child("HandCards", true, false).get_child(0)
	await _touch_tap(hand.get_global_rect().get_center())
	check(app.selected == 0 and battle.energy == 2, "A real viewport tap still selects a hand card")
	var empty_point: Vector2 = app.ally_slots[2].get_global_rect().get_center()
	await _touch_tap(empty_point)
	check(battle.board[2] != null and battle.board[2].id == "blue_slime" and battle.energy == 1, "A real viewport tap on an empty full-size slot plays the selected unit")

	battle.boss = true
	battle.boss_id = "desert"
	app.run.state.battle = battle
	battle.boss_health_mode = 1
	battle.enemy[0] = app.run.unit("desert", false)
	battle.enemy[0].boss_entity = true
	battle.boss_entity_uid = battle.enemy[0].unit_uid
	battle.enemy[0].hp = 16
	battle.enemy[0].max_hp = 16
	battle.enemy_hp = 16
	battle.enemy_max_hp = 16
	battle.enemy[3] = app.run.unit("zombie", false)
	app.render()
	await process_frame
	var boss_entity_slot: Button = app.enemy_slots[0]
	var boss_entity_style: StyleBoxFlat = boss_entity_slot.get_theme_stylebox("normal", "Button")
	check(boss_entity_style.border_color.r > boss_entity_style.border_color.g and boss_entity_style.border_width_left >= 2,
		"The actual enemy Boss entity gets a visible red frame")

	var occupied_clone := app.ally_slots[2].duplicate(0) as Button
	app.fx.add_child(occupied_clone)
	var occupied_clone_surface := occupied_clone.get_node("SlotSurface") as Control
	var cloned_rim := occupied_clone_surface.get_node_or_null("OccupiedRim") as Panel
	check(cloned_rim != null and cloned_rim.get_theme_stylebox("panel").border_width_left == 1, "Duplicated occupied slots preserve the inner frame resource")
	occupied_clone.queue_free()

	app.mode = "capture"
	battle.enemy[3].hp = 1
	app.render()
	await process_frame
	var capture: Button = app.enemy_slots[3]
	var capture_style: StyleBoxFlat = capture.get_theme_stylebox("normal", "Button")
	check(capture_style.border_color.g > capture_style.border_color.r and capture_style.border_width_left >= 2, "A capture-eligible non-Boss enemy keeps the green frame beside the Boss")
	var boss_in_capture_mode: Button = app.enemy_slots[0]
	var boss_capture_style: StyleBoxFlat = boss_in_capture_mode.get_theme_stylebox("normal", "Button")
	check(boss_capture_style.border_color.r > boss_capture_style.border_color.g and boss_capture_style.border_width_left >= 2,
		"Boss entity remains red while another enemy is capture-eligible")
	await _right_click(boss_in_capture_mode.get_global_rect().get_center())
	var details := app.get_node_or_null("CardDetails") as PopupPanel
	check(details != null and details.visible, "Right-click on an enemy slot opens its card details")
	if details != null:
		details.hide()
		details.queue_free()
	app.mode = "play"
	app.render()
	await process_frame
	await _long_press(app.enemy_slots[3].get_global_rect().get_center())
	details = app.get_node_or_null("CardDetails") as PopupPanel
	check(details != null and details.visible, "Long-press on an enemy slot opens its card details")
	if details != null:
		details.hide()
		details.queue_free()

	print("BATTLE SLOT STYLE: %d checks, %d failures" % [checks, failures])
	app.queue_free()
	await process_frame
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		var path: String = SAVE + suffix
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(1 if failures > 0 else 0)

func _touch_tap(point: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = point
	root.push_input(down, true)
	await process_frame
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = point
	root.push_input(up, true)
	await process_frame
	await process_frame

func _right_click(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = point
	root.push_input(event, true)
	await process_frame

func _long_press(point: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = point
	root.push_input(down, true)
	await create_timer(0.5).timeout
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = point
	root.push_input(up, true)
	await process_frame

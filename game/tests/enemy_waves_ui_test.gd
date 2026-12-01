extends SceneTree

const AppScene = preload("res://main.tscn")
const SAVE := "user://enemy-waves-ui-save.json"
const PROFILE := "user://enemy-waves-ui-profile.json"

var app: Control
var checks := 0
var failures := 0
var output_dir := ""
var viewport: SubViewport

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("_run")

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("output="): output_dir = arg.trim_prefix("output=")
	if output_dir.is_empty():
		push_error("Pass output=<directory> for enemy wave UI review.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	viewport = SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	app = AppScene.instantiate()
	app.save_path = SAVE
	app.profile.path = PROFILE
	viewport.add_child(app)
	await _settle()
	for layout in [{"name":"standard","size":Vector2i(720,1280),"scale":1.0},{"name":"long125","size":Vector2i(720,1610),"scale":1.25}]:
		for mode in ["double", "blocked", "rest"]:
			await _fixture(4, layout, mode)
	await _fixture(5, {"name":"standard","size":Vector2i(720,1280),"scale":1.0}, "double")
	await _check_real_navigation()
	_finish()

func _fixture(lanes: int, layout: Dictionary, mode: String) -> void:
	viewport.size = layout.size
	await _settle()
	app.profile.data.settings.text_scale = float(layout.scale)
	app.profile.data.settings.reduced_motion = true
	app.build_theme()
	app.run.new_run(20261101 + lanes)
	_expect(app.run.start_battle(false, lanes), "valid Run.start_battle starts %d lane fixture" % lanes)
	app.page = "game"
	app.mode = "play"
	app.selected = -1
	var battle: Dictionary = app.run.state.battle
	if mode == "rest":
		battle.enemy_queue = app.run.enemy_reinforcements().map(func(_unit): return null)
	else:
		battle.enemy_queue = app.run.enemy_reinforcements().map(func(_unit): return null)
		var ids := ["zombie", "skeleton", "baby", "blue_slime"]
		var count := 2 if mode == "double" else mini(4, lanes)
		for lane in range(count):
			battle.enemy_queue[lane] = app.run.unit(ids[lane], false)
		if mode == "blocked": battle.enemy[1] = app.run.unit("zombie", false)
	var before_queue: Array = battle.enemy_queue.duplicate(true)
	var rng_before: int = app.run.rng.state
	app.render()
	await _settle()
	var tag := ("five-lane-" if lanes == 5 else str(layout.name) + "-") + mode
	var row := app.find_child("EnemyQueueRow", true, false) as HBoxContainer
	var title := app.find_child("EnemyQueueTitle", true, false) as Label
	_expect(row != null and row.get_child_count() == lanes, tag + " renders exactly one aligned preview per lane")
	_expect(title != null and title.text.contains("待上场 %d 张" % before_queue.filter(func(unit): return unit != null).size()) if mode != "rest" else title != null and title.text.contains("本次增援空档"), tag + " queue title reports count or empty gap")
	_expect(app.run.state.battle.enemy_queue == before_queue and app.run.rng.state == rng_before, tag + " rendering leaves queue and RNG unchanged")
	if row != null and row.get_child_count() == lanes:
		for lane in range(lanes):
			var queued: Variant = before_queue[lane]
			var active: bool = queued is Dictionary and not queued.is_empty()
			var expected := "待命" if active and battle.enemy[lane] != null else "下回合" if active else "暂无"
			var content := row.get_child(lane).get_child(0) as VBoxContainer
			var status := content.get_child(0) as Label
			var details := content.get_child(2) as Label
			_expect(status.text == expected, tag + " lane %d status matches queue and occupied board" % lane)
			_expect(row.get_child(lane).mouse_filter == Control.MOUSE_FILTER_IGNORE, tag + " lane %d preview ignores gestures" % lane)
			if active:
				_expect(details.text.contains(str(queued.name)) and details.text.contains("%d攻 · %d血" % [queued.atk, queued.hp]), tag + " lane %d text matches queued unit" % lane)
				_expect(details.get_global_rect().end.x <= app.body_scroll.get_global_rect().end.x + 1.0, tag + " lane %d text stays in viewport width" % lane)
	_expect(app.body_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, tag + " remains a single fixed page")
	_expect(app.root_box.get_global_rect().end.y <= app.body_scroll.get_global_rect().end.y + 2.0, tag + " primary page content fits viewport")
	var hand := app.find_child("HandScroll", true, false) as Control
	if hand != null: _expect(hand.get_global_rect().position.y >= app.body_scroll.get_global_rect().position.y and hand.get_global_rect().end.y <= app.body_scroll.get_global_rect().end.y + 2.0, tag + " hand remains onscreen")
	await _save(tag)

func _check_real_navigation() -> void:
	var battle: Dictionary = app.run.state.battle
	var queue_before: Array = battle.enemy_queue.duplicate(true)
	var rules := _button("规则")
	_expect(rules != null, "battle has existing Rules navigation button")
	if rules != null:
		await _tap(rules)
		_expect(app.page == "rules", "real GUI click navigates to existing rules page")
		_expect(app.run.state.battle.enemy_queue == queue_before, "navigation leaves reinforcement queue unchanged")
		var back := _button("返回")
		if back != null:
			await _tap(back)
			_expect(app.page == "game" and app.run.state.battle.enemy_queue == queue_before, "real GUI click returns to battle without queue change")
	_expect(app.run.state.battle.enemy_queue == queue_before, "input and render do not consume or alter previews")
	var turn_before := int(app.run.state.battle.turn)
	var end_turn := _button("结束回合")
	_expect(end_turn != null, "battle has its normal end-turn button")
	if end_turn != null:
		await _tap(end_turn)
		_expect(app.run.state.battle.turn > turn_before, "real GUI click completes a battle turn")
		_expect(app.run.state.battle.enemy_queue.size() == app.run.battle_lane_count(), "after the turn, reinforcement queue remains lane-aligned")

func _button(label: String) -> Button:
	for node in app.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == label: return button
	return null

func _tap(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = point
	viewport.push_input(down, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = point
	viewport.push_input(up, true)
	await _settle()

func _save(tag: String) -> void:
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	var err := viewport.get_texture().get_image().save_png(output_dir.path_join(tag + ".png"))
	_expect(err == OK, "saved %s screenshot" % tag)

func _settle() -> void:
	for _frame in range(6): await process_frame

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func _finish() -> void:
	print("ENEMY WAVES UI TEST: %d checks, %d failures" % [checks, failures])
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		for path in [SAVE + suffix, PROFILE + suffix]:
			var absolute := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(absolute): DirAccess.remove_absolute(absolute)
	quit(1 if failures else 0)

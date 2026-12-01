extends SceneTree

const AppScene = preload("res://main.tscn")
const SAVE_PATH := "user://stellar_altar_ui_test.json"
const PROFILE_PATH := "user://stellar_altar_profile_test.json"
var app: Control
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_remove_files()
	root.size = Vector2i(720, 1280)
	root.content_scale_size = root.size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	app = AppScene.instantiate()
	app.save_path = SAVE_PATH
	app.profile.path = PROFILE_PATH
	app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(app)
	await _settle()
	app.run.new_run(20261101)
	app.run.state.route_destination = "stellar_altar"
	app.page = "stellar_altar"
	app.message = ""
	app.render()
	await _settle()
	var starting_deck: Array = app.run.state.deck.duplicate()
	var first_card := _card_button(0)
	if not await _tap(first_card): return _finish()
	if not _expect(int(app.get_meta("stellar_altar_selected_index", -1)) == 0, "点选卡牌应进入确认步骤"):
		return _finish()
	if not await _tap(_button("重新选择")): return _finish()
	if not _expect(int(app.get_meta("stellar_altar_selected_index", -1)) == -1 and app.run.state.deck == starting_deck, "取消献祭应回到列表且保留牌组"):
		return _finish()
	var next_page := _button("下一页")
	if next_page == null: _expect(false, "应显示分页页脚"); return _finish()
	if not await _tap(next_page): return _finish()
	if not _expect(_label_starts("2 / "), "分页按钮应切换到后续页面"):
		return _finish()
	var page_card := _card_button(0)
	if not await _tap(page_card): return _finish()
	if not _expect(int(app.get_meta("stellar_altar_selected_index", -1)) >= 0, "分页后的实体卡可以选择"):
		return _finish()
	if not await _tap(_button("重新选择")): return _finish()
	# Confirm a card through the rendered confirmation page using real GUI input.
	if not await _tap(_card_button(0)): return _finish()
	var deck_count: int = app.run.state.deck.size()
	if not await _tap(_button("确认献祭")): return _finish()
	if not _expect(app.run.state.stellar_altar_used and app.run.state.deck.size() == deck_count - 1, "确认按钮应调用一次权威献祭命令"):
		return _finish()
	if not _expect(app.run.state.stats.discarded.values().reduce(func(total, value): return total + int(value), 0) == 1, "确认献祭只记录一次弃牌统计"):
		return _finish()
	if not await _tap(_button("返回地图")): return _finish()
	_expect(app.page == "map" and app.run.state.route_destination == "map", "返回地图应清除祭坛驻留并保留已用状态")
	_finish()

func _tap(control: Control) -> bool:
	if control == null or not is_instance_valid(control):
		_expect(false, "目标控件应存在")
		return false
	var point := control.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = point
	root.push_input(down, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = point
	root.push_input(up, true)
	await _settle()
	return true

func _card_button(index: int) -> Button:
	var grid := app.find_child("PagedCardItems", true, false) as GridContainer
	if grid == null or index < 0 or index >= grid.get_child_count(): return null
	return grid.get_child(index) as Button

func _button(text_value: String) -> Button:
	for node in app.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == text_value: return button
	return null

func _label_text(value: String) -> bool:
	for node in app.find_children("*", "Label", true, false):
		if (node as Label).text == value: return true
	return false

func _label_starts(value: String) -> bool:
	for node in app.find_children("*", "Label", true, false):
		if (node as Label).text.begins_with(value): return true
	return false

func _expect(value: bool, description: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		push_error(description)
	return value

func _settle() -> void:
	await process_frame
	await process_frame
	await process_frame

func _finish() -> void:
	print("STELLAR ALTAR UI TEST: %d checks, %d failures" % [checks, failures])
	_remove_files()
	quit(1 if failures else 0)

func _remove_files() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp", SAVE_PATH + ".profile", SAVE_PATH + ".profile.tmp", PROFILE_PATH, PROFILE_PATH + ".tmp"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

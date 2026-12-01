extends SceneTree

const AppScene = preload("res://main.tscn")
const Catalog = preload("res://scripts/catalog.gd")
const StarterScreen = preload("res://scripts/screens/starter_screen.gd")
const QA_SAVE := "user://starter_selection_ui_test.json"
var app: Control
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_remove_qa_files()
	root.size = Vector2i(720, 1280)
	root.content_scale_size = Vector2i(720, 1280)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.gui_embed_subwindows = true
	app = AppScene.instantiate()
	if not app.has_method("new_game"):
		push_error("STARTER SELECTION UI FAIL: app did not load")
		quit(1)
		return
	app.save_path = QA_SAVE
	app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(app)
	await _settle()
	if not _check(bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", false)), "触屏路径应使用项目正式开启的触摸鼠标模拟设置"):
		return
	assert(app.run.new_run(20261029, "classic"))
	app.run.state.phase = "ending"
	app.run.state.ending = "旅人离席"
	app.run.state.hp = maxi(1, int(app.run.state.hp))
	app.has_save = true
	var original_run = app.run
	var original_deck: Array = app.run.state.deck.duplicate()
	var archived_count: int = app.profile.data.runs.size()
	var popup_layouts := [
		{"size": Vector2i(720, 1280), "scale": 1.0, "top": 16, "bottom": 16},
		{"size": Vector2i(720, 1610), "scale": 1.0, "top": 64, "bottom": 32},
		{"size": Vector2i(720, 1280), "scale": 1.25, "top": 80, "bottom": 48}
	]
	for layout in popup_layouts:
		if not await _check_popup_geometry(layout):
			return
	root.size = Vector2i(720, 1280)
	root.content_scale_size = root.size
	app.profile.data.settings.text_scale = 1.0
	app.build_theme()
	app.page = "menu"
	app.render()
	await _layout_app()

	app.new_game()
	await _layout_app()
	if not _check(app.page == "starter", "新远征应先展示起始牌包选择页"):
		return
	var first_cover := app.find_child("StarterCover_classic", true, false) as Button
	await _tap(first_cover)
	await _settle()
	if not _check(app.get_node_or_null("StarterPackDetailPopup") != null and app.page == "starter", "第一次点经典封面应只打开介绍，不创建新局"):
		return
	if not _check(app.run == original_run and app.run.state.deck == original_deck and app.profile.data.runs.size() == archived_count, "介绍弹窗打开时旧远征不得改变或归档"):
		return
	var first_cancel := app.find_child("StarterPackCancel", true, false) as Button
	await _tap(first_cancel)
	await _settle()
	if not _check(app.get_node_or_null("StarterPackDetailPopup") == null and app.run == original_run, "取消介绍弹窗应回到选择页并保留旧远征"):
		return
	if not await _open_and_confirm("classic"):
		return
	await _layout_app()
	if not _check(app.page == "inherit", "确认经典封面后应进入旧卡继承选择"):
		return
	if not _check(app.run == original_run and app.profile.data.runs.size() == archived_count, "继承选择完成前不得替换或归档旧远征"):
		return
	if not _check(not app.choose_starter("unknown") and app.run == original_run and app.page == "inherit", "未知起始牌组ID不得改变选择流程或旧局"):
		return
	if not app.start_new_run("mystery", "unknown"):
		if not _check(app.run == original_run and app.profile.data.runs.size() == archived_count, "未知牌组必须原子拒绝"):
			return
	else:
		_check(false, "未知牌组必须被拒绝")
		return
	await _tap(_button("不继承 · 开始"))
	await _settle()
	if not _check(app.run.state.get("starter_id", "") == "classic" and app.run.state.deck == Catalog.starter("classic"), "真实GUI确认经典牌包并跳过继承后应使用经典12张牌组"):
		return
	var classic_run = app.run
	var records_after_classic: int = app.profile.data.runs.size()

	app.has_save = false
	app.new_game()
	if not _check(not app.pending_inheritance_source.is_empty() and not app.pending_inheritance.is_empty(), "没有运行存档时只从 Profile 最近一场合格结局读取继承卡"):
		return
	app.page = "menu"
	app.render()
	app.has_save = true
	app.new_game()
	await _layout_app()
	if not _check(app.pending_inheritance_source.is_empty() and app.pending_inheritance.is_empty(), "新远征确认后产生的进行中存档不得回退到 Profile 中更早的继承记录"):
		return
	await _tap(app.find_child("StarterCover_classic", true, false) as Control)
	await _settle()
	await _tap(app.find_child("StarterPackCancel", true, false) as Control)
	await _settle()
	await _tap(app.find_child("StarterCover_slime", true, false) as Control)
	await _settle()
	if not _check(app.get_node_or_null("StarterPackDetailPopup") != null and app.run == classic_run, "取消经典介绍后可以切到史莱姆牌包，旧局仍保留"):
		return
	await _tap(_button("返回牌包"))
	await _settle()
	await _tap(_button("返回菜单"))
	await _settle()
	if not _check(app.page == "menu" and app.run == classic_run and app.profile.data.runs.size() == records_after_classic, "从起始牌包页返回菜单不得替换或归档旧远征"):
		return

	classic_run.state.phase = "ending"
	classic_run.state.ending = "旅人离席"
	classic_run.state.hp = maxi(1, int(classic_run.state.hp))
	app.new_game()
	await _layout_app()
	await _touch_tap(app.find_child("StarterCover_slime", true, false) as Control)
	await _settle()
	if not _check(app.get_node_or_null("StarterPackDetailPopup") != null and app.page == "starter", "真实触屏第一次点史莱姆封面应只打开介绍"):
		return
	await _touch_tap(app.find_child("StarterDetailCover_slime", true, false) as Control)
	await _settle()
	if not _check(app.get_node_or_null("StarterPackDetailPopup") == null, "真实触屏第二次点史莱姆封面应确认牌组"):
		return
	await _layout_app()
	if not _check(app.page == "inherit" and app.run == classic_run, "确认史莱姆封面后应先展示继承选项"):
		return
	var inherited_id := str(app.pending_inheritance[0].get("id", ""))
	var inherited_button := _button("携带这张")
	if not _check(not inherited_id.is_empty() and inherited_button != null, "继承页应提供可选择的旧卡"):
		return
	await _tap(inherited_button)
	await _settle()
	var expected_deck: Array = Catalog.starter("slime")
	expected_deck.append(inherited_id)
	if not _check(app.run.state.get("starter_id", "") == "slime" and app.run.state.deck == expected_deck, "真实GUI继承确认后应保留史莱姆起始牌组并加入所选旧卡"):
		return
	if not _check(app.run.state.inheritance.get("id", "") == inherited_id, "继承实例身份应与选择的旧卡一致"):
		return
	print("STARTER SELECTION UI PASS: cover confirmation, both decks, cancel, menu return, inheritance, and unknown-id rejection.")
	app.queue_free()
	await process_frame
	_remove_qa_files()
	quit(0)

func _open_and_confirm(starter_id: String) -> bool:
	await _tap(app.find_child("StarterCover_" + starter_id, true, false) as Control)
	await _settle()
	if not _check(app.get_node_or_null("StarterPackDetailPopup") != null and app.page == "starter", "封面第一次点击只应打开介绍：" + starter_id):
		return false
	await _tap(app.find_child("StarterDetailCover_" + starter_id, true, false) as Control)
	await _settle()
	return _check(app.get_node_or_null("StarterPackDetailPopup") == null, "弹窗封面第二次点击应确认牌组：" + starter_id)

func _button(label: String) -> Button:
	for node in app.find_children("*", "Button", true, false):
		var button := node as Button
		if button != null and button.text == label:
			return button
	return null

func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	failures += 1
	push_error("STARTER SELECTION UI FAIL: " + message)
	_remove_qa_files()
	quit(1)
	return false

func _settle() -> void:
	for _frame in range(5):
		await process_frame

func _layout_app(top: int = 16, bottom: int = 16) -> void:
	await _settle()
	var width := float(root.size.x)
	var height := float(root.size.y)
	var margin := app.body_scroll.get_parent() as MarginContainer
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_bottom", bottom)
	app.body_scroll.position = Vector2(16, top)
	app.body_scroll.size = Vector2(width - 32, height - top - bottom)
	app.root_box.position = Vector2.ZERO
	app.root_box.size = app.body_scroll.size
	await _settle()

func _check_popup_geometry(layout: Dictionary) -> bool:
	root.size = layout.size
	root.content_scale_size = layout.size
	app.profile.data.settings.text_scale = float(layout.scale)
	app.build_theme()
	app.page = "starter"
	app.render()
	await _layout_app(int(layout.top), int(layout.bottom))
	StarterScreen._show_detail(app, "slime")
	await _settle()
	var popup := app.get_node_or_null("StarterPackDetailPopup") as Control
	if not _check(popup != null, "各版式都应能显示史莱姆牌包简介窗口"):
		return false
	var viewport_rect := Rect2(Vector2.ZERO, Vector2(layout.size))
	var popup_rect := popup.get_global_rect()
	var panel := popup.find_child("StarterPackDetailPanel", true, false) as PanelContainer
	if not _check(panel != null and panel.size.x <= 540 and panel.size.y <= 900 and viewport_rect.encloses(popup_rect) and viewport_rect.encloses(panel.get_global_rect()), "简介窗口必须固定在合理尺寸并完整落在视口内：" + str(layout)):
		return false
	var description := popup.find_child("StarterPackDescription", true, false) as Label
	var description_scroll := popup.find_child("StarterDescriptionScroll", true, false) as ScrollContainer
	var cancel := popup.find_child("StarterPackCancel", true, false) as Button
	if not _check(description != null and description_scroll != null and cancel != null, "简介、滚动区和返回按钮都必须存在"):
		return false
	var panel_rect := panel.get_global_rect()
	for control in [description, description_scroll, cancel]:
		if not _check(panel_rect.encloses(control.get_global_rect()), "简介和返回控件必须完整落在弹窗窗口内：" + control.name + " " + str(layout)):
			return false
	if not _check(cancel.get_global_rect().end.y <= panel_rect.end.y, "返回牌包按钮在三种版式下都必须可见"):
		return false
	popup.queue_free()
	await _settle()
	return true

func _tap(control: Control) -> void:
	if control == null:
		_check(false, "预期的可点击界面元素不存在")
		return
	var point := control.get_global_rect().get_center()
	var control_window := control.get_window()
	if control_window != root:
		point += Vector2(control_window.position)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = point
	down.global_position = point
	root.push_input(down, true)
	await process_frame
	var up := down.duplicate() as InputEventMouseButton
	up.pressed = false
	root.push_input(up, true)
	await _settle()

func _touch_tap(control: Control) -> void:
	if control == null:
		_check(false, "预期的触屏界面元素不存在")
		return
	var point := control.get_global_rect().get_center()
	var control_window := control.get_window()
	if control_window != root:
		point += Vector2(control_window.position)
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = point
	root.push_input(down, true)
	await process_frame
	var up := down.duplicate() as InputEventScreenTouch
	up.pressed = false
	root.push_input(up, true)
	await _settle()

func _remove_qa_files() -> void:
	for path in [QA_SAVE, QA_SAVE + ".profile"]:
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			if error != OK:
				push_error("Could not remove isolated starter test file: %s" % path)

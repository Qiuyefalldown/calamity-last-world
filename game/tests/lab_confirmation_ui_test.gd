extends SceneTree

const AppScene = preload("res://main.tscn")
const LabScreen = preload("res://scripts/screens/lab_screen.gd")
const QA_SAVE := "user://lab_confirmation_ui_test.json"
var app: Control

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_remove_qa_files()
	root.gui_embed_subwindows = true
	root.size = Vector2i(720, 1280)
	root.content_scale_size = root.size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	app = AppScene.instantiate()
	app.save_path = QA_SAVE
	app.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(app)
	await _settle()
	app.run.new_run(20261030)
	_prepare_final_protocol()
	app.run.state.experiment = 0
	LabScreen.confirm_experiment(app)
	if not _expect(app.run.state.experiment == 1 and _dialog() == null, "前两级应直接沿用既有升级流程"):
		return
	LabScreen.confirm_experiment(app)
	if not _expect(app.run.state.experiment == 2 and _dialog() == null, "第二级应直接沿用既有升级流程"):
		return
	var cases := [
		{"size": Vector2i(720, 1280), "scale": 1.0},
		{"size": Vector2i(720, 1610), "scale": 1.0},
		{"size": Vector2i(360, 640), "scale": 1.0},
		{"size": Vector2i(720, 1280), "scale": 1.25}
	]
	for layout in cases:
		if not await _check_dialog_layout(layout):
			return
	# Cancellation must leave the authoritative run state untouched.
	var before := _snapshot()
	var dialog := await _open_dialog()
	if dialog == null:
		return
	dialog.get_cancel_button().pressed.emit()
	await _settle()
	if not _expect(_dialog() == null and _snapshot() == before, "取消协议应关闭并清理弹窗，且不改变远征状态"):
		return
	# A confirmed dialog calls the authoritative Run command once.
	dialog = await _open_dialog()
	if dialog == null:
		return
	var ore_before: int = app.run.state.ore
	var scrap_before: int = app.run.state.materials.scrap
	dialog.get_ok_button().pressed.emit()
	await _settle()
	if not _expect(app.run.state.experiment == 3, "确认后三级协议应恰好接入一次"):
		return
	if not _expect(app.run.state.ore < ore_before and app.run.state.materials.scrap == scrap_before - 1, "确认应通过 Run 权威规则扣除费用与零件"):
		return
	if not _expect(_dialog() == null, "确认后弹窗应关闭并清理"):
		return
	print("LAB CONFIRMATION UI PASS: responsive wrapped dialog, cancellation, and authoritative tier upgrades.")
	app.queue_free()
	await process_frame
	_remove_qa_files()
	quit(0)

func _check_dialog_layout(layout: Dictionary) -> bool:
	var size: Vector2i = layout.size
	root.size = size
	root.content_scale_size = size
	app.profile.data.settings.text_scale = float(layout.scale)
	app.build_theme()
	await _settle()
	var dialog := await _open_dialog()
	if dialog == null:
		return false
	await _settle()
	var viewport := Rect2(Vector2.ZERO, Vector2(size))
	var dialog_rect := Rect2(dialog.position, dialog.size)
	var label := dialog.get_label()
	var ok_rect := dialog.get_ok_button().get_global_rect()
	var cancel_rect := dialog.get_cancel_button().get_global_rect()
	if not _expect(viewport.encloses(dialog_rect), "%s / 字号 %s 确认弹窗必须完整落在当前视口内：%s" % [size, layout.scale, dialog_rect]):
		return false
	if not _expect(viewport.encloses(ok_rect) and viewport.encloses(cancel_rect), "%s / 字号 %s 两个按钮必须完整可见" % [size, layout.scale]):
		return false
	if not _expect(dialog.dialog_autowrap and label.autowrap_mode != TextServer.AUTOWRAP_OFF, "%s / 字号 %s 协议说明必须启用自动换行" % [size, layout.scale]):
		return false
	if not _expect(label.get_line_count() > 1, "%s / 字号 %s 协议说明应实际换行" % [size, layout.scale]):
		return false
	dialog.get_cancel_button().pressed.emit()
	await _settle()
	return _expect(_dialog() == null, "关闭布局用弹窗后节点应清理")

func _open_dialog() -> ConfirmationDialog:
	LabScreen.confirm_experiment(app)
	await process_frame
	var dialog := _dialog()
	if not _expect(dialog != null, "三级协议应显示确认弹窗"):
		return null
	return dialog

func _dialog() -> ConfirmationDialog:
	return app.get_node_or_null("FinalProtocolConfirmation") as ConfirmationDialog

func _prepare_final_protocol() -> void:
	var state: Dictionary = app.run.state
	state.phase = "camp"
	state.stage = 3
	state.route_destination = "lab"
	state.flags.lab_discovered = true
	state.experiment = 2
	state.ore = 100
	state.materials.scrap = 3

func _snapshot() -> Dictionary:
	return {"experiment": app.run.state.experiment, "ore": app.run.state.ore, "scrap": app.run.state.materials.scrap, "phase": app.run.state.phase, "ending": app.run.state.ending}

func _expect(value: bool, description: String) -> bool:
	if value:
		return true
	push_error("LAB CONFIRMATION UI FAIL: " + description)
	_remove_qa_files()
	quit(1)
	return false

func _settle() -> void:
	for _i in range(3):
		await process_frame

func _remove_qa_files() -> void:
	for path in [QA_SAVE, QA_SAVE + ".profile"]:
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			if error != OK:
				push_error("Could not remove isolated test file: %s" % path)

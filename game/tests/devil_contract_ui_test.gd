extends SceneTree
const AppScene = preload("res://main.tscn")
const RunReload = preload("res://scripts/run.gd")
const SAVE := "user://devil-contract-ui-save.json"
const PROFILE := "user://devil-contract-ui-profile.json"
var app: Control
var checks := 0
var failures := 0
func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("_run")
func _run() -> void:
	root.size = Vector2i(720, 1280)
	root.content_scale_size = root.size
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	app = AppScene.instantiate()
	app.save_path = SAVE
	app.profile.path = PROFILE
	root.add_child(app)
	await _settle()
	var event_id := _start_at_real_event()
	_expect(event_id != "", "Fixture enters a generated devil contract node")
	app.page = "devil_contract"
	app.render()
	await _settle()
	var ore: int = app.run.state.ore
	if not await _tap(_button("选择「空缺的席位」")): return _finish()
	_expect(_button("烙下契印") != null, "选择进入二次确认页面")
	if not await _tap(_button("取消，返回选择")): return _finish()
	_expect(app.run.state.ore == ore and str(app.run.state.devil_contract_id) == "", "取消不扣资源也不签约")
	if not await _tap(_button("选择「禁猎之誓」")): return _finish()
	if not await _tap(_button("离开，不签约")): return _finish()
	_expect(app.page == "map" and app.run.state.ore == ore, "离开不签约返回地图")
	app.run.state.route_destination = "devil_contract"
	app.page = "devil_contract"
	app.render()
	await _settle()
	if not await _tap(_button("选择「血税」")): return _finish()
	if not await _tap(_button("烙下契印")): return _finish()
	_expect(app.run.state.devil_contract_id == "blood_tithe" and app.run.state.ore == ore + 12, "确认调用权威签约并结算一次矿石")
	var persisted := RunReload.new()
	var loaded_ok: bool = persisted.load_from(SAVE)
	_expect(loaded_ok, "UI-confirmed contract survives a save/load")
	if loaded_ok: _expect(persisted.state.devil_contract_id == "blood_tithe" and persisted.state.ore == ore + 12, "Reload preserves contract and single ore payment")
	_finish()

func _start_at_real_event() -> String:
	for seed in range(500, 1500):
		app.run.new_run(seed)
		for node in app.run.available_route_nodes():
			if str(node.type) == "devil_contract":
				var id := str(node.id)
				if app.run.choose_route_node(id): return id
	return ""
func _button(label: String) -> Button:
	for node in app.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text == label: return button
	return null
func _tap(control: Control) -> bool:
	if control == null:
		_expect(false, "目标按钮存在")
		return false
	var point := control.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = point
	root.push_input(down, true)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.position = point
	root.push_input(up, true)
	await _settle()
	return true
func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
func _settle() -> void:
	for _i in range(3): await process_frame
func _finish() -> void:
	print("DEVIL CONTRACT UI TEST: %d checks, %d failures" % [checks, failures])
	for path in [SAVE, SAVE + ".tmp", PROFILE, PROFILE + ".tmp"]:
		var absolute := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(absolute): DirAccess.remove_absolute(absolute)
	quit(1 if failures else 0)

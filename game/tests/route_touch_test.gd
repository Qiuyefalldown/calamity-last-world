extends SceneTree

const QA_SAVE := "user://qa_route_touch_run.json"
const RouteMap = preload("res://scripts/route_map.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)

func _find_map(node: Node) -> Control:
	if node is Control and node.get_script() == RouteMap: return node
	for child in node.get_children():
		var found := _find_map(child)
		if found != null: return found
	return null

func _touch_node(map: Control, id: String, pressed: bool, finger: int = 0, cancelled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = map.global_position + map.node_center_local(id)
	event.pressed = pressed
	event.canceled = cancelled
	root.push_input(event, true)

func _tap_node(map: Control, id: String) -> void:
	_touch_node(map, id, true)
	_touch_node(map, id, false)

func _leave_route_event(app) -> void:
	if app.page in ["forge", "lab"]:
		var return_button=_find_button(app,"返回地图")
		if return_button!=null:return_button.pressed.emit()
	elif app.page=="monument":
		var continue_button=_find_button(app,"继续前行")
		if continue_button!=null:continue_button.pressed.emit()
	for _frame in range(2):await process_frame

func _find_button(node: Node,text: String) -> Button:
	if node is Button and node.text==text:return node
	for child in node.get_children():
		var found=_find_button(child,text)
		if found!=null:return found
	return null

func _find_non_hunt(available: Array) -> Dictionary:
	for node in available:
		if str(node.type) != "hunt": return node
	return {}

func _run() -> void:
	_remove(QA_SAVE)
	_remove(QA_SAVE + ".tmp")
	_remove(QA_SAVE + ".profile")
	var app = load("res://main.tscn").instantiate()
	app.save_path = QA_SAVE
	root.add_child(app)
	await process_frame
	var chosen: Dictionary = {}
	var previous: Dictionary = {}
	for seed_value in range(20261028, 20261128):
		app.run.new_run(seed_value)
		var graph: Dictionary = app.run.route_graph()
		var first: Dictionary = graph.layers[0][0]
		app.run.state.route_history = [{"stage":0,"step":0,"choice":first.type,"node_id":first.id}]
		app.run.state.route_step = 1
		var available: Array = app.run.available_route_nodes()
		chosen = _find_non_hunt(available)
		if not chosen.is_empty():
			previous = first
			break
	_check(not chosen.is_empty(), "Seed selection finds a reachable non-combat route for interaction coverage")
	app.page = "map"
	app.render()
	await process_frame
	await process_frame
	var map := _find_map(app)
	_check(map != null and map.size.y >= 500, "Five-layer route map occupies a touchable page area")
	if map != null and not chosen.is_empty():
		var target_id := str(chosen.id)
		var visited_id := str(previous.id)
		var future_id := str(app.run.route_graph().layers[2][0].id)
		var history_before: Array = app.run.state.route_history.duplicate(true)
		# A release without a prior press must not select a reachable node.
		_touch_node(map, target_id, false)
		await process_frame
		_check(app.run.state.route_step == 1 and app.run.state.route_history == history_before, "Release without a matching node press is ignored")
		_touch_node(map, target_id, true)
		_touch_node(map, target_id, false, 0, true)
		await process_frame
		_check(app.run.state.route_step == 1 and app.run.state.route_history == history_before, "A canceled viewport touch cannot activate a route")
		# A press alone must not take the route.
		_touch_node(map, target_id, true)
		await process_frame
		_check(app.run.state.route_step == 1 and app.run.state.route_history == history_before, "Touch-down does not select a route node")
		# Future and already visited nodes are drawn, but cannot be entered.
		_tap_node(map, future_id)
		_tap_node(map, visited_id)
		await process_frame
		_check(app.run.state.route_step == 1 and app.run.state.route_history == history_before, "Future and visited route nodes do not change the run")
		# A press on one node and release on another cannot activate either.
		_touch_node(map, target_id, true)
		_touch_node(map, future_id, false)
		await process_frame
		_check(app.run.state.route_step == 1 and app.run.state.route_history == history_before, "A drag release on a different node is ignored")
		# A second finger cancels the first touch.
		_touch_node(map, target_id, true, 0)
		_touch_node(map, target_id, true, 1)
		_touch_node(map, target_id, false, 0)
		_touch_node(map, target_id, true, 2)
		_touch_node(map, target_id, false, 1)
		_touch_node(map, target_id, false, 2)
		await process_frame
		_check(app.run.state.route_step == 1 and app.run.state.route_history == history_before, "A second finger cancels the in-progress route touch")
		# The available node activates only on its matching release.
		_touch_node(map, target_id, true)
		await process_frame
		_check(app.run.state.route_step == 1, "Current route remains unchanged while pressed")
		_touch_node(map, target_id, false)
		await process_frame
		await process_frame
		_check(app.run.state.route_step == 2, "Touch release on a reachable node advances one route layer")
		_check(app.run.state.route_history.size() == 2 and app.run.state.route_history[1].node_id == target_id, "The selected node ID is stored in route history")
		if app.page in ["forge", "lab", "monument"]:
			_check(app.facility_return_page=="map","Route-side facility records the map as its return page")
			_leave_route_event(app)
			_check(app.page=="map" and app.run.route_destination()=="map","Leaving the route-side facility returns to the live map context")
		# Emulated mouse events after a touch must not activate a second route.
		map = _find_map(app)
		_check(map!=null,"Exiting the selected route facility returns to a live map")
		if map!=null:
			var next_nodes: Array = app.run.available_route_nodes()
			var next_id := str(next_nodes[0].id) if not next_nodes.is_empty() else ""
			if next_id != "":
				_touch_node(map, next_id, false)
				var emulated_mouse := InputEventMouseButton.new()
				emulated_mouse.device = InputEvent.DEVICE_ID_EMULATION
				emulated_mouse.button_index = MOUSE_BUTTON_LEFT
				emulated_mouse.position = map.global_position + map.node_center_local(next_id)
				emulated_mouse.pressed = true
				root.push_input(emulated_mouse, true)
				emulated_mouse = emulated_mouse.duplicate()
				emulated_mouse.pressed = false
				root.push_input(emulated_mouse, true)
				await process_frame
				_check(app.run.state.route_step == 2, "Duplicate touch and emulated mouse events do not activate another route")
		var restored = load("res://scripts/run.gd").new()
		_check(restored.load_from(QA_SAVE), "Touch-selected route is saved in the isolated run")
		if not restored.state.is_empty():
			_check(restored.state.route_history == app.run.state.route_history, "Reload preserves the touch-selected route history")

	print("ROUTE TOUCH TESTS: %d failures" % failures)
	_remove(QA_SAVE)
	_remove(QA_SAVE + ".tmp")
	_remove(QA_SAVE + ".profile")
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)

func _remove(path: String) -> void:
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

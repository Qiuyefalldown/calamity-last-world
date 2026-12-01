extends SceneTree

const QA_SAVE := "user://qa_ui_routes_run.json"
const Catalog = preload("res://scripts/catalog.gd")
const RouteMap = preload("res://scripts/route_map.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)

func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text:
		return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null

func _find_options(node: Node, found: Array) -> void:
	if node is OptionButton:
		found.append(node)
	for child in node.get_children():
		_find_options(child, found)

func _find_map(node: Node) -> Control:
	if node is Control and node.get_script() == RouteMap: return node
	for child in node.get_children():
		var found := _find_map(child)
		if found != null: return found
	return null

func _tap_route_node(map: Control, id: String) -> void:
	for pressed in [true,false]:
		var event := InputEventScreenTouch.new()
		event.position = map.global_position + map.node_center_local(id)
		event.pressed = pressed
		root.push_input(event, true)

func _find_starting_node(app, facility: String) -> Dictionary:
	for seed_value in range(20261200,20261300):
		app.run.new_run(seed_value)
		for node in app.run.available_route_nodes():
			if str(node.type)==facility:return node
	return {}

func _check_fixed_page(app, label: String) -> void:
	_check(app.body_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "%s disables vertical scrolling" % label)
	_check(app.root_box.get_combined_minimum_size().y <= app.body_scroll.size.y + 2.0, "%s content fits its viewport" % label)

func _run() -> void:
	_remove(QA_SAVE)
	_remove(QA_SAVE + ".tmp")
	_remove(QA_SAVE + ".profile")
	var app = load("res://main.tscn").instantiate()
	app.save_path = QA_SAVE
	root.add_child(app)
	await process_frame
	app.run.new_run(20261028)
	app.page = "game"
	app.render()
	await process_frame
	await process_frame
	_check_fixed_page(app, "Camp")

	# Populate all monument slots to verify the compact four-column layout.
	app.run.state.defeated = Catalog.BOSSES.map(func(boss): return boss.id)
	app.run.state.ore = 30
	app.render()
	await process_frame
	_check_fixed_page(app, "Camp with a full Boss monument")

	var map_button := _find_button(app, "远征地图 · 0 / 5")
	_check(map_button != null, "Camp exposes the route map entry")
	if map_button != null:
		map_button.pressed.emit()
		await process_frame
		await process_frame
		_check(app.page == "map", "Camp route entry navigates to map")
		_check_fixed_page(app, "Route map")
		var route_map := _find_map(app)
		_check(route_map != null and route_map.size.y >= 500, "Route map fills the main page area")
		_check(app.run.route_graph().layers.size() == 5, "New expeditions display the five-layer route graph")
		_check(app.run.available_route_nodes().size() >= 2, "The first route layer presents reachable choices")
		var map_return := _find_button(app, "返回营地")
		if map_return != null:
			map_return.pressed.emit()
			await process_frame
		_check(app.page == "game", "Map return goes back to camp")

	# Open each route-side facility through a real viewport touch. Their return
	# action and Android Back both return to the map and clear the pending route.
	for facility in ["forge", "lab", "monument"]:
		var candidate: Dictionary = _find_starting_node(app,facility)
		_check(not candidate.is_empty(), "%s appears on a reachable starting route" % facility)
		if candidate.is_empty(): continue
		app.page = "map"
		app.message = ""
		app.render()
		await process_frame
		await process_frame
		var facility_map := _find_map(app)
		_check(facility_map != null, "%s route map is rendered" % facility)
		if facility_map == null: continue
		_tap_route_node(facility_map, str(candidate.id))
		await process_frame
		await process_frame
		var expected_page=facility
		_check(app.page == expected_page, "Touching the %s route opens the facility" % facility)
		_check(app.facility_return_page == "map", "%s route records map as its return page" % facility)
		if facility == "forge":
			app._notification(app.NOTIFICATION_WM_GO_BACK_REQUEST)
			await process_frame
			_check(app.page == "map", "Android Back from route forge returns to map")
		elif facility=="lab":
			var return_map := _find_button(app, "返回地图")
			_check(return_map != null, "Route lab exposes a map return action")
			if return_map != null:
				return_map.pressed.emit()
				await process_frame
			_check(app.page == "map", "Route lab button returns to map")
		else:
			var continue_map := _find_button(app,"继续前行")
			_check(continue_map!=null,"Route monument exposes a continue action")
			if continue_map!=null:
				continue_map.pressed.emit()
				await process_frame
			_check(app.page=="map","Route monument continues back to the map")
		if facility!="monument":_check(app.facility_return_page == "game", "Facility return target resets after returning")
		_check(app.run.route_destination() == "map", "Facility return clears the pending route destination")
	app.page = "game"
	app.render()
	await process_frame
	await process_frame

	_check(_find_button(app,"工作台")==null,"Camp has no permanent workbench entry")
	_check(_find_button(app,"实验终端")==null,"Camp has no permanent experiment terminal entry")
	for pair in [["起身调查", "room"]]:
		var entry := _find_button(app, pair[0])
		_check(entry != null, "Camp exposes the %s page" % pair[0])
		if entry != null:
			entry.pressed.emit()
			await process_frame
			await process_frame
			_check(app.page == pair[1], "%s opens its page" % pair[0])
			_check_fixed_page(app, pair[1])
			app._notification(app.NOTIFICATION_WM_GO_BACK_REQUEST)
			await process_frame
			_check(app.page == "game", "Android Back from %s returns to camp" % pair[1])

	# Use the equipment tab and perform a real workbench action at its content end.
	var forge_candidate=_find_starting_node(app,"forge")
	_check(not forge_candidate.is_empty(),"A reachable forge node is available for equipment context")
	if not forge_candidate.is_empty():
		_check(app.run.choose_route_node(str(forge_candidate.id)),"Selecting the forge establishes workbench context")
	app.run.state.ore = 30
	app.run.state.materials.wood = 3
	app.run.state.materials.crystal = 2
	app.run.state.materials.scrap = 2
	app.page = "forge"
	app.facility_tab = "gear"
	app.facility_return_page="map"
	app.render()
	await process_frame
	await process_frame
	_check_fixed_page(app, "Workbench equipment tab")
	var armor_button := _find_button(app, "铁甲护具 · 最大生命 +4\n制造：5矿 + 木材 + 零件")
	_check(armor_button != null, "Workbench shows the available equipment action")
	if armor_button != null:
		armor_button.pressed.emit()
		await process_frame
		await process_frame
		_check(app.run.state.gear == "iron", "Equipment action succeeds from the workbench tab")
		_check_fixed_page(app, "Workbench after crafting")
	app._notification(app.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	await process_frame
	_check(app.page == "map" and app.body_scroll.scroll_vertical == 0, "Returning from route workbench starts at the top of the map")
	_check_fixed_page(app, "Map after returning from workbench")
	app.run.clear_route_destination()
	app.page="game"
	app.facility_return_page="game"
	app.render()
	await process_frame

	app.return_page = "game"
	app.page = "music"
	app._notification(app.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(app.page == "settings", "Android Back from music returns to settings")
	app._notification(app.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	_check(app.page == "game", "Android Back from settings returns to its caller")

	app.page = "room"
	app.render()
	await process_frame
	await process_frame
	_check_fixed_page(app, "Room")
	var selectors: Array = []
	_find_options(app, selectors)
	_check(selectors.size() == 3, "Room shows three symbol selectors")
	if selectors.size() == 3:
		selectors[0].item_selected.emit(1)
		await process_frame
		_check(app.run.state.room.symbols[0] == "wave", "Selecting a room symbol updates run state")
		_check(FileAccess.file_exists(QA_SAVE), "Room symbol selection saves the isolated run immediately")
		var restored = load("res://scripts/run.gd").new()
		var loaded: bool = restored.load_from(QA_SAVE)
		_check(loaded, "Saved room symbols can be loaded again")
		if loaded:
			_check(restored.state.room.symbols == ["wave", "moon", "moon"], "Reload preserves the chosen symbol order")

	for viewport_size in [Vector2i(720,1280), Vector2i(720,1610)]:
		root.size = viewport_size
		await process_frame
		for target in ["game", "map", "forge", "room", "lab", "monument"]:
			if target in ["forge","lab","monument"]:
				var event_node=_find_starting_node(app,target)
				if not event_node.is_empty():app.run.choose_route_node(str(event_node.id))
				app.facility_return_page="map"
			app.page = target
			if target == "forge":app.facility_tab = "gear"
			app.render()
			await process_frame
			await process_frame
			_check_fixed_page(app, "%s at %d px" % [target, viewport_size.y])

	print("UI ROUTE TESTS: %d failures" % failures)
	_remove(QA_SAVE)
	_remove(QA_SAVE + ".tmp")
	_remove(QA_SAVE + ".profile")
	app.queue_free()
	await process_frame
	quit(1 if failures else 0)

func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

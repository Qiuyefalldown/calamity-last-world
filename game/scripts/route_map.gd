extends Control

const BiomePainter = preload("res://scripts/biome_painter.gd")
const BiomeThemes = preload("res://scripts/biome_themes.gd")

signal node_selected(id: String)

const BASE_WIDTH := 676.0
const TYPE_LABELS := {
	"mine": "矿洞", "ruins": "遗迹", "hunt": "猎场", "rest": "篝火",
	"forge": "工作台", "home": "建屋", "lab": "终端", "monument": "纪念碑", "stellar_altar": "星辉祭坛", "devil_contract": "恶魔契约"
}
var graph: Dictionary = {}
var text_scale := 1.0
var reachable: Array = []
var history: Array = []
var step := 0
var legacy := false
var boss_reachable := false
var _active_touch := -1
var _pressed_node := ""
var _touch_cancelled := false
var _touch_fingers: Dictionary = {}
var _pending_touch_node := ""
var _mouse_pressed_node := ""
var theme_definition: Dictionary = {}

func _ready() -> void:
	custom_minimum_size = Vector2(0, 640)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func configure(route_graph: Dictionary, available: Array, records: Array, current_step: int, is_legacy: bool = false, boss_ready_override: bool = false) -> void:
	graph = route_graph.duplicate(true)
	reachable = available.duplicate(true)
	history = records.duplicate(true)
	step = current_step
	legacy = is_legacy
	boss_reachable = step >= graph.get("layers", []).size() or boss_ready_override
	queue_redraw()

func node_center_local(id: String) -> Vector2:
	return _logical_center(id) * _scale_factor()

func _scale_factor() -> float:
	return size.x / BASE_WIDTH

func _logical_height() -> float:
	var scale := _scale_factor()
	return size.y / scale if scale > 0.0 else 600.0

func _logical_center(id: String) -> Vector2:
	var logical_height := _logical_height()
	if id == "boss": return Vector2(338, 45)
	var node: Dictionary = graph.get("nodes", {}).get(id, {})
	if node.is_empty(): return Vector2(-1000, -1000)
	var layer_count: int = graph.get("layers", []).size()
	var bottom := logical_height - 75.0
	var gap := (bottom - 45.0) / maxf(1.0, float(layer_count))
	var y := bottom - float(node.layer) * gap
	return Vector2(94.0 + float(node.column) * 162.0, y)

func _record_node_id(record: Dictionary) -> String:
	if record.has("node_id"): return str(record.node_id)
	var layer_index := int(record.get("step", -1))
	if layer_index < 0 or layer_index >= graph.get("layers", []).size(): return ""
	for node in graph.layers[layer_index]:
		if str(node.type) == str(record.get("choice", "")): return str(node.id)
	return ""

func _visited_ids() -> Array:
	var result: Array = []
	for record in history:
		if not record is Dictionary or not record.has("step"): continue
		# Old saves store only the old route choice; resolve it to its layer node.
		var id := _record_node_id(record)
		if id != "": result.append(id)
	return result

func _active_source_id() -> String:
	for index in range(history.size() - 1, -1, -1):
		var record = history[index]
		if record is Dictionary:
			var id := _record_node_id(record)
			if id != "": return id
	return ""

func _history_has_edge(source_id: String, destination_id: String) -> bool:
	var previous := ""
	for record in history:
		if not record is Dictionary: continue
		var id := _record_node_id(record)
		if id == "": continue
		if previous == source_id and id == destination_id: return true
		previous = id
	return false

func _is_reachable(id: String) -> bool:
	if id == "boss": return boss_reachable
	for node in reachable:
		if str(node.get("id", "")) == id: return true
	return false

func _is_visited(id: String) -> bool:
	return _visited_ids().has(id)

func _draw() -> void:
	if size.x <= 0 or size.y <= 0: return
	var scale := _scale_factor()
	var logical_height := _logical_height()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(scale, scale))
	var active_theme := theme_definition
	if active_theme.is_empty():
		active_theme = BiomeThemes.for_stage(int(graph.get("stage", 0)))
	BiomePainter.draw_route(self, BASE_WIDTH, logical_height, active_theme, _background_obstacles(logical_height))
	var visited := _visited_ids()
	var previous_id := _active_source_id()
	var edges: Dictionary = graph.get("edges", {})
	for source_id in edges:
		for destination_id in edges[source_id]:
			var start := _logical_center(str(source_id))
			var finish := _logical_center(str(destination_id))
			var travelled := _history_has_edge(str(source_id), str(destination_id))
			var active_edge := str(source_id) == previous_id and _is_reachable(str(destination_id))
			var color := Color("dfbd74") if travelled else Color("78b8c0") if active_edge else Color("39475a")
			draw_line(start, finish, color, 5.0 if travelled else 3.0, false)
			for t in [0.25, 0.5, 0.75]:
				var point := start.lerp(finish, t)
				draw_rect(Rect2(point - Vector2(2, 2), Vector2(4, 4)), color.darkened(0.14))
	var layers: Array = graph.get("layers", [])
	if layers.size() > 0:
		var last_layer: Array = layers[layers.size() - 1]
		for node in last_layer:
			var start := _logical_center(str(node.id))
			var finish := _logical_center("boss")
			var active_edge := str(node.id) == previous_id and boss_reachable
			var color := Color("dfbd74") if active_edge else Color("46556a")
			draw_line(start, finish, color, 3.0, false)
	for layer_index in range(layers.size()):
		for node in layers[layer_index]: _draw_node(node, visited)
	_draw_boss(visited)
	for layer_index in range(layers.size()):
		var label_y := _logical_center(str(layers[layer_index][0].id)).y + 5.0
		draw_string(ThemeDB.fallback_font, Vector2(8, label_y), "第%d层" % (layer_index + 1), HORIZONTAL_ALIGNMENT_LEFT, 44, 13, Color("8492a5"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _background_obstacles(logical_height: float) -> Array:
	var obstacles: Array = []
	for layer in graph.get("layers", []):
		for node in layer:
			var center := _logical_center(str(node.get("id", "")))
			# Reserve the node icon, its title, and a little breathing room.
			obstacles.append(Rect2(center - Vector2(67, 67), Vector2(134, 134)))
	if not graph.get("layers", []).is_empty():
		for layer in graph.layers:
			if not layer.is_empty():
				var label_y := _logical_center(str(layer[0].id)).y + 5.0
				obstacles.append(Rect2(0, label_y - 16, 57, 26))
	obstacles.append(Rect2(_logical_center("boss") - Vector2(72, 55), Vector2(144, 110)))
	return obstacles

func _draw_node(node: Dictionary, visited: Array) -> void:
	var id := str(node.id)
	var point := _logical_center(id)
	var available := _is_reachable(id)
	var has_visited := visited.has(id)
	var color := Color("d6b773") if has_visited else Color("84b8bb") if available else Color("515b6b")
	var dark := Color("253346") if available or has_visited else Color("171e2b")
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(point - Vector2(30, 30), Vector2(60, 60)), Color("080e18"))
	draw_rect(Rect2(point - Vector2(26, 26), Vector2(52, 52)), color.darkened(0.2))
	draw_rect(Rect2(point - Vector2(21, 21), Vector2(42, 42)), dark)
	_draw_type_icon(str(node.type), point, color)
	var title := str(TYPE_LABELS.get(str(node.type), "未知"))
	var label_size=roundi(20*text_scale)
	var baseline=30.0+label_size*1.1
	draw_string(font, point + Vector2(-55, baseline), title, HORIZONTAL_ALIGNMENT_CENTER, 110, label_size, Color("e0d9c5") if available or has_visited else Color("7d8796"))
	if has_visited:
		draw_rect(Rect2(point + Vector2(18, -24), Vector2(8, 8)), Color("f0d28d"))
		draw_rect(Rect2(point + Vector2(20, -22), Vector2(4, 4)), Color("fff0bf"))
	elif not available:
		draw_rect(Rect2(point + Vector2(16, -25), Vector2(10, 8)), Color("656a72"))
		draw_rect(Rect2(point + Vector2(18, -29), Vector2(6, 5)), Color("656a72"))

func _draw_type_icon(kind: String, p: Vector2, c: Color) -> void:
	# Small geometric sprites are drawn from square blocks so every route type
	# reads as a pixel icon without relying on font glyphs.
	match kind:
		"mine": # pickaxe and shaft
			draw_line(p + Vector2(-11, 14), p + Vector2(10, -10), c, 5, false)
			draw_rect(Rect2(p + Vector2(-16, -13), Vector2(12, 5)), c)
			draw_rect(Rect2(p + Vector2(-7, -18), Vector2(22, 5)), c)
			draw_rect(Rect2(p + Vector2(10, -14), Vector2(5, 9)), c.darkened(0.2))
		"ruins": # cracked archway made from fallen stone blocks
			draw_rect(Rect2(p + Vector2(-15, -14), Vector2(9, 7)), c)
			draw_rect(Rect2(p + Vector2(-15, -7), Vector2(6, 18)), c)
			draw_rect(Rect2(p + Vector2(-15, 11), Vector2(11, 6)), c)
			draw_rect(Rect2(p + Vector2(7, -14), Vector2(9, 6)), c)
			draw_rect(Rect2(p + Vector2(10, -8), Vector2(6, 19)), c)
			draw_rect(Rect2(p + Vector2(6, 11), Vector2(12, 6)), c)
			draw_rect(Rect2(p + Vector2(-5, -12), Vector2(10, 6)), c)
			draw_rect(Rect2(p + Vector2(-2, -6), Vector2(7, 6)), c.darkened(0.25))
		"hunt": # three claw marks and a hooked talon
			draw_line(p + Vector2(-12, -13), p + Vector2(-5, 11), c, 5, false)
			draw_line(p + Vector2(-1, -15), p + Vector2(2, 9), c, 5, false)
			draw_line(p + Vector2(10, -12), p + Vector2(8, 7), c, 5, false)
			draw_line(p + Vector2(8, 7), p + Vector2(14, 12), c, 4, false)
		"rest": # stacked ember flame
			draw_rect(Rect2(p + Vector2(-4, -18), Vector2(8, 7)), Color("f0d899"))
			draw_rect(Rect2(p + Vector2(-9, -11), Vector2(18, 7)), Color("e7a45e"))
			draw_rect(Rect2(p + Vector2(-14, -4), Vector2(28, 11)), Color("d97843"))
			draw_rect(Rect2(p + Vector2(-9, 7), Vector2(18, 7)), Color("bd5841"))
			draw_rect(Rect2(p + Vector2(-4, 1), Vector2(8, 8)), Color("ffdf8b"))
		"forge": # anvil
			draw_colored_polygon(PackedVector2Array([p + Vector2(-17,-8),p + Vector2(-7,-8),p + Vector2(-3,-14),p + Vector2(11,-14),p + Vector2(17,-8),p + Vector2(12,-2),p + Vector2(9,7),p + Vector2(-11,7),p + Vector2(-8,1),p + Vector2(-17,1)]), c)
			draw_rect(Rect2(p + Vector2(-15, 8), Vector2(30, 5)), c.darkened(0.22))
		"home": # roof, walls and doorway
			draw_colored_polygon(PackedVector2Array([p + Vector2(-18,-5),p + Vector2(0,-19),p + Vector2(18,-5),p + Vector2(13,0),p + Vector2(0,-10),p + Vector2(-13,0)]), c)
			draw_rect(Rect2(p + Vector2(-12, -2), Vector2(24, 18)), c)
			draw_rect(Rect2(p + Vector2(-4, 6), Vector2(8, 10)), Color("253346"))
		"lab": # terminal screen and two status lights
			draw_rect(Rect2(p + Vector2(-15, -16), Vector2(30, 23)), c)
			draw_rect(Rect2(p + Vector2(-10, -11), Vector2(20, 13)), Color("243f4b"))
			draw_rect(Rect2(p + Vector2(-6, -7), Vector2(12, 2)), Color("99d7cb"))
			draw_rect(Rect2(p + Vector2(-4, 8), Vector2(8, 7)), c)
			draw_rect(Rect2(p + Vector2(-15, 15), Vector2(30, 4)), c.darkened(0.25))
		"monument": # carved boss-name stele with a glowing ember
			draw_rect(Rect2(p + Vector2(-13, -17), Vector2(26, 31)), c.darkened(0.18))
			draw_rect(Rect2(p + Vector2(-9, -13), Vector2(18, 23)), Color("273346"))
			draw_rect(Rect2(p + Vector2(-5, -9), Vector2(10, 3)), Color("e3c27a"))
			draw_rect(Rect2(p + Vector2(-3, -4), Vector2(6, 3)), c.lightened(0.12))
			draw_rect(Rect2(p + Vector2(-5, 14), Vector2(10, 5)), c.darkened(0.3))
		"stellar_altar": # a radiant pixel star above a small stone base
			draw_colored_polygon(PackedVector2Array([p + Vector2(0,-19),p + Vector2(5,-6),p + Vector2(17,-11),p + Vector2(9,-1),p + Vector2(19,5),p + Vector2(7,7),p + Vector2(5,18),p + Vector2(0,9),p + Vector2(-7,17),p + Vector2(-6,6),p + Vector2(-18,4),p + Vector2(-8,-2),p + Vector2(-15,-12),p + Vector2(-4,-7)]), c.lightened(0.18))
			draw_rect(Rect2(p + Vector2(-13, 18), Vector2(26, 4)), c.darkened(0.2))
		"devil_contract": # horned seal with a red core
			draw_colored_polygon(PackedVector2Array([p+Vector2(-18,-14),p+Vector2(-9,-11),p+Vector2(-4,-18),p+Vector2(0,-10),p+Vector2(5,-18),p+Vector2(10,-11),p+Vector2(18,-14),p+Vector2(14,7),p+Vector2(7,17),p+Vector2(-7,17),p+Vector2(-14,7)]), Color("7c3946"))
			draw_rect(Rect2(p + Vector2(-5, -2), Vector2(10, 9)), Color("f2b16e"))

func _draw_boss(visited: Array) -> void:
	var point := _logical_center("boss")
	var color := Color("e0b75d") if boss_reachable else Color("626679")
	draw_rect(Rect2(point - Vector2(60, 28), Vector2(120, 56)), Color("080e18"))
	draw_rect(Rect2(point - Vector2(56, 24), Vector2(112, 48)), color.darkened(0.28))
	draw_rect(Rect2(point - Vector2(50, 18), Vector2(100, 36)), Color("30283a") if boss_reachable else Color("202532"))
	var title := "召唤 Boss" if boss_reachable else "封印首领"
	draw_string(ThemeDB.fallback_font, point + Vector2(-55, 9), title, HORIZONTAL_ALIGNMENT_CENTER, 110, roundi(20*text_scale), color.lightened(0.25))

func _node_at(point: Vector2) -> String:
	var scale := _scale_factor()
	if scale <= 0.0: return ""
	var logical := point / scale
	if _logical_center("boss").distance_to(logical) <= 50.0: return "boss"
	var closest_id=""
	var closest_distance=INF
	for layer in graph.get("layers", []):
		for node in layer:
			var id := str(node.id)
			var offset=logical-_logical_center(id)
			# Include the caption, while resolving any overlapping edges by distance.
			if Rect2(-48,-40,96,108).has_point(offset) and offset.length_squared()<closest_distance:
				closest_id=id
				closest_distance=offset.length_squared()
	return closest_id

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if _touch_fingers.has(event.index): return
			if _touch_fingers.is_empty():
				_active_touch = event.index
				_pressed_node = _node_at(event.position)
				_touch_cancelled = false
				_pending_touch_node = ""
			else:
				_touch_cancelled = true
				_pressed_node = ""
				_pending_touch_node = ""
			_touch_fingers[event.index] = true
			accept_event()
		else:
			if not _touch_fingers.has(event.index): return
			if event.canceled:
				_touch_cancelled = true
				_pending_touch_node = ""
			if event.index == _active_touch and not _touch_cancelled:
				var released := _node_at(event.position)
				if _pressed_node != "" and _pressed_node == released and _is_reachable(_pressed_node):
					_pending_touch_node = _pressed_node
				else:
					_touch_cancelled = true
			_touch_fingers.erase(event.index)
			accept_event()
			if _touch_fingers.is_empty():
				var activate := not _touch_cancelled and _pending_touch_node != ""
				var selected := _pending_touch_node
				_active_touch = -1
				_pressed_node = ""
				_pending_touch_node = ""
				_touch_cancelled = false
				if activate: node_selected.emit(selected)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION: return
		if event.pressed:
			_mouse_pressed_node = _node_at(event.position)
			accept_event()
		else:
			var pressed := _mouse_pressed_node
			_mouse_pressed_node = ""
			accept_event()
			if pressed != "" and pressed == _node_at(event.position) and _is_reachable(pressed): node_selected.emit(pressed)

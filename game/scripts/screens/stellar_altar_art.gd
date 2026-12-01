extends Control
## Small pixel-like altar motifs for the Stellar Altar screen.

var phase := "select"
var text_scale := 1.0

const INK := Color("0a1021")
const STONE := Color("201d38")
const EDGE := Color("5a5575")
const GOLD := Color("d4b66f")
const CYAN := Color("74d5d2")
const VIOLET := Color("8d79d5")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, 116 if phase == "select" else (420 if phase == "confirm" else (480 if phase == "complete" else 0)))
	queue_redraw()

func set_centerpiece(node: Control) -> void:
	add_child(node)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.anchor_left = 0.5
	node.anchor_right = 0.5
	node.anchor_top = 0.47
	node.anchor_bottom = 0.47
	node.offset_left = -98.0
	node.offset_right = 98.0
	node.offset_top = -138.0
	node.offset_bottom = 138.0

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0 or h <= 0: return
	if phase == "backdrop":
		_draw_backdrop(w, h)
		return
	# A dark cut-stone plaque, inset with stepped pixel corners.
	draw_rect(Rect2(4, 8, w - 8, h - 16), INK)
	draw_rect(Rect2(8, 4, w - 16, h - 8), STONE)
	draw_rect(Rect2(12, 8, w - 24, h - 16), Color("17182f"))
	draw_rect(Rect2(12, 8, w - 24, 2), EDGE)
	draw_rect(Rect2(12, h - 10, w - 24, 2), EDGE)
	var cx := w * 0.5
	var cy := h * 0.47
	var radius := minf(w * 0.27, h * 0.40)
	var active := phase == "complete"
	var glow := GOLD if active else CYAN
	# Broken orbit rings and small square stars retain the game's pixel scale.
	for i in range(3):
		var r := radius - i * 7.0
		var points := PackedVector2Array()
		for step in range(25):
			var a := TAU * float(step) / 24.0
			points.append(Vector2(cx + cos(a) * r, cy + sin(a) * r * 0.43))
		draw_polyline(points, Color(glow, 0.76 if active else 0.48), 2.0, false)
	for i in range(8):
		var a := TAU * float(i) / 8.0 - PI * 0.5
		var p := Vector2(cx + cos(a) * radius, cy + sin(a) * radius * 0.43)
		draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), GOLD if active else CYAN)
	# A low stepped plinth signals a physical altar beneath the central card.
	var base_y := minf(h - 5.0, h * 0.47 + 172.0)
	var plinth := PackedVector2Array([
		Vector2(cx - 76, base_y - 9), Vector2(cx - 59, base_y - 17),
		Vector2(cx + 59, base_y - 17), Vector2(cx + 76, base_y - 9),
		Vector2(cx + 67, base_y + 3), Vector2(cx - 67, base_y + 3)
	])
	draw_colored_polygon(plinth, Color("35314e"))
	draw_polyline(PackedVector2Array([plinth[0], plinth[1], plinth[2], plinth[3]]), EDGE, 2.0)
	draw_rect(Rect2(cx - 48, base_y - 4, 96, 3), glow)
	# Stepped side runes.
	for side in [-1, 1]:
		var sx: float = cx + float(side) * minf(w * 0.39, 250.0)
		for row in range(3):
			draw_rect(Rect2(sx - 2, cy - 9 + row * 7, 4, 4), VIOLET if row == 1 else EDGE)
	if phase == "select":
		_draw_caption("OFFERING / 星辉祭台", Color("c5c0dc"))
	elif phase == "confirm":
		_draw_caption("THE CHOSEN NAME / 待献之名", GOLD)
	else:
		_draw_caption("STAR CIRCUIT / 星环已点亮", GOLD)

func _draw_caption(value: String, tint: Color) -> void:
	var font := ThemeDB.fallback_font
	if font:
		var size_px := int(12 * text_scale)
		draw_string(font, Vector2(20, size.y - 16), value, HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, size_px, tint)

func _draw_backdrop(w: float, h: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("080d1b"))
	draw_rect(Rect2(0, 0, w, h), Color("0c1226"))
	# Sparse constellation paths, kept away from the central reading corridor.
	var stars := [
		Vector2(0.08, 0.12), Vector2(0.19, 0.18), Vector2(0.29, 0.09),
		Vector2(0.72, 0.12), Vector2(0.84, 0.20), Vector2(0.94, 0.10),
		Vector2(0.11, 0.72), Vector2(0.22, 0.79), Vector2(0.31, 0.70),
		Vector2(0.70, 0.76), Vector2(0.81, 0.68), Vector2(0.93, 0.80),
		Vector2(0.47, 0.08), Vector2(0.55, 0.91)
	]
	var paths := [[0, 1, 2], [3, 4, 5], [6, 7, 8], [9, 10, 11], [12, 1], [13, 10]]
	for path in paths:
		for index in range(path.size() - 1):
			var a: Vector2 = stars[path[index]] * size
			var b: Vector2 = stars[path[index + 1]] * size
			draw_line(a, b, Color("39405e", 0.48), 1.0, false)
	for index in range(stars.size()):
		var point: Vector2 = stars[index] * size
		var tint := Color("91a4c5") if index % 3 == 0 else Color("7773a1")
		draw_rect(Rect2(point - Vector2(2, 2), Vector2(4, 4)), tint)
		if index % 3 == 0:
			draw_rect(Rect2(point - Vector2(1, 6), Vector2(2, 12)), Color(tint, 0.48))
			draw_rect(Rect2(point - Vector2(6, 1), Vector2(12, 2)), Color(tint, 0.48))
	# Stepped stone lintels frame the field without reducing its usable area.
	for block in range(0, ceili(w / 32.0)):
		var x := float(block) * 32.0
		var shade := Color("292942") if block % 2 == 0 else Color("22243d")
		draw_rect(Rect2(x, 0, 31, 12), shade)
		draw_rect(Rect2(x, h - 12, 31, 12), shade)
		draw_rect(Rect2(x, 12, 2, 4), Color("6e6689"))
		draw_rect(Rect2(x, h - 16, 2, 4), Color("6e6689"))
	draw_rect(Rect2(0, 16, w, 2), Color("746b92", 0.7))
	draw_rect(Rect2(0, h - 18, w, 2), Color("746b92", 0.7))

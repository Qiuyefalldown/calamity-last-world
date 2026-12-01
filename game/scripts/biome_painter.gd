extends RefCounted
## CanvasItem-based, deterministic pixel primitives for maps and table layers.
## No random source, route state, or image assets are involved.

static func _color(theme: Dictionary, key: String, fallback: String) -> Color:
	var palette: Dictionary = theme.get("palette", {})
	return Color(str(palette.get(key, fallback)))

static func _terrain_color(theme: Dictionary, terrain: String) -> Color:
	var palette: Dictionary = theme.get("palette", {})
	match terrain:
		"sand": return Color(str(palette.get("ground_alt", "514332")))
		"snow": return Color(str(palette.get("ground_alt", "3a4d57")))
		"cosmos": return Color(str(palette.get("ground_alt", "292a46")))
		"metal": return Color(str(palette.get("ground_alt", "394044")))
		_: return Color(str(palette.get("ground_alt", "293f33")))

static func _blocked(rect: Rect2, obstacles: Array) -> bool:
	for obstacle in obstacles:
		if obstacle is Rect2 and rect.intersects(obstacle):
			return true
	return false

static func draw_route(canvas: CanvasItem, width: float, height: float, theme: Dictionary, obstacles: Array = []) -> void:
	var terrain := str(theme.get("terrain", "grass"))
	var ground := _color(theme, "ground", "24392f")
	var alt := _terrain_color(theme, terrain)
	var light := _color(theme, "ground_light", "385342")
	var detail := _color(theme, "detail", "8ca178").darkened(0.22)
	canvas.draw_rect(Rect2(0, 0, width, height), ground)
	# Broad, low-contrast patches establish the terrain without reducing text legibility.
	for row in range(ceili(height / 48.0)):
		for column in range(ceili(width / 64.0)):
			var mark := (row * 13 + column * 7 + row * column * 3) % 9
			if mark < 3:
				var x := float(column * 64 + (row % 2) * 16 + 5)
				var y := float(row * 48 + 7)
				canvas.draw_rect(Rect2(x, y, 38, 24), alt.darkened(0.16))
		for column in range(ceili(width / 32.0)):
			var speck_x := float(column * 32 + 9)
			var speck_y := float(row * 48 + 4 + (column % 3) * 5)
			if (row * 11 + column * 5) % 4 == 0:
				canvas.draw_rect(Rect2(speck_x, speck_y, 3, 2), light.darkened(0.26))
	var decor: Array = theme.get("decor", [])
	if decor.is_empty():
		decor = ["stone"]
	# Grid placement and pattern selection are fixed from coordinates, never seeded from Run.
	for row in range(ceili(height / 82.0)):
		for column in range(ceili(width / 94.0)):
			var selector := (row * 17 + column * 11 + row * column * 5) % 7
			if selector > 2:
				continue
			var center := Vector2(float(column * 94 + 23 + (row % 2) * 24), float(row * 82 + 31))
			var bounds := Rect2(center - Vector2(14, 13), Vector2(28, 26))
			if center.x > width - 12.0 or center.y > height - 10.0 or _blocked(bounds, obstacles):
				continue
			var kind := str(decor[(row * 3 + column * 5) % decor.size()])
			_draw_decor(canvas, center, kind, detail, light, alt)

static func _draw_decor(canvas: CanvasItem, p: Vector2, kind: String, detail: Color, light: Color, alt: Color) -> void:
	match kind:
		"grass", "tuft", "fern":
			canvas.draw_rect(Rect2(p + Vector2(-8, 1), Vector2(3, 7)), detail)
			canvas.draw_rect(Rect2(p + Vector2(-3, -3), Vector2(3, 11)), detail.lightened(0.05))
			canvas.draw_rect(Rect2(p + Vector2(2, 0), Vector2(3, 8)), detail)
			if kind == "fern": canvas.draw_rect(Rect2(p + Vector2(5, -5), Vector2(6, 3)), light.darkened(0.12))
		"flower", "mushroom", "spore":
			canvas.draw_rect(Rect2(p + Vector2(-5, 3), Vector2(3, 6)), detail)
			canvas.draw_rect(Rect2(p + Vector2(-8, -1), Vector2(9, 5)), light)
			canvas.draw_rect(Rect2(p + Vector2(-7, -3), Vector2(6, 3)), detail.lightened(0.15))
			if kind == "spore": canvas.draw_rect(Rect2(p + Vector2(5, -7), Vector2(3, 3)), light)
		"cactus", "snow_pine", "dead_tree":
			canvas.draw_rect(Rect2(p + Vector2(-2, -11), Vector2(5, 21)), detail)
			canvas.draw_rect(Rect2(p + Vector2(-8, -5), Vector2(7, 4)), detail)
			canvas.draw_rect(Rect2(p + Vector2(3, 1), Vector2(7, 4)), detail)
			if kind == "snow_pine":
				canvas.draw_rect(Rect2(p + Vector2(-8, -11), Vector2(16, 5)), light)
				canvas.draw_rect(Rect2(p + Vector2(-6, -6), Vector2(12, 5)), light)
		"ice", "crystal":
			canvas.draw_rect(Rect2(p + Vector2(-6, -6), Vector2(4, 12)), light)
			canvas.draw_rect(Rect2(p + Vector2(-2, -11), Vector2(5, 17)), detail.lightened(0.18))
			canvas.draw_rect(Rect2(p + Vector2(3, -4), Vector2(4, 10)), light.darkened(0.12))
		"bone":
			canvas.draw_rect(Rect2(p + Vector2(-9, 1), Vector2(18, 4)), light.darkened(0.18))
			canvas.draw_rect(Rect2(p + Vector2(-10, -1), Vector2(4, 8)), light)
			canvas.draw_rect(Rect2(p + Vector2(6, -1), Vector2(4, 8)), light)
		"ember", "star", "light":
			canvas.draw_rect(Rect2(p + Vector2(-4, -4), Vector2(8, 8)), light)
			canvas.draw_rect(Rect2(p + Vector2(-2, -8), Vector2(4, 16)), detail.lightened(0.15))
		"metal":
			canvas.draw_rect(Rect2(p + Vector2(-9, -5), Vector2(18, 10)), alt.lightened(0.08))
			canvas.draw_rect(Rect2(p + Vector2(-6, -2), Vector2(3, 3)), detail)
			canvas.draw_rect(Rect2(p + Vector2(4, -2), Vector2(3, 3)), detail)
		_:
			canvas.draw_rect(Rect2(p + Vector2(-8, -4), Vector2(16, 9)), alt.lightened(0.08))
			canvas.draw_rect(Rect2(p + Vector2(-5, -8), Vector2(9, 4)), detail)
			canvas.draw_rect(Rect2(p + Vector2(-6, 5), Vector2(13, 3)), alt.darkened(0.1))

static func draw_table(canvas: CanvasItem, dimensions: Vector2, theme: Dictionary, high_contrast: bool, hardmode: bool, region_mode: String) -> void:
	var width := dimensions.x
	var height := dimensions.y
	if high_contrast:
		canvas.draw_rect(Rect2(Vector2.ZERO, dimensions), Color("050b16"))
		return
	var bg := _color(theme, "bg", "101a1a")
	var table := _color(theme, "table", "182a28")
	var trim := _color(theme, "trim", "62785c")
	var grain := _color(theme, "detail", "8ca178").darkened(0.68)
	if hardmode:
		bg = bg.darkened(0.22)
		table = table.darkened(0.12)
	if region_mode == "lab":
		bg = Color("101820")
		table = Color("202b33")
		trim = Color("647e84")
	elif region_mode == "forge":
		bg = Color("201817")
		table = Color("30201d")
		trim = Color("845447")
	canvas.draw_rect(Rect2(Vector2.ZERO, dimensions), bg)
	var plank := table
	var seam := bg.darkened(0.2)
	for row in range(ceili(height / 64.0)):
		var y := float(row * 64)
		canvas.draw_rect(Rect2(0, y, width, 62), plank.darkened(0.035 if row % 2 == 0 else 0.11))
		canvas.draw_line(Vector2(0, y), Vector2(width, y), seam, 2)
		var joint := 46.0 + float((row * 131) % maxi(1, int(width) - 92))
		canvas.draw_line(Vector2(joint, y + 3), Vector2(joint, y + 59), seam, 2)
		for grain_index in range(3):
			var gx := 24.0 + float((row * 59 + grain_index * 179) % maxi(1, int(width) - 80))
			canvas.draw_rect(Rect2(gx, y + 12 + grain_index * 13, 26 + (row + grain_index) % 4 * 7, 2), grain)
	var center := Rect2(12, 8, maxf(0.0, width - 24), maxf(0.0, height - 16))
	canvas.draw_rect(center, table)
	canvas.draw_rect(center, trim.darkened(0.48), false, 2)
	canvas.draw_rect(center.grow(-4), trim.darkened(0.7), false, 2)
	for point in [center.position, Vector2(center.end.x - 18, center.position.y), Vector2(center.position.x, center.end.y - 18), center.end - Vector2(18, 18)]:
		canvas.draw_rect(Rect2(point, Vector2(18, 3)), trim.darkened(0.25))
		canvas.draw_rect(Rect2(point, Vector2(3, 18)), trim.darkened(0.25))
	if region_mode == "battle":
		# Terrain stays beneath the battlefield; the timber edge still frames the table.
		var inner := center.grow(-10)
		canvas.draw_set_transform(inner.position)
		draw_route(canvas, inner.size.x, inner.size.y, theme)
		canvas.draw_set_transform(Vector2.ZERO)
		canvas.draw_rect(inner, Color(0, 0, 0, 0.3))
		canvas.draw_rect(inner, trim.darkened(0.63), false, 1)
	elif region_mode == "lab":
		for x in [26.0, width - 29.0]:
			for y in range(30, int(height) - 16, 96):
				canvas.draw_rect(Rect2(x, y, 4, 4), trim)

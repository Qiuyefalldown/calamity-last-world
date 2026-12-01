extends RefCounted
## Native pixel paper, scorch marks and wax seal for the devil's folios.

static func mount_backdrop(app) -> void:
	var backdrop := ContractBackdrop.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	app.add_child(backdrop)
	app.move_child(backdrop, app.gameplay_frame.get_index())

class ContractBackdrop extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("1b1118"))
		# Stone jambs and a dormant seal frame the parchment, never the text itself.
		for side in [0.0, size.x - 10.0]:
			for row in range(ceili(size.y / 44.0)):
				draw_rect(Rect2(side, row * 44.0, 10, 41), Color("493035"))
		var center := Vector2(size.x * 0.5, size.y * 0.78)
		var radius := size.x * 0.26
		var seal := PackedVector2Array()
		for step in range(13):
			var angle := TAU * step / 12.0
			seal.append(center + Vector2(cos(angle), sin(angle)) * radius)
		draw_polyline(seal, Color("41202a"), 2.0)
		for step in range(6):
			draw_line(seal[step], seal[(step + 5) % 12], Color("321b24"), 1.0)
		for step in range(24):
			var x := 16.0 + fmod(float(step * 83), maxf(1, size.x - 32))
			var y := size.y - 22.0 - float((step * 31) % 83)
			draw_rect(Rect2(x, y, 3, 5), Color("ad5946") if step % 3 == 0 else Color("65323a"))
		draw_rect(Rect2(10, size.y - 9, size.x - 20, 3), Color("674039"))

static func page(app, title: String, body: String, reward: String = "") -> Control:
	var shell := HBoxContainer.new()
	shell.add_theme_constant_override("separation", 10)
	var paper := PanelContainer.new()
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color("d4bd8c")
	style.border_color = Color("57343a")
	style.set_border_width_all(4)
	style.set_content_margin_all(12)
	paper.add_theme_stylebox_override("panel", style)
	var labels := VBoxContainer.new()
	labels.add_theme_constant_override("separation", 4)
	var heading: Label = app.label_text(title, 21, Color("3c2728"))
	heading.add_theme_constant_override("outline_size", 0)
	heading.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	heading.add_theme_constant_override("outline_size", 0)
	labels.add_child(heading)
	var description: Label = app.label_text(body, 16, Color("3c3230"))
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_constant_override("outline_size", 0)
	description.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	description.add_theme_constant_override("outline_size", 0)
	labels.add_child(description)
	if reward != "":
		var gift: Label = app.label_text(reward, 16, Color("783b38"))
		gift.add_theme_constant_override("outline_size", 0)
		gift.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
		gift.add_theme_constant_override("outline_size", 0)
		labels.add_child(gift)
	paper.add_child(labels)
	shell.add_child(paper)
	var wax := Seal.new()
	wax.custom_minimum_size = Vector2(40, 44)
	shell.add_child(wax)
	return shell

static func folio_button(app, title: String, body: String, reward: String, action_title: String, callback: Callable, prominent: bool = false) -> Button:
	var folio := FolioButton.new()
	folio.text = action_title
	folio.pressed.connect(callback)
	folio.custom_minimum_size = Vector2(0, 420 if prominent else 164)
	folio.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	folio.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	folio.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	folio.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	folio.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		folio.add_theme_color_override(state, Color(0, 0, 0, 0))
	folio.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var text_stack := VBoxContainer.new()
	text_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_stack.add_theme_constant_override("separation", 3)
	text_stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	text_stack.offset_left = 20
	text_stack.offset_top = 14
	text_stack.offset_right = -56
	text_stack.offset_bottom = -10
	var heading: Label = app.label_text(title, 21 if prominent else 19, Color("3c2728"))
	heading.add_theme_constant_override("outline_size", 0)
	heading.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	text_stack.add_child(heading)
	var description: Label = app.label_text(body, 16, Color("3c3230"))
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_constant_override("outline_size", 0)
	description.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	text_stack.add_child(description)
	var gift: Label = app.label_text(reward, 16, Color("783b38"))
	gift.add_theme_constant_override("outline_size", 0)
	gift.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	text_stack.add_child(gift)
	var action: Label = app.label_text(action_title, 15, Color("57343a"))
	action.add_theme_constant_override("outline_size", 0)
	action.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0))
	if prominent:
		action.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		action.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		action.add_theme_color_override("font_color", Color("ffe0ae"))
		var seal_style := StyleBoxFlat.new()
		seal_style.bg_color = Color("873b3a")
		seal_style.border_color = Color("d49a66")
		seal_style.set_border_width_all(2)
		seal_style.set_content_margin_all(4)
		var action_plate := PanelContainer.new()
		action_plate.add_theme_stylebox_override("panel", seal_style)
		action_plate.custom_minimum_size.y = 38
		action_plate.add_child(action)
		text_stack.add_child(action_plate)
	else:
		text_stack.add_child(action)
	folio.add_child(text_stack)
	return folio

static func ritual_button(app, title: String, callback: Callable, quiet: bool = false) -> Button:
	var button: Button = app.button(title, callback)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("3a292a") if quiet else Color("873b3a")
	normal.border_color = Color("92644d")
	normal.set_border_width_all(3)
	normal.set_content_margin_all(8)
	var hover: StyleBoxFlat = normal.duplicate()
	hover.bg_color = Color("59403b") if quiet else Color("a64b42")
	var pressed: StyleBoxFlat = normal.duplicate()
	pressed.bg_color = Color("2a2025")
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_color_override("font_color", Color("e7cfaa"))
	button.add_theme_color_override("font_hover_color", Color("fff0cc"))
	return button

class Seal extends Control:
	func _draw() -> void:
		_draw_wax(Vector2(20, 22))
	func _draw_wax(center: Vector2) -> void:
		var red := Color("9e3e39")
		draw_colored_polygon(PackedVector2Array([center+Vector2(-12,-19),center+Vector2(10,-19),center+Vector2(18,-8),center+Vector2(15,12),center+Vector2(0,21),center+Vector2(-15,12),center+Vector2(-19,-8)]), red)
		draw_rect(Rect2(center + Vector2(-10, -7), Vector2(18, 3)), Color("e3aa6b"))
		draw_rect(Rect2(center + Vector2(-5, 0), Vector2(9, 3)), Color("e3aa6b"))
		draw_rect(Rect2(center + Vector2(-10, 7), Vector2(18, 3)), Color("e3aa6b"))

class FolioButton extends Button:
	func _draw() -> void:
		var bounds := Rect2(Vector2(2, 3), size - Vector2(7, 8))
		var paper_color := Color("c8ad77") if is_hovered() else Color("d4bd8c")
		draw_rect(bounds, Color("261b22"))
		draw_rect(bounds.grow(-4), Color("57343a"))
		draw_rect(bounds.grow(-7), paper_color)
		# Pixel nicks, charred corners and sulphur sparks.
		for corner in [Vector2(bounds.position.x + 8, bounds.position.y + 8), Vector2(bounds.end.x - 14, bounds.position.y + 8), Vector2(bounds.position.x + 8, bounds.end.y - 13), Vector2(bounds.end.x - 14, bounds.end.y - 13)]:
			draw_rect(Rect2(corner, Vector2(6, 5)), Color("734346"))
		draw_rect(Rect2(bounds.position + Vector2(17, bounds.size.y - 15), Vector2(32, 2)), Color("825044"))
		draw_rect(Rect2(bounds.position + Vector2(46, 12), Vector2(13, 2)), Color("915146"))
		draw_rect(Rect2(bounds.position + Vector2(57, 14), Vector2(3, 5)), Color("915146"))
		draw_rect(Rect2(bounds.end - Vector2(77, 25), Vector2(21, 2)), Color("915146"))
		draw_rect(Rect2(bounds.end - Vector2(60, 23), Vector2(3, 7)), Color("915146"))
		draw_rect(Rect2(Vector2(size.x - 38, 12), Vector2(4, 4)), Color("f0b66e"))
		draw_rect(Rect2(Vector2(size.x - 19, 22), Vector2(3, 3)), Color("e0784d"))
		draw_rect(Rect2(Vector2(size.x - 32, 27), Vector2(3, 3)), Color("f0b66e"))
		var c := Vector2(size.x - 30, 53)
		draw_colored_polygon(PackedVector2Array([c+Vector2(-12,-19),c+Vector2(10,-19),c+Vector2(18,-8),c+Vector2(15,12),c+Vector2(0,21),c+Vector2(-15,12),c+Vector2(-19,-8)]), Color("9e3e39"))
		draw_rect(Rect2(c + Vector2(-10, -7), Vector2(18, 3)), Color("e3aa6b"))
		draw_rect(Rect2(c + Vector2(-5, 0), Vector2(9, 3)), Color("e3aa6b"))

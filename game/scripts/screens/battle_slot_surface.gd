extends Control
## Non-interactive tabletop engraving. Ready builds child primitives so duplicate(0)
## can copy the rendered state during combat playback even without script cloning.

@export var occupied := false
@export var enemy_side := false
@export var high_contrast := false
@export var accent := Color("c49bc0")
@export var trim := Color("6e5274")

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ink := accent if high_contrast else accent.darkened(0.12)
	var groove := trim.lightened(0.1)
	_add_corner(0.0, 0.0, 1.0, 1.0, groove)
	_add_corner(1.0, 0.0, -1.0, 1.0, groove)
	_add_corner(0.0, 1.0, 1.0, -1.0, groove)
	_add_corner(1.0, 1.0, -1.0, -1.0, groove)
	_add_direction_mark(ink)
	if occupied:
		_add_rim(trim.lightened(0.18))
		_add_rivet(0.0, 1.0, trim.lightened(0.2))
		_add_rivet(1.0, -1.0, trim.lightened(0.2))

func _add_corner(anchor_x: float, anchor_y: float, x_sign: float, y_sign: float, color: Color) -> void:
	var tick_color := color
	tick_color.a = 0.76 if high_contrast else 0.42
	var length := 8.0 if high_contrast else 7.0
	var thickness := 2.0 if high_contrast else 1.0
	_add_bar(Vector2(anchor_x, anchor_y), Vector2(4.0 * x_sign, 4.0 * y_sign), Vector2(length, thickness), tick_color, x_sign, y_sign)
	_add_bar(Vector2(anchor_x, anchor_y), Vector2(4.0 * x_sign, 4.0 * y_sign), Vector2(thickness, length), tick_color, x_sign, y_sign)

func _add_bar(anchor: Vector2, offset: Vector2, dimensions: Vector2, color: Color, x_sign: float, y_sign: float) -> void:
	var bar := ColorRect.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.color = color
	bar.anchor_left = anchor.x
	bar.anchor_top = anchor.y
	bar.anchor_right = anchor.x
	bar.anchor_bottom = anchor.y
	bar.offset_left = offset.x if x_sign > 0.0 else offset.x - dimensions.x
	bar.offset_top = offset.y if y_sign > 0.0 else offset.y - dimensions.y
	bar.offset_right = bar.offset_left + dimensions.x
	bar.offset_bottom = bar.offset_top + dimensions.y
	add_child(bar)

func _add_direction_mark(color: Color) -> void:
	var mark_color := color
	mark_color.a = 0.68 if high_contrast else 0.3
	var edge_y := 0.0 if not enemy_side else 1.0
	for band in range(3):
		var width := 6.0 - float(band) * 2.0 if enemy_side else 2.0 + float(band) * 2.0
		var bar := ColorRect.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.color = mark_color
		bar.anchor_left = 0.5
		bar.anchor_right = 0.5
		bar.anchor_top = edge_y
		bar.anchor_bottom = edge_y
		bar.offset_left = -width * 0.5
		bar.offset_right = width * 0.5
		var y_offset := 2.0 + float(band) if not enemy_side else -4.0 + float(band)
		bar.offset_top = y_offset if not enemy_side else y_offset - 1.0
		bar.offset_bottom = bar.offset_top + 1.0
		add_child(bar)

func _add_rim(color: Color) -> void:
	var rim := Panel.new()
	rim.name = "OccupiedRim"
	rim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = color
	style.border_color.a = 0.5 if high_contrast else 0.24
	style.set_border_width_all(1)
	rim.add_theme_stylebox_override("panel", style)
	add_child(rim)

func _add_rivet(anchor_x: float, horizontal_sign: float, color: Color) -> void:
	var rivet := ColorRect.new()
	rivet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rivet.color = color
	rivet.color.a = 0.72 if high_contrast else 0.48
	rivet.anchor_left = anchor_x
	rivet.anchor_right = anchor_x
	rivet.anchor_top = 0.5
	rivet.anchor_bottom = 0.5
	rivet.offset_left = 4.0 if horizontal_sign > 0.0 else -6.0
	rivet.offset_right = rivet.offset_left + 2.0
	rivet.offset_top = -1.0
	rivet.offset_bottom = 1.0
	add_child(rivet)

extends Control
## Visual-only green healing crosses. Uses a private seeded RNG and never reads Run.

signal arrived

const PARTICLE_COLOR := Color("73f08e")
const FONT_SIZE := 20
const MIN_COUNT := 3
const MAX_COUNT := 6
const FLIGHT_MIN := 0.34
const FLIGHT_MAX := 0.52

var _tweens: Array[Tween] = []
var _remaining := 0
var _completed := false
var source_rect := Rect2()
var destination := Vector2.ZERO
var vital_owner := ""
var start_points: Array[Vector2] = []
var path_control_points: Array[Vector2] = []

func start(source_rect: Rect2, destination: Vector2, owner: String, seed_value: int) -> void:
	self.source_rect=source_rect
	self.destination=destination
	vital_owner=owner
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_remaining = rng.randi_range(MIN_COUNT, MAX_COUNT)
	var direction := -1.0 if owner == "board" else 1.0
	for index in range(_remaining):
		var particle := Label.new()
		particle.text = "+"
		particle.add_theme_color_override("font_color", PARTICLE_COLOR)
		particle.add_theme_font_size_override("font_size", FONT_SIZE)
		particle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		particle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		particle.size = Vector2(24, 24)
		particle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(particle)
		var start_point := Vector2(
			rng.randf_range(source_rect.position.x, source_rect.end.x),
			rng.randf_range(source_rect.position.y, source_rect.end.y)
		)
		start_points.append(start_point)
		particle.position = start_point - particle.size * 0.5
		var control := (start_point + destination) * 0.5
		control.x += rng.randf_range(-42.0, 42.0)
		control.y += direction * rng.randf_range(65.0, 125.0)
		path_control_points.append(control)
		var duration := rng.randf_range(FLIGHT_MIN, FLIGHT_MAX)
		var tween := create_tween()
		_tweens.append(tween)
		tween.tween_method(func(progress: float) -> void:
			particle.position = _bezier(start_point, control, destination, progress) - particle.size * 0.5,
			0.0, 1.0, duration)
		tween.parallel().tween_property(particle, "modulate:a", 0.0, duration)
		tween.finished.connect(_particle_arrived)

func _bezier(start_point: Vector2, control: Vector2, end_point: Vector2, progress: float) -> Vector2:
	var inverse := 1.0 - progress
	return inverse * inverse * start_point + 2.0 * inverse * progress * control + progress * progress * end_point

func _particle_arrived() -> void:
	if _completed:
		return
	_remaining -= 1
	if _remaining <= 0:
		_completed = true
		arrived.emit()

func cancel() -> void:
	if _completed:
		return
	_completed = true
	for tween in _tweens:
		if is_instance_valid(tween) and tween.is_running():
			tween.kill()
	_tweens.clear()
	arrived.emit()
	queue_free()

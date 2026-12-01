extends VBoxContainer
class_name BattleVitals

signal settled

const CHASE_RATE := 3.6
const MIN_HP_PER_SECOND := 1.2
const SNAP_DISTANCE := 0.03
const BOARD_COLOR := Color("8fcf91")
const ENEMY_COLOR := Color("efa07d")
const TRACK_COLOR := Color("101a2a")

var _bars: Dictionary = {}
var _labels: Dictionary = {}
var _shown: Dictionary = {}
var _targets: Dictionary = {}
var _max_values: Dictionary = {}
var _reduce_motion := false
var _built := false
var _transition_active := false

func setup(app: Variant, player_hp: int, max_hp: int, enemy_hp: int, enemy_maxhp: int) -> void:
	var was_built := _built
	if not _built:
		add_theme_constant_override("separation", 2)
		var text_scale := _text_scale(app)
		_create_owner_row("enemy", "敌方生命", ENEMY_COLOR, text_scale)
		_create_owner_row("board", "我方生命", BOARD_COLOR, text_scale)
		_built = true
	_reduce_motion = _uses_reduced_motion(app)
	_set_maximum("board", max_hp)
	_set_maximum("enemy", enemy_maxhp)
	show_values(player_hp, enemy_hp, was_built)

func set_vital_owner(owner: String, value: int, smooth: bool = true) -> void:
	if not _targets.has(owner): return
	var target := clampf(float(value), 0.0, float(_max_values[owner]))
	_targets[owner] = target
	if not smooth or _reduce_motion:
		_shown[owner] = target
		_render_value(owner, target)
	elif not is_equal_approx(float(_shown[owner]), target):
		_transition_active = true
	if _transition_active and is_settled():
		_finish_settled_transition()

func show_values(player: int, enemy: int, smooth: bool = true) -> void:
	set_vital_owner("board", player, smooth)
	set_vital_owner("enemy", enemy, smooth)

func anchor_for(owner: String) -> Vector2:
	if not _bars.has(owner): return Vector2.ZERO
	var bar: ProgressBar = _bars[owner]
	return bar.get_global_rect().get_center()

func is_settled() -> bool:
	for owner in _targets:
		if absf(float(_targets[owner]) - float(_shown[owner])) >= SNAP_DISTANCE:
			return false
	return true

static func _chase_step(current: float, target: float, delta: float) -> float:
	var gap := target - current
	var factor := 1.0 - exp(-CHASE_RATE * delta)
	var exponential_step := absf(gap) * factor
	var minimum_step := MIN_HP_PER_SECOND * delta
	var step := minf(absf(gap), maxf(exponential_step, minimum_step))
	var next_value := current + signf(gap) * step
	return target if absf(target - next_value) < SNAP_DISTANCE else next_value
func _process(delta: float) -> void:
	if not _transition_active: return
	for owner in _targets:
		var target := float(_targets[owner])
		var current := float(_shown[owner])
		var next_value := _chase_step(current, target, delta)
		_shown[owner] = next_value
		_render_value(owner, next_value)
	if is_settled():
		_finish_settled_transition()

func _finish_settled_transition() -> void:
	for owner in _targets:
		_shown[owner] = _targets[owner]
		_render_value(owner, float(_targets[owner]))
	var should_emit := _transition_active
	_transition_active = false
	if should_emit:
		settled.emit()

func _create_owner_row(owner: String, title: String, tint: Color, text_scale: float) -> void:
	var row := HBoxContainer.new()
	row.name = "EnemyVitalsRow" if owner == "enemy" else "BoardVitalsRow"
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value_label := Label.new()
	value_label.name = "EnemyValue" if owner == "enemy" else "BoardValue"
	value_label.text = "%s 0/1" % title
	value_label.custom_minimum_size.x = 132.0 * text_scale
	value_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_label.add_theme_color_override("font_color", tint)
	value_label.add_theme_font_size_override("font_size", roundi(16.0 * text_scale))
	row.add_child(value_label)
	var bar := ProgressBar.new()
	bar.name = "EnemyBar" if owner == "enemy" else "BoardBar"
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.value = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("background", _progress_style(TRACK_COLOR))
	bar.add_theme_stylebox_override("fill", _progress_style(tint))
	row.add_child(bar)
	add_child(row)
	_bars[owner] = bar
	_labels[owner] = value_label
	_shown[owner] = 0.0
	_targets[owner] = 0.0
	_max_values[owner] = 1

func _progress_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(2)
	return style

func _set_maximum(owner: String, maximum: int) -> void:
	var safe_maximum := maxi(1, maximum)
	_max_values[owner] = safe_maximum
	var bar: ProgressBar = _bars[owner]
	var shown := minf(float(_shown[owner]), float(safe_maximum))
	var target := minf(float(_targets[owner]), float(safe_maximum))
	bar.max_value = safe_maximum
	_shown[owner] = shown
	_targets[owner] = target
	_render_value(owner, shown)

func _render_value(owner: String, current: float) -> void:
	var bar: ProgressBar = _bars[owner]
	bar.value = clampf(current, 0.0, bar.max_value)
	var title := "我方生命" if owner == "board" else "敌方生命"
	_labels[owner].text = "%s %d/%d" % [title, roundi(bar.value), int(_max_values[owner])]

func _uses_reduced_motion(app: Variant) -> bool:
	if app == null or not is_instance_valid(app): return false
	if not "profile" in app: return false
	var profile: Variant = app.get("profile")
	if profile == null or not profile is Object: return false
	var data: Variant = profile.get("data")
	if not data is Dictionary: return false
	var settings: Variant = data.get("settings", {})
	return settings is Dictionary and bool(settings.get("reduced_motion", false))

func _text_scale(app: Variant) -> float:
	if app == null or not is_instance_valid(app): return 1.0
	if not "profile" in app: return 1.0
	var profile: Variant = app.get("profile")
	if profile == null or not profile is Object: return 1.0
	var data: Variant = profile.get("data")
	if not data is Dictionary: return 1.0
	var settings: Variant = data.get("settings", {})
	return clampf(float(settings.get("text_scale", 1.0)), 0.75, 2.0) if settings is Dictionary else 1.0








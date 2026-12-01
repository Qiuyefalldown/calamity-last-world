extends Node

const Catalog = preload("res://scripts/catalog.gd")
const DRAG_THRESHOLD := 18.0
const HORIZONTAL_THRESHOLD := 16.0
var app: Control
var reduced_motion := false
var active := false
var touch_mode := false
var touch_index := -1
var origin := Vector2.ZERO
var last := Vector2.ZERO
var source_rect := Rect2()
var target: Control
var ghost: Control
var shadow: Panel
var kind := ""
var index := -1
var lane := -1
var card_id := ""
var gesture := "idle"
var ghost_angle_speed := 0.0
var lift_height:=10.0
var lift_speed:=0.0
var pointer_speed := Vector2.ZERO
var last_event_usec := 0
var active_touches := {}
var canceled_multitouch := false
var dispatching_action := false
var started_msec := 0

func setup(owner: Control, low_motion: bool) -> void:
	app = owner
	reduced_motion = low_motion

func prepare_for_render() -> void:
	if active and not dispatching_action: cancel_current()

func _input(event: InputEvent) -> void:
	var event_viewport := get_viewport()
	if active and (app == null or app.page != "game" or app.run.state.phase != "battle"):
		cancel_current()
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			active_touches[event.index] = true
			if active and touch_mode and event.index != touch_index:
				_cancel()
				canceled_multitouch = true
			if canceled_multitouch and event_viewport != null: event_viewport.set_input_as_handled()
		else:
			active_touches.erase(event.index)
			if canceled_multitouch:
				if active_touches.is_empty(): canceled_multitouch = false
				if event_viewport != null: event_viewport.set_input_as_handled()
			elif active and touch_mode and event.index == touch_index:
				if event_viewport != null: event_viewport.set_input_as_handled()
				if event.canceled: cancel_current()
				else: _end(event.position)
		return
	if event is InputEventScreenDrag:
		if active and touch_mode and event.index == touch_index:
			if event_viewport != null: event_viewport.set_input_as_handled()
			_move(event.position)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.device == InputEvent.DEVICE_ID_EMULATION or Time.get_ticks_msec() < _mouse_block_until(): return
		if active and not touch_mode:
			if event_viewport != null: event_viewport.set_input_as_handled()
			if not event.pressed: _end(event.position)
		return
	if event is InputEventMouseMotion and active and not touch_mode:
		if event_viewport != null: event_viewport.set_input_as_handled()
		_move(event.position)

func attach(control: Control, gesture_kind: String, value: int, id: String = "") -> void:
	control.gui_input.connect(func(event): _begin_from_gui(control, event, gesture_kind, value, id))

func _begin_from_gui(control: Control, event: InputEvent, gesture_kind: String, value: int, id: String) -> void:
	if app.animating or app.page!="game" or app.run.state.phase!="battle": return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and gesture_kind in ["enemy", "ally", "unit"]:
		_inspect_slot(gesture_kind, value, id)
		control.accept_event()
		return
	if event is InputEventScreenTouch and event.pressed:
		if active: _cancel(); return
		_begin(control, gesture_kind, value, id, _to_global(control, event.position), true, event.index)
		control.accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if event.device == InputEvent.DEVICE_ID_EMULATION or Time.get_ticks_msec() < _mouse_block_until() or active: return
		_begin(control, gesture_kind, value, id, _to_global(control, event.position), false, -1)
		control.accept_event()

func _begin(control: Control, gesture_kind: String, value: int, id: String, point: Vector2, is_touch: bool, finger: int) -> void:
	active = true
	touch_mode = is_touch
	touch_index = finger
	origin = point
	last = point
	target = control
	source_rect = control.get_global_rect()
	kind = gesture_kind
	index = value if gesture_kind in ["card", "overlay"] else -1
	lane = value if gesture_kind != "card" else -1
	card_id = id
	gesture = "pending"
	started_msec = Time.get_ticks_msec()
	last_event_usec = Time.get_ticks_usec()
	pointer_speed = Vector2.ZERO
	ghost_angle_speed=0.0
	lift_height=10.0
	lift_speed=0.0
	if is_touch: app.set("gesture_mouse_block_until", Time.get_ticks_msec() + 700)

func _to_global(control: Control, point: Vector2) -> Vector2:
	return control.get_global_transform_with_canvas() * point

func _move(point: Vector2) -> void:
	if not active or not is_instance_valid(target): return
	var move_delta := point - last
	var now := Time.get_ticks_usec()
	var elapsed := maxf(0.001, float(now - last_event_usec) / 1000000.0)
	pointer_speed = (point - last) / elapsed
	last_event_usec = now
	last = point
	var delta := point - origin
	if gesture == "pending": gesture = classify(delta, kind)
	if gesture == "drag":
		_ensure_ghost(point)
		if is_instance_valid(ghost):
			ghost.global_position = point - ghost.size / 2.0
			if not reduced_motion:
				ghost_angle_speed = clampf(pointer_speed.x / 1600.0, -0.6, 0.6)
				ghost.scale = Vector2.ONE * 1.06
			if is_instance_valid(shadow): shadow.global_position = ghost.global_position + Vector2(5, 9)
	elif gesture == "scroll":
		var scroll := _scroll_ancestor(target)
		if scroll != null: scroll.scroll_horizontal = maxi(0, int(scroll.scroll_horizontal - move_delta.x))

func _process(delta: float) -> void:
	if not active or reduced_motion or not is_instance_valid(ghost): return
	var safe_delta := clampf(delta, 0.0, 0.05)
	pointer_speed *= exp(-safe_delta * 8.0)
	var target_angle := clampf(pointer_speed.x / 2400.0, -0.12, 0.12)
	var acceleration := (target_angle - ghost.rotation) * 75.0 - ghost_angle_speed * 14.0
	ghost_angle_speed += acceleration * safe_delta
	ghost.rotation = clampf(ghost.rotation + ghost_angle_speed * safe_delta, -0.16, 0.16)
	var desired_lift=10.0+8.0*clampf(pointer_speed.length()/1600.0,0,1)
	lift_speed+=((desired_lift-lift_height)*75.0-lift_speed*14.0)*safe_delta
	lift_height=clampf(lift_height+lift_speed*safe_delta,6.0,22.0)
	ghost.global_position=last-ghost.size/2.0-Vector2(0,lift_height)
	ghost.scale=Vector2.ONE*(1.0+lift_height/180.0)
	if is_instance_valid(shadow):
		shadow.global_position=last-shadow.size/2.0+Vector2(5,7)
		shadow.scale=Vector2.ONE*(1.0-lift_height/180.0)
		shadow.modulate.a=clampf(0.9-lift_height/70.0,0.45,0.9)

func _ensure_ghost(point: Vector2) -> void:
	if is_instance_valid(ghost): return
	var size := target.size if kind == "card" else Vector2(154, 216)
	var definition: Dictionary
	if kind == "card":
		definition = app.run.hand_card_definition(index)
	elif kind == "overlay":
		var snapshot: Dictionary = app.run.fusion_lane_snapshot(lane)
		var overlays: Array = snapshot.get("overlays", [])
		if index < 0 or index >= overlays.size(): return
		var overlay: Dictionary = overlays[index]
		definition = app.run.card_definition(card_id, "", bool(overlay.get("inherited", false)))
		if overlay.get("source", "") == "board" and overlay.get("unit", null) is Dictionary:
			var saved_unit: Dictionary = overlay.unit
			definition.atk = int(saved_unit.get("atk", definition.get("atk", 0)))
			definition.hp = int(saved_unit.get("hp", definition.get("hp", 0)))
	elif kind == "unit":
		definition = app.run.card_definition(card_id, "", bool(app.run.state.battle.board[lane].get("inherited", false)))
		var field_unit = app.run.state.battle.board[lane]
		definition.atk = field_unit.atk
		definition.hp = field_unit.hp
	else:
		definition = app.run.card_definition(card_id)
	ghost = app.make_card(card_id, size, false, definition)
	ghost.name = "DragGhost"
	ghost.set_as_top_level(true)
	ghost.size = size
	ghost.custom_minimum_size = size
	ghost.global_position = point - size / 2.0
	ghost.z_index = 200
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	app.fx.add_child(ghost)
	ghost.propagate_call("set_mouse_filter", [Control.MOUSE_FILTER_IGNORE])
	target.modulate.a = 0.22
	shadow = Panel.new()
	shadow.name = "DragShadow"
	shadow.set_as_top_level(true)
	shadow.size = size
	shadow.global_position = ghost.global_position + Vector2(5, 9)
	shadow.z_index = 199
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow.add_theme_stylebox_override("panel", _shadow_style())
	app.fx.add_child(shadow)

func _end(point: Vector2) -> void:
	if not active:
		return
	last = point
	var was_drag := gesture == "drag"
	var accepted := false
	# Commands below may synchronously call app.render(). During this release,
	# this controller owns the ghost until it hands the landing to its tween.
	dispatching_action = true
	if was_drag:
		accepted = _drop(_find_destination(point), point)
	elif gesture == "pending":
		if kind == "enemy" and Time.get_ticks_msec() - started_msec >= 420:
			_inspect_slot(kind, lane, card_id)
		else:
			_activate_tap(point)
	dispatching_action = false
	if was_drag and is_instance_valid(ghost):
		_settle_ghost(accepted, point)
	else:
		_clean_visuals()
	_clear()

func _drop(destination: Dictionary, point: Vector2) -> bool:
	if destination.is_empty():
		return false
	if kind == "overlay":
		if destination.get("kind", "") != "hand": return false
		var removed: Dictionary = app.run.fusion_remove(lane, index)
		if not bool(removed.get("success", false)):
			_show_fusion_failure(removed)
			return false
		app.changed()
		return true
	if kind == "fusion_candidate":
		return false
	if destination.get("kind", "") != "slot" or not _valid_drop(destination): return false
	var target_lane: int = destination.lane
	var target_is_enemy: bool = destination.enemy
	if kind == "card":
		if not target_is_enemy and app.run.state.battle.board[target_lane] != null and Catalog.target_side(card_id) == "empty":
			var staged: Dictionary = app.run.fusion_drop_hand(target_lane, index)
			if bool(staged.get("success", false)):
				app.changed()
				if str(staged.get("kind", "")) == "choose": app.call_deferred("open_fusion_choices",target_lane)
				return true
			_show_fusion_failure(staged)
			return false
		app.selected_origin = point
		app.selected = index
		app.mode = "play"
		return app.choose_lane(target_lane, target_is_enemy)
	if kind == "unit" and not target_is_enemy:
		if app.run.state.battle.board[target_lane] != null:
			var staged: Dictionary = app.run.fusion_drop_unit(lane, target_lane)
			if bool(staged.get("success", false)):
				app.changed()
				if str(staged.get("kind", "")) == "choose": app.call_deferred("open_fusion_choices",target_lane)
				return true
			if not bool(staged.get("fallback_move", false)):
				_show_fusion_failure(staged)
				return false
		if app.run.move_unit(lane, target_lane):
			app.changed()
			return true
		app.message = "本回合已经换位过。"
		app.render()
	return false

func _show_fusion_failure(result: Dictionary) -> void:
	var reason := str(result.get("reason", ""))
	match reason:
		"not_enough_energy": app.message = "行动不足：无法支付这张材料牌的费用。"
		"hand_reservation": app.message = "先腾出手牌位：叠放材料需要预留回手空间。"
		"source_lane_stacked": app.message = "先取回源牌上叠放的材料，再移动这张牌。"
		"not_candidate": app.message = "这组材料暂不符合任何融合配方。"
		_:
			app.message = "暂时无法叠放这张牌。"
	app.render()

func _activate_tap(point: Vector2) -> void:
	if kind == "fusion_candidate":
		if app.run.has_method("fusion_choose"):
			var result: Dictionary = app.run.fusion_choose(lane, card_id)
			if bool(result.get("success", false)):
				app.changed()
			else:
				app.message = "融合候选已失效，请重新选择材料。"
				app.render()
		return
	if kind == "card":
		if app.selected == index:
			app.show_card_details(card_id)
			return
		app.selected = index
		app.mode = "play"
		app.selected_origin = point
		var definition: Dictionary = app.run.hand_card_definition(index)
		app.message = "已选「%s」· %d 费；上拖出牌，或点目标列。" % [definition.name, definition.cost]
		app.render()
	elif kind in ["enemy", "ally", "unit"]:
		if kind == "enemy" and app.selected >= 0 and app.selected < app.run.state.battle.hand.size() and app.mode == "play":
			var selected_id := str(app.run.state.battle.hand[app.selected])
			if Catalog.target_side(selected_id) != "enemy":
				_inspect_slot(kind, lane, card_id)
				return
		app.choose_lane(lane, kind == "enemy")

func _inspect_slot(slot_kind: String, slot_lane: int, id: String) -> void:
	var data: Variant = app.run.state.battle.enemy[slot_lane] if slot_kind == "enemy" else app.run.state.battle.board[slot_lane]
	if not data is Dictionary: return
	var card_id := str(data.get("id", id))
	if card_id.is_empty(): return
	app.selected = -1
	app.mode = ""
	app.show_card_details(card_id)

func _settle_ghost(accepted: bool, point: Vector2) -> void:
	var ghost_ref := ghost
	var shadow_ref := shadow
	var destination := point - ghost.size / 2.0 if accepted else source_rect.get_center() - ghost.size / 2.0
	var tween := ghost_ref.create_tween()
	if not reduced_motion:
		tween.set_trans(Tween.TRANS_ELASTIC if not accepted else Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(ghost_ref, "global_position", destination, 0.36)
		tween.parallel().tween_property(ghost_ref, "rotation", 0.0, 0.30)
		tween.parallel().tween_property(ghost_ref, "scale", Vector2(0.72, 0.72) if accepted else Vector2.ONE, 0.36)
	else:
		tween.tween_property(ghost_ref, "global_position", destination, 0.12)
	tween.finished.connect(ghost_ref.queue_free)
	if is_instance_valid(shadow_ref): tween.finished.connect(shadow_ref.queue_free)
	# The visual nodes now own the landing animation, so a new drag can start.
	ghost=null
	shadow=null

func _clean_visuals() -> void:
	if is_instance_valid(ghost): ghost.queue_free()
	if is_instance_valid(shadow): shadow.queue_free()
	ghost = null
	shadow = null

func _find_destination(point: Vector2) -> Dictionary:
	if kind == "overlay":
		var hand_scroll := app.find_child("HandScroll", true, false) as Control
		if hand_scroll != null and hand_scroll.get_global_rect().has_point(point):
			return {"kind": "hand"}
	for slot_lane in range(app.enemy_slots.size()):
		if app.enemy_slots[slot_lane].get_global_rect().has_point(point):
			return {"kind": "slot", "lane": slot_lane, "enemy": true}
	for slot_lane in range(app.ally_slots.size()):
		if app.ally_slots[slot_lane].get_global_rect().has_point(point):
			return {"kind": "slot", "lane": slot_lane, "enemy": false}
	return {}

func _valid_drop(destination: Dictionary) -> bool:
	var target_lane: int = destination.lane
	var is_enemy: bool = destination.enemy
	if kind == "unit":
		return not is_enemy and target_lane != lane
	if kind != "card":
		return false
	match Catalog.target_side(card_id):
		"enemy": return is_enemy and app.run.state.battle.enemy[target_lane] != null
		"ally": return not is_enemy and app.run.state.battle.board[target_lane] != null
		"empty": return not is_enemy
		"self": return not is_enemy
	return false

static func classify(delta: Vector2, source_kind: String) -> String:
	if source_kind == "card" and delta.y < -DRAG_THRESHOLD and absf(delta.y) > absf(delta.x): return "drag"
	if source_kind == "card" and absf(delta.x) > HORIZONTAL_THRESHOLD and absf(delta.x) > absf(delta.y): return "scroll"
	if source_kind == "fusion_candidate" and absf(delta.x) > HORIZONTAL_THRESHOLD and absf(delta.x) > absf(delta.y): return "scroll"
	if source_kind in ["unit", "overlay"] and delta.length() > DRAG_THRESHOLD: return "drag"
	return "pending"

func _scroll_ancestor(node: Node) -> ScrollContainer:
	var parent := node.get_parent()
	while parent != null:
		if parent is ScrollContainer: return parent
		parent = parent.get_parent()
	return null

func _mouse_block_until() -> int:
	return int(app.get("gesture_mouse_block_until"))

func cancel_current() -> void:
	if dispatching_action:
		return
	_clean_visuals()
	_clear()

func _cancel() -> void:
	cancel_current()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		cancel_current()

func _exit_tree() -> void:
	cancel_current()

func _clear() -> void:
	if is_instance_valid(target):
		target.modulate.a = 1.0
	active = false
	touch_mode = false
	touch_index = -1
	gesture = "idle"
	target = null

func _shadow_style() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0.4)
	box.shadow_color = Color(0, 0, 0, 0.7)
	box.shadow_size = 16
	return box



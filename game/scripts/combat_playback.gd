extends Control
## Replays resolved combat and vital changes without changing battle state.
signal finished
signal impact(event: Dictionary, point: Vector2)
signal phase_started(phase: String)
signal owner_hit(amount: int)
const Slot=preload("res://scripts/screens/battle_slot.gd")
const HealingParticles=preload("res://scripts/healing_particles.gd")
const LIFT_SECONDS=0.09
const STRIKE_SECONDS=0.14
const CONTACT_SECONDS=0.05
const RETURN_SECONDS=0.16
var completed=false
var cancelled=false
var phase="idle"
var app
var events: Array=[]
var cursor=0
var originals: Array=[]
var slots={"board":[],"enemy":[]}
var rectangles={"board":[],"enemy":[]}
var ghost: Control
var shadow: Panel
var tween: Tween
var healing_fx: Array=[]
var waiting_for_vitals=false
var visual_rng := RandomNumberGenerator.new()

func configure(owner, allies: Array, enemies: Array) -> void:
 app=owner
 visual_rng.seed=Time.get_ticks_usec()+get_instance_id()
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 mouse_filter=Control.MOUSE_FILTER_STOP
 for side in ["board","enemy"]:
  for original in (allies if side=="board" else enemies):
   var rect=original.get_global_rect()
   rect.position=get_global_transform().affine_inverse()*rect.position
   rectangles[side].append(rect)
   var view=original.duplicate(0) as Control
   _place_view(view,rect)
   slots[side].append(view)
   originals.append({"node":original,"alpha":original.modulate.a})
   original.modulate.a=0.0

func _place_view(view: Control, rect: Rect2) -> void:
 add_child(view)
 view.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
 view.custom_minimum_size=rect.size
 view.size=rect.size
 view.position=rect.position
 view.mouse_filter=Control.MOUSE_FILTER_IGNORE

func start(sequence: Array) -> void:
 events=[]
 for event in sequence:
  if not event is Dictionary:
   continue
  var steps := _valid_vital_steps(event)
  var unit_steps := _valid_unit_vital_steps(event)
  var kind := str(event.get("kind", "attack"))
  var attack_damage := int(event.get("damage_dealt", 0))
  if (kind == "attack" and attack_damage > 0) or not steps.is_empty() or not unit_steps.is_empty() or kind in ["status", "affliction_tick"]:
   events.append(event.duplicate(true))
 cursor=0
 _prime_vitals()
 _next()

func _valid_vital_steps(event: Dictionary) -> Array:
 var result: Array=[]
 var steps: Variant=event.get("vital_steps", [])
 if not steps is Array:
  return result
 for step in steps:
  if not step is Dictionary:
   continue
  if not str(step.get("owner", "")) in ["board", "enemy"] or not str(step.get("kind", "")) in ["damage", "heal"]:
   continue
  var valid_numbers := true
  for key in ["before", "after", "amount", "source_lane"]:
   var value: Variant=step.get(key)
   if not (value is int or value is float) or not is_finite(float(value)) or floor(float(value)) != float(value):
    valid_numbers=false
    break
  if not valid_numbers or int(step.amount) <= 0 or int(step.source_lane) < -1:
   continue
  if not str(step.get("source_side", "")) in ["", "board", "enemy", "hand"]:
   continue
  if (step.kind == "damage" and int(step.after) >= int(step.before)) or (step.kind == "heal" and int(step.after) <= int(step.before)):
   continue
  result.append(step)
 return result

func _valid_unit_vital_steps(event: Dictionary) -> Array:
 var result: Array = []
 var steps: Variant = event.get("unit_vital_steps", [])
 if not steps is Array:
  return result
 for step in steps:
  if not step is Dictionary:
   continue
  if str(step.get("side", "")) not in ["board", "enemy"] or str(step.get("kind", "")) not in ["heal", "loss"]:
   continue
  var numeric_fields_valid := true
  for key in ["lane", "before", "after", "amount", "source_lane"]:
   var value: Variant = step.get(key, null)
   if not (value is int or value is float) or not is_finite(float(value)) or floor(float(value)) != float(value):
    numeric_fields_valid = false
    break
  if not numeric_fields_valid:
   continue
  if int(step.lane) < 0 or int(step.amount) <= 0:
   continue
  var source_side := str(step.get("source_side", ""))
  if source_side not in ["", "board", "enemy"]:
   continue
  if int(step.source_lane) < -1:
   continue
  if step.kind == "heal" and int(step.after) <= int(step.before):
   continue
  if step.kind == "loss" and int(step.after) >= int(step.before):
   continue
  if step.get("target_id", "") is String and not str(step.get("target_id", "")).is_empty():
   result.append(step)
 return result

func _prime_vitals() -> void:
 var vitals = _vitals()
 if vitals == null:
  return
 var primed := {}
 for event in events:
  for step in _valid_vital_steps(event):
   var owner := str(step.owner)
   if primed.has(owner):
    continue
   vitals.set_vital_owner(owner, int(step.before), false)
   primed[owner]=true

func _vitals():
 if app == null or not is_instance_valid(app) or not "battle_vitals" in app:
  return null
 return app.get("battle_vitals")

func _next() -> void:
 if completed:return
 _clear_moving_card()
 if cursor>=events.size():_finish();return
 var event: Dictionary=events[cursor]
 var steps := _valid_vital_steps(event)
 var unit_steps := _valid_unit_vital_steps(event)
 var is_attack := str(event.get("kind", "attack")) == "attack" and int(event.get("damage_dealt",0)) > 0
 if not is_attack:
  _run_vitals_event(event, steps, unit_steps)
  return
 var source_side: String=str(event.get("source_side", ""))
 var target_side: String=str(event.get("target_side", ""))
 var source_lane: int=int(event.get("source_lane", -1))
 var target_lane: int=int(event.get("target_lane", -1))
 if source_side not in slots or target_side not in slots or source_lane<0 or source_lane>=slots[source_side].size() or target_lane<0 or target_lane>=slots[target_side].size():
  _run_vitals_event(event, steps, unit_steps)
  return
 var source_rect: Rect2=rectangles[source_side][source_lane]
 var target_rect: Rect2=rectangles[target_side][target_lane]
 var source: Control=slots[source_side][source_lane]
 source.visible=false
 ghost=source.duplicate(0) as Control
 ghost.visible=true
 _place_view(ghost,source_rect)
 ghost.pivot_offset=ghost.size/2
 shadow=Panel.new()
 var ink=StyleBoxFlat.new()
 ink.bg_color=Color(0,0,0,0.38)
 shadow.add_theme_stylebox_override("panel",ink)
 _place_view(shadow,source_rect)
 move_child(shadow,ghost.get_index())
 shadow.position+=Vector2(4,7)
 var direction=(target_rect.get_center()-source_rect.get_center()).normalized()
 var source_extent=(absf(direction.x)*source_rect.size.x+absf(direction.y)*source_rect.size.y)/2
 var target_extent=(absf(direction.x)*target_rect.size.x+absf(direction.y)*target_rect.size.y)/2
 var contact=target_rect.get_center()-direction*(source_extent+target_extent-7)-source_rect.size/2
 _animate_attack(event,target_rect,source_rect,contact,source_side,source_lane)

func _animate_attack(event: Dictionary, target_rect: Rect2, source_rect: Rect2, contact: Vector2, source_side: String, source_lane: int) -> void:
 _phase("lift")
 tween=create_tween()
 tween.set_parallel(true)
 tween.tween_property(ghost,"position",source_rect.position+Vector2(0,-10),LIFT_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
 tween.tween_property(ghost,"scale",Vector2.ONE*1.055,LIFT_SECONDS)
 tween.tween_property(shadow,"position",source_rect.position+Vector2(5,15),LIFT_SECONDS)
 await tween.finished
 if completed:return
 _phase("strike")
 tween=create_tween()
 tween.set_parallel(true)
 tween.tween_property(ghost,"position",contact,STRIKE_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
 tween.tween_property(shadow,"position",contact+Vector2(5,15),STRIKE_SECONDS)
 await tween.finished
 if completed:return
 _hit(event,target_rect)
 await _play_vital_steps(event, _valid_vital_steps(event))
 if not completed:
  await _play_unit_vital_steps(event, _valid_unit_vital_steps(event))
 if completed:return
 await get_tree().create_timer(CONTACT_SECONDS).timeout
 if completed:return
 _phase("return")
 tween=create_tween()
 tween.set_parallel(true)
 tween.tween_property(ghost,"position",source_rect.position,RETURN_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
 tween.tween_property(ghost,"scale",Vector2.ONE,RETURN_SECONDS)
 tween.tween_property(shadow,"position",source_rect.position+Vector2(4,7),RETURN_SECONDS)
 await tween.finished
 if completed:return
 if is_instance_valid(slots[source_side][source_lane]):
  slots[source_side][source_lane].visible=true
 cursor+=1
 _next()

func _run_vitals_event(event: Dictionary, steps: Array, unit_steps: Array) -> void:
 _refresh_slots(_unit_vitals_before_snapshot(event, unit_steps),false)
 _run_vitals_only(event,steps,unit_steps)

func _run_vitals_only(event: Dictionary, steps: Array, unit_steps: Array) -> void:
 await _play_vital_steps(event,steps,true)
 if not completed:
  await _play_unit_vital_steps(event,unit_steps)
 if completed:return
 cursor+=1
 _next()

func _play_vital_steps(event: Dictionary, steps: Array, vitals_only: bool = false) -> void:
 var vitals = _vitals()
 if vitals == null:
  return
 for step_index in range(steps.size()):
  if completed:return
  var step: Dictionary=steps[step_index]
  var owner := str(step.owner)
  if step.kind == "heal" and not _motion_reduced():
   await _fly_healing(event,step,step_index)
   if completed:return
  vitals.set_vital_owner(owner,int(step.after),not _motion_reduced())
  if vitals_only and step.kind == "damage" and owner == "board":
   owner_hit.emit(int(step.amount))

func _fly_healing(event: Dictionary, step: Dictionary, step_index: int) -> void:
 var vitals = _vitals()
 if vitals == null:
  return
 var owner := str(step.owner)
 var lane := int(step.get("source_lane", event.get("source_lane", -1)))
 var source_side := str(step.get("source_side", event.get("source_side", owner)))
 var origin_rect := Rect2(Vector2.ZERO,Vector2.ZERO)
 if source_side == "hand":
  var hand_origin: Variant=app.get("selected_origin")
  if not hand_origin is Vector2:
   return
  var origin: Vector2=get_global_transform().affine_inverse()*hand_origin
  origin_rect=Rect2(origin-Vector2(77,108),Vector2(154,216))
 elif source_side in rectangles and lane>=0 and lane<rectangles[source_side].size():
  origin_rect=rectangles[source_side][lane]
 else:
  return
 var destination_global: Vector2=vitals.anchor_for(owner)
 var destination: Vector2=get_global_transform().affine_inverse()*destination_global
 var particles=HealingParticles.new()
 add_child(particles)
 healing_fx.append(particles)
 particles.start(origin_rect,destination,owner,int(visual_rng.randi()))
 await particles.arrived
 if is_instance_valid(particles):
  particles.queue_free()
 healing_fx.erase(particles)

func _play_unit_vital_steps(event: Dictionary, steps: Array) -> void:
 for step in steps:
  if completed:
   return
  var side := str(step.side)
  var lane := int(step.lane)
  if side not in slots or lane < 0 or lane >= slots[side].size():
   continue
  var target_view: Control = slots[side][lane]
  if not _target_identity_matches(event, step):
   continue
  var health_label := target_view.find_child("HealthValue", true, false) as Label
  if not is_instance_valid(health_label):
   continue
  health_label.text = "%d血" % int(step.before)
  if str(step.kind) == "heal" and not _motion_reduced():
   await _fly_unit_healing(step, health_label)
   if completed:
    return
  health_label.text = "%d血" % int(step.after)
  if str(step.kind) == "loss":
   var pulse := health_label.create_tween()
   pulse.tween_property(health_label, "modulate", Color(1.0, 0.48, 0.46), 0.06)
   pulse.tween_property(health_label, "modulate", Color.WHITE, 0.20)

func _target_identity_matches(event: Dictionary, step: Dictionary) -> bool:
 var side := str(step.side)
 var lane := int(step.lane)
 var after: Variant = event.get("board_after" if side == "board" else "enemy_after", [])
 if not after is Array or lane < 0 or lane >= after.size() or not after[lane] is Dictionary:
  return false
 var target_after: Dictionary = after[lane]
 var target_id := str(step.get("target_id", ""))
 var expected_uid: Variant = step.get("target_uid", null)
 if (expected_uid is int or expected_uid is float) and is_finite(float(expected_uid)) and int(expected_uid) >= 0:
  return int(target_after.get("unit_uid", -2)) == int(expected_uid)
 return not target_id.is_empty() and str(target_after.get("id", "")) == target_id

func _unit_vitals_before_snapshot(event: Dictionary, steps: Array) -> Dictionary:
 var display_event := event.duplicate(true)
 var initialized := {}
 for step in steps:
  var side := str(step.get("side", ""))
  var lane := int(step.get("lane", -1))
  var identity_key := side + ":" + str(lane)
  if initialized.has(identity_key):
   continue
  var key := "board_after" if side == "board" else "enemy_after"
  var after: Variant = display_event.get(key, [])
  if not after is Array or lane < 0 or lane >= after.size() or not after[lane] is Dictionary:
   continue
  if not _snapshot_matches_step(after[lane], step):
   continue
  after[lane]["hp"] = int(step.get("before", after[lane].get("hp", 0)))
  initialized[identity_key] = true
 return display_event

func _snapshot_matches_step(snapshot: Dictionary, step: Dictionary) -> bool:
 var expected_uid: Variant = step.get("target_uid", null)
 if (expected_uid is int or expected_uid is float) and is_finite(float(expected_uid)) and int(expected_uid) >= 0:
  return int(snapshot.get("unit_uid", -2)) == int(expected_uid)
 var target_id := str(step.get("target_id", ""))
 return not target_id.is_empty() and str(snapshot.get("id", "")) == target_id

func _fly_unit_healing(step: Dictionary, target_label: Label) -> void:
 var source_side := str(step.get("source_side", ""))
 var source_lane := int(step.get("source_lane", -1))
 if source_side not in rectangles or source_lane < 0 or source_lane >= rectangles[source_side].size():
  return
 var destination_global := target_label.get_global_rect().get_center()
 var destination: Vector2 = get_global_transform().affine_inverse() * destination_global
 var particles := HealingParticles.new()
 add_child(particles)
 healing_fx.append(particles)
 particles.start(rectangles[source_side][source_lane], destination, str(step.side), int(visual_rng.randi()))
 await particles.arrived
 if is_instance_valid(particles):
  particles.queue_free()
 healing_fx.erase(particles)

func _motion_reduced() -> bool:
 if app == null or not is_instance_valid(app) or not "profile" in app:
  return false
 var profile = app.get("profile")
 if profile == null or not profile is Object:
  return false
 var data = profile.get("data")
 if not data is Dictionary:
  return false
 var settings = data.get("settings", {})
 return bool(settings.get("reduced_motion", false)) if settings is Dictionary else false

func _hit(event: Dictionary, target_rect: Rect2) -> void:
 _phase("impact")
 _refresh_slots(_unit_vitals_before_snapshot(event, _valid_unit_vital_steps(event)),true)
 # The moving frame must stay above the refreshed stationary frames.
 if is_instance_valid(shadow):move_child(shadow,get_child_count()-1)
 if is_instance_valid(ghost):move_child(ghost,get_child_count()-1)
 var flash=Panel.new()
 var light=StyleBoxFlat.new()
 light.bg_color=Color(1,0.86,0.62,0.18)
 light.border_color=Color(1,0.88,0.65,0.8)
 light.set_border_width_all(3)
 flash.add_theme_stylebox_override("panel",light)
 _place_view(flash,target_rect)
 var fade=flash.create_tween()
 fade.tween_property(flash,"modulate:a",0.0,0.16)
 fade.tween_callback(flash.queue_free)
 impact.emit(event,get_global_transform()*target_rect.get_center())

func _refresh_slots(event: Dictionary, hide_source: bool) -> void:
 var battle_context: Dictionary = app.run.state.battle.duplicate(false)
 for side in ["board","enemy"]:
  var key := "board_after" if side=="board" else "enemy_after"
  var after: Variant=event.get(key,[])
  if not after is Array or after.size()!=slots[side].size():
   continue
  battle_context[side]=after
 for side in ["board","enemy"]:
  var key := "board_after" if side=="board" else "enemy_after"
  var after: Variant=event.get(key,[])
  if not after is Array or after.size()!=slots[side].size():
   continue
  for lane in range(slots[side].size()):
   var old: Control=slots[side][lane]
   old.queue_free()
   var view=Slot.create(app,after[lane],lane,side=="enemy",battle_context)
   _place_view(view,rectangles[side][lane])
   view.visible=not (hide_source and side==str(event.get("source_side","")) and lane==int(event.get("source_lane",-1)))
   slots[side][lane]=view

func _phase(value: String) -> void:
 phase=value
 phase_started.emit(value)

func _clear_moving_card() -> void:
 for node in [ghost,shadow]:
  if is_instance_valid(node):node.queue_free()
 ghost=null
 shadow=null

func cancel() -> void:
 if completed:return
 cancelled=true
 if is_instance_valid(tween):tween.kill()
 _finish()

func _finish() -> void:
 if completed:return
 if waiting_for_vitals and not cancelled:return
 waiting_for_vitals=false
 var vitals = _vitals()
 if not cancelled and vitals != null and not vitals.is_settled():
  waiting_for_vitals=true
  vitals.settled.connect(_on_vitals_settled, CONNECT_ONE_SHOT)
  if vitals.is_settled():
   waiting_for_vitals=false
   _finish_now()
  return
 _finish_now()

func _on_vitals_settled() -> void:
 waiting_for_vitals=false
 _finish_now()

func _finish_now() -> void:
 if completed:return
 completed=true
 _clear_moving_card()
 for fx in healing_fx.duplicate():
  if is_instance_valid(fx):
   fx.cancel()
 healing_fx.clear()
 for original in originals:
  if is_instance_valid(original.node):original.node.modulate.a=original.alpha
 for side in slots:
  for view in slots[side]:
   if is_instance_valid(view):view.queue_free()
 finished.emit()

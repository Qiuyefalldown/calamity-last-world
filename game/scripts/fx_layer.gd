extends Control

signal shake_offset_changed(offset: Vector2)

var reduced = false:
 set(value):
  reduced=value
  if reduced:
   shake_remaining=0.0
   shake_elapsed=0.0
   shake_offset=Vector2.ZERO
   shake_offset_changed.emit(shake_offset)
var particles = []
var rng = RandomNumberGenerator.new()
var projectiles = []
var hurt_tint_remaining=0.0
var hurt_tint_strength=0.0
var shake_remaining=0.0
var shake_elapsed=0.0
var shake_strength=0.0
var shake_offset=Vector2.ZERO
const HURT_TINT_DURATION=0.3
const SHAKE_DURATION=0.2

func _ready() -> void:
 mouse_filter = Control.MOUSE_FILTER_IGNORE
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 rng.randomize()

func player_hurt(amount: int = 1) -> void:
 if amount<=0:return
 var intensity=clampf(0.75+float(maxi(0,amount-1))*0.08,0.75,1.0)
 hurt_tint_strength=maxf(hurt_tint_strength,0.14*intensity)
 hurt_tint_remaining=HURT_TINT_DURATION
 if not reduced:
  shake_remaining=SHAKE_DURATION
  shake_elapsed=0.0
  shake_strength=lerpf(2.0,3.0,intensity)
  shake_offset=Vector2(0.0,shake_strength)
  shake_offset_changed.emit(shake_offset)
 queue_redraw()

func clear_feedback() -> void:
 hurt_tint_remaining=0.0
 hurt_tint_strength=0.0
 shake_remaining=0.0
 shake_elapsed=0.0
 shake_strength=0.0
 shake_offset=Vector2.ZERO
 shake_offset_changed.emit(shake_offset)
 queue_redraw()

func burst(point: Vector2, color: Color, kind: String = "hit") -> void:
 if reduced: return
 for i in range(18):
  var angle = rng.randf()*TAU
  var speed = rng.randf_range(50,220)
  var velocity = Vector2(cos(angle),sin(angle))*speed
  if kind == "heal": velocity = Vector2(rng.randf_range(-45,45),rng.randf_range(-170,-50))
  particles.append({"point":point,"velocity":velocity,"life":0.6,"color":color,"size":rng.randi_range(3,7),"kind":kind})
 queue_redraw()

func _process(delta: float) -> void:
 var had_tint=hurt_tint_remaining>0.0
 if hurt_tint_remaining>0.0:
  hurt_tint_remaining=maxf(0.0,hurt_tint_remaining-delta)
  if hurt_tint_remaining==0.0:hurt_tint_strength=0.0
 if shake_remaining>0.0:
  shake_elapsed+=delta
  shake_remaining=maxf(0.0,shake_remaining-delta)
  if shake_remaining==0.0:
   shake_offset=Vector2.ZERO
   shake_strength=0.0
   shake_offset_changed.emit(shake_offset)
  else:
   var phase=shake_elapsed/SHAKE_DURATION
   var envelope=1.0-phase
   shake_offset=(Vector2(sin(shake_elapsed*TAU*17.0),cos(shake_elapsed*TAU*13.0))*shake_strength*envelope).limit_length(shake_strength*envelope)
   shake_offset_changed.emit(shake_offset)
 if particles.is_empty() and projectiles.is_empty():
  if had_tint:queue_redraw()
  return
 for i in range(projectiles.size()-1,-1,-1):
  var projectile=projectiles[i]
  projectile.time+=delta
  if projectile.time>=projectile.duration:
   burst(projectile.end,projectile.color,"heal" if projectile.kind in ["heal","ward"] else "hit")
   projectiles.remove_at(i)
 for i in range(particles.size()-1,-1,-1):
  var p = particles[i]
  p.life -= delta
  if p.life <= 0: particles.remove_at(i); continue
  p.point += p.velocity*delta
  if p.kind != "heal": p.velocity.y += delta*260
 queue_redraw()

func _draw() -> void:
 for projectile in projectiles:
  var progress=projectile.time/projectile.duration
  for trail in range(7):
   var t=maxf(0,progress-trail*0.035)
   var point=projectile.start.lerp(projectile.end,t)
   if projectile.kind in ["bolt","spore","recall"]:point.x+=sin(t*TAU*2)*12
   var color=projectile.color
   color.a=1.0-float(trail)/8
   var width=9.0-trail
   draw_rect(Rect2((point/3).round()*3,Vector2.ONE*width),color)
 for p in particles:
  var color = p.color
  color.a = minf(1,p.life*3)
  var snapped = (p.point/3).round()*3
  draw_rect(Rect2(snapped,Vector2.ONE*p.size),color)
 if hurt_tint_remaining>0.0 and size.x>0.0 and size.y>0.0:
  _draw_hurt_tint()

func _draw_hurt_tint() -> void:
 var alpha= hurt_tint_strength*clampf(hurt_tint_remaining/HURT_TINT_DURATION,0.0,1.0)
 if alpha<=0.0:return
 var extent=minf(size.x,size.y)*0.12
 var bands=10
 var band=extent/float(bands)
 for index in range(bands):
  var fade=1.0-float(index)/float(bands)
  var color=Color(0.78,0.12,0.16,alpha*fade*0.58)
  var inset=float(index)*band
  var span_x=maxf(0.0,size.x-2.0*inset)
  var span_y=maxf(0.0,size.y-2.0*inset)
  draw_rect(Rect2(inset,inset,span_x,band),color)
  draw_rect(Rect2(inset,size.y-inset-band,span_x,band),color)
  draw_rect(Rect2(inset,inset,band,span_y),color)
  draw_rect(Rect2(size.x-inset-band,inset,band,span_y),color)

func cast(start: Vector2, target: Vector2, kind: String, color: Color) -> void:
 if reduced:return
 if kind in ["heal","ward",""]:
  burst(target,color,"heal" if kind!="" else "play")
  return
 projectiles.append({"start":start,"end":target,"kind":kind,"color":color,"time":0.0,"duration":0.28})
 queue_redraw()

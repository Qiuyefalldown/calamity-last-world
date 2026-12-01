extends Control
## Presentation-only motion. No game commands, saved state, or battle RNG live here.
var reduced=false
var accent=Color("d7b97d")
var settings={"press_scale":0.97,"release_seconds":0.14,"page_seconds":0.18}
var last_page=""
var ripples: Array=[]

func _ready() -> void:
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func configure(reduce_motion: bool,options: Dictionary={}) -> void:
 reduced=reduce_motion
 for key in settings:
  var value=options.get(key,settings[key])
  if (value is int or value is float) and is_finite(float(value)):
   settings[key]=clampf(float(value),0.9,1.0) if key=="press_scale" else clampf(float(value),0.05,0.6)
 if reduced:ripples.clear();queue_redraw()

func bind_button(button: Button) -> void:
 if button.has_meta("motion_bound"):return
 button.set_meta("motion_bound",true)
 button.button_down.connect(func():_button_scale(button,float(settings.press_scale),0.06))
 button.button_up.connect(func():_button_scale(button,1.0,float(settings.release_seconds)))
 button.pressed.connect(func():
  if not reduced and is_instance_valid(button):
   ripples.append({"point":button.get_global_rect().get_center(),"time":0.0})
   queue_redraw())

func _button_scale(button: Button,target: float,seconds: float) -> void:
 if not is_instance_valid(button) or button.disabled:return
 var old=button.get_meta("motion_tween") if button.has_meta("motion_tween") else null
 if old is Tween and old.is_valid():old.kill()
 button.pivot_offset=button.size/2
 if reduced:button.scale=Vector2.ONE;return
 var tween=button.create_tween()
 button.set_meta("motion_tween",tween)
 tween.tween_property(button,"scale",Vector2.ONE*target,seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func enter_page(content: Control,key: String) -> void:
 if key==last_page:return
 last_page=key
 fade_content(content,float(settings.page_seconds))

func fade_content(content: Control,seconds: float=0.12) -> void:
 if not is_instance_valid(content):return
 var old=content.get_meta("fade_tween") if content.has_meta("fade_tween") else null
 if old is Tween and old.is_valid():old.kill()
 if reduced:content.modulate.a=1.0;return
 content.modulate.a=0.0
 var tween=content.create_tween()
 content.set_meta("fade_tween",tween)
 tween.tween_property(content,"modulate:a",1.0,seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _process(delta: float) -> void:
 if ripples.is_empty():return
 for i in range(ripples.size()-1,-1,-1):
  ripples[i].time+=delta
  if ripples[i].time>=0.28:ripples.remove_at(i)
 queue_redraw()

func _draw() -> void:
 for ripple in ripples:
  var progress=float(ripple.time)/0.28
  var color=accent
  color.a=0.45*(1.0-progress)
  var extent=roundf((12+progress*28)/2)*2
  draw_rect(Rect2(ripple.point-Vector2.ONE*extent/2,Vector2.ONE*extent),color,false,2)

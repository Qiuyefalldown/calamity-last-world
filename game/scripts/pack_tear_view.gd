extends Control
## A visual tear gesture only. Payment and random outcomes are owned by Run.

const PackCoverArt = preload("res://scripts/pack_cover_art.gd")
const TarotArt = preload("res://scripts/tarot_art_catalog.gd")

signal opened
var title_text="主题补给"
var pack_id=""
var accent=Color("d7b97d")
var reduced=false
var interactive=true
var progress=0.0:
 set(value):progress=clampf(value,0.0,1.0);queue_redraw()
var opening=false
var active_touch=-1
var mouse_down=false
var start=Vector2.ZERO
var mouse_block_until=0
var tear_tween: Tween

func _ready() -> void:
 texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
 mouse_filter=Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
 resized.connect(queue_redraw)

func pack_rect() -> Rect2:
 var width=minf(260.0,minf(size.x*0.78,maxf(80.0,(size.y-28.0)/1.35)))
 var dimensions=Vector2(width,width*1.35)
 return Rect2((size-dimensions)/2,dimensions)

func _begin(point: Vector2) -> void:
 if opening:return
 var rect=pack_rect()
 var seam_zone=Rect2(rect.position-Vector2(16,10),Vector2(rect.size.x+32,rect.size.y*0.48))
 if not seam_zone.has_point(point):return
 if is_instance_valid(tear_tween):tear_tween.kill()
 start=point
 mouse_down=true

func _drag(point: Vector2) -> void:
 if not mouse_down or opening:return
 progress=absf(point.x-start.x)/maxf(60.0,pack_rect().size.x*0.72)

func _release(cancelled: bool=false) -> void:
 if not mouse_down:return
 mouse_down=false
 if not cancelled and progress>=0.72:tear_open()
 else:
  tear_tween=create_tween()
  tear_tween.tween_property(self,"progress",0.0,0.14 if not reduced else 0.0)

func tear_open() -> void:
 if opening:return
 opening=true
 if reduced:progress=1.0;opened.emit();return
 if is_instance_valid(tear_tween):tear_tween.kill()
 tear_tween=create_tween()
 tear_tween.tween_property(self,"progress",1.0,0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
 tear_tween.tween_interval(0.12)
 tear_tween.tween_callback(func():opened.emit())

func _gui_input(event: InputEvent) -> void:
 if not interactive:return
 if event is InputEventScreenTouch:
  mouse_block_until=Time.get_ticks_msec()+450
  if event.pressed and active_touch==-1:
   active_touch=event.index
   _begin(event.position)
  elif not event.pressed and event.index==active_touch:
   _release(event.canceled)
   active_touch=-1
  accept_event()
 elif event is InputEventScreenDrag and event.index==active_touch:
  _drag(event.position)
  accept_event()
 elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
  if event.device==InputEvent.DEVICE_ID_EMULATION or active_touch!=-1 or Time.get_ticks_msec()<mouse_block_until:return
  if event.pressed:_begin(event.position)
  else:_release()
  accept_event()
 elif event is InputEventMouseMotion and mouse_down and active_touch==-1:
  _drag(event.position)
  accept_event()

func _draw() -> void:
 var rect=pack_rect()
 var center=rect.get_center()
 var glow=accent
 glow.a=0.12+progress*0.22
 for ring in range(4):draw_rect(rect.grow(8+ring*8),Color(glow,glow.a/float(ring+1)),false,3)
 var body=Rect2(rect.position+Vector2(0,46+progress*10),rect.size-Vector2(0,46))
 # Keep the actual card behind the packet. As the upper seal lifts, the card
 # travels upward from the opening while the opaque bag body masks its lower half.
 var card_back := TarotArt.texture("ordinary_back")
 if card_back != null and progress > 0.0:
  var back_rect := Rect2(Vector2(center.x - 31, body.position.y - 88.0 * progress), Vector2(62, 88))
  draw_texture_rect(card_back, back_rect, false)
 draw_rect(body,Color("19243a"))
 draw_rect(body,accent.darkened(0.3),false,4)
 draw_rect(body.grow(-9),accent.darkened(0.65),false,2)
 for y in range(int(body.position.y+12),int(body.end.y-10),14):
  draw_rect(Rect2(body.position.x+8,y,6,5),accent.darkened(0.25))
  draw_rect(Rect2(body.end.x-14,y,6,5),accent.darkened(0.25))
 if pack_id == "slime_series":
  var art_rect := Rect2(body.position + Vector2(10, 50), Vector2(body.size.x - 20, maxf(10.0, body.size.y - 132)))
  PackCoverArt.draw_cover(self, pack_id, art_rect)
 else:
  var emblem=center+Vector2(0,-12)
  draw_colored_polygon(PackedVector2Array([emblem+Vector2(0,-42),emblem+Vector2(36,0),emblem+Vector2(0,42),emblem+Vector2(-36,0)]),accent.darkened(0.12))
  draw_rect(Rect2(emblem-Vector2(10,21),Vector2(20,42)),Color("18243c"))
 var font=ThemeDB.fallback_font
 draw_string(font,Vector2(body.position.x+18,body.end.y-52),title_text,HORIZONTAL_ALIGNMENT_CENTER,body.size.x-36,clampi(int((body.size.x-36)/maxi(1,title_text.length())),12,21),Color("eee4cf"))
 draw_string(font,Vector2(body.position.x+18,body.end.y-23),"撕开封口 · 留下一个名字",HORIZONTAL_ALIGNMENT_CENTER,body.size.x-36,14,accent.lightened(0.25))
 var flap=Rect2(rect.position+Vector2(progress*28,-progress*102),Vector2(rect.size.x,48))
 draw_rect(flap,accent.darkened(0.5))
 draw_rect(flap,accent,false,3)
 for x in range(int(flap.position.x+5),int(flap.end.x-5),9):draw_rect(Rect2(x,flap.end.y-7,5,7),accent.lightened(0.1))
 var seam_y=rect.position.y+46
 draw_line(Vector2(rect.position.x,seam_y),Vector2(rect.position.x+rect.size.x*progress,seam_y),accent.lightened(0.8),5)

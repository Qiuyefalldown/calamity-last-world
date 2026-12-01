extends Control
## Flip and rarity rays around a card. This node has no reward-selection authority.
signal revealed
const COLORS={"boss":"f3c75d","spell":"b785ed","common":"e7e8e7","rare":"77bde8"}
var glow=Color.WHITE
var card_view: Control
var delay=0.0
var reduced=false
var elapsed=0.0
var complete=false

static func color_for(rarity: String) -> Color:
 return Color(COLORS.get(rarity,"e7e8e7"))

func setup(view: Control,dimensions: Vector2,rarity: String,reveal_delay: float,reduce_motion: bool) -> void:
 custom_minimum_size=dimensions+Vector2(18,18)
 mouse_filter=Control.MOUSE_FILTER_IGNORE
 glow=color_for(rarity)
 delay=reveal_delay
 reduced=reduce_motion
 card_view=view
 view.position=Vector2(9,9)
 view.pivot_offset=dimensions/2
 view.mouse_filter=Control.MOUSE_FILTER_IGNORE
 add_child(view)
 if not reduced:view.scale.x=0.02;view.modulate.a=0.0

func _ready() -> void:
 if reduced:_finish()

func _finish() -> void:
 if complete:return
 complete=true
 card_view.scale=Vector2.ONE
 card_view.modulate.a=1.0
 revealed.emit()
 queue_redraw()

func _process(delta: float) -> void:
 elapsed+=delta
 var t=clampf((elapsed-delay)/0.45,0.0,1.0)
 if not complete:
  card_view.scale.x=maxf(0.02,1.0-pow(1.0-t,3.0))
  card_view.modulate.a=t
  if t>=1.0:_finish()
 queue_redraw()
 if complete and elapsed>delay+1.2:set_process(false)

func _draw() -> void:
 var flash=0.0 if reduced else clampf(1.0-absf(elapsed-delay-0.4)/0.5,0.0,1.0)
 var center=size/2
 if flash>0:
  for index in range(12):
   var angle=TAU*index/12.0+0.08
   var ray=Vector2(cos(angle),sin(angle))*minf(size.x,size.y)*0.72
   var side=Vector2(-ray.y,ray.x)*0.13
   draw_colored_polygon(PackedVector2Array([center,center+ray+side,center+ray-side]),Color(glow,flash*0.20))
 draw_rect(Rect2(2,2,maxf(0,size.x-4),maxf(0,size.y-4)),Color(glow,0.45+flash*0.5),false,3)

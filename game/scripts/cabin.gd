extends Control

signal inspected(id: String)

var reduced=false
var tick=0.0
var interactive=false
var hardmode=false
var terminal_awake=false
var homes=0

func _ready() -> void:
 custom_minimum_size=Vector2(0,300)
 mouse_filter=Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
 texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST

func _process(delta: float) -> void:
 if reduced:return
 tick+=delta
 if tick>0.2:tick=0;queue_redraw()

func _draw() -> void:
 draw_set_transform(Vector2.ZERO,0,size/Vector2(676,300))
 draw_rect(Rect2(0,0,676,300),Color("151b2b"))
 # Layered timber, chipped paint and square nail heads deepen the room without
 # changing the seated figure or its silhouette.
 for y in range(0,250,24):
  draw_rect(Rect2(0,y,676,22),Color("332c33"))
  draw_line(Vector2(0,y+2),Vector2(676,y+2),Color("4d3b38"),2)
  draw_line(Vector2(18,y+19),Vector2(658,y+19),Color("241f2b"),2)
 for x in range(42,676,86):
  draw_rect(Rect2(x,4,3,238),Color("3f3035"))
  for y in [14,70,134,198]:draw_rect(Rect2(x-2,y,7,5),Color("806044"))
 draw_rect(Rect2(0,0,676,8),Color("60483c"))
 draw_rect(Rect2(0,8,676,4),Color("8b6546"))
 for x in [12,644]:
  draw_rect(Rect2(x,0,20,300),Color("5a4235"))
  draw_rect(Rect2(x+3,0,3,300),Color("806044"))
 draw_rect(Rect2(225,18,226,142),Color("101626"))
 draw_rect(Rect2(231,24,214,130),Color("172e45"))
 if hardmode:draw_rect(Rect2(231,24,214,130),Color("302849"))
 draw_rect(Rect2(231,24,214,4),Color("b39b73"))
 draw_rect(Rect2(231,150,214,4),Color("745640"))
 draw_rect(Rect2(335,24,5,130),Color("705039"))
 draw_rect(Rect2(231,86,214,4),Color("705039"))
 for i in range(16):
  draw_rect(Rect2(240+(i*47)%191,33+(i*31)%97,3,3),Color("8cbac2"))
 for point in [Vector2(252,46),Vector2(417,61),Vector2(390,121)]:
  draw_rect(Rect2(point,Vector2(6,2)),Color("b0d0d1"))
  draw_rect(Rect2(point+Vector2(2,-2),Vector2(2,6)),Color("b0d0d1"))
 for x in range(231,445,12):
  var height=20+(x*7)%34
  draw_rect(Rect2(x,154-height,12,height),Color("103636"))
 draw_rect(Rect2(334,24,7,130),Color("72513a"))
 draw_rect(Rect2(231,88,214,6),Color("72513a"))
 draw_colored_polygon(PackedVector2Array([Vector2(270,228),Vector2(287,156),Vector2(304,121),Vector2(372,121),Vector2(391,158),Vector2(409,228)]),Color("121927"))
 var mask=["..GGGG..",".GLLLLG.","GLLLLLLG","GLKKKKLG","GLKLLKLG","GLLLLLLG",".GLLLLG.","..GLLG..","..GLLG..","...GG..."]
 for y in range(mask.size()):
  for x in range(mask[y].length()):
   var symbol=mask[y][x]
   if symbol==".":continue
   var color=Color("b89a57") if symbol=="G" else Color("ddbf76") if symbol=="L" else Color("151b25")
   draw_rect(Rect2(314+x*6,130+y*6,6,6),color)
 draw_rect(Rect2(44,232,588,68),Color("6a4935"))
 draw_rect(Rect2(44,232,588,7),Color("ad8052"))
 draw_rect(Rect2(49,241,578,5),Color("805a40"))
 for y in range(235,287,16):
  draw_rect(Rect2(44,y,588,2),Color("a37547"))
  draw_rect(Rect2(44,y+13,588,3),Color("3c3030"))
 for x in range(62,632,32):
  draw_rect(Rect2(x,257+(x%3)*5,14,2),Color("936843"))
 draw_rect(Rect2(48,292,580,5),Color("31292f"))
 # Warm lantern spill falls in stepped blocks across the tabletop.
 for point in [Vector2(75,172),Vector2(541,172)]:
  draw_rect(Rect2(point+Vector2(-14,16),Vector2(42,8)),Color(0.87,0.56,0.27,0.13))
  draw_rect(Rect2(point+Vector2(-7,7),Vector2(28,9)),Color(0.95,0.69,0.35,0.18))
  draw_rect(Rect2(point,Vector2(14,7)),Color(1.0,0.82,0.5,0.22))
 for x in [100,566]:
  draw_rect(Rect2(x-10,226,24,6),Color("c09a50"))
  draw_rect(Rect2(x-4,201,12,25),Color("dfca93"))
  draw_rect(Rect2(x-7,188,18,14),Color("e2a052"))
  draw_rect(Rect2(x-1,184+(randi()%2)*3 if not reduced else 187,6,15),Color("f3dd9e"))
 for x in [275,325,375]:
  draw_rect(Rect2(x,247,34,45),Color("a6afd0"))
  draw_rect(Rect2(x+3,250,28,39),Color("294369"))
  draw_rect(Rect2(x+12,262,10,12),Color("91b3a1"))
  draw_rect(Rect2(x+4,252,6,2),Color("e2d3aa"))
  draw_rect(Rect2(x+6,254,2,8),Color("e2d3aa"))
 # The small model homes on the tabletop show the settlement growing as new
 # rooms are built. They stay within the background and never cover controls.
 var house_positions=[Vector2(190,263),Vector2(221,253),Vector2(445,258),Vector2(476,248)]
 for index in range(mini(homes,house_positions.size())):
  var p=house_positions[index]
  var wall=Color("8d7156") if index%2==0 else Color("73877e")
  draw_rect(Rect2(p+Vector2(2,12),Vector2(22,17)),wall)
  draw_rect(Rect2(p+Vector2(0,9),Vector2(26,5)),Color("4e3940"))
  draw_rect(Rect2(p+Vector2(4,5),Vector2(18,5)),Color("65464a"))
  draw_rect(Rect2(p+Vector2(10,19),Vector2(6,10),),Color("2b2932"))
  draw_rect(Rect2(p+Vector2(4,15),Vector2(4,4),),Color("e1bd78"))
  draw_rect(Rect2(p+Vector2(18,15),Vector2(4,4),),Color("e1bd78"))
 if interactive:
  draw_rect(Rect2(64,250,100,30),Color("ae9871"))
  for i in range(4):draw_line(Vector2(70+i*23,253),Vector2(79+i*23,277),Color("685a4e"),2)
  draw_rect(Rect2(487,245,112,44),Color("3f3534"))
  draw_rect(Rect2(490,248,106,38),Color("78583d"))
  draw_rect(Rect2(535,261,15,8),Color("cab876"))
  draw_rect(Rect2(493,250,100,3),Color("997650"))
  draw_rect(Rect2(495,279,96,3),Color("4e3d36"))
  draw_rect(Rect2(520,120,70,70),Color("1e2838"))
  draw_rect(Rect2(526,126,58,46),Color("70ab9d") if terminal_awake else Color("344a56"))
  for i in range(3):draw_rect(Rect2(533,133+i*11,36-i*7,3),Color("19333e"))
  draw_rect(Rect2(531,177,48,3),Color("a1b7a7"))
 draw_rect(Rect2(0,0,676,300),Color("8993ae"),false,3)

func _gui_input(event: InputEvent) -> void:
 if not interactive or not event is InputEventMouseButton or event.pressed or event.button_index!=MOUSE_BUTTON_LEFT:return
 var point=event.position*Vector2(676,300)/size
 var objects={"window":Rect2(225,18,226,142),"cards":Rect2(258,238,165,62),"candle":Rect2(70,175,65,65),"map":Rect2(50,240,140,60),"cabinet":Rect2(475,238,136,62),"terminal":Rect2(510,110,90,90)}
 for id in objects:
  if objects[id].has_point(point):inspected.emit(id);accept_event();return

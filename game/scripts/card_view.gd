extends Card

const Art = preload("res://scripts/card_art.gd")
const Catalog = preload("res://scripts/catalog.gd")
const CardTraits = preload("res://scripts/card_traits.gd")
var highlighted = false
var locked = false

func update_display() -> void:
 queue_redraw()

func _draw() -> void:
 if card_data == null: return
 var d = card_data.definition
 var tint = Color(d.color)
 var font = ThemeDB.fallback_font
 draw_set_transform(Vector2.ZERO,0,size/Vector2(200,282))
 draw_rect(Rect2(0,0,200,282),Color("080f1d"))
 var frame=Color("a9b9d4") if highlighted else Color("6b7ca1") if not d.get("boss",false) else Color("b99b55")
 draw_rect(Rect2(2,2,196,278),frame)
 draw_rect(Rect2(5,5,190,272),Color("101b31"))
 draw_rect(Rect2(7,7,186,268),Color("243a62"))
 draw_rect(Rect2(10,10,180,262),Color("1b2a49"))
 # Short stepped corners and small rivets give the frame a hand-cut pixel finish.
 for x in [14,178]:
  for y in [14,256]:draw_rect(Rect2(x,y,8,8),Color("d7b97d") if d.get("boss",false) or highlighted else Color("8799ba"))
 draw_rect(Rect2(10,40,180,2),frame.darkened(0.35))
 draw_rect(Rect2(10,184,180,3),Color("0b1427"))
 draw_rect(Rect2(12,186,176,1),Color("667999"))
 draw_rect(Rect2(10,10,30,29),Color("111d35"))
 draw_string(font,Vector2(18,34),"?" if locked else str(d.cost),HORIZONTAL_ALIGNMENT_LEFT,-1,25,Color("88b9ed"))
 var rarity=Catalog.rarity(d.id)
 var rarity_label={"common":"普通","rare":"稀有","boss":"首领","spell":"法术"}.get(rarity,"生物")
 if Catalog.is_token(d.id): rarity_label="衍生物"
 if d.get("boss",false) and d.has("form"):rarity_label=d.form
 draw_string(font,Vector2(49,31),rarity_label,HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("d4c995") if d.get("boss",false) else Color("9bacce"))
 Art.draw_portrait(self,d.id,Rect2(12,43,176,145),tint,locked)
 draw_rect(Rect2(9,40,3,151),Color("d7b97d") if d.get("boss",false) else Color("7386a8"))
 draw_rect(Rect2(188,40,3,151),Color("725b3e") if d.get("boss",false) else Color("344c72"))
 for point in [Vector2(10,41),Vector2(181,41),Vector2(10,181),Vector2(181,181)]:
  draw_rect(Rect2(point,Vector2(7,7)),frame)
 draw_rect(Rect2(12,187,176,2),Color("566d94"))
 var title = "尚未击败" if locked else d.name
 var name_size = 23 if title.length() <= 6 else 21
 var text_width = font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,name_size).x
 draw_string(font,Vector2((200-text_width)/2,217),title,HORIZONTAL_ALIGNMENT_LEFT,-1,name_size,Color("eef0e9"))
 var trait_text := CardTraits.display(d)
 var trait_size := 18
 while trait_size > 12 and font.get_string_size(trait_text, HORIZONTAL_ALIGNMENT_LEFT, -1, trait_size).x > 172:
  trait_size -= 1
 draw_string(font,Vector2(14,241),"????" if locked else trait_text,HORIZONTAL_ALIGNMENT_LEFT,172,trait_size,tint.lightened(0.4))
 if d.hp > 0:
  draw_string(font,Vector2(24,269),"%d 攻" % d.atk,HORIZONTAL_ALIGNMENT_CENTER,70,23,Color("e6c591"))
  draw_string(font,Vector2(106,269),"%d 血" % d.hp,HORIZONTAL_ALIGNMENT_CENTER,70,23,Color("e9a3a3"))
 else:
  # The bottom corner rivets occupy x=14..22 and 178..186. Keep spell
  # captions centered in the same inner stat area used by unit cards.
  draw_string(font,Vector2(24,269),"即时生效",HORIZONTAL_ALIGNMENT_CENTER,152,20,Color("b1bad7"))
 if highlighted:
  draw_rect(Rect2(0,0,200,282),Color("f3d987"),false,3)
  for point in [Vector2(0,0),Vector2(192,0),Vector2(0,274),Vector2(192,274)]: draw_rect(Rect2(point,Vector2(8,8)),Color("f6df9c"))

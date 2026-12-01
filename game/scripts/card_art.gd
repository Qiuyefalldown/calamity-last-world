extends RefCounted

static var cache = {}
const ART_ALIASES := {
 "blue_slime":"slime", "token_blue_slime":"slime", "token_slimelet":"baby",
 "token_ebonian_paladin":"slimegod_ebonian", "token_crimulan_paladin":"slimegod_crimulan",
 "token_slime_god":"slimegod", "token_temp_earth_elemental":"earth_elemental",
 "token_temp_cloud_elemental":"cloud_elemental", "token_temp_anahita":"anahita",
 "token_temp_brimstone_elemental":"brimstone_elemental", "token_temp_oasis_elemental":"oasis_elemental",
 "token_temp_sand_elemental":"sand_elemental"
}



static func texture(id: String) -> Texture2D:
 if cache.has(id): return cache[id]
 var path = "res://assets/sprites/" + id + ".png"
 if not ResourceLoader.exists(path):
  var art_id: String = ART_ALIASES.get(id, id)
  path = "res://assets/sprites/" + art_id + ".png"
 if ResourceLoader.exists(path):
  var loaded: Texture2D = load(path)
  if id == "elemental_heart":
   var atlas := AtlasTexture.new()
   atlas.atlas = loaded
   atlas.region = Rect2(0, 0, loaded.get_size().x, loaded.get_size().y / 8.0)
   cache[id] = atlas
  else:
   cache[id]=loaded
  return cache[id]
 return null

static func draw_portrait(canvas: CanvasItem, id: String, rect: Rect2, tint: Color, locked: bool = false) -> void:
 canvas.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
 canvas.draw_rect(rect,Color("101a2d"))
 # Layered block scenery stays behind the supplied sprite, leaving its identity intact.
 canvas.draw_rect(Rect2(rect.position+Vector2(4,4),Vector2(rect.size.x-8,rect.size.y*0.58)),Color("1a304d"))
 for i in range(7):
  var x=rect.position.x+12+i*19
  var y=rect.position.y+12+((i*17+id.length()*5)%30)
  canvas.draw_rect(Rect2(x,y,3,3),Color("a9b9d4").darkened(0.12 if i%2==0 else 0.28))
 # Keep ridge_y in the portrait's local coordinates; vertices add rect.position below.
 var ridge_y=rect.size.y*0.60
 var ridge_shift=float(id.hash()%13)
 canvas.draw_colored_polygon(PackedVector2Array([
  rect.position+Vector2(5,ridge_y+13),rect.position+Vector2(42+ridge_shift,ridge_y-16),
  rect.position+Vector2(78,ridge_y+4),rect.position+Vector2(122-ridge_shift/2,ridge_y-23),
  rect.position+Vector2(rect.size.x-5,ridge_y+10),rect.position+Vector2(rect.size.x-5,rect.size.y-5),
  rect.position+Vector2(5,rect.size.y-5)
 ]),Color("20364b"))
 canvas.draw_rect(Rect2(rect.position+Vector2(5,rect.size.y-27),Vector2(rect.size.x-10,18)),Color("243a4b"))
 for i in range(10):
  var x=rect.position.x+9+i*16
  var height=5+((i*11+id.length()*3)%12)
  canvas.draw_rect(Rect2(x,rect.end.y-10-height,8,height),Color("314354") if i%2==0 else Color("293c4d"))
 canvas.draw_rect(Rect2(rect.position,Vector2(rect.size.x,4)),Color("8a9bb6"))
 canvas.draw_rect(Rect2(rect.position,Vector2(4,rect.size.y)),Color("687b99"))
 canvas.draw_rect(Rect2(rect.end-Vector2(4,rect.size.y),Vector2(4,rect.size.y)),Color("0b1425"))
 for corner in [Vector2(4,4),Vector2(rect.size.x-8,4),Vector2(4,rect.size.y-8),rect.size-Vector2(8,8)]:
  canvas.draw_rect(Rect2(rect.position+corner,Vector2(4,4)),tint.darkened(0.1))
 if locked:
  canvas.draw_string(ThemeDB.fallback_font,rect.position+rect.size*Vector2(0.40,0.62),"?",HORIZONTAL_ALIGNMENT_LEFT,-1,42,Color("65758e"))
  return
 if id == "slimegod" and texture("slimegod_crimulan")!=null and texture("slimegod_ebonian")!=null:
  draw_fitted(canvas,texture("slimegod_crimulan"),Rect2(rect.position+Vector2(4,35),Vector2(rect.size.x*0.51,rect.size.y-40)))
  draw_fitted(canvas,texture("slimegod_ebonian"),Rect2(rect.position+Vector2(rect.size.x*0.47,35),Vector2(rect.size.x*0.51,rect.size.y-40)))
  draw_fitted(canvas,texture("slimegod"),Rect2(rect.position+Vector2(rect.size.x*0.35,5),Vector2(rect.size.x*0.3,rect.size.y*0.4)))
  return
 var image = texture(id)
 if image != null:
  draw_fitted(canvas,image,rect.grow(-6))
 else:
  var center = rect.get_center()
  canvas.draw_rect(Rect2(center-Vector2(18,18),Vector2(36,36)),tint)
  canvas.draw_rect(Rect2(center-Vector2(10,6),Vector2(5,5)),Color("152137"))
  canvas.draw_rect(Rect2(center+Vector2(5,-6),Vector2(5,5)),Color("152137"))

static func draw_fitted(canvas: CanvasItem, image: Texture2D, rect: Rect2) -> void:
 var native=image.get_size()
 var factor=minf(rect.size.x/native.x,rect.size.y/native.y)
 if factor>=1:factor=maxf(1,floorf(factor))
 var scaled=native*factor
 canvas.draw_texture_rect(image,Rect2((rect.get_center()-scaled/2).round(),scaled),false)






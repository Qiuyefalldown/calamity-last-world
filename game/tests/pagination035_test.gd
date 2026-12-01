extends SceneTree
## Reproduce the phone footer overflow with real content margins, not just window size.
const SAVE="user://pagination035_fixture.json"
const CardView=preload("res://scripts/card_view.gd")
var checks=0
var failures=0
var app: Control
func _initialize() -> void:call_deferred("exercise")
func check(value: bool, detail: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(detail)
func settle() -> void:
 for _frame in range(7):await process_frame
func next_button() -> Button:
 for button in app.find_children("*","Button",true,false):
  if button.text=="下一页":return button
 return null
func visible_ids() -> Array:
 var ids: Array=[]
 for node in app.find_children("*","Control",true,false):
  if node.get_script()==CardView:ids.append(node.card_data.definition.id)
 return ids
func apply_insets(top: int,bottom: int) -> void:
 var margin=app.body_scroll.get_parent() as MarginContainer
 margin.add_theme_constant_override("margin_top",top)
 margin.add_theme_constant_override("margin_bottom",bottom)
 await settle()
func pointer_click(point: Vector2) -> void:
 for pressed in [true,false]:
  var event=InputEventMouseButton.new()
  event.button_index=MOUSE_BUTTON_LEFT
  event.position=point
  event.pressed=pressed
  root.push_input(event,true)
  await process_frame
 await settle()
func prepare(target: String,count: int) -> void:
 app.run.new_run(320)
 app.run.state.deck.append("desert")
 app.run.state.defeated=["desert"]
 app.run.state.boss_forms={"desert":"contract"}
 if count==24:
  app.run.state.deck=[]
  for id in app.Catalog.CARDS:
   if id!="baby" and not app.Catalog.CARDS[id].get("boss",false):app.run.state.deck.append(id)
 app.deck_page=0;app.legacy_page=0;app.shop_remove_page=0;app.forge_page=0
 app.forge_detail_open=false;app.facility_tab="forge"
 app.page=target
 if target=="inherit":app.pending_inheritance=app.run.Inheritance.snapshot({"deck":app.Catalog.CARDS.keys()})
 if target=="shop_remove":
  app.run.state.homes=2
  app.run.open_shop()
  app.shop_removing_cards=true
  app.shop_remove_page=0
  app.page="shop"
 if target=="forge":
  app.run.state.route_destination="forge"
  app.run.state.active_forge_node="l0-c0"
 app.render()
 await settle()
func check_bounds(context: String) -> void:
 var next=next_button()
 check(next!=null,context+" has a next-page button")
 if next==null:return
 var bounds=app.body_scroll.get_global_rect()
 var rect=next.get_global_rect()
 check(rect.position.y>=bounds.position.y-1 and rect.end.y<=bounds.end.y+1,context+" entire pager is inside the usable screen (%s vs %s)" % [rect,bounds])
 check(app.root_box.size.y<=app.body_scroll.size.y+1,context+" page never grows below its viewport")
 for view in app.find_children("*","Control",true,false):
  if view.get_script()!=CardView:continue
  var card_rect=view.get_global_rect()
  check(card_rect.position.y>=bounds.position.y-1 and card_rect.end.y<=rect.position.y+1,context+" each card fits above the pager")
 check(app.body_scroll.vertical_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED,context+" uses no whole-page vertical scrolling")
func exercise() -> void:
 root.content_scale_size=Vector2i(720,1280)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
 root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
 app=load("res://main.tscn").instantiate()
 app.save_path=SAVE
 root.add_child(app)
 await settle()
 # The first case matches the user's 13-card phone deck plus Android-safe margins.
 for dimensions in [Vector2i(1440,3200),Vector2i(720,1280)]:
  root.size=dimensions
  await settle()
  for scale in [1.0,1.25]:
   app.profile.data.settings.text_scale=scale
   app.build_theme()
   for insets in [Vector2i(16,16),Vector2i(64,32),Vector2i(80,48)]:
    for target in ["deck","inherit","shop_remove","forge"]:
     await prepare(target,13 if target=="deck" else 24)
     await apply_insets(insets.x,insets.y)
     check_bounds("%s %s scale%s insets%s" % [target,dimensions,scale,insets])
 # Traverse every actual deck page by viewport pointer input, including a one-card last page.
 root.size=Vector2i(1440,3200)
 app.profile.data.settings.text_scale=1.0
 app.build_theme()
 await prepare("deck",13)
 await apply_insets(80,48)
 var collected: Array=[]
 for _page in range(24):
  collected.append_array(visible_ids())
  var next=next_button()
  if next==null or next.disabled:break
  var before_page=app.deck_page
  await pointer_click(next.get_global_rect().get_center())
  check(app.deck_page>before_page,"Visible next-page button receives actual viewport pointer input")
  if app.deck_page<=before_page:break
  await apply_insets(80,48)
  check_bounds("deck after next page")
 check(collected==app.run.state.deck,"All cards appear exactly once and in order across pages")
 var last_page=app.deck_page
 app.render()
 await settle()
 await apply_insets(80,48)
 var layout=app.find_child("PagedCards",true,false)
 check(app.deck_page==last_page and visible_ids().has("desert"),"Redraw page %s -> %s, ids=%s, capacity=%s anchor=%s area=%s" % [last_page,app.deck_page,visible_ids(),layout.capacity,layout.anchor_index,layout.area.size])
 await prepare("deck",24)
 await apply_insets(16,16)
 var next=next_button()
 if next!=null and not next.disabled:
  await pointer_click(next.get_global_rect().get_center())
  var anchor=visible_ids()[0]
  await apply_insets(80,48)
  check(visible_ids().has(anchor),"Changing safe margins keeps the previous first visible card on the page")
  check_bounds("resized deck page")
 app.queue_free()
 await settle()
 for suffix in ["",".tmp",".profile",".profile.tmp"]:
  if FileAccess.file_exists(SAVE+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE+suffix))
 print("PAGINATION 0.35 TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)

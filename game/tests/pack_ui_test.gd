extends SceneTree
const SAVE="user://pack_ui_fixture.json"
const Market=preload("res://scripts/screens/market_screen.gd")
const Reveal=preload("res://scripts/rarity_reveal.gd")
var checks=0
var failures=0
var app
func _initialize() -> void:call_deferred("exercise")
func check(value: bool,message: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(message)
func settle() -> void:
 for _i in range(8):await process_frame
func prepare(seed_value: int=35) -> void:
 app.run.new_run(seed_value)
 app.run.state.homes=2
 app.run.state.ore=100
 app.run.state.defeated=["desert"]
 app.run.open_shop()
 app.run.buy_card_pack("desert")
 app.pack_revealed_id=""
 app.pack_page=0
 app.page="pack"
 app.render()
 await settle()
func touch_drag(start: Vector2,finish: Vector2) -> void:
 var press=InputEventScreenTouch.new()
 press.index=0;press.pressed=true;press.position=start
 root.push_input(press,true)
 await process_frame
 var motion=InputEventScreenDrag.new()
 motion.index=0;motion.position=finish;motion.relative=finish-start
 root.push_input(motion,true)
 await process_frame
 var release=InputEventScreenTouch.new()
 release.index=0;release.pressed=false;release.position=finish
 root.push_input(release,true)
 await process_frame
func click(point: Vector2) -> void:
 for pressed in [true,false]:
  var event=InputEventMouseButton.new()
  event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed;event.position=point
  root.push_input(event,true)
  await process_frame
 await settle()
func within_screen(label: String) -> void:
 check(app.root_box.size.y<=app.body_scroll.size.y+1,label+" fits height")
 check(app.root_box.size.x<=app.body_scroll.size.x+1,label+" fits width")
 check(app.body_scroll.vertical_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED,label+" stays one screen")
func exercise() -> void:
 root.content_scale_size=Vector2i(720,1280)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
 root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
 root.size=Vector2i(720,1280)
 app=load("res://main.tscn").instantiate()
 app.save_path=SAVE
 root.add_child(app)
 await settle()
 await prepare()
 var before=app.run.pending_card_pack()
 var ore=app.run.state.ore
 var rng=app.run.rng.state
 var tear=app.find_child("PackTear",true,false)
 check(tear!=null,"A purchased pack starts sealed")
 var seam=tear.get_global_rect().position+tear.pack_rect().position+Vector2(20,22)
 await touch_drag(seam,seam+Vector2(35,0))
 await create_timer(0.2).timeout
 check(app.pack_revealed_id=="" and app.find_child("PackTear",true,false)!=null,"A short tear returns without opening")
 check(app.run.pending_card_pack()==before and app.run.state.ore==ore and app.run.rng.state==rng,"Tearing is presentation-only and never charges or rerolls")
 await touch_drag(seam,seam+Vector2(240,0))
 await create_timer(1.1).timeout
 check(app.find_child("PackTear",true,false)==null and app.pack_revealed_id!="","A real viewport tear reveals the saved candidates")
 var choices=[]
 for button in app.find_children("*","Button",true,false):
  if button.text=="带走这张":choices.append(button)
 check(choices.size()==before.candidates.size(),"Every candidate has one selection button")
 var count=app.run.state.deck.size()
 await click(choices[0].get_global_rect().get_center())
 check(app.page=="shop" and app.run.pending_card_pack().is_empty(),"Selecting by viewport input closes the pending reward")
 check(app.run.state.deck.size()==count+1 and app.run.state.deck.has(before.candidates[0]),"Exactly one selected card enters the real expedition deck")
 check(not app.run.claim_pack_card(0),"A selected pack cannot be claimed twice")
 check(Reveal.color_for("boss")==Color("f3c75d") and Reveal.color_for("spell")==Color("b785ed") and Reveal.color_for("common")==Color("e7e8e7"),"Boss/spell/common rarity lights map to gold/purple/white")
 check(app.run.buy_card_pack("desert"),"A second pack can be bought after the first is resolved")
 check(app.persist_progress(),"A pending pack is checkpointed")
 var restored=app.Run.new()
 check(restored.load_from(SAVE) and restored.pending_card_pack()==app.run.pending_card_pack(),"Pending candidates survive save/load without a reroll")
 app.profile.data.settings.reduced_motion=true
 for dimensions in [Vector2i(720,1280),Vector2i(1440,3200)]:
  root.size=dimensions
  await settle()
  for scale in [1.0,1.25]:
   app.profile.data.settings.text_scale=scale
   app.build_theme()
   for target in ["sealed","choices","shop_cards","shop_packs","shop_new_pack"]:
    await prepare(350)
    if target=="choices":app.find_child("PackTear",true,false).tear_open()
    elif target.begins_with("shop"):
     if target=="shop_new_pack":app.run.skip_pack()
     app.page="shop";app.shop_tab="cards" if target=="shop_cards" else "packs";app.render()
    await settle()
    var margin=app.body_scroll.get_parent()
    margin.add_theme_constant_override("margin_top",64)
    margin.add_theme_constant_override("margin_bottom",32)
    await settle()
    within_screen("%s %s scale%s" % [target,dimensions,scale])
 # Full deck with two Bosses can replace an ordinary card with an ordinary reward.
 app.run.new_run(351)
 app.run.state.homes=2;app.run.state.ore=100;app.run.state.defeated=["desert","slimegod"]
 app.run.state.deck=[]
 for id in app.Catalog.CARDS:
  if app.Catalog.is_collectible(id) and not app.Catalog.CARDS[id].get("boss",false) and app.run.state.deck.size()<28:app.run.state.deck.append(id)
 app.run.state.deck.append_array(["desert","slimegod"])
 app.run.open_shop();app.run.buy_card_pack("desert")
 Market.begin_pack_choice(app,0)
 await settle()
 check(app.page=="shop" and app.run.state.deck.size()==31,"A pack card is added to a deck above the former limit without replacement")
 app.queue_free()
 await settle()
 for suffix in ["",".tmp",".profile",".profile.tmp"]:
  if FileAccess.file_exists(SAVE+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE+suffix))
 print("PACK UI TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)

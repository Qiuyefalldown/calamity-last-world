extends SceneTree

func _initialize() -> void:
 if "background" in OS.get_cmdline_user_args():
  root.mode=Window.MODE_MINIMIZED
  root.unfocusable=true
 call_deferred("capture")

func capture() -> void:
 var args=Array(OS.get_cmdline_user_args())
 if "batch" not in args:
  await capture_case(args)
 else:
  var common=["background"]
  for argument in args:
   if argument.begins_with("output="):common.append(argument)
  var targets=["battle","drag","camp","route","forge","room","lab","boss_reward","witch_lore","gallery","boss_gallery"]
  for mode in [[],["phone"],["phone","large_text"]]:
   for target in targets:
    await capture_case([target]+common+mode)
  for offset in [1300,2600]:
   await capture_case(["gallery",str(offset)]+common+["phone"])
  await capture_case(["boss_gallery","600"]+common+["phone"])
 quit()

func capture_case(args: Array) -> void:
 var background="background" in args
 var capture_viewport: Viewport=root
 if background:
  var offscreen=SubViewport.new()
  offscreen.size=Vector2i(720,1610) if "phone" in args else Vector2i(720,1280)
  offscreen.render_target_update_mode=SubViewport.UPDATE_ALWAYS
  offscreen.gui_embed_subwindows=true
  root.add_child(offscreen)
  capture_viewport=offscreen
 var app=load("res://main.tscn").instantiate()
 app.save_path="user://visual_review_run.json"
 capture_viewport.add_child(app)
 await process_frame
 app.run.new_run(20261028)
 var target=args[0] if not args.is_empty() else "battle"
 if "small" in args and not background: root.size=Vector2i(360,640)
 if "phone" in args and not background: root.size=Vector2i(450,1006)
 if "large_text" in args: app.profile.data.settings.text_scale=1.25;app.build_theme()
 if "reduced" in args: app.profile.data.settings.reduced_motion=true
 match target:
  "battle", "selected", "drag":
   app.run.start_battle()
   app.run.state.battle.hand=["slime","zombie","flinx","heal","net","crystal"]
   app.run.state.battle.hand_inherited=[false,false,false,false,false,false]
   app.run.state.battle.enemy=[app.run.unit("hornet"),app.run.unit("turtle"),null,null]
   app.page="game"
   if target=="selected":app.selected=0
  "gallery":
   app.page="gallery"
  "boss_gallery", "witch", "witch_contract", "witch_lore":
   app.profile.data.bosses=app.run.Catalog.BOSSES.map(func(b):return b.id)
   for id in app.profile.data.bosses:app.profile.discover(id,true)
   app.gallery_filter="Boss"
   app.page="gallery"
  "camp":app.page="game"
  "route", "map":
   for step in range(2):
    var options=app.run.available_route_nodes()
    var chosen=options[0]
    for option in options:
     if option.type!="hunt":chosen=option;break
    app.run.choose_route_node(chosen.id)
    if app.run.state.phase=="battle":
     app.run.state.battle.enemy_hp=0
     app.run.check_result()
     app.run.claim_card()
    app.run.clear_route_destination()
   app.run.state.ore=6
   app.run.state.materials.wood=3
   app.run.state.materials.crystal=1
   app.run.state.materials.scrap=1
   app.page="map"
  "forge":
   app.run.state.ore=14
   app.run.state.materials.wood=3
   app.run.state.materials.crystal=2
   app.run.state.materials.scrap=2
   app.forge_target="slime"
   app.page="forge"
  "room":
   app.run.state.room.clues=["window","cards"]
   app.page="room"
  "lab":
   app.run.state.stage=3
   app.run.state.flags["lab_discovered"]=true
   app.run.state.experiment=2
   app.run.state.ore=12
   app.run.state.materials.scrap=2
   app.page="lab"
  "settings":app.page="settings"
  "music":app.page="music"
  "reward":
   app.run.state.phase="card_reward"
   app.run.state.rewards=["net","granite","drone"]
   app.page="game"
  "boss_reward":
   app.run.start_battle(true)
   var boss_battle: Dictionary=app.run.state.battle
   boss_battle.enemy.fill(null)
   boss_battle.enemy_queue.fill(null)
   boss_battle.boss_entity_uid=0
   var draw_index: int=boss_battle.enemy_draw.find(str(boss_battle.boss_id))
   if draw_index>=0:boss_battle.enemy_draw.remove_at(draw_index)
   var boss_entity: Dictionary=app.run._enemy_unit(str(boss_battle.boss_id),false)
   boss_battle.enemy[0]=boss_entity
   app.run.damage_unit_direct("enemy",0,int(boss_entity.hp))
   app.run.check_result()
   app.page="game"
  "form_battle":
   app.run.state.boss_forms={"desert":"contract","calamitas":"trophy"}
   app.run.start_battle(true)
   app.run.state.battle.hand=["desert","calamitas","slime","heal"]
   app.run.state.battle.hand_inherited=[false,false,false,false]
   app.page="game"
  _:app.page="menu"
 app.render()
 await process_frame
 await process_frame
 if target=="witch":
  app.show_card_details("calamitas")
  await process_frame
 if target=="witch_lore":
  app.show_card_details("calamitas")
  await process_frame
  app.find_child("CardDetailTabs",true,false).current_tab=1
  await process_frame
 if target=="witch_contract":
  app.show_card_details("calamitas",false,"contract")
  await process_frame
  await process_frame
  await process_frame
 if args.size()>1 and args[1].is_valid_int():
  app.body_scroll.scroll_vertical=int(args[1])
  await process_frame
 if target=="drag":
  var hand=app.find_child("HandCards",true,false)
  var point=hand.get_child(0).get_global_rect().get_center()
  var touch=InputEventScreenTouch.new()
  touch.index=0
  touch.pressed=true
  touch.position=point
  capture_viewport.push_input(touch,true)
  await process_frame
  var motion=InputEventScreenDrag.new()
  motion.index=0
  motion.position=point+Vector2(90,-150)
  motion.relative=Vector2(90,-150)
  capture_viewport.push_input(motion,true)
  for frame in range(3):await process_frame
 if target=="selected":
  app.fx.burst(Vector2(300,450),Color("9bebae"),"capture")
  app.fx.cast(Vector2(100,920),Vector2(350,400),"bolt",Color("7abdeb"))
  await create_timer(0.12).timeout
  await process_frame
  await process_frame
 var dir="res://../docs/visual-review"
 for argument in args:
  if argument.begins_with("output="):
   dir=argument.trim_prefix("output=")
 var absolute=ProjectSettings.globalize_path(dir)
 DirAccess.make_dir_recursive_absolute(absolute)
 var suffix="-small" if "small" in args else "-large-text" if "large_text" in args else ""
 if "phone" in args:suffix+="-phone"
 if args.size()>1 and args[1].is_valid_int():suffix+="-"+args[1]
 var output=absolute+"/"+("0.3-" if background else "")+target+suffix+".png"
 if background:
  RenderingServer.force_draw(true,0.016)
  await process_frame
  RenderingServer.force_draw(true,0.016)
 capture_viewport.get_texture().get_image().save_png(output)
 print("VISUAL REVIEW: ",output)
 app.queue_free()
 await process_frame
 if capture_viewport!=root:capture_viewport.queue_free()
 await process_frame







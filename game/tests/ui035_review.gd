extends SceneTree
## Isolated GPU acceptance captures; never launch against the player's userdata.
var output=""
func _initialize() -> void:
 root.mode=Window.MODE_MINIMIZED
 root.unfocusable=true
 call_deferred("capture")
func settle(seconds: float=0.32) -> void:
 await create_timer(seconds).timeout
 for _i in range(8):await process_frame
func arrange(app,mode: String) -> void:
 await settle(0.01)
 var margin=app.body_scroll.get_parent() as MarginContainer
 margin.add_theme_constant_override("margin_top",80 if mode=="large" else 64 if mode=="phone" else 16)
 margin.add_theme_constant_override("margin_bottom",48 if mode=="large" else 32 if mode=="phone" else 16)
 await settle()
func picture(viewport: SubViewport,name: String) -> void:
 RenderingServer.force_draw(true,0.016)
 await process_frame
 RenderingServer.force_draw(true,0.016)
 var texture=viewport.get_texture().get_image()
 if texture==null:push_error("GPU image unavailable");quit(1);return
 var path=output+"/0.35-"+name+".png"
 texture.save_png(path)
 print("REVIEW: ",path)
func capture() -> void:
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("output="):output=arg.trim_prefix("output=")
 if output=="":push_error("Review output required");quit(1);return
 DirAccess.make_dir_recursive_absolute(output)
 for mode in ["base","phone","large"]:
  var viewport=SubViewport.new()
  viewport.size=Vector2i(720,1280) if mode=="base" else Vector2i(720,1610)
  viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
  viewport.gui_embed_subwindows=true
  root.add_child(viewport)
  var app=load("res://main.tscn").instantiate()
  app.save_path="user://ui035_visual.json"
  viewport.add_child(app)
  await settle()
  app.profile.data.settings.text_scale=1.25 if mode=="large" else 1.0
  app.build_theme()
  for stage in [0,3,4]:
   app.run.new_run(350)
   app.run.state.stage=stage
   app.run.state.erase("route_graph_snapshot")
   app.run.ensure_campaign_data()
   app.page="map"
   app.render()
   await arrange(app,mode)
   await picture(viewport,"map%d-%s" % [stage,mode])
  app.run.new_run(350)
  app.run.state.stage=3
  app.run.state.erase("route_graph_snapshot")
  app.run.ensure_campaign_data()
  app.run.start_battle(true)
  app.page="game"
  app.mode="play"
  app.render()
  await arrange(app,mode)
  await picture(viewport,"battle-"+mode)
  app.run.new_run(350)
  app.run.state.homes=2
  app.run.state.ore=100
  app.run.state.defeated=["desert"]
  app.run.open_shop()
  app.page="shop"
  app.shop_tab="packs"
  app.render()
  await arrange(app,mode)
  await picture(viewport,"shop-"+mode)
  # Find a valid, reproducible draw showing all three requested light categories.
  for seed_value in range(1,500):
   app.run.new_run(seed_value)
   app.run.state.homes=2
   app.run.state.ore=100
   app.run.state.defeated=["desert"]
   app.run.open_shop()
   app.run.buy_card_pack("desert")
   var rarities=[]
   for id in app.run.pending_card_pack().candidates:rarities.append(app.Catalog.rarity(id))
   if rarities.has("boss") and rarities.has("spell") and rarities.has("common"):break
  app.page="pack"
  app.pack_revealed_id=""
  app.render()
  await arrange(app,mode)
  await picture(viewport,"sealed-"+mode)
  app.find_child("PackTear",true,false).progress=0.55
  await settle()
  await picture(viewport,"tear-"+mode)
  app.find_child("PackTear",true,false).tear_open()
  await create_timer(0.5).timeout
  await arrange(app,mode)
  await picture(viewport,"reveal-"+mode)
  await settle(1.1)
  await picture(viewport,"choices-"+mode)
  app.run.skip_pack()
  app.run.state.deck=app.Catalog.CARDS.keys()
  app.page="deck"
  app.deck_page=0
  app.render()
  await arrange(app,mode)
  await picture(viewport,"deck-"+mode)
  var pager=app.find_child("PagedCards",true,false)
  while not pager.next_button.disabled:
   pager.next_button.pressed.emit()
   await settle(0.16)
  await picture(viewport,"decklast-"+mode)
  viewport.queue_free()
  await process_frame
 quit()

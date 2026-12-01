extends SceneTree
## Isolated minimized GPU review of the shop set, never the player's save.
func _initialize() -> void:
 root.mode=Window.MODE_MINIMIZED
 root.unfocusable=true
 call_deferred("capture")
func settle(seconds: float=0.3) -> void:
 await create_timer(seconds).timeout
 for _i in range(8):await process_frame
func capture() -> void:
 var output=""
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("output="):output=arg.trim_prefix("output=")
 if output=="":push_error("Output required");quit(1);return
 DirAccess.make_dir_recursive_absolute(output)
 for mode in ["base","phone","large"]:
  for target in ["shelves","pending","multi"]:
   var viewport=SubViewport.new()
   viewport.size=Vector2i(720,1280) if mode=="base" else Vector2i(720,1610)
   viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
   viewport.gui_embed_subwindows=true
   root.add_child(viewport)
   var app=load("res://main.tscn").instantiate()
   app.save_path="user://shop035_visual.json"
   viewport.add_child(app)
   await settle()
   app.run.new_run(350)
   app.run.state.homes=2
   app.run.state.ore=100
   app.run.state.defeated=["desert"]
   app.run.open_shop()
   app.profile.data.settings.text_scale=1.25 if mode=="large" else 1.0
   app.build_theme()
   if target=="pending":app.run.buy_card_pack("desert")
   if target=="multi":
    for index in range(5):
     var extra=app.CardPacks.catalog("desert")
     extra.id="review_extra%d" % index
     extra.name="荒漠补给%d" % index
     app.CardPacks.register_pack(extra)
   app.page="shop"
   app.render()
   await settle(0.01)
   var margin=app.body_scroll.get_parent()
   margin.add_theme_constant_override("margin_top",80 if mode=="large" else 64 if mode=="phone" else 16)
   margin.add_theme_constant_override("margin_bottom",48 if mode=="large" else 32 if mode=="phone" else 16)
   await settle()
   RenderingServer.force_draw(true,0.016)
   await process_frame
   RenderingServer.force_draw(true,0.016)
   var picture=viewport.get_texture().get_image()
   if picture==null:push_error("No GPU texture");quit(1);return
   var path=output+"/0.35-shop-"+target+"-"+mode+".png"
   picture.save_png(path)
   print("REVIEW: ",path)
   viewport.queue_free()
   await process_frame
 quit()

extends SceneTree
## Run only from a minimized, unfocusable, isolated GPU review project.
func _initialize() -> void:
 root.mode=Window.MODE_MINIMIZED
 root.unfocusable=true
 call_deferred("capture")
func settle() -> void:
 await create_timer(0.25).timeout
 for _i in range(8):await process_frame
func capture() -> void:
 var output=""
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("output="):output=arg.trim_prefix("output=")
 if output=="":push_error("Review output required");quit(1);return
 DirAccess.make_dir_recursive_absolute(output)
 for mode in ["base","phone","large"]:
  for target in ["deck","deck_last","inherit","swap","forge"]:
   var viewport=SubViewport.new()
   viewport.size=Vector2i(720,1280) if mode=="base" else Vector2i(720,1600)
   viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
   viewport.gui_embed_subwindows=true
   root.add_child(viewport)
   var app=load("res://main.tscn").instantiate()
   app.save_path="user://pagination035_visual.json"
   viewport.add_child(app)
   await settle()
   app.run.new_run(350)
   app.run.state.deck.append("desert")
   app.run.state.defeated=["desert"]
   app.run.state.boss_forms={"desert":"contract"}
   app.page="deck" if target=="deck_last" else target
   app.profile.data.settings.text_scale=1.25 if mode=="large" else 1.0
   app.build_theme()
   if target=="inherit":app.pending_inheritance=app.run.Inheritance.snapshot({"deck":app.Catalog.CARDS.keys()})
   if target in ["swap","forge"]:
    app.run.state.deck=[]
    for id in app.Catalog.CARDS:
     if id!="baby" and not app.Catalog.CARDS[id].get("boss",false):app.run.state.deck.append(id)
   if target=="swap":app.pending_transaction={"kind":"monument","id":"desert","map":false,"return":"game"}
   if target=="forge":
    app.run.state.route_destination="forge"
    app.run.state.active_forge_node="l0-c0"
   app.render()
   await settle()
   var margin=app.body_scroll.get_parent() as MarginContainer
   margin.add_theme_constant_override("margin_top",80 if mode=="large" else 64 if mode=="phone" else 16)
   margin.add_theme_constant_override("margin_bottom",48 if mode=="large" else 32 if mode=="phone" else 16)
   await settle()
   if target=="deck_last":
    for button in app.find_children("*","Button",true,false):
     if button.text=="下一页" and not button.disabled:button.pressed.emit();break
    await settle()
   RenderingServer.force_draw(true,0.016)
   await process_frame
   RenderingServer.force_draw(true,0.016)
   var picture=viewport.get_texture().get_image()
   if picture==null:push_error("No GPU image");quit(1);return
   var path=output+"/0.35-"+target+"-"+mode+".png"
   picture.save_png(path)
   print("REVIEW: ",path)
   viewport.queue_free()
   await process_frame
 quit()

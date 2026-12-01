extends SceneTree
## GPU offscreen review. Launch only from a minimized, isolated QA project.
func _initialize() -> void:
 root.mode=Window.MODE_MINIMIZED
 root.unfocusable=true
 call_deferred("capture")

func capture() -> void:
 var output=""
 var targets=["battle","deck","inherit","forge","forge_detail","shop","swap","camp","route","lore","information","archive","monument","death","death_intro","hurt"]
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("output="):output=arg.trim_prefix("output=")
  if arg.begins_with("targets="):targets=Array(arg.trim_prefix("targets=").split(","))
 if output=="":push_error("Explicit review output is required");quit(1);return
 DirAccess.make_dir_recursive_absolute(output)
 for review in ["base","phone","large"]:
  for target in targets:
   var viewport=SubViewport.new()
   viewport.size=Vector2i(720,1280) if review=="base" else Vector2i(720,1610)
   viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
   viewport.gui_embed_subwindows=true
   root.add_child(viewport)
   var app=load("res://main.tscn").instantiate()
   app.save_path="user://ui031_visual_fixture.json"
   viewport.add_child(app)
   for frame in range(3):await process_frame
   var fixture=load("res://tests/revision031_ui_test.gd")
   fixture.prepare(app,"battle" if target=="hurt" else target)
   app.profile.data.settings.text_scale=1.25 if review=="large" else 1.0
   app.build_theme()
   if target=="camp":
    app.page="game"
    app.run.state.stage=7
    app.run.state.defeated=app.run.Catalog.BOSSES.slice(0,7).map(func(b):return b.id)
   if target=="lore":app.page="gallery"
   if target=="information":app.page="map"
   if target=="route":app.page="map"
   if target=="archive":app.profile.archive_run(app.run.state,true)
   if target in ["five_lane","five_lane_empty"]:
    app.run.new_run(315)
    app.run.start_battle(true,5)
    var battle: Dictionary=app.run.state.battle
    battle.hand=["slime","bolt","heal","flare","crystal","net"]
    battle.hand_inherited=[false,false,false,false,false,false]
    battle.energy=5
    battle.turn=3
    battle.hazard=4
    if target=="five_lane":
     battle.board=[app.run.unit("slime"),app.run.unit("zombie"),app.run.unit("turtle"),app.run.unit("granite"),app.run.unit("wulfrum")]
     battle.enemy=[app.run.unit("flinx",false),app.run.unit("hornet",false),app.run.unit("crab",false),app.run.unit("spider",false),app.run.unit("imp",false)]
    else:
     battle.board.fill(null)
     battle.enemy.fill(null)
    app.page="game"
   if target in ["death","death_intro"]:
    app.run.state.phase="ending"
    app.run.state.ending="烛火熄灭"
    app.run.state.hp=0
    app.run.Records.record_card_event(app.run.state,"zombie","played",7)
    app.run.Records.record_card_event(app.run.state,"zombie","upgraded",3)
    app.run.Records.add_seconds(app.run.state,627)
    app.page="game"
   app.render()
   if target=="hurt":
    app.fx.player_hurt(5)
    app.fx.set_process(false)
   if target=="death":await create_timer(1.0).timeout
   if target=="death_intro":await create_timer(0.2).timeout
   for frame in range(4):await process_frame
   if target=="lore":app.show_card_details("wulfrum")
   if target=="information":app.show_info("路线节点","从底部向上选择相连节点。矿洞、猎场、终端权重各为 1，建屋和工作台为 0.5，篝火为 0.6，Boss 纪念碑为 0.3。Boss 前只出现篝火或工作台，可留空位。\n\n本局首次篝火、建屋、工作台强化免费；每次工作台最多强化两次。")
   for frame in range(4):await process_frame
   RenderingServer.force_draw(true,0.016)
   await process_frame
   RenderingServer.force_draw(true,0.016)
   var picture=viewport.get_texture().get_image()
   if picture==null:push_error("No GPU image");quit(1);return
   var path=output+"/0.31-"+target+"-"+review+".png"
   picture.save_png(path)
   print("REVIEW: ",path)
   viewport.queue_free()
   await process_frame
 quit()

extends SceneTree
const Playback=preload("res://scripts/combat_playback.gd")
func _initialize() -> void:
 root.mode=Window.MODE_MINIMIZED
 root.unfocusable=true
 call_deferred("capture")
func picture(viewport: SubViewport,path: String) -> void:
 RenderingServer.force_draw(true,0.016)
 await process_frame
 RenderingServer.force_draw(true,0.016)
 var result=viewport.get_texture().get_image()
 if result==null:push_error("No GPU image");quit(1);return
 result.save_png(path)
 print("REVIEW: ",path)
func capture() -> void:
 var output=""
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("output="):output=arg.trim_prefix("output=")
 if output=="":quit(1);return
 for mode in ["base","phone","large"]:
  var viewport=SubViewport.new()
  viewport.size=Vector2i(720,1280) if mode=="base" else Vector2i(720,1610)
  viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
  root.add_child(viewport)
  var app=load("res://main.tscn").instantiate()
  app.save_path="user://combat035_visual.json"
  viewport.add_child(app)
  await create_timer(0.2).timeout
  app.run.new_run(35043);app.run.start_battle(false,5 if mode=="large" else 4)
  var b=app.run.state.battle
  b.board.fill(null);b.enemy.fill(null)
  b.board[0]=app.run.unit("zombie",true)
  b.enemy[0]=app.run.unit("skeleton",false)
  b.enemy[0].hp=20;b.enemy[0].max_hp=20
  b.enemy_hp=500;b.enemy_max_hp=500
  app.profile.data.settings.text_scale=1.25 if mode=="large" else 1.0
  app.build_theme();app.page="game";app.render()
  await create_timer(0.05).timeout
  var margin=app.body_scroll.get_parent()
  margin.add_theme_constant_override("margin_top",80 if mode=="large" else 64 if mode=="phone" else 16)
  margin.add_theme_constant_override("margin_bottom",48 if mode=="large" else 32 if mode=="phone" else 16)
  await create_timer(0.3).timeout
  var player=Playback.new();app.fx.add_child(player);player.configure(app,app.ally_slots,app.enemy_slots)
  app.run.end_turn()
  var event=app.run.attack_sequence()[0]
  player.start([event])
  # Freeze the real tween at exact instants; minimized rendering may have low FPS.
  player.tween.pause()
  player.tween.custom_step(0.07)
  await picture(viewport,output+"/0.35-attack-lift-"+mode+".png")
  player.tween.custom_step(0.17)
  await picture(viewport,output+"/0.35-attack-contact-"+mode+".png")
  player.tween.custom_step(0.12)
  await picture(viewport,output+"/0.35-attack-return-"+mode+".png")
  player.tween.play()
  if not player.completed:await player.finished
  player.queue_free()
  viewport.queue_free()
  await process_frame
 quit()

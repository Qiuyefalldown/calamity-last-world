extends SceneTree
var checks=0
var failures=0
const SAVE="user://death_summary_fixture.json"
func _initialize() -> void:call_deferred("exercise")
func check(value: bool, message: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(message)
func settle() -> void:
 for _i in range(4):await process_frame
func prepare(app) -> void:
 app.run.new_run(310)
 app.run.Records.record_card_event(app.run.state,"zombie","played",5)
 app.run.Records.record_card_event(app.run.state,"zombie","upgraded",3)
 app.run.Records.record_card_event(app.run.state,"eye","acquired",2)
 app.run.Records.add_seconds(app.run.state,123)
 app.run.state.hp=0
 app.run.state.phase="ending"
 app.run.state.ending="烛火熄灭"
 app.page="game"
 app.ending_intro_run_id=""
 app.render()
func exercise() -> void:
 var app=load("res://main.tscn").instantiate()
 app.save_path=SAVE
 root.add_child(app)
 root.content_scale_size=Vector2i(720,1280)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
 root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
 await settle()
 prepare(app)
 await settle()
 var summary=app.find_child("DeathSummary",true,false)
 check(summary!=null,"Death renders its expedition summary")
 check(summary.position.y>18 and summary.modulate.a<1,"Summary begins below its resting position and fades in")
 var before=app.run.state.stats.duplicate(true)
 await create_timer(1.0).timeout
 check(absf(summary.position.y-18)<0.5 and is_equal_approx(summary.modulate.a,1.0),"Summary settles after its upward reveal")
 check(app.run.state.stats==before,"Viewing the summary does not add card counters")
 app.render()
 await settle()
 check(is_equal_approx(app.find_child("DeathSummary",true,false).modulate.a,1.0),"The same death does not replay the intro on redraw")
 app.profile.data.settings.reduced_motion=true
 prepare(app)
 await settle()
 check(is_equal_approx(app.find_child("DeathSummary",true,false).modulate.a,1.0),"Reduced motion shows the complete result immediately")
 for dimensions in [Vector2i(720,1280),Vector2i(1440,3220)]:
  root.size=dimensions
  for text_scale in [1.0,1.25]:
   app.profile.data.settings.text_scale=text_scale
   app.build_theme()
   prepare(app)
   await settle()
   summary=app.find_child("DeathSummary",true,false)
   check(summary.get_combined_minimum_size().y<=summary.size.y+2,"Death content fits %s at %s text" % [dimensions,text_scale])
   check(app.root_box.size.y<=app.body_scroll.size.y+2,"Death page remains fixed in one screen")
 app.run.new_run(311)
 app.run.start_battle(false)
 app.run.state.max_hp=36
 app.run.state.hp=20
 app.run.state.battle.board=[app.run.unit("mushroom"),app.run.unit("mushroom"),null,null]
 app.run.state.battle.enemy=[null,null,app.run.unit("eye",false),null]
 app.page="game"
 app.render()
 await app.finish_turn()
 check(app.run.state.hp>20 and app.run.last_player_damage==3,"Actual wounds are counted even when same-turn healing raises net HP")
 check(app.fx.hurt_tint_remaining>0 and app.fx.shake_offset==Vector2.ZERO,"Actual battle damage triggers tint while reduced motion suppresses shake")
 app.queue_free()
 await settle()
 for suffix in ["",".tmp",".profile",".profile.tmp"]:
  if FileAccess.file_exists(SAVE+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE+suffix))
 print("DEATH SUMMARY TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)

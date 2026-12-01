extends SceneTree
const Run=preload("res://scripts/run.gd")
const Sequence=preload("res://scripts/combat_sequence.gd")
const Playback=preload("res://scripts/combat_playback.gd")
const SAVE="user://combat_playback035_fixture.json"
class CrossLaneRun:
 extends "res://scripts/run.gd"
 func attack_plan(side: String, lane: int, targets: Array=[], hit_count: int=-1) -> Array:
  if side=="board" and lane==0:return super.attack_plan(side,lane,[3,1],2)
  return super.attack_plan(side,lane,targets,hit_count)
var checks=0
var failures=0
var app
func _initialize() -> void:call_deferred("exercise")
func check(value: bool,message: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(message)
func settle() -> void:
 for _i in range(8):await process_frame
func prepare(lanes: int=4) -> void:
 app.run.new_run(35041)
 app.run.start_battle(false,lanes)
 var b=app.run.state.battle
 b.board.fill(null);b.enemy.fill(null)
 b.board[0]=app.run.unit("zombie",true)
 b.board[0].hp=20;b.board[0].max_hp=20
 b.enemy[0]=app.run.unit("skeleton",false)
 b.enemy[0].hp=20;b.enemy[0].max_hp=20
 b.enemy_hp=500;b.enemy_max_hp=500
 app.page="game";app.mode="play";app.render()
 await settle()
func click(point: Vector2) -> void:
 for pressed in [true,false]:
  var event=InputEventMouseButton.new()
  event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed;event.position=point
  root.push_input(event,true)
  await process_frame
func exercise() -> void:
 var plan=Sequence.plan("board",2,[4,0],2,5)
 check(plan.map(func(e):return e.target_lane)==[0,0,4,4],"Cross-lane target chains are ordered from left to right")
 check(plan.map(func(e):return e.hit_index)==[0,1,0,1],"Each target's chain retains its strike indices")
 check(Sequence.plan("enemy",0,[5],1,5).is_empty(),"Invalid target lanes are rejected")
 check(Sequence.plan("board",0,[2.0],1,5)[0].target_lane==2,"Whole-number JSON target lanes are accepted")
 var cross_run=CrossLaneRun.new()
 cross_run.new_run(35042);cross_run.start_battle(false,5)
 var cross_battle=cross_run.state.battle
 cross_battle.board.fill(null);cross_battle.enemy.fill(null)
 cross_battle.board[0]=cross_run.unit("zombie",true)
 for lane in [1,3]:
  cross_battle.enemy[lane]=cross_run.unit("skeleton",false)
  cross_battle.enemy[lane].hp=20;cross_battle.enemy[lane].max_hp=20
 cross_battle.enemy_hp=500;cross_battle.enemy_max_hp=500
 cross_run.end_turn()
 check(cross_battle.enemy[1].hp==16 and cross_battle.enemy[3].hp==16,"An extended attack plan resolves actual cross-lane chained damage")
 check(cross_run.attack_sequence().slice(0,4).map(func(e):return e.target_lane)==[1,1,3,3],"Extended rules and animation records use the same ordered plan")
 var run=Run.new()
 run.new_run(35);run.start_battle(false,5)
 var b=run.state.battle
 b.board.fill(null);b.enemy.fill(null)
 b.board[0]=run.unit("exo",true);b.board[1]=run.unit("zombie",true);b.board[4]=run.unit("blue_slime",true)
 b.enemy[3]=run.unit("skeleton",false);b.enemy_hp=500;b.enemy_max_hp=500
 var rng_before=run.rng.state
 check(run.attack_plan("board",0,[4,1],2).map(func(e):return e.target_lane)==[1,1,4,4],"Run exposes the same ordered cross-lane plan interface")
 check(run.rng.state==rng_before,"Planning does not consume battle randomness")
 run.end_turn()
 var sequence=run.attack_sequence()
 check(sequence.map(func(e):return e.source_side+str(e.source_lane))==["board0","board0","board1","board4","enemy3"],"Actual card and repeated-strike resolution both run left to right")
 sequence[0].source_lane=4
 check(run.attack_sequence()[0].source_lane==0,"Presentation consumers receive independent event copies")
 run.new_run(36);run.start_battle()
 b=run.state.battle;b.board.fill(null);b.enemy.fill(null)
 b.board[0]=run.unit("exo",true);b.board[0].hp=1
 b.enemy[0]=run.unit("granite",false);b.enemy[0].hp=20;b.enemy[0].max_hp=20
 b.enemy_hp=500;b.enemy_max_hp=500
 run.end_turn()
 check(run.attack_sequence().filter(func(e):return e.source_side=="board").size()==1,"Retaliation killing a double attacker prevents a phantom second strike")
 check(run.attack_sequence()[0].board_after[0]==null,"Impact snapshots include attacker deaths")
 root.size=Vector2i(720,1280)
 app=load("res://main.tscn").instantiate();app.save_path=SAVE;root.add_child(app)
 await settle()
 for lanes in [4,5]:
  await prepare(lanes)
  var end_button: Button
  for button in app.find_children("*","Button",true,false):
   if button.text.begins_with("结束回合"):end_button=button
  check(end_button!=null,"Battle offers an end-turn control")
  await click(end_button.get_global_rect().get_center())
  var player=app.combat_playback
  check(is_instance_valid(player) and app.animating,"A real viewport click starts card-frame playback")
  var impacts: Array=[]
  player.impact.connect(func(event,_point):impacts.append(event.source_side))
  await create_timer(0.045).timeout
  check(player.ghost.scale.x>1.0 and player.ghost.position.y<player.rectangles.board[0].position.y,"The source frame lifts and grows before charging")
  var restored=Run.new()
  check(restored.load_from(SAVE) and restored.state.battle.turn==2,"The resolved turn is checkpointed before presentation ends")
  if not player.completed:await player.finished
  await settle()
  check(impacts==["board","enemy"],"Both sides collide in actual resolution order")
  check(not app.animating and app.combat_playback==null,"Playback restores input and removes its temporary frames")
  check(app.run.state.battle.turn==2,"Animation never resolves the turn twice")
 await prepare(5)
 var cross=Playback.new();app.fx.add_child(cross);cross.configure(app,app.ally_slots,app.enemy_slots)
 app.run.state.battle.enemy[1]=app.run.unit("skeleton",false)
 app.run.state.battle.enemy[1].hp=20
 app.run.state.battle.enemy[1].max_hp=20
 app.run.state.battle.enemy[4]=app.run.unit("skeleton",false)
 app.run.state.battle.enemy[4].hp=20
 app.run.state.battle.enemy[4].max_hp=20
 var records: Array=[]
 for strike in Sequence.plan("board",0,[4,1],1,5):
  var event=Sequence.begin(app.run.state,strike,0)
  app.run.damage_unit("enemy",strike.target_lane,1)
  Sequence.finish(event,app.run.state,0);records.append(event)
 var target_order: Array=[]
 cross.impact.connect(func(event,point):
  target_order.append(event.target_lane)
  check(is_equal_approx(point.x,app.enemy_slots[event.target_lane].get_global_rect().get_center().x),"Cross-lane playback impacts the requested frame"))
 cross.start(records)
 if not cross.completed:await cross.finished
 check(target_order==[1,4] and records.map(func(event):return event.damage_dealt)==[1,1],"Actual cross-lane damage is animated in ordered target plan")
 check(not records[0].has("_target_refs") and not records[0].has("_target_hp_before") and not records[0].has("_opponent_hp_before"),"Finished trace records do not retain snapshot references")
 cross.queue_free();await settle()
 await _zero_damage_playback_cases()
 await _unit_vital_playback_cases()
 await prepare()
 app.finish_turn()
 await create_timer(0.04).timeout
 app.render()
 await settle()
 check(not app.animating and app.combat_playback==null and app.run.state.battle.turn==2,"Redraw cancels presentation safely without undoing or repeating the turn")
 await prepare()
 app.profile.data.settings.reduced_motion=true
 app.run.state.battle.board.fill(null)
 app.finish_turn()
 check(not app.animating and app.combat_playback==null,"Reduced motion resolves without moving-card frames")
 check(app.fx.hurt_tint_remaining>0 and app.fx.shake_remaining==0,"Reduced motion preserves damage tint without shake")
 await prepare()
 app.profile.data.settings.reduced_motion=true
 app.run.state.battle.hand=["bolt"]
 app.run.state.battle.hand_inherited=[false]
 app.run.state.battle.enemy[0]=app.run.unit("token_crimulan_paladin",false)
 app.page="game";app.selected=0
 var hp_before_spell: int=app.run.state.hp
 check(app.choose_lane(0,true),"A spell can resolve a damaging enemy death effect with reduced motion")
 check(app.run.state.hp==hp_before_spell-3 and app.fx.hurt_tint_remaining>0 and app.fx.shake_remaining==0,"Reduced motion retains real death-trigger damage feedback without flight or shake")
 app.queue_free();await settle()
 for suffix in ["",".tmp",".profile",".profile.tmp"]:
  if FileAccess.file_exists(SAVE+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE+suffix))
 print("COMBAT PLAYBACK TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)

func playback_summary(sequence: Array) -> Dictionary:
 var player=Playback.new()
 app.fx.add_child(player)
 player.configure(app,app.ally_slots,app.enemy_slots)
 var phases: Array=[]
 var impacts: Array=[]
 player.phase_started.connect(func(value):phases.append(value))
 player.impact.connect(func(event,_point):impacts.append(event))
 player.start(sequence)
 var summary={"count":player.events.size(),"phase":player.phase,"completed_immediately":player.completed,"phases":phases,"impacts":impacts}
 if not player.completed:player.cancel()
 await settle()
 player.queue_free()
 await settle()
 return summary

func _zero_damage_playback_cases() -> void:
 var summary: Dictionary
 var missing_field=await playback_summary([{"source_side":"board"},{"damage_dealt":0}])
 check(missing_field.count==0 and missing_field.completed_immediately and missing_field.phases.is_empty() and missing_field.impacts.is_empty(),"Missing and zero damage records finish synchronously without lift or impact")
 var empty=await playback_summary([])
 check(empty.count==0 and empty.completed_immediately and empty.phases.is_empty(),"Empty sequence completes synchronously")

 await prepare()
 var run=app.run
 var b=run.state.battle
 b.enemy.fill(null);b.enemy_queue.fill(null);b.board.fill(null)
 b.board[0]=run.unit("mushroom",true)
 run.state.max_hp=36
 run.state.hp=20
 app.render();await settle()
 app.finish_turn()
 var trace=run.attack_sequence()
 check(trace.size()==2 and trace[0].kind=="attack" and trace[0].damage_dealt==0 and trace[1].kind=="vitals" and trace[1].vital_steps[0].after==22 and run.state.hp==22,"Zero-attack Mushroom heals through an ordered vital event")
 var healing_playback=app.combat_playback
 check(is_instance_valid(healing_playback) and app.animating and healing_playback.events.size()==1 and healing_playback.healing_fx.size()==1,"Zero-attack healing shows crosses and keeps input locked")
 if is_instance_valid(healing_playback) and not healing_playback.completed:await healing_playback.finished
 await settle()
 check(not app.animating and app.combat_playback==null and run.state.hp==22,"Healing animation settles without applying model healing twice")

 await prepare()
 run=app.run;b=run.state.battle
 b.enemy.fill(null);b.enemy_queue.fill(null);b.board.fill(null)
 b.board[0]=run.unit("mushroom",true);b.board[0].atk=1
 b.enemy_hp=100
 app.render();await settle();run.end_turn()
 trace=run.attack_sequence()
 check(trace.size()==1 and trace[0].damage_dealt==1 and run.state.battle.enemy_hp==99,"An attack-buffed Mushroom records real damage")
 summary=await playback_summary(trace)
 check(summary.count==1 and summary.phase=="lift","A buffed Mushroom with real damage starts playback")

 await prepare()
 run=app.run;b=run.state.battle
 b.enemy.fill(null);b.enemy_queue.fill(null);b.board.fill(null)
 b.board[0]=run.unit("zombie",true);b.board[0].atk=1
 b.enemy[0]=run.unit("turtle",false);b.enemy[0].atk=0
 app.render();await settle();run.end_turn()
 trace=run.attack_sequence()
 check(trace.size()==2 and trace[0].damage_dealt==0,"Full armor reduction records no dealt damage")
 summary=await playback_summary(trace)
 check(summary.count==0 and summary.phases.is_empty(),"Fully armored strike does not animate")

 await prepare()
 run=app.run;b=run.state.battle
 b.enemy.fill(null);b.enemy_queue.fill(null);b.board.fill(null)
 b.board[0]=run.unit("zombie",true);b.board[0].atk=2
 b.enemy[0]=run.unit("turtle",false);b.enemy[0].atk=0
 var armored_hp_before: int = b.enemy[0].hp
 app.render();await settle();run.end_turn()
 trace=run.attack_sequence()
 check(trace[0].damage_dealt==1 and b.enemy[0].hp==armored_hp_before-1,"Armor reduction that leaves one damage is counted")
 summary=await playback_summary(trace)
 check(summary.count==1 and summary.phase=="lift","Partially mitigated strike still animates")

 await prepare()
 run=app.run;b=run.state.battle
 b.board.fill(null);b.enemy.fill(null);b.enemy_queue.fill(null)
 b.enemy[0]=run.unit("zombie",false);b.enemy[0].atk=2
 b.ward=2
 var hp_before=run.state.hp
 app.render();await settle();run.end_turn()
 trace=run.attack_sequence()
 check(trace.size()==1 and trace[0].damage_dealt==0 and trace[0].player_damage==0 and run.state.hp==hp_before,"Ward that absorbs all damage leaves no damage record")
 summary=await playback_summary(trace)
 check(summary.count==0 and summary.impacts.is_empty(),"Fully warded attack does not animate or impact")

 await prepare()
 run=app.run;b=run.state.battle
 b.enemy.fill(null);b.enemy_queue.fill(null);b.board.fill(null)
 b.board[0]=run.unit("zombie",true);b.board[0].atk=0;b.board[0].sigil="毒";b.board[0].traits=["毒"]
 b.enemy[0]=run.unit("skeleton",false);b.enemy[0].atk=0
 app.render();await settle();run.end_turn()
 trace=run.attack_sequence()
 check(trace[0].damage_dealt==1 and b.enemy[0].hp==1,"Poison damage is measured even when base attack is zero")
 summary=await playback_summary(trace)
 check(summary.count==1,"Poison damage starts playback")

 await prepare()
 run=app.run;b=run.state.battle
 b.enemy.fill(null);b.enemy_queue.fill(null);b.board.fill(null)
 b.board[0]=run.unit("zombie",true);b.board[0].atk=0;b.board[0].sigil="压迫";b.board[0].traits=["压迫"]
 var enemy_hp_before: int=b.enemy_hp
 app.render();await settle();run.end_turn()
 trace=run.attack_sequence()
 check(trace[0].damage_dealt==1 and b.enemy_hp==enemy_hp_before-1,"Pressure sigil damage is detected with zero base attack")
 summary=await playback_summary(trace)
 check(summary.count==1,"Pressure damage starts playback")

 await prepare()
 run=app.run;b=run.state.battle
 b.enemy.fill(null);b.enemy_queue.fill(null);b.board.fill(null)
 b.board[0]=run.unit("imp",true);b.board[0].atk=0;b.board[0].sigil="硫火";b.board[0].traits=["硫火"]
 b.enemy[0]=run.unit("skeleton",false);b.enemy[0].atk=0
 b.enemy[1]=run.unit("skeleton",false);b.enemy[1].atk=0
 app.render();await settle();run.end_turn()
 trace=run.attack_sequence()
 check(trace[0].damage_dealt==1 and b.enemy[1].hp==1,"Sulfur splash damage is detected with zero base attack")
 summary=await playback_summary(trace)
 check(summary.count==1,"Sulfur splash damage starts playback")

 await prepare()
 run=app.run;b=run.state.battle
 b.enemy.fill(null);b.enemy_queue.fill(null);b.board.fill(null)
 b.board[0]=run.unit("zombie",true);b.board[0].atk=2
 b.enemy[0]=run.unit("blue_slime",false);b.enemy[0].hp=1
 b.enemy[0].atk=0
 app.render();await settle();run.end_turn()
 trace=run.attack_sequence()
 check(trace[0].damage_dealt==1 and trace[0].enemy_after[0]==null,"Killed slime damage uses the original target reference after removal")
 summary=await playback_summary(trace)
 check(summary.count==1,"A lethal hit still animates after its target leaves the field")

func _unit_vital_playback_cases() -> void:
 await prepare()
 app.profile.data.settings.reduced_motion = false
 var battle: Dictionary = app.run.state.battle
 var target: Dictionary = battle.board[0]
 target.unit_uid = 17
 target.hp = 5
 var step := {"side":"board","lane":0,"kind":"heal","before":4,"after":5,"amount":1,"source_side":"board","source_lane":0,"target_id":"zombie","target_uid":17}
 var event := Sequence.unit_vital_event(app.run.state, step)
 check(event.kind == "unit_vitals" and event.unit_vital_steps.size() == 1 and event.vital_steps.is_empty() and event.board_after[0].unit_uid == 17,"Unit-vitals snapshots retain target identity without adding player vitals")
 var player := Playback.new()
 app.fx.add_child(player)
 player.configure(app, app.ally_slots, app.enemy_slots)
 var heal_impacts := 0
 var healed_display: Array[String] = []
 player.impact.connect(func(_record, _point): heal_impacts += 1)
 player.finished.connect(func():
  var finished_label := player.slots.board[0].find_child("HealthValue", true, false) as Label if player.slots.board[0] != null else null
  if is_instance_valid(finished_label): healed_display.append(finished_label.text))
 player.start([event])
 await process_frame
 var health_before_flight := player.slots.board[0].find_child("HealthValue", true, false) as Label
 check(player.events.size() == 1 and player.healing_fx.size() == 1 and heal_impacts == 0 and health_before_flight.text == "4血","A matching unit heal keeps its old number while particles fly, without an attack impact")
 if not player.completed: await player.finished
 check(not healed_display.is_empty() and healed_display[0] == "5血" and app.run.state.battle.board[0].hp == 5,"Unit health changes visually only after arrival and playback never reapplies the model heal")
 player.queue_free()
 await settle()

 var cancelled := Playback.new()
 app.fx.add_child(cancelled)
 cancelled.configure(app, app.ally_slots, app.enemy_slots)
 var cancel_display: Array[String] = []
 cancelled.finished.connect(func():
  var finished_label := cancelled.slots.board[0].find_child("HealthValue", true, false) as Label if cancelled.slots.board[0] != null else null
  if is_instance_valid(finished_label): cancel_display.append(finished_label.text))
 cancelled.start([event])
 await process_frame
 cancelled.cancel()
 if not cancelled.completed: await cancelled.finished
 check(not cancel_display.is_empty() and cancel_display[0] == "4血" and app.run.state.battle.board[0].hp == 5,"Cancelling unit-heal particles leaves the displayed and model health untouched")
 cancelled.queue_free()
 await settle()

 var mismatch := event.duplicate(true)
 mismatch.unit_vital_steps[0].target_uid = 18
 var stale := Playback.new()
 app.fx.add_child(stale)
 stale.configure(app, app.ally_slots, app.enemy_slots)
 var stale_impacts := 0
 stale.impact.connect(func(_record, _point): stale_impacts += 1)
 stale.start([mismatch])
 if not stale.completed: await stale.finished
 check(stale.healing_fx.is_empty() and stale_impacts == 0,"A heal aimed at a replaced unit never flies to the new occupant")
 stale.queue_free()
 await settle()

 var loss_step := {"side":"board","lane":0,"kind":"loss","before":5,"after":4,"amount":1,"source_side":"","source_lane":-1,"target_id":"zombie","target_uid":17}
 app.run.state.battle.board[0].hp = 4
 var tick_event := Sequence.unit_vital_event(app.run.state, loss_step)
 tick_event.kind = "affliction_tick"
 var tick := Playback.new()
 app.fx.add_child(tick)
 tick.configure(app, app.ally_slots, app.enemy_slots)
 var tick_display: Array[String] = []
 tick.finished.connect(func():
  var finished_label := tick.slots.board[0].find_child("HealthValue", true, false) as Label if tick.slots.board[0] != null else null
  if is_instance_valid(finished_label): tick_display.append(finished_label.text))
 tick.start([tick_event])
 if not tick.completed: await tick.finished
 check(tick.events.size() == 1 and not tick_display.is_empty() and tick_display[0] == "4血" and app.run.state.battle.board[0].hp == 4,"Source-free status loss is retained, displayed, and never applied to model HP")
 tick.queue_free()
 await settle()

 var status_only := Playback.new()
 app.fx.add_child(status_only)
 status_only.configure(app, app.ally_slots, app.enemy_slots)
 status_only.start([{"kind":"status","damage_dealt":0}])
 check(status_only.events.size() == 1 and status_only.completed and status_only.phase == "idle","Status-only presentation refreshes without masquerading as an attack")
 status_only.queue_free()
 await settle()

extends SceneTree

var failures=0
var checks=0
const SAVE="user://single_screen_ui_fixture.json"
const CabinScript=preload("res://scripts/cabin.gd")

func _initialize() -> void:
 call_deferred("exercise")

func check(value: bool, description: String) -> void:
 checks+=1
 if not value:
  failures+=1
  push_error(description)

func settle() -> void:
 for frame in range(4):await process_frame

func defeat_boss_entity(run: RefCounted) -> void:
 var battle: Dictionary = run.state.battle
 battle.enemy.fill(null)
 battle.enemy_queue.fill(null)
 battle.boss_entity_uid = 0
 var draw_index: int = battle.enemy_draw.find(str(battle.boss_id))
 if draw_index >= 0: battle.enemy_draw.remove_at(draw_index)
 var boss: Dictionary = run._enemy_unit(str(battle.boss_id), false)
 battle.enemy[0] = boss
 run.damage_unit_direct("enemy", 0, int(boss.hp))

func prepare(app, target: String) -> void:
 app.run.new_run(20261028)
 app.run.state.stage=7
 app.run.state.homes=3
 app.run.state.evidence=3
 app.run.state.ore=100
 app.run.state.materials={"wood":20,"crystal":20,"scrap":20}
 app.run.state.flags={"hardmode":true,"lab_discovered":true}
 app.run.state.defeated=["desert","slimegod","wall","ravager","polter","dog","exo"]
 app.run.state.deck=app.run.Catalog.starter()+["desert","slimegod"]
 if target=="camp":app.run.state.homes=4
 app.message=""
 app.page=target
 match target:
  "battle":
   app.run.start_battle(true)
   app.run.state.battle.hand=["slime","wulfrum","heal","net","crystal","desert","recall","battery"]
   app.run.state.battle.hand_inherited=[false,false,false,false,false,false,false,false]
   app.run.state.battle.board=[app.run.unit("desert"),app.run.unit("crystal"),null,null]
   app.run.state.battle.enemy=[app.run.unit("granite"),app.run.unit("spider"),null,null]
   app.message="行动不足：需要 4，当前只有 1。"
   app.page="game"
  "camp":app.page="game"
  "map":
   _walk_route_fixture(app,2)
  "forge":app.facility_tab="forge"
  "gear":app.page="forge";app.facility_tab="gear"
  "room":app.run.state.room.clues=["window","cards","candle"]
  "lab":app.run.state.experiment=2
  "boss_reward":
   app.run.start_battle(true)
   defeat_boss_entity(app.run)
   app.run.check_result()
   app.page="game"
  "card_reward":
   app.run.start_battle(false)
   app.run.state.battle.enemy_hp=0
   app.run.check_result()
   app.run.state.rewards=["net","crystal","recall"]
   app.page="game"
  "ending":app.run.finish();app.page="game"
  "deck":app.run.state.deck.append_array(app.run.Catalog.starter())
 app.render()

func _walk_route_fixture(app, steps: int) -> void:
 for step in range(steps):
  var options=app.run.available_route_nodes()
  if options.is_empty():return
  var chosen=options[0]
  for option in options:
   if option.type!="hunt":chosen=option;break
  app.run.choose_route_node(chosen.id)
  if app.run.state.phase=="battle":
   app.run.state.battle.enemy_hp=0
   app.run.check_result()
   app.run.claim_card()
  app.run.clear_route_destination()

func exercise() -> void:
 var app=load("res://main.tscn").instantiate()
 app.save_path=SAVE
 root.add_child(app)
 root.content_scale_size=Vector2i(720,1280)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
 root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
 for dimensions in [Vector2i(720,1280),Vector2i(1440,3220)]:
  root.size=dimensions
  await settle()
  for text_scale in [1.0,1.25]:
   app.profile.data.settings.text_scale=text_scale
   app.build_theme()
   for target in ["battle","camp","map","forge","gear","room","lab","boss_reward","card_reward","ending","deck"]:
    prepare(app,target)
    await settle()
    var label="%s at %s text %s" % [target,str(dimensions),str(text_scale)]
    check(app.body_scroll.vertical_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED,label+" has no vertical page scroll")
    check(app.root_box.size.y<=app.body_scroll.size.y+2,label+" fits available height (%s / %s)" % [app.root_box.size.y,app.body_scroll.size.y])
    check(app.root_box.size.x<=app.body_scroll.size.x+2,label+" fits available width (%s / %s)" % [app.root_box.size.x,app.body_scroll.size.x])
    if target=="battle":
     var hand=app.find_child("HandScroll",true,false)
     check(hand!=null and hand.get_global_rect().end.y<=app.body_scroll.get_global_rect().end.y+1,label+" hand remains onscreen")
    if target=="camp":
     var cabins=app.find_children("*","Control",true,false).filter(func(node):return node.get_script()==CabinScript)
     check(app.run.state.homes==4 and not cabins.is_empty() and cabins[0].homes==4,label+" fourth house appears in the camp scene")
  if dimensions.y==3220:
   check(app.size.y/app.size.x>2.2,"Tall phone expands the logical play area instead of letterboxing at 16:9")
 app.queue_free()
 await process_frame
 for suffix in ["",".tmp",".profile"]:
  if FileAccess.file_exists(SAVE+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE+suffix))
 print("SINGLE SCREEN TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)


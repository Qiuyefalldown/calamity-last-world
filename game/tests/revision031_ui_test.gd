extends SceneTree
const SAVE="user://revision031_ui_fixture.json"
var failures=0
var checks=0

func _initialize() -> void:call_deferred("exercise")
func check(value: bool, message: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(message)
func settle() -> void:
 for _frame in range(5):await process_frame

func exercise() -> void:
 var app=load("res://main.tscn").instantiate()
 app.save_path=SAVE
 root.content_scale_size=Vector2i(720,1280)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
 root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
 root.add_child(app)
 await settle()
 app.run.new_run(40001)
 app.run.state.deck.append("zombie")
 app.run.state.phase="ending"
 app.run.state.ending="金色继承人"
 app.run.state.hp=20
 app.has_save=true
 var original_id=app.run.state.run_id
 var original_records=app.profile.data.runs.size()
 app.new_game()
 check(app.page=="starter","A new expedition first offers its starting pack")
 app.choose_starter("classic")
 check(app.page=="inherit","New expedition offers a previous card")
 check(app.pending_inheritance_source.run_id==original_id and app.pending_inheritance_source.ending=="金色继承人","Inheritance is sourced from the current eligible completed run")
 check(app.profile.data.runs.size()==original_records,"Viewing inheritance does not abandon an active run")
 check(app.run.state.run_id==original_id,"Old expedition remains intact before choosing")
 app.start_new_run("zombie")
 check(app.run.state.deck.size()==13,"Exactly one physical card is added")
 check(app.run.state.inheritance.id=="zombie","Chosen heir is preserved")
 check(app.profile.data.runs.size()==original_records+1,"Starting another run archives once")
 check(app.run.state.run_id!=original_id,"Run identity is unique")
 app.new_game()
 check(app.page=="starter" and app.pending_inheritance.is_empty() and app.pending_inheritance_source.is_empty(),"An unfinished active save cannot fall back to an older eligible Profile record")
 app.profile.record_run(app.run.state)
 app.profile.record_run(app.run.state)
 check(app.profile.data.runs.size()==original_records+1,"Checkpoints do not count as finished runs")
 for dimensions in [Vector2i(720,1280),Vector2i(1440,3220)]:
  root.size=dimensions
  await settle()
  for text_scale in [1.0,1.25]:
   app.profile.data.settings.text_scale=text_scale
   app.build_theme()
   for target in ["deck","inherit","shop","shop_remove","monument","forge","forge_detail","battle"]:
    prepare(app,target)
    await settle()
    var detail="%s at %s scale %.2f" % [target,str(dimensions),text_scale]
    check(app.body_scroll.vertical_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED,detail+" fixed page")
    check(app.root_box.size.y<=app.body_scroll.size.y+2,detail+" height fits %s/%s" % [app.root_box.size.y,app.body_scroll.size.y])
    check(app.root_box.size.x<=app.body_scroll.size.x+2,detail+" width fits")
    if target=="shop_remove":
     var footer: Control=app.find_child("PagedCardFooter",true,false)
     check(footer!=null,detail+" has the fixed card-removal footer")
     if footer!=null:
      var footer_rect=footer.get_global_rect()
      var body_rect=app.body_scroll.get_global_rect()
      check(footer_rect.position.y>=body_rect.position.y-1 and footer_rect.end.y<=body_rect.end.y+1,detail+" keeps the fixed footer inside the usable screen")
    if target=="deck" and dimensions.y==3220 and text_scale==1.0:
     check(app.find_child("DeckGrid",true,false).get_child_count()>4,"Tall deck uses more than four cards per page")
   app.show_info("路线节点","矿洞、终端、猎场、建屋、工作台、篝火、Boss 纪念碑。".repeat(30))
   await settle()
   var popup=app.get_node("InformationPopup")
   check(popup.size.x<=app.size.x and popup.size.y<=app.size.y,"Long information popup stays in phone bounds")
   popup.queue_free()
   await settle()
 app.run.new_run(940)
 app.run.state.stage=2
 app.run.state.deck.append_array(["desert","slimegod"])
 app.run.state.defeated=["desert","slimegod"]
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
 check(app.run.claim_boss(true),"A third Boss reward joins a non-full deck without replacing a card")
 check(app.run.boss_count()==3 and app.run.state.deck.has("desert") and app.run.state.deck.has("slimegod") and app.run.state.deck.has("wall"),
  "A third Boss preserves both previously collected Boss cards")
 app.run.new_run(941)
 app.run.state.homes=2
 check(app.run.open_shop(),"Shop opens in the current Boss area")
 app.page="menu"
 app.continue_game()
 check(app.page=="shop","Continue restores an unfinished shop visit")
 app.run.clear_route_destination()
 check(not app.run.open_shop(),"Leaving does not reset the per-area shop visit")
 app.page="archive"
 app.render()
 await settle()
 check(app.body_scroll.vertical_scroll_mode==ScrollContainer.SCROLL_MODE_AUTO,"Archive permits menu list scrolling")
 app.queue_free()
 await settle()
 for suffix in ["",".tmp",".profile",".profile.tmp"]:
  if FileAccess.file_exists(SAVE+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE+suffix))
 print("REVISION 0.31 UI TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)

static func prepare(app,target: String) -> void:
 app.run.new_run(4444)
 app.run.state.stage=3
 app.run.state.ore=100
 app.run.state.materials={"wood":20,"crystal":20,"scrap":20}
 app.run.state.homes=4
 app.run.state.defeated=["desert","slimegod","wall"]
 app.run.state.deck.append_array(["desert","slimegod","flinx","granite","spider","drone","imp","pixie","crystal","net","recall","battery"])
 app.message=""
 app.page=target
 app.forge_detail_open=false
 match target:
  "inherit":app.pending_inheritance=app.run.Inheritance.snapshot(app.run.state)
  "shop":app.run.open_shop()
  "shop_remove":
   app.run.state.homes=2
   app.run.open_shop()
   app.shop_removing_cards=true
   app.shop_remove_page=0
   app.page="shop"
  "monument":app.run.state.route_destination="monument"
  "forge","forge_detail":
   app.run.state.route_destination="forge"
   app.run.state.active_forge_node="l0-c0"
   app.forge_target="slime"
   app.forge_detail_open=target=="forge_detail"
   app.page="forge"
  "battle":
   app.run.start_battle(true)
   app.page="game"
 app.render()

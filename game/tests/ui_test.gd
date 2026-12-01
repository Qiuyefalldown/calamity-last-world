extends SceneTree

const Catalog = preload("res://scripts/catalog.gd")

var failures = 0

func _initialize() -> void:
 call_deferred("run_test")

func check(value: bool, description: String) -> void:
 if not value:
  failures += 1
  push_error(description)

func find_deck(node: Node):
 if node.name == "HandCards": return node
 for child in node.get_children():
  var found = find_deck(child)
  if found != null: return found
 return null

func find_grid(node: Node):
 if node is GridContainer:return node
 for child in node.get_children():
  var found=find_grid(child)
  if found!=null:return found
 return null

func click_at(point: Vector2) -> void:
 var event = InputEventMouseButton.new()
 event.button_index = MOUSE_BUTTON_LEFT
 event.position = point
 event.global_position = point
 event.pressed = true
 root.push_input(event, true)
 event = event.duplicate()
 event.pressed = false
 root.push_input(event, true)

func drag_at(from: Vector2, to: Vector2) -> void:
 var down=InputEventMouseButton.new()
 down.button_index=MOUSE_BUTTON_LEFT
 down.pressed=true
 down.position=from
 down.global_position=from
 root.push_input(down,true)
 for step in range(1,5):
  var motion=InputEventMouseMotion.new()
  motion.button_mask=MOUSE_BUTTON_MASK_LEFT
  motion.position=from.lerp(to,step/4.0)
  motion.global_position=motion.position
  motion.relative=(to-from)/4.0
  root.push_input(motion,true)
 var up=down.duplicate()
 up.pressed=false
 up.position=to
 up.global_position=to
 root.push_input(up,true)

func run_test() -> void:
 var app = load("res://main.tscn").instantiate()
 app.save_path = "user://ui_test_roundtrip.json"
 root.add_child(app)
 await process_frame
 app.run.new_run(20261028)
 app.run.start_battle()
 app.run.state.battle.hand=["slime","wulfrum","zombie","heal"]
 app.run.state.battle.hand_inherited=[false,false,false,false]
 app.page = "game"
 app.render()
 await process_frame
 await process_frame
 var deck = find_deck(app)
 check(deck != null and deck.get_child_count() == 4, "Battle renders four actual hand cards")
 var card = deck.get_child(0)
 check(card.get_global_rect().intersects(app.get_global_rect()), "First hand card is visible")
 click_at(card.global_position + card.size * 0.5)
 await process_frame
 check(app.selected == 0, "Pointer press selects the actual hand card")
 app.choose_lane(0, false)
 await process_frame
 check(app.run.state.battle.board[0] != null, "Selected creature deploys through UI")
 check(app.run.state.battle.hand.size() == 3, "UI deployment consumes one hand card")
 drag_at(app.ally_slots[0].get_global_rect().get_center(),app.ally_slots[1].get_global_rect().get_center())
 await process_frame
 check(app.run.state.battle.board[1] != null and app.run.state.battle.board[0] == null, "Dragging a field unit moves it to the empty lane")
 app.run.end_turn()
 app.render()
 await process_frame
 check(app.run.state.phase in ["battle","camp"], "A turn resolves without UI runtime errors")
 app.run.state.boss_forms["desert"]="trophy"
 app.run.state.battle.hand=["desert"]
 app.run.state.battle.hand_inherited=[false]
 app.run.state.battle.energy=4
 app.run.state.hp=2
 app.selected=0
 app.mode="play"
 app.render()
 await process_frame
 app.choose_lane(2,false)
 check(app.message.contains("至少需要 3 生命") and app.selected==0,"Invalid blood payment explains the problem and preserves the selected card")
 app.run.state.hp=3
 app.choose_lane(2,false)
 check(app.run.state.hp==1 and app.run.state.battle.board[2].atk==5,"The same selected card can be deployed after its cost becomes affordable")
 var saved_hp=app.run.state.hp
 app.page="gallery"
 app.gallery_query="毒"
 app.render()
 await process_frame
 var grid=find_grid(app)
 check(grid!=null and grid.get_child_count()==2,"Gallery searches actual card abilities")
 app.gallery_query=""
 app.gallery_filter="Boss"
 app.render()
 await process_frame
 grid=find_grid(app)
 check(grid.get_child_count()==8,"Boss gallery shows eight entries")
 check(grid.get_child(0).get_child(0).locked,"Unbeaten Boss art is locked")
 app.gallery_filter="元素之灵"
 app.render()
 await process_frame
 grid=find_grid(app)
 var elemental_count := 0
 for id in Catalog.CARDS:
  if Catalog.family(str(id)) == "元素之灵": elemental_count += 1
 check(grid != null and grid.get_child_count() == elemental_count and elemental_count > 0,"Gallery dynamically filters cards by elemental family")
 check(app.run.state.hp==saved_hp,"Browsing collection does not mutate battle")
 app.fx.reduced=true
 app.fx.particles.clear()
 app.fx.projectiles.clear()
 app.fx.cast(Vector2.ZERO,Vector2(200,200),"bolt",Color.WHITE)
 app.fx.burst(Vector2.ZERO,Color.WHITE)
 check(app.fx.particles.is_empty() and app.fx.projectiles.is_empty(),"Reduced motion prevents particles and traveling effects")
 print("UI TESTS: %d failures" % failures)
 DirAccess.remove_absolute(ProjectSettings.globalize_path(app.save_path))
 DirAccess.remove_absolute(ProjectSettings.globalize_path(app.profile.path))
 app.queue_free()
 await process_frame
 await create_timer(0.12).timeout
 quit(1 if failures else 0)



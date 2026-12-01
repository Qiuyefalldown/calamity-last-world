extends SceneTree

const QA_SAVE := "user://touch_gestures_run.json"
var failures := 0
var checks := 0
var app: Control

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)

func _run() -> void:
	root.content_scale_size=Vector2i(720,1280)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	root.size=Vector2i(720,1280)
	app = load("res://main.tscn").instantiate()
	app.save_path = QA_SAVE
	root.add_child(app)
	await process_frame
	app.run.new_run(4811)
	app.run.start_battle(true)
	var b: Dictionary = app.run.state.battle
	b.hand = ["blue_slime", "bolt", "heal", "spore", "net", "blue_slime", "heal", "net"]
	b.hand_inherited = [false, false, false, false, false, false, false, false]
	b.board = [null, null, null, null]
	b.enemy = [app.run.unit("turtle"), null, null, null]
	b.energy = 5
	b.moved = false
	app.page = "game"
	app.selected = -1
	app.mode = "play"
	app.render()
	await process_frame
	await process_frame
	var hand_scroll := app.find_child("HandScroll", true, false) as ScrollContainer
	var hand := app.find_child("HandCards", true, false) as HBoxContainer
	check(hand_scroll != null and hand != null, "Battle renders a named scrollable hand container")
	if hand == null or hand_scroll == null:
		_finish()
		return

	var first: Control = hand.get_child(0)
	var before_energy: int = b.energy
	await _touch_drag(first.get_global_rect().get_center(), first.get_global_rect().get_center() + Vector2(-150, 0))
	check(hand_scroll.scroll_horizontal > 0, "Horizontal card drag scrolls the hand")
	check(app.selected == -1 and app.run.state.battle.energy == before_energy, "Horizontal swipe neither selects nor plays a card")

	app.hand_scroll=0
	app.render()
	await process_frame
	hand = app.find_child("HandCards", true, false) as HBoxContainer
	var bolt_card: Control = hand.get_child(1)
	var bolt_center: Vector2 = bolt_card.get_global_rect().get_center()
	var bolt_before: int = app.run.state.battle.energy
	await _touch_tap(bolt_center)
	check(app.selected == 1 and app.run.state.battle.energy == bolt_before, "Release tap selects a card without spending energy")
	var mouse_emulated := InputEventMouseButton.new()
	mouse_emulated.button_index = MOUSE_BUTTON_LEFT
	mouse_emulated.pressed = true
	mouse_emulated.device = InputEvent.DEVICE_ID_EMULATION
	mouse_emulated.position = bolt_center
	root.push_input(mouse_emulated, true)
	mouse_emulated = InputEventMouseButton.new()
	mouse_emulated.button_index = MOUSE_BUTTON_LEFT
	mouse_emulated.pressed = false
	mouse_emulated.device = InputEvent.DEVICE_ID_EMULATION
	mouse_emulated.position = bolt_center
	root.push_input(mouse_emulated, true)
	await process_frame
	check(app.run.state.battle.energy == bolt_before and app.selected == 1, "Emulated mouse does not repeat a touch action")

	var enemy_point: Vector2 = app.enemy_slots[0].get_global_rect().get_center()
	var enemy_hp_before: int = app.run.state.battle.enemy[0].hp
	await _touch_drag(bolt_center, enemy_point)
	check(app.run.state.battle.enemy[0].hp < enemy_hp_before and app.run.state.battle.energy == bolt_before - 1, "Enemy-target spell plays on release over a valid enemy")
	check(not app.run.state.battle.hand.has("bolt"), "Successfully dropped spell leaves the hand")
	await create_timer(0.5).timeout
	check(app.fx.find_child("DragGhost",true,false)==null and app.fx.find_child("DragShadow",true,false)==null,"Successful landing frees its visual nodes")
	await create_timer(0.5).timeout
	check(app.fx.find_child("DragGhost", true, false) == null and app.fx.find_child("DragShadow", true, false) == null, "Accepted drop animation frees its ghost and shadow after the controller rerenders")

	app.run.state.battle.hand = ["blue_slime", "heal", "spore", "net"]
	app.run.state.battle.hand_inherited = [false, false, false, false]
	app.run.state.battle.energy = 5
	app.render()
	await process_frame
	hand = app.find_child("HandCards", true, false) as HBoxContainer
	var slime_card: Control = hand.get_child(0)
	var enemy_point2: Vector2 = app.enemy_slots[0].get_global_rect().get_center()
	await _touch_drag(slime_card.get_global_rect().get_center(), enemy_point2)
	check(app.run.state.battle.energy == 5 and app.run.state.battle.hand.has("blue_slime"), "Drop on an illegal enemy lane returns the card without cost")

	app.render()
	for _frame in range(3): await process_frame
	hand = app.find_child("HandCards", true, false) as HBoxContainer
	slime_card = hand.get_child(0)
	var ally_rect_before: Rect2=app.ally_slots[1].get_global_rect()
	for _frame in range(3): await process_frame
	var ally_rect_stable: Rect2=app.ally_slots[1].get_global_rect()
	for _frame in range(3): await process_frame
	var ally_rect_after: Rect2=app.ally_slots[1].get_global_rect()
	check(ally_rect_stable.is_equal_approx(ally_rect_after),"Battle lane geometry settles after layout and remains stable")
	var ally_point: Vector2 = ally_rect_after.get_center()
	await _touch_drag(slime_card.get_global_rect().get_center(), ally_point)
	check(app.run.state.battle.board[1] != null and app.run.state.battle.energy == 4, "Creature drop on a legal empty ally lane succeeds")

	app.run.state.battle.board[0] = app.run.unit("eye")
	app.run.state.battle.moved = false
	app.render()
	await process_frame
	var unit_point: Vector2 = app.ally_slots[0].get_global_rect().get_center()
	var swap_point: Vector2 = app.ally_slots[2].get_global_rect().get_center()
	await _touch_drag(unit_point, swap_point)
	check(app.run.state.battle.board[2] != null and app.run.state.battle.board[0] == null and app.run.state.battle.moved, "Dragging a field unit swaps occupied lanes and consumes the free move")
	var swapped_board: Array = app.run.state.battle.board.duplicate(true)
	app.render()
	await process_frame
	unit_point = app.ally_slots[2].get_global_rect().get_center()
	swap_point = app.ally_slots[3].get_global_rect().get_center()
	await _touch_drag(unit_point, swap_point)
	check(app.run.state.battle.board == swapped_board, "A second lane swap is rejected during the same turn")

	app.run.state.battle.enemy[3] = app.run.unit("zombie")
	app.run.state.battle.enemy[3].hp = 1
	app.run.state.battle.energy = 5
	app.run.state.battle.captured = false
	app.render()
	await process_frame
	var capture_button := _find_button(app, "收编 · 2")
	check(capture_button != null, "Battle action bar exposes the capture action")
	if capture_button != null:
		capture_button.pressed.emit()
		await process_frame
		var capture_point: Vector2 = app.enemy_slots[3].get_global_rect().get_center()
		await _touch_tap(capture_point)
		check(app.run.state.battle.captured and app.run.state.battle.energy == 3 and app.run.state.deck.has("zombie"), "Capture tap spends its normal cost and adds the weakened enemy to the run deck")

	app.run.state.battle.hand = ["blue_slime"]
	app.run.state.battle.hand_inherited = [false]
	app.run.state.battle.energy = 0
	app.render()
	await process_frame
	hand = app.find_child("HandCards", true, false) as HBoxContainer
	slime_card = hand.get_child(0)
	var no_energy_start := slime_card.get_global_rect().get_center()
	var no_energy_target: Vector2 = app.ally_slots[3].get_global_rect().get_center()
	await _touch_drag(no_energy_start, no_energy_target)
	check(app.run.state.battle.energy == 0 and app.run.state.battle.hand == ["blue_slime"], "Insufficient-energy drop returns the card without spending resources")
	await create_timer(0.5).timeout
	check(app.fx.find_child("DragGhost", true, false) == null and app.fx.find_child("DragShadow", true, false) == null, "Rejected drop return animation cleans up independently of the gesture controller")

	app.run.state.battle.energy = 5
	app.run.state.battle.hand = ["blue_slime", "heal"]
	app.run.state.battle.hand_inherited = [false, false]
	app.run.state.battle.moved = false
	app.render()
	await process_frame
	hand = app.find_child("HandCards", true, false) as HBoxContainer
	slime_card = hand.get_child(0)
	var start := slime_card.get_global_rect().get_center()
	app.profile.data.settings.reduced_motion = true
	app.render()
	await process_frame
	hand = app.find_child("HandCards", true, false) as HBoxContainer
	slime_card = hand.get_child(0)
	start = slime_card.get_global_rect().get_center()
	await _touch_start(start)
	await _touch_move(start + Vector2(0, -90))
	var gestures = app.battle_gestures
	check(gestures.active, "Touch drag remains active until release")
	check(gestures.ghost.rotation == 0.0 and gestures.ghost.scale == Vector2.ONE, "Reduced motion keeps the drag but disables tilt and bounce scale")
	var canceled_release := InputEventScreenTouch.new()
	canceled_release.index = 0
	canceled_release.pressed = false
	canceled_release.canceled = true
	canceled_release.position = start + Vector2(0, -90)
	root.push_input(canceled_release, true)
	await process_frame
	check(not gestures.active and app.run.state.battle.energy == 5 and app.run.state.battle.hand.has("blue_slime"), "A canceled touch releases no play and spends nothing")
	app.profile.data.settings.reduced_motion = false
	app.render()
	await process_frame
	hand = app.find_child("HandCards", true, false) as HBoxContainer
	slime_card = hand.get_child(0)
	start = slime_card.get_global_rect().get_center()
	await _touch_start(start)
	await _touch_move(start + Vector2(0, -90))
	gestures = app.battle_gestures
	var second := InputEventScreenTouch.new()
	second.index = 1
	second.pressed = true
	second.position = Vector2(700, 1240)
	root.push_input(second, true)
	await process_frame
	check(not gestures.active, "A second finger cancels the in-progress drag")
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.pressed = false
	release.position = start + Vector2(0, -90)
	root.push_input(release, true)
	var second_release := InputEventScreenTouch.new()
	second_release.index = 1
	second_release.pressed = false
	second_release.position = Vector2(700, 1240)
	root.push_input(second_release, true)
	await process_frame
	check(app.run.state.battle.energy == 5 and app.run.state.battle.hand.has("blue_slime"), "Canceled multitouch does not release or play the card")
	app.render()
	await process_frame
	hand = app.find_child("HandCards", true, false) as HBoxContainer
	slime_card = hand.get_child(0)
	start = slime_card.get_global_rect().get_center()
	await _touch_start(start)
	await _touch_move(start + Vector2(0, -90))
	gestures = app.battle_gestures
	app._notification(app.NOTIFICATION_APPLICATION_PAUSED)
	await process_frame
	check(not gestures.active and app.run.state.battle.energy == 5 and app.run.state.battle.hand.has("blue_slime"), "Backgrounding cancels the active touch drag without playing")

	app.run.new_run(4812)
	app.run.start_battle()
	var fusion_battle: Dictionary = app.run.state.battle
	fusion_battle.board = [app.run.unit("blue_slime"), null, null, null]
	fusion_battle.enemy = [null, null, null, null]
	fusion_battle.hand = ["red_slime"]
	fusion_battle.hand_inherited = [false]
	fusion_battle.energy = 2
	app.page = "game"
	app.mode = "play"
	app.selected = -1
	app.render()
	for _frame in range(5): await process_frame
	var fusion_hand := app.find_child("HandCards", true, false) as HBoxContainer
	var fusion_scroll := app.find_child("HandScroll", true, false) as ScrollContainer
	await _touch_drag(fusion_hand.get_child(0).get_global_rect().get_center(), app.ally_slots[0].get_global_rect().get_center())
	check(fusion_battle.energy == 1 and fusion_battle.hand.is_empty(), "Touch-dragging a candidate hand material to an occupied ally stages it and pays its cost")
	var staged: Dictionary = app.run.fusion_lane_snapshot(0)
	check(staged.overlays.size() == 1 and staged.overlays[0].paid_energy == 1, "The staged material retains its original paid-energy record")
	var energy_value := app.find_child("EnergyValue", true, false) as Label
	var reserved_header := app.find_child("HandHeader", true, false) as HBoxContainer
	check(energy_value != null and energy_value.text == "1 / 2", "Energy display updates after staging")
	check(reserved_header != null and (reserved_header.get_child(0) as Label).text.contains("预留 1"), "Hand header reports the reserved return slot")
	var overlay_card := app.ally_slots[0].find_child("FusionOverlay_0", true, false) as Control
	check(overlay_card != null, "An individual staged material has its own drag target")
	await create_timer(0.8).timeout
	overlay_card = app.ally_slots[0].find_child("FusionOverlay_0", true, false) as Control
	fusion_scroll = app.find_child("HandScroll", true, false) as ScrollContainer
	if overlay_card == null or fusion_scroll == null:
		check(false, "Staged material and hand area remain rendered for cancellation")
		_finish()
		return
	await _mouse_drag(overlay_card.get_global_rect().get_center(), fusion_scroll.get_global_rect().get_center())
	check(fusion_battle.hand == ["red_slime"] and fusion_battle.energy == 2 and app.run.fusion_lane_snapshot(0).overlays.is_empty(), "Mouse-dragging a staged card back to hand cancels it and refunds its recorded cost")
	for _frame in range(5): await process_frame
	fusion_hand = app.find_child("HandCards", true, false) as HBoxContainer
	await _touch_drag(fusion_hand.get_child(0).get_global_rect().get_center(), app.ally_slots[0].get_global_rect().get_center())
	overlay_card = app.ally_slots[0].find_child("FusionOverlay_0", true, false) as Control
	fusion_scroll = app.find_child("HandScroll", true, false) as ScrollContainer
	await _touch_drag(overlay_card.get_global_rect().get_center(), fusion_scroll.get_global_rect().get_center())
	check(fusion_battle.hand == ["red_slime"] and fusion_battle.energy == 2, "Touch-dragging an overlay back to hand also refunds the paid energy")
	fusion_battle.hand = ["zombie"]
	fusion_battle.hand_inherited = [false]
	app.message = ""
	app.render()
	for _frame in range(5): await process_frame
	fusion_hand = app.find_child("HandCards", true, false) as HBoxContainer
	await _touch_drag(fusion_hand.get_child(0).get_global_rect().get_center(), app.ally_slots[0].get_global_rect().get_center())
	check(fusion_battle.hand == ["zombie"] and fusion_battle.energy == 2 and app.message.contains("不符合任何融合配方"), "An invalid hand drop returns without cost and explains the recipe mismatch")
	fusion_battle.board = [app.run.unit("blue_slime"), app.run.unit("red_slime"), null, null]
	fusion_battle.hand = []
	fusion_battle.hand_inherited = []
	fusion_battle.energy = 2
	fusion_battle.moved = false
	app.message = ""
	app.render()
	for _frame in range(5): await process_frame
	await _touch_drag(app.ally_slots[1].get_global_rect().get_center(), app.ally_slots[0].get_global_rect().get_center())
	var field_stack: Dictionary = app.run.fusion_lane_snapshot(0)
	check(fusion_battle.board[1] == null and field_stack.overlays.size() == 1 and field_stack.overlays[0].source == "board" and field_stack.overlays[0].paid_energy == 0 and not fusion_battle.moved, "Dragging an on-field ingredient stages it without consuming the ordinary move")
	overlay_card = app.ally_slots[0].find_child("FusionOverlay_0", true, false) as Control
	fusion_scroll = app.find_child("HandScroll", true, false) as ScrollContainer
	await _touch_drag(overlay_card.get_global_rect().get_center(), fusion_scroll.get_global_rect().get_center())
	check(fusion_battle.board[1] == null and fusion_battle.hand == ["red_slime"] and fusion_battle.energy == 2, "Canceling an on-field ingredient returns it to hand without refunding historical energy")

	fusion_battle.board = [app.run.unit("blue_slime"), null, null, null]
	fusion_battle.hand = ["red_slime", "yellow_slime"]
	fusion_battle.hand_inherited = [false, false]
	fusion_battle.energy = 2
	app.render()
	for _frame in range(5): await process_frame
	fusion_hand = app.find_child("HandCards", true, false) as HBoxContainer
	await _touch_drag(fusion_hand.get_child(0).get_global_rect().get_center(), app.ally_slots[0].get_global_rect().get_center())
	await create_timer(0.8).timeout
	fusion_hand = app.find_child("HandCards", true, false) as HBoxContainer
	await _mouse_drag(fusion_hand.get_child(0).get_global_rect().get_center(), app.ally_slots[0].get_global_rect().get_center())
	check(fusion_battle.board[0] != null and fusion_battle.board[0].id == "token_king_slime", "Two staged materials complete a three-ingredient fusion directly in its battle lane")
	check(fusion_battle.energy == 0 and fusion_battle.hand.is_empty() and app.run.fusion_lane_snapshot(0).overlays.is_empty(), "Three-ingredient completion charges only material cards and clears the temporary stack")

	fusion_battle.board = [app.run.unit("blue_slime"), null, null, null]
	fusion_battle.enemy = [null, null, null, null]
	fusion_battle.hand = ["red_slime"]
	fusion_battle.hand_inherited = [false]
	fusion_battle.energy = 2
	app.render()
	for _frame in range(5): await process_frame
	fusion_hand = app.find_child("HandCards", true, false) as HBoxContainer
	await _touch_drag(fusion_hand.get_child(0).get_global_rect().get_center(), app.ally_slots[0].get_global_rect().get_center())
	var turn_result: bool = app.run.end_turn()
	check(turn_result and fusion_battle.hand.has("red_slime") and app.run.fusion_lane_snapshot(0).overlays.is_empty(), "An incomplete stack returns its materials to hand automatically at turn end")

	app.run.new_run(20261028)
	app.run.state.stage=7
	app.run.start_battle(true)
	app.run.state.max_hp=100
	app.run.state.hp=100
	var calamitas_battle: Dictionary=app.run.state.battle
	calamitas_battle.enemy.fill(null)
	calamitas_battle.enemy_queue.fill(null)
	calamitas_battle.boss_entity_uid=0
	var boss_draw_index: int=calamitas_battle.enemy_draw.find("calamitas")
	if boss_draw_index>=0:calamitas_battle.enemy_draw.remove_at(boss_draw_index)
	var calamitas: Dictionary=app.run._enemy_unit("calamitas",false)
	calamitas_battle.enemy[0]=calamitas
	app.run.damage_unit_direct("enemy",0,int(calamitas.hp)-10)
	app.run.end_turn()
	app.profile.data.settings.reduced_motion=true
	app.render()
	await process_frame
	var keep_fighting=_find_button(app,"继续攻击")
	check(_find_button(app,"接受停战")!=null and keep_fighting!=null,"Truce screen preserves both accepting peace and continuing combat")
	if keep_fighting!=null:
		keep_fighting.pressed.emit()
		await process_frame
		check(app.run.state.phase=="battle" and not app.run.state.get("spared",false),"Continue attacking does not force the truce ending (phase=%s hp=%s spared=%s boss_hp=%s)" % [app.run.state.phase, app.run.state.hp, app.run.state.get("spared", false), app.run.state.battle.enemy_hp if app.run.state.has("battle") else -1])
	_finish()

func _touch_start(point: Vector2, finger: int = 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.pressed = true
	event.position = point
	root.push_input(event, true)
	await process_frame

func _touch_move(point: Vector2, finger: int = 0) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = point
	event.relative = Vector2.ZERO
	root.push_input(event, true)
	await process_frame

func _touch_tap(point: Vector2, finger: int = 0) -> void:
	await _touch_start(point, finger)
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.pressed = false
	event.position = point
	root.push_input(event, true)
	await process_frame

func _touch_drag(start: Vector2, finish: Vector2, finger: int = 0) -> void:
	await _touch_start(start, finger)
	await _touch_move(finish, finger)
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.pressed = false
	event.position = finish
	root.push_input(event, true)
	await process_frame
	await process_frame

func _mouse_drag(start: Vector2, finish: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = start
	down.global_position = start
	root.push_input(down, true)
	await process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = finish
	motion.global_position = finish
	motion.relative = finish - start
	root.push_input(motion, true)
	await process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = finish
	up.global_position = finish
	root.push_input(up, true)
	await process_frame
	await process_frame

func _finish() -> void:
	print("TOUCH GESTURE TESTS: %d checks, %d failures" % [checks, failures])
	if is_instance_valid(app): app.queue_free()
	for path in [QA_SAVE, QA_SAVE + ".tmp", QA_SAVE + ".profile"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(1 if failures else 0)

func _find_button(node: Node, text: String) -> Button:
	if node is Button and node.text == text: return node
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null: return found
	return null

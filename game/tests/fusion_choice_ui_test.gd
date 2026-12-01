extends SceneTree

const AppScene = preload("res://main.tscn")
const RunScript = preload("res://scripts/run.gd")
const QA_SAVE := "user://fusion_choice_ui_test.json"
var app: Control
var failures := 0

class TestRun extends RunScript:
	func fusion_lane_snapshot(lane: int) -> Dictionary:
		var snapshot: Dictionary = super.fusion_lane_snapshot(lane)
		if lane == 0 and bool(snapshot.get("choice_required", false)):
			for id in ["token_slimelet","token_king_slime","token_slime_god","ebonian_blight_slime","crimulan_blight_slime"]:
				snapshot.candidates.append({"id":id,"description":"仅用于候选滚动验证","matched":2,"required":2,"remaining":0})
		return snapshot

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_remove_qa_files()
	root.size = Vector2i(720,1280)
	root.content_scale_size = Vector2i(720,1280)
	app = AppScene.instantiate()
	app.save_path = QA_SAVE
	app.profile.path = QA_SAVE + ".profile"
	root.add_child(app)
	await process_frame
	await _check_lane_layout(4)
	await _check_lane_layout(5)
	if failures == 0: print("FUSION CHOICE UI PASS: swipe does not confirm, tap selects, enemy view survives prior action, 4/5 lanes render.")
	else: push_error("FUSION CHOICE UI FAILURES: %d" % failures)
	app.queue_free()
	await process_frame
	_remove_qa_files()
	quit(1 if failures else 0)

func _expect(condition: bool, detail: String) -> void:
	if not condition:
		failures += 1
		push_error("FUSION CHOICE UI: " + detail)

func _check_lane_layout(lanes: int) -> void:
	app.run = TestRun.new()
	app.run.new_run(44100+lanes)
	_expect(app.run.start_battle(false,lanes),"%d列战斗可启动" % lanes)
	var battle: Dictionary = app.run.state.battle
	battle.board[0] = app.run.unit("ebonian_blight_slime")
	battle.hand = ["crimulan_blight_slime"]
	battle.hand_inherited = [false]
	battle.energy_cap = 6
	battle.energy = 6
	battle.enemy[0] = app.run.unit("eye",false)
	app.profile.data.settings.text_scale = 1.25
	app.page = "game"
	app.render()
	await _settle()
	_expect(app.root_box.size.y <= app.body_scroll.size.y + 1.0,"%d列大字号战斗页保留在固定一屏内" % lanes)
	var hand_cards := app.find_child("HandCards",true,false) as HBoxContainer
	var material: Control = hand_cards.get_child(0)
	await _touch_drag(material.get_global_rect().get_center(),app.ally_slots[0].get_global_rect().get_center())
	await _settle()
	_expect(app.root_box.size.y <= app.body_scroll.size.y + 1.0,"显示多结果入口后仍不撑出单屏")
	var snapshot: Dictionary = app.run.fusion_lane_snapshot(0)
	_expect(snapshot.choice_required and snapshot.candidates.size() >= 2 and battle.fusion_stacks[0].size() == 1,"真拖拽暂存后自动进入真实双结果候选态")
	_expect(app.get_node_or_null("FusionChoicePopup") != null,"真拖拽产生多结果时自动弹出候选层")
	var trigger := app.find_child("FusionChoiceLane_0",true,false) as Button
	_expect(trigger != null,"%d列歧义融合应显示结果选择入口" % lanes)
	if trigger == null: return
	var popup := app.get_node_or_null("FusionChoicePopup") as Control
	_expect(popup != null,"真拖拽应打开有背景的融合候选面板")
	if popup == null: return
	var choices := popup.find_child("FusionChoiceScroll",true,false) as ScrollContainer
	_expect(choices != null,"候选卡面应位于横向滚动面板")
	if choices == null: return
	var row := choices.get_child(0) as HBoxContainer
	_expect(row.get_child_count() == 7,"%d列候选数量不应限制为固定两至四张" % lanes)
	_expect(choices.get_global_rect().size.x <= 700.0,"候选浮层应使用屏幕范围内的明确宽度")
	(popup.find_child("FusionChoiceReturn",true,false) as Button).pressed.emit()
	await _settle()
	_expect(app.get_node_or_null("FusionChoicePopup") == null and battle.fusion_stacks[0].size() == 1,"返回材料关闭浮层但保留未完成材料")
	await _touch_tap(trigger.get_global_rect().get_center())
	popup = app.get_node_or_null("FusionChoicePopup") as Control
	choices = popup.find_child("FusionChoiceScroll",true,false) as ScrollContainer
	var first := choices.find_child("FusionChoice_0",true,false) as Control
	var swipe_start: Vector2 = first.get_global_rect().get_center()
	await _touch_swipe(swipe_start,swipe_start-Vector2(42,0))
	_expect(choices.scroll_horizontal > 0,"超过可视宽度的候选可横滑")
	_expect(battle.board[0].id == "ebonian_blight_slime" and battle.fusion_stacks[0].size() == 1,"候选横滑不能误触确认或消耗暂存材料")
	var target := choices.find_child("FusionChoice_1",true,false) as Control
	if target != null and choices.get_global_rect().has_point(target.get_global_rect().get_center()):
		await _touch_tap(target.get_global_rect().get_center())
		_expect(battle.board[0].id == "token_crimulan_paladin" and battle.fusion_stacks[0].is_empty(),"点选指定卡面后应完成对应配方")
	else:
		_expect(false,"横滑后应能点选真实候选卡面")
	await _settle()
	battle.hand = ["recall"]
	battle.hand_inherited = [false]
	app.selected = 0
	app.mode = "play"
	app.render()
	await _settle()
	var enemy_slot: Control = app.enemy_slots[0]
	var enemy_before: String = str(battle.enemy[0].id)
	await _touch_tap(enemy_slot.get_global_rect().get_center())
	_expect(app.get_node_or_null("CardDetails") != null,"融合操作后点敌牌仍可打开卡牌介绍")
	_expect(app.selected == -1 and app.mode == "" and str(battle.enemy[0].id) == enemy_before,"错误目标手牌选择不会阻断查看或对敌牌执行操作")
	var detail := app.get_node_or_null("CardDetails") as PopupPanel
	if detail != null: detail.queue_free()
	await process_frame
	await _mouse_right_click(enemy_slot.get_global_rect().get_center())
	_expect(app.get_node_or_null("CardDetails") != null,"右键是始终有效的显式敌牌查看手势")
	detail = app.get_node_or_null("CardDetails") as PopupPanel
	if detail != null: detail.queue_free()
	await process_frame

func _settle() -> void:
	for _i in range(3): await process_frame

func _touch_tap(point: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = point
	root.push_input(down,true)
	await process_frame
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = point
	root.push_input(up,true)
	await _settle()

func _touch_swipe(start: Vector2, finish: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = start
	root.push_input(down,true)
	await process_frame
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = finish
	drag.relative = finish-start
	root.push_input(drag,true)
	await process_frame
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = finish
	root.push_input(up,true)
	await _settle()

func _touch_drag(start: Vector2, finish: Vector2) -> void:
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = start
	root.push_input(down,true)
	await process_frame
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = finish
	drag.relative = finish-start
	root.push_input(drag,true)
	await process_frame
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = finish
	root.push_input(up,true)
	await _settle()

func _mouse_right_click(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	event.position = point
	event.global_position = point
	root.push_input(event,true)
	await process_frame

func _remove_qa_files() -> void:
	for path in [QA_SAVE,QA_SAVE+".profile"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

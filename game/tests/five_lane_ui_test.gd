extends SceneTree

const QA_SAVE="user://five_lane_ui_run.json"
var failures=0
var checks=0
var app: Control

func _initialize() -> void:
	call_deferred("exercise")

func check(value: bool, detail: String) -> void:
	checks+=1
	if not value:
		failures+=1
		push_error(detail)

func settle() -> void:
	for _frame in range(3):await process_frame

func _touch_drag(start: Vector2, finish: Vector2) -> void:
	var press=InputEventScreenTouch.new()
	press.index=0
	press.pressed=true
	press.position=start
	root.push_input(press,true)
	await process_frame
	var motion=InputEventScreenDrag.new()
	motion.index=0
	motion.position=finish
	motion.relative=finish-start
	root.push_input(motion,true)
	await process_frame
	var release=InputEventScreenTouch.new()
	release.index=0
	release.pressed=false
	release.position=finish
	root.push_input(release,true)
	await process_frame
	await process_frame

func _start_battle(lane_count: int, seed_value: int) -> void:
	app.run.new_run(seed_value)
	check(app.run.start_battle(false,lane_count),"Run starts a %d-lane test battle" % lane_count)
	app.page="game"
	app.selected=-1
	app.mode="play"
	app.animating=false
	app.render()
	await settle()

func _layout_case(lane_count: int, viewport_size: Vector2i, text_scale: float, seed_value: int) -> void:
	root.size=viewport_size
	await settle()
	app.profile.data.settings.text_scale=text_scale
	app.profile.data.settings.reduced_motion=false
	app.build_theme()
	await _start_battle(lane_count,seed_value)
	var label="%d lanes at %s text %s" % [lane_count,str(viewport_size),str(text_scale)]
	check(app.run.battle_lane_count()==lane_count,label+" Run reports the configured lane count")
	check(app.enemy_slots.size()==lane_count and app.ally_slots.size()==lane_count,label+" both fields render every lane")
	check(app.body_scroll.vertical_scroll_mode==ScrollContainer.SCROLL_MODE_DISABLED,label+" remains a fixed page")
	check(app.root_box.size.x<=app.body_scroll.size.x+2.0 and app.root_box.size.y<=app.body_scroll.size.y+2.0,label+" stays within the viewport")
	var queue_before: Array=app.run.state.battle.enemy_queue.duplicate(true)
	var preview: Array=app.run.enemy_reinforcements()
	var queue_row=app.find_child("EnemyQueueRow",true,false) as HBoxContainer
	check(preview.size()==lane_count and queue_row!=null and queue_row.get_child_count()==lane_count,label+" shows an aligned reinforcement preview for every lane")
	check(preview==queue_before,label+" preview reads do not change the queued reinforcement")
	if queue_row!=null and queue_row.get_child_count()==lane_count:
		for lane in range(lane_count):
			var queued=preview[lane]
			var active=queued is Dictionary and not queued.is_empty()
			var expected="待命" if active and app.run.state.battle.enemy[lane]!=null else "下回合" if active else "暂无"
			var status: Label=queue_row.get_child(lane).get_child(0).get_child(0)
			check(status.text==expected,label+" lane %d preview explains its queue state" % lane)
			check(queue_row.get_child(lane).mouse_filter==Control.MOUSE_FILTER_IGNORE,label+" preview lane %d cannot receive battlefield gestures" % lane)
	for lane in range(preview.size()):
		if preview[lane] is Dictionary and not preview[lane].is_empty():
			preview[lane].atk=999
			check(app.run.enemy_reinforcements()[lane].atk!=999,label+" returned preview is a deep copy")
			break
	if lane_count==5 and app.ally_slots.size()==5:
		var fifth: Control=app.ally_slots[4]
		check(fifth.get_global_rect().end.x<=app.body_scroll.get_global_rect().end.x+1.0,label+" fifth lane stays onscreen")
		check(absf(fifth.size.y/fifth.size.x-282.0/200.0)<0.04,label+" fifth lane keeps card proportions")

func exercise() -> void:
	app=load("res://main.tscn").instantiate()
	app.save_path=QA_SAVE
	root.add_child(app)
	await process_frame
	root.content_scale_size=Vector2i(720,1280)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
	root.size=Vector2i(720,1280)
	app.profile.data.settings.text_scale=1.0
	app.profile.data.settings.reduced_motion=false
	app.build_theme()
	await _start_battle(5,20261029)

	var b: Dictionary=app.run.state.battle
	b.hand=["heal","heal","heal","blue_slime"]
	b.hand_inherited=[false,false,false,false]
	b.board=[null,null,null,null,null]
	b.enemy=[null,null,null,null,null]
	b.energy=5
	app.render()
	await settle()
	var hand=app.find_child("HandCards",true,false) as HBoxContainer
	check(hand!=null and app.ally_slots.size()==5,"Five-lane fixture has a hand and fifth ally slot")
	if hand!=null and app.ally_slots.size()==5:
		var fifth_rect=app.ally_slots[4].get_global_rect()
		await _touch_drag(hand.get_child(3).get_global_rect().get_center(),fifth_rect.get_center())
		check(app.run.state.battle.board[4]!=null and app.run.state.battle.board[4].id=="blue_slime","Real touch drag deploys a card into lane five")
		check(app.run.state.battle.energy==4,"Lane-five deployment spends its normal energy")
	await create_timer(0.45).timeout

	app.run.state.battle.board=[null,null,null,null,null]
	app.run.state.battle.board[1]=app.run.unit("blue_slime")
	app.run.state.battle.board[4]=app.run.unit("zombie")
	app.run.state.battle.moved=false
	app.render()
	await settle()
	if app.ally_slots.size()==5:
		await _touch_drag(app.ally_slots[1].get_global_rect().get_center(),app.ally_slots[4].get_global_rect().get_center())
		check(app.run.state.battle.board[1]!=null and app.run.state.battle.board[1].id=="zombie" and app.run.state.battle.board[4].id=="blue_slime","Real touch drag swaps an occupied lane with lane five")
		check(app.run.state.battle.moved,"The lane-five swap uses the normal once-per-turn move")
	await create_timer(0.45).timeout

	app.run.state.battle.hand=["bolt"]
	app.run.state.battle.hand_inherited=[false]
	app.run.state.battle.board=[null,null,null,null,null]
	app.run.state.battle.enemy=[null,null,null,null,app.run.unit("zombie")]
	app.run.state.battle.energy=5
	app.render()
	await settle()
	hand=app.find_child("HandCards",true,false) as HBoxContainer
	if hand!=null and app.enemy_slots.size()==5:
		var hp_before=app.run.state.battle.enemy[4].hp
		await _touch_drag(hand.get_child(0).get_global_rect().get_center(),app.enemy_slots[4].get_global_rect().get_center())
		check(app.run.state.battle.enemy[4].hp==hp_before-2,"Real touch drag resolves an enemy-target spell on lane five")
		check(app.run.state.battle.energy==4 and not app.run.state.battle.hand.has("bolt"),"Lane-five spell consumes the normal cost and leaves the hand")
	await create_timer(0.45).timeout

	for viewport_size in [Vector2i(720,1280),Vector2i(1440,3220)]:
		for text_scale in [1.0,1.25]:
			for lane_count in [4,5]:
				await _layout_case(lane_count,viewport_size,text_scale,20261028+lane_count+int(text_scale*100))

	print("FIVE LANE UI TESTS: %d checks, %d failures" % [checks,failures])
	app.queue_free()
	for path in [QA_SAVE,QA_SAVE+".tmp",QA_SAVE+".profile"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await process_frame
	quit(1 if failures else 0)

extends RefCounted
const Cabin=preload("res://scripts/cabin.gd")

static func render(app) -> void:
	var s=app.run.state
	app.heading("起身 · 木屋", "证据 %d / 3 · 刻痕线索 %d / 3" % [s.evidence,s.room.clues.size()])
	app.root_box.add_child(app.button("坐回牌桌",func():app.message="";app.page="game";app.render()))
	var scene=Cabin.new()
	scene.interactive=true
	scene.reduced=app.profile.data.settings.reduced_motion
	scene.hardmode=s.flags.get("hardmode",false)
	scene.terminal_awake=s.flags.get("lab_discovered",false)
	scene.inspected.connect(func(id):app.message=app.run.inspect_room(id);app.changed())
	app.root_box.add_child(scene)
	if app.message!="":app.root_box.add_child(app.label_text(app.message,20,app.GOLD))
	var objects={"window":"窗沿","cards":"旧卡背面","candle":"烛台","map":"地图","terminal":"终端","cabinet":"抽屉"}
	var grid=GridContainer.new()
	grid.columns=3
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	app.root_box.add_child(grid)
	for id in objects:
		grid.add_child(app.button(objects[id],func():app.message=app.run.inspect_room(id);app.changed()))
	if not s.room.opened:
		var locks=app.row()
		for slot in range(3):
			var chooser=OptionButton.new()
			chooser.custom_minimum_size.y=64
			chooser.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			for name in ["月亮","波纹","火焰"]:chooser.add_item(name)
			var ids=["moon","wave","flame"]
			chooser.select(ids.find(s.room.symbols[slot]))
			chooser.item_selected.connect(func(index):_set_symbol(app,slot,index))
			locks.add_child(chooser)
		var actions=app.row()
		actions.add_child(app.button("试开符号锁",func():_try_drawer(app)))
		actions.add_child(app.button("锁的线索",func():app.show_info("三枚符号锁","先查看窗沿、旧卡背面和烛台底座上的刻痕，再按找到的顺序排列月亮、波纹与火焰。")))
	else:
		app.root_box.add_child(app.label_text("抽屉已开 · 证言已收好",20,Color("acc7a4")))

static func _set_symbol(app, slot: int, index: int) -> void:
	var symbols: Array = app.run.state.room.symbols.duplicate()
	symbols[slot]=["moon","wave","flame"][index]
	if app.run.set_room_symbols(symbols):app.persist_progress()

static func _try_drawer(app) -> void:
	if app.run.unlock_drawer(app.run.state.room.symbols):
		app.message="抽屉打开了。名册已收好。"
		app.changed()
	else:
		app.message="线索尚未齐全或顺序不对。"
		app.render()

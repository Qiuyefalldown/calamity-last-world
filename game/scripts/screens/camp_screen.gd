extends RefCounted
const Catalog=preload("res://scripts/catalog.gd")
const Cabin=preload("res://scripts/cabin.gd")

static func render(app) -> void:
	var s=app.run.state
	var boss=Catalog.BOSSES[s.stage]
	app.heading("烛光营地 · "+boss.biome,"第 %d / 8 幕 · 下一位：%s" % [s.stage+1,boss.name])
	app.root_box.add_child(app.label_text("「%s」" % boss.quote,22,Color("c1b298")))
	var travel=app.row()
	travel.add_child(app.button("远征地图 · %d / %d" % [s.route_step,app.run.route_graph().layers.size()],func():app.page="map";app.render()))
	travel.add_child(app.button("直接挑战 Boss",func():app.run.start_battle(true);app.mode="play";app.changed()))
	var camp_actions=app.row()
	camp_actions.add_child(app.button("休息 · 2 矿",func():app.run.camp_action("rest");app.changed(),s.ore<2 or s.hp==s.max_hp))
	camp_actions.add_child(app.button("建屋 · 3 矿",func():app.run.camp_action("home");app.changed(),s.ore<3 or s.homes>=4))
	var facilities=app.row()
	facilities.add_child(app.button("起身调查",func():app.message="";app.page="room";app.render()))
	if s.homes>=2:
		facilities.add_child(app.button("商人",func():_open_shop(app)))
	if s.homes>0:
		var services=[]
		if s.homes>=1:services.append("向导入住 · 锻造优惠")
		if s.homes>=2:services.append("商人入住")
		if s.homes>=3:services.append("护士入住 · 胜利后多恢复 2")
		if s.homes>=4:services.append("工匠入住")
		app.root_box.add_child(app.label_text("住户："+" · ".join(services),19,Color("a9c6a2")))
	if s.evidence>0:app.root_box.add_child(app.button("从暗门离开 · 提前结局",app.confirm_leave))
	_render_monument(app,s)
	_render_cabin_in_free_space(app,s)

static func _render_cabin_in_free_space(app,s: Dictionary) -> void:
	# Decoration yields space to controls on short screens and preserves its
	# aspect ratio on tall phones. It never increases the page minimum height.
	var frame=AspectRatioContainer.new()
	frame.ratio=676.0/300.0
	frame.stretch_mode=AspectRatioContainer.STRETCH_FIT
	frame.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var cabin=Cabin.new()
	cabin.reduced=app.profile.data.settings.reduced_motion
	cabin.hardmode=s.flags.get("hardmode",false)
	cabin.homes=s.homes
	frame.add_child(cabin)
	app.root_box.add_child(frame)
	cabin.custom_minimum_size=Vector2.ZERO

static func _render_monument(app,s: Dictionary) -> void:
	var pool=app.run.boss_pool()
	app.root_box.add_child(app.label_text("Boss 纪念碑 · 本局已败首领" ,21,app.GOLD))
	if pool.is_empty():
		app.root_box.add_child(app.label_text("首胜后，击败过的 Boss 会留在这里。",19,Color("9caaa8")))
		return
	var grid=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	app.root_box.add_child(grid)
	for id in pool:
		var equipped=s.deck.has(id)
		var title=Catalog.CARDS[id].name+("\n已装备" if equipped else "\n取回 · 15矿")
		var control=app.button(title,func():app.open_monument(id,false),equipped or s.ore<15)
		control.custom_minimum_size.y=64
		control.add_theme_font_size_override("font_size",19)
		grid.add_child(control)

static func _open_shop(app) -> void:
	if app.run.open_shop():
		app.page="shop"
		app.message=""
		app.changed()
	else:
		app.message="商人只在建成第二间屋后入住，并且每幕只能拜访一次。"
		app.render()


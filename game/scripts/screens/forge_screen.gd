extends RefCounted
const Catalog=preload("res://scripts/catalog.gd")
const PagedGrid=preload("res://scripts/screens/paged_card_grid.gd")

static func render(app) -> void:
	var s=app.run.state
	var available=[]
	for id in s.deck:
		if Catalog.CARDS[id].hp>0 and not available.has(id):available.append(id)
	if not available.is_empty() and not available.has(app.forge_target):app.forge_target=available[0]
	if app.message!="":app.root_box.add_child(app.label_text(app.message,20,app.GOLD))
	if app.facility_tab=="gear":
		_render_gear(app,s)
	elif app.forge_detail_open:
		_render_detail(app,s,available)
	else:
		_render_grid(app,available)

static func _render_grid(app,available: Array) -> void:
	var s=app.run.state
	app.heading("工作台", "选择一张生物牌 · 本次事件最多强化 2 次")
	var navigation=app.row()
	var return_label="返回地图" if app.facility_return_page=="map" else "返回营地"
	navigation.add_child(app.button(return_label,func():_return(app)))
	navigation.add_child(app.button("装备制作",func():app.facility_tab="gear";app.message="";app.render(),app.facility_tab=="gear"))
	if available.is_empty():
		app.root_box.add_child(app.label_text("牌组中没有可强化的生物牌。",22))
		return
	var make_item=func(index: int,dimensions: Vector2)->Control:
		var id=available[index]
		var card_button=Button.new()
		card_button.custom_minimum_size=dimensions+Vector2(12,18)
		card_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card_button.add_theme_stylebox_override("normal",app.pixel_style(Color("17243b"),Color("536986")))
		card_button.add_theme_stylebox_override("hover",app.pixel_style(Color("243550"),Color("d7b97d")))
		if is_instance_valid(app.motion):app.motion.bind_button(card_button)
		var definition=app.run.deck_card_definition(_deck_index(s,id))
		var card=app.make_card(id,dimensions,false,definition)
		card.mouse_filter=Control.MOUSE_FILTER_IGNORE
		card_button.add_child(card)
		card.set_anchors_preset(Control.PRESET_CENTER)
		card.position=-dimensions/2
		card_button.pressed.connect(func():app.forge_target=id;app.forge_detail_open=true;app.message="";app.render())
		return card_button
	PagedGrid.mount(app,available,app.forge_page,func(value):app.forge_page=value,make_item,8,10)

static func _render_detail(app,s: Dictionary,available: Array) -> void:
	if not available.has(app.forge_target):
		app.forge_detail_open=false
		_render_grid(app,available)
		return
	var id=app.forge_target
	var current=app.run.deck_card_definition(_deck_index(s,id))
	var uses_left=app.run.forge_uses_left()
	app.heading(current.name,"本次工作台剩余 %d 次强化" % uses_left)
	var navigation=app.row()
	navigation.add_child(app.button("返回卡牌",func():app.forge_detail_open=false;app.message="";app.render()))
	navigation.add_child(app.button("返回地图" if app.facility_return_page=="map" else "返回营地",func():_return(app)))
	var portrait=CenterContainer.new()
	portrait.size_flags_vertical=Control.SIZE_EXPAND_FILL
	portrait.add_child(app.make_card(id,Vector2(220,310),false,current))
	app.root_box.add_child(portrait)
	var free=app.run.forge_first_free_available()
	app.root_box.add_child(app.label_text("首次强化免费 · 攻击 +1 或生命 +2" if free else "攻击 +1 或生命 +2",20,Color("d7b97d")))
	var price=app.run.forge_price(id)
	var cost_text="首次免费" if free else "%d 矿石与 1 水晶" % price
	app.root_box.add_child(app.label_text("%s · 剩余强化 %d / 2" % [cost_text,uses_left],19,Color("a4b5d4")))
	var actions=app.row()
	actions.add_child(app.button("攻击 +1",func():_forge(app,"attack"),uses_left<=0 or (not free and s.ore<price) or (not free and s.materials.crystal<1)))
	actions.add_child(app.button("生命 +2",func():_forge(app,"health"),uses_left<=0 or (not free and s.ore<price) or (not free and s.materials.crystal<1)))
	app.root_box.add_child(app.button("卡牌说明",func():app.show_info(current.name,current.text)))

static func _return(app) -> void:
	app.forge_detail_open=false
	app.page=app.facility_return_page
	app.facility_return_page="game"
	app.run.clear_route_destination()
	app.message=""
	app.render()

static func _deck_index(s: Dictionary,id: String) -> int:
	var inherited_index=int(s.get("inheritance",{}).get("deck_index",-1))
	if inherited_index>=0 and inherited_index<s.deck.size() and s.deck[inherited_index]==id:return inherited_index
	return s.deck.find(id)

static func _forge(app,kind: String) -> void:
	if app.run.forge_card(app.forge_target,kind):
		app.message="锻造完成。"
		app.changed()
	else:
		app.message="锻造未完成，请检查材料和强化次数。"
		app.render()

static func _render_gear(app,s: Dictionary) -> void:
	var free=app.run.forge_first_free_available()
	app.heading("装备制作","本节点首次成功强化或装备制作免费 · 一件装备生效")
	var navigation=app.row()
	navigation.add_child(app.button("返回卡牌",func():app.facility_tab="forge";app.render()))
	navigation.add_child(app.button("返回地图" if app.facility_return_page=="map" else "返回营地",func():_return(app)))
	var gear_names={"iron":"铁甲护具 · 最大生命 +4","amulet":"守护护符 · 每场初始守护 +3","lens":"观测透镜 · 每场起手多抽 1 张"}
	for id in gear_names:
		var is_equipped=s.gear==id
		var label=gear_names[id]+("\n已装备" if is_equipped else "\n首次免费" if free else "\n制造：5矿 + 木材 + 零件")
		app.root_box.add_child(app.button(label,func():_craft(app,id),is_equipped or (not free and (s.ore<5 or s.materials.wood<1 or s.materials.scrap<1))))
	app.root_box.add_child(app.button("装备规则",func():app.show_info("装备规则","每个工作台节点的第一次成功强化或制作装备免费，共用一次免费资格。付费制作消耗 5 矿石、1 木材和 1 零件，并替换当前装备。装备效果只在本次远征生效。")))

static func _craft(app,id: String) -> void:
	if app.run.craft_gear(id):
		app.message="装备已更换。"
		app.changed()
	else:
		app.message="材料不足，或已经装备此物品。"
		app.render()

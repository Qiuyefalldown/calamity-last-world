extends RefCounted

const Catalog = preload("res://scripts/catalog.gd")
const RouteMap = preload("res://scripts/route_map.gd")
const BiomeThemes = preload("res://scripts/biome_themes.gd")

static func render(app) -> void:
	# Android Back from a route-side facility comes through this render path.
	if app.run.route_destination() in ["forge", "lab", "monument", "stellar_altar", "devil_contract"]:
		app.run.clear_route_destination()
		app.facility_return_page = "game"
	var s: Dictionary = app.run.state
	var graph: Dictionary = app.run.route_graph()
	var legacy := int(s.get("route_version", 1)) == 1
	var layer_count: int = graph.get("layers", []).size()
	var history: Array = s.route_history.filter(func(record): return int(record.get("stage", -1)) == int(s.stage))
	var progress := mini(int(s.route_step), layer_count)
	var subtitle := "第 %d / %d 径 · 生命 %d / %d · 矿石 %d" % [progress, layer_count, s.hp, s.max_hp, s.ore]
	subtitle += " · 木材 %d · 水晶 %d · 零件 %d" % [s.materials.wood, s.materials.crystal, s.materials.scrap]
	app.heading("远征地图 · " + Catalog.BOSSES[s.stage].biome, subtitle)
	var navigation: HBoxContainer = app.row()
	navigation.add_child(app.button("返回营地", func(): app.page = "game"; app.run.clear_route_destination(); app.facility_return_page = "game"; app.message = ""; app.render()))
	navigation.add_child(app.button("节点说明", func(): app.show_info("路线节点", "沿着岔路向上攀行，在可达节点上轻触并松开确认。矿洞获得 3 矿、木材和水晶，消耗 2 生命（至少保留 1）；猎场会进入战斗。旧路线中的遗迹可获得矿石与零件并揭示终端。每个篝火节点首次成功休息免费恢复 12 生命，之后消耗 2 矿；每个建屋节点首次成功建屋免费，之后 3 矿，最多 4 间，每间最大生命 +2。每个工作台节点首次成功的卡牌强化或装备制作免费，共享该节点的免费资格；每次工作台事件最多强化 2 次。第二间屋入住商人（每幕拜访一次），第三间屋入住护士（胜利后多恢复 2），第四间屋降低实验费用。Boss 纪念碑每次事件可花 2 矿购买一张已击败的 Boss 卡；永久牌组没有张数上限，同名 Boss 卡不会重复收集。走完岔路后触碰顶端封印挑战首领。")))
	if app.message != "":
		app.root_box.add_child(app.label_text(app.message, 20, app.GOLD))
	var route := RouteMap.new()
	route.text_scale=app.profile.data.settings.text_scale
	route.theme_definition=BiomeThemes.for_stage(int(s.stage))
	route.configure(graph, app.run.available_route_nodes(), history, int(s.route_step), legacy, app.run.route_boss_ready())
	route.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	route.size_flags_vertical = Control.SIZE_EXPAND_FILL
	route.node_selected.connect(func(id: String): _select_node(app, id, legacy))
	app.root_box.add_child(route)
	var footer := "向上寻路 · 已探 %d / %d" % [progress, layer_count]
	if app.run.route_boss_ready() and not legacy:
		footer = "所有岔路已走尽 · 触碰顶端封印挑战 Boss"
	app.root_box.add_child(app.label_text(footer, 19, Color("aec5ad")))

static func _select_node(app, id: String, legacy: bool) -> void:
	if id == "boss":
		var started: bool = app.run.start_battle(true) if legacy else app.run.start_route_boss()
		if started:
			app.message = ""
			app.page = "game"
			app.mode = "play"
			app.changed()
		else:
			app.message = "首领封印尚未开启。"
			app.render()
		return
	var graph: Dictionary = app.run.route_graph()
	var node: Dictionary = graph.get("nodes", {}).get(id, {})
	if node.is_empty(): return
	var selected: bool = app.run.route_action(str(node.type)) if legacy else app.run.choose_route_node(id)
	if not selected:
		app.message = "这条岔路现在无法前进。"
		app.render()
		return
	var state: Dictionary = app.run.state
	app.message = str(state.log.back()) if not state.log.is_empty() else "你踏上了新的岔路。"
	var destination: String = app.run.route_destination()
	if destination == "forge" or destination == "lab" or destination == "monument" or destination == "stellar_altar" or destination == "devil_contract":
		if destination == "devil_contract": app.set_meta("devil_contract_selected", "")
		if destination == "stellar_altar":
			app.set_meta("stellar_altar_selected_index", -1)
			app.set_meta("stellar_altar_page", 0)
		app.facility_return_page = "map"
		app.page = destination
		app.mode = "play"
	elif destination == "game" or state.phase == "battle":
		app.page = "game"
		app.mode = "play"
	else:
		app.page = "map"
	app.changed()

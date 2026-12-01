extends RefCounted
const Rules = preload("res://scripts/devil_contract.gd")
const Catalog = preload("res://scripts/catalog.gd")
const ContractArt = preload("res://scripts/screens/devil_contract_art.gd")
static func render(app) -> void:
	ContractArt.mount_backdrop(app)
	var state: Dictionary = app.run.state
	app.heading("恶魔契约", "当前区域 · %s" % Catalog.BOSSES[int(state.stage)].name)
	if app.message != "": app.root_box.add_child(app.label_text(app.message, 17, Color("e7a59a")))
	if Rules.active(state):
		var active: Dictionary = Rules.CONTRACTS[state.devil_contract_id]
		app.root_box.add_child(ContractArt.page(app, "本区域契约 · " + str(active.title), "代价：" + str(active.cost) + "\n击败本区域 Boss 后解除。", "已领取矿石 +%d" % int(active.reward)))
		app.root_box.add_child(ContractArt.ritual_button(app, "离开", func(): _leave(app), true))
		return
	app.root_box.add_child(app.label_text("三纸陈列在硫火之间。签订即得矿石，代价延续至本区域 Boss 倒下。", 18, app.INK))
	var selected := str(app.get_meta("devil_contract_selected", ""))
	if selected != "" and Rules.CONTRACTS.has(selected):
		var chosen: Dictionary = Rules.CONTRACTS[selected]
		app.root_box.add_child(ContractArt.folio_button(app, "将烙下契印 · " + str(chosen.title), "代价：" + str(chosen.cost) + "\n持续至击败本区域 Boss。", "即时献礼 · 矿石 +%d" % int(chosen.reward), "烙下契印", func(): _sign(app, selected), true))
		app.root_box.add_child(ContractArt.ritual_button(app, "取消，返回选择", func(): app.set_meta("devil_contract_selected", ""); app.render(), true))
		app.root_box.add_child(ContractArt.ritual_button(app, "离开，不签约", func(): _leave(app), true))
		return
	for id in Rules.CONTRACTS:
		var c: Dictionary = Rules.CONTRACTS[id]
		app.root_box.add_child(ContractArt.folio_button(app, str(c.title), "代价：" + str(c.cost), "即时献礼 · 矿石 +%d" % int(c.reward), "选择「%s」" % c.title, func(): app.set_meta("devil_contract_selected", id); app.render()))
	app.root_box.add_child(ContractArt.ritual_button(app, "离开，不签约", func(): _leave(app), true))
static func _sign(app, id: String) -> void:
	if app.run.sign_devil_contract(id): app.set_meta("devil_contract_selected", "")
	else: app.message = "契约未能成立：区域契约或矿石上限可能已改变。"
	app.changed()
static func _leave(app) -> void:
	app.set_meta("devil_contract_selected", "")
	app.run.clear_route_destination()
	app.page = "map"
	app.render()

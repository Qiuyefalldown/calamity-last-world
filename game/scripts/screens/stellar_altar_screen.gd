extends RefCounted

const Catalog = preload("res://scripts/catalog.gd")
const PagedGrid = preload("res://scripts/screens/paged_card_grid.gd")
const StellarAltar = preload("res://scripts/stellar_altar.gd")
const BattleEnergy = preload("res://scripts/battle_energy.gd")
const AltarArt = preload("res://scripts/screens/stellar_altar_art.gd")

static func render(app) -> void:
	var state: Dictionary = app.run.state
	var backdrop := _art(app, "backdrop")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app.add_child(backdrop)
	app.move_child(backdrop, app.get_children().find(app.gameplay_frame))
	var header := HBoxContainer.new()
	header.add_child(_altar_button(app, "返回地图", func(): _leave(app)))
	app.root_box.add_child(header)
	var completed := bool(state.get("stellar_altar_used", false))
	var bonus := StellarAltar.current_bonus(state)
	app.root_box.add_child(_plaque(app, "星辉祭坛", "本局星辉 +%d    ·    下场开局能量 %d / 6" % [bonus, BattleEnergy.starting_ceiling(bonus)], Color("d4b66f")))
	if completed:
		var completed_art := _art(app, "complete")
		app.root_box.add_child(completed_art)
		var result_text := "献祭已铭刻：今后每场战斗开局上限与初始能量 +%d。" % bonus
		if app.message != "": result_text = app.message
		app.root_box.add_child(_plaque(app, "星环已亮", result_text, Color("76d7d0")))	
		return
	if state.deck.size() <= StellarAltar.MIN_DECK_SIZE:
		app.root_box.add_child(_plaque(app, "牌组封印", "至少保留 8 张牌；当前牌组不足以献祭。", Color("e0a18b")))
		return
	if BattleEnergy.starting_ceiling(bonus) >= BattleEnergy.MAX_CAP:
		app.root_box.add_child(_plaque(app, "星环已满", "开局能量上限已达 6，献祭不会带来收益。", Color("e0a18b")))
		return
	var selected_index := int(app.get_meta("stellar_altar_selected_index", -1))
	if selected_index >= 0 and selected_index < state.deck.size():
		_render_confirmation(app, selected_index)
		return
	app.root_box.add_child(_plaque(app, "献祭一张实体卡", "卡牌永久移除；通常星辉 +1，带「蓄能」+2。本局每场战斗开局能量随之提升，最多至 6。", Color("c9c5dc")))
	app.root_box.add_child(_art(app, "select"))
	if app.message != "": app.root_box.add_child(_plaque(app, "祭台回响", app.message, Color("e1c981")))
	var physical_indices: Array = []
	for index in range(state.deck.size()): physical_indices.append(index)
	var make_item := func(item_index: int, dimensions: Vector2) -> Control:
		var deck_index := int(physical_indices[item_index])
		var id := str(state.deck[deck_index])
		var button := Button.new()
		button.custom_minimum_size = dimensions + Vector2(12, 18)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_stylebox_override("normal", app.pixel_style(Color("201d38"), Color("71678e")))
		button.add_theme_stylebox_override("hover", app.pixel_style(Color("302b50"), Color("d7b97d")))
		if is_instance_valid(app.motion): app.motion.bind_button(button)
		var card: Control = app.make_card(id, dimensions, false, app.run.deck_card_definition(deck_index))
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(card)
		card.set_anchors_preset(Control.PRESET_CENTER)
		card.position = -dimensions / 2
		button.pressed.connect(func(): app.set_meta("stellar_altar_selected_index", deck_index); app.render())
		return button
	PagedGrid.mount(app, physical_indices, int(app.get_meta("stellar_altar_page", 0)), func(value): app.set_meta("stellar_altar_page", value), make_item, 8, 10)
	_skin_pager(app)

static func _render_confirmation(app, deck_index: int) -> void:
	var state: Dictionary = app.run.state
	var actions: HBoxContainer = app.row()
	actions.add_child(_altar_button(app, "重新选择", func(): app.set_meta("stellar_altar_selected_index", -1); app.render()))
	var id := str(state.deck[deck_index])
	var card: Dictionary = Catalog.CARDS[id]
	var inherited := int(state.get("inheritance", {}).get("deck_index", -1)) == deck_index
	var current_bonus := StellarAltar.current_bonus(state)
	var gain := StellarAltar.actual_gain(state, card)
	var before := BattleEnergy.starting_ceiling(current_bonus)
	var after := BattleEnergy.starting_ceiling(current_bonus + gain)
	var selected_note := "这张实体卡将从牌组中永久移除。"
	if inherited: selected_note += "它的继承身份也会移除。"
	app.root_box.add_child(_plaque(app, "献祭确认 · " + card.name, selected_note, Color("e0c57f")))
	var altar_stage := _art(app, "confirm") as AltarArt
	altar_stage.set_centerpiece(app.make_card(id, Vector2(196, 276), false, app.run.deck_card_definition(deck_index)))
	app.root_box.add_child(altar_stage)
	var explanation := "永久移除此卡。今后每场战斗：开局上限与初始能量 %d → %d（+%d）。" % [before, after, gain]
	if inherited: explanation += "\n本卡的继承标记也会一并移除。"
	app.root_box.add_child(_plaque(app, "星辉回报", explanation, Color("bfe4dc")))
	app.root_box.add_child(_altar_button(app, "确认献祭", func(): _confirm(app, deck_index, id), not app.run.can_sacrifice_at_stellar_altar(deck_index)))

static func _art(app, phase: String) -> Control:
	var art = AltarArt.new()
	art.phase = phase
	art.text_scale = float(app.profile.data.settings.text_scale)
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return art

static func _altar_button(app, label: String, action: Callable, disabled: bool = false) -> Button:
	var button: Button = app.button(label, action, disabled)
	_apply_button_skin(app, button)
	return button

static func _skin_pager(app) -> void:
	for node in app.root_box.find_children("*", "Button", true, false):
		var button := node as Button
		if button.text in ["上一页", "下一页"]: _apply_button_skin(app, button)

static func _apply_button_skin(app, button: Button) -> void:
	button.add_theme_stylebox_override("normal", app.pixel_style(Color("1c203b"), Color("7770a0")))
	button.add_theme_stylebox_override("hover", app.pixel_style(Color("2b3154"), Color("80d8d0")))
	button.add_theme_stylebox_override("pressed", app.pixel_style(Color("353052"), Color("d6bb77")))
	button.add_theme_stylebox_override("disabled", app.pixel_style(Color("171b30"), Color("4c4a68")))
	button.add_theme_stylebox_override("focus", app.pixel_style(Color("232845"), Color("d6bb77")))

static func _plaque(app, title: String, detail: String, tint: Color) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", app.pixel_style(Color("11172b"), Color("625d7d")))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	panel.add_child(stack)
	var heading: Label = app.label_text(title, 21, tint)
	stack.add_child(heading)
	if detail != "": stack.add_child(app.label_text(detail, 17, Color("c9c6d5")))
	return panel

static func _confirm(app, deck_index: int, expected_id: String) -> void:
	var state: Dictionary = app.run.state
	if deck_index < 0 or deck_index >= state.deck.size() or str(state.deck[deck_index]) != expected_id or not app.run.can_sacrifice_at_stellar_altar(deck_index):
		app.set_meta("stellar_altar_selected_index", -1)
		app.message = "牌组已变化，请重新选择要献祭的卡。"
		app.render()
		return
	var result: Dictionary = app.run.sacrifice_at_stellar_altar(deck_index)
	if result.is_empty():
		app.message = "献祭未能完成，请重新选择卡牌。"
		app.set_meta("stellar_altar_selected_index", -1)
		app.render()
		return
	app.set_meta("stellar_altar_selected_index", -1)
	app.message = "已献祭「%s」：开局能量上限与初始能量 +%d，今后每场战斗生效。" % [Catalog.CARDS[expected_id].name, int(result.gain)]
	app.changed()

static func _leave(app) -> void:
	app.set_meta("stellar_altar_selected_index", -1)
	app.page = "map"
	app.run.clear_route_destination()
	app.message = ""
	app.render()

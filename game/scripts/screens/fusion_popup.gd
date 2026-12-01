extends RefCounted

const Catalog = preload("res://scripts/catalog.gd")

static func show_popup(app) -> void:
	var popup := PopupPanel.new()
	popup.name = "FusionPopup"
	popup.add_theme_stylebox_override("panel", app.pixel_style(Color("16233d"), app.GOLD))
	app.add_child(popup)
	var size := Vector2(minf(620.0, app.size.x - 32.0), minf(840.0, app.size.y - 64.0))
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	popup.add_child(margin)
	var shell := VBoxContainer.new()
	shell.custom_minimum_size = size - Vector2(32, 32)
	shell.add_theme_constant_override("separation", 8)
	margin.add_child(shell)
	var recipes: Array = app.run.fusion_recipes()
	var state := {"page": 0, "note": ""}
	_render_page(app, popup, shell, recipes, state)
	popup.popup_centered(Vector2i(size))

static func _render_page(app, popup: PopupPanel, shell: VBoxContainer, recipes: Array, state: Dictionary) -> void:
	for child in shell.get_children():
		shell.remove_child(child)
		child.queue_free()
	if recipes.is_empty():
		shell.add_child(app.label_text("暂无融合配方。", 24))
		shell.add_child(app.button("关闭", popup.queue_free))
		return
	var page: int = clampi(int(state.page), 0, recipes.size() - 1)
	state.page = page
	var recipe: Dictionary = recipes[page]
	var id := str(recipe.get("id", ""))
	var output: Dictionary = app.run.card_definition(id)
	var header := HBoxContainer.new()
	var counter: Label = app.label_text("融合配方 · %d / %d" % [page + 1, recipes.size()], 22, app.GOLD)
	counter.name = "RecipeCounter"
	header.add_child(counter)
	var output_name := str(output.get("name", id))
	var title: Label = app.label_text(output_name, 22, Color("d7e6ef"))
	title.name = "RecipeTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(title)
	shell.add_child(header)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	scroll.add_child(content)
	var card_center := CenterContainer.new()
	card_center.add_child(app.make_card(id, Vector2(168, 236), false, output))
	content.add_child(card_center)
	content.add_child(app.label_text(str(recipe.get("description", "融合材料按配方消耗。")), 19, Color("c5d2df")))
	content.add_child(app.label_text("配方：" + str(recipe.get("description", "按配方叠放材料。")), 19, Color("9fd1bd")))
	content.add_child(app.label_text("把材料拖到我方场上的单位上逐张叠放；材料按自身费用支付。配方齐全时，产物直接留在该列，不另收费。", 18, Color("aab8ca")))
	content.add_child(app.label_text("不完整的叠放可逐张拖回手牌取消，并退还该材料本次支付的行动点；结束回合时材料自动回手，不退行动点。", 18, Color("c6b4dd")))
	content.add_child(app.label_text("当前手牌可用材料：" + _available_materials(app), 18, Color("edc696")))
	var staged := _staged_materials(app)
	if not staged.is_empty(): content.add_child(app.label_text("场上暂存：\n" + staged, 18, Color("e7cd9f")))
	if str(state.get("note", "")) != "":
		content.add_child(app.label_text(str(state.note), 18, Color("edc696")))
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 6)
	var previous_action := func():
		state.page = maxi(0, page - 1)
		state.note = ""
		_render_page(app, popup, shell, recipes, state)
	var previous: Button = app.button("上一页", previous_action, page <= 0)
	previous.name = "PreviousRecipe"
	previous.custom_minimum_size.y = 62
	var next_action := func():
		state.page = mini(recipes.size() - 1, page + 1)
		state.note = ""
		_render_page(app, popup, shell, recipes, state)
	var next: Button = app.button("下一页", next_action, page >= recipes.size() - 1)
	next.name = "NextRecipe"
	next.custom_minimum_size.y = 62
	var close: Button = app.button("关闭", popup.queue_free)
	close.name = "CloseFusion"
	close.custom_minimum_size.y = 62
	controls.add_child(previous)
	controls.add_child(next)
	controls.add_child(close)
	shell.add_child(controls)

static func _staged_materials(app) -> String:
	var lines := PackedStringArray()
	var stacks: Variant = app.run.state.battle.get("fusion_stacks", [])
	if not stacks is Array: return ""
	for lane in range(stacks.size()):
		if not stacks[lane] is Array or stacks[lane].is_empty(): continue
		var names := PackedStringArray()
		for overlay in stacks[lane]:
			var definition: Dictionary = app.run.card_definition(str(overlay.get("id", "")), "", bool(overlay.get("inherited", false)))
			names.append(str(definition.get("name", overlay.get("id", "材料"))))
		lines.append("第 %d 列：%s" % [lane + 1, " + ".join(names)])
	return "\n".join(lines)

static func _available_materials(app) -> String:
	var hand: Array = app.run.state.battle.get("hand", [])
	var found := PackedStringArray()
	for i in range(hand.size()):
		var definition: Dictionary = app.run.hand_card_definition(i)
		if str(hand[i]) == "token_gel" or Catalog.has_tag(str(hand[i]), "slime"):
			found.append("%s（第 %d 张）" % [str(definition.get("name", hand[i])), i + 1])
	return "、".join(found) if not found.is_empty() else "无"

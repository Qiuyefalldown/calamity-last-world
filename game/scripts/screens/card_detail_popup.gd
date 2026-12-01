extends RefCounted

const Catalog = preload("res://scripts/catalog.gd")
const Lore = preload("res://scripts/card_lore.gd")
const CardRelations = preload("res://scripts/card_relations.gd")
const PAGE_SIZE = Vector2(536, 820)

static func show_card(app, id: String, locked: bool, preview_form: String) -> void:
	var popup := app.get_node_or_null("CardDetails") as PopupPanel
	if popup == null:
		popup = PopupPanel.new()
		popup.name = "CardDetails"
		popup.min_size = Vector2i(580, 920)
		popup.add_theme_stylebox_override("panel", app.pixel_style(Color("16233d"), app.GOLD))
		app.add_child(popup)
	_render_view(app, popup, id, locked, preview_form, "detail", "")
	if not popup.visible:
		popup.popup_centered(Vector2i(580, 940))

static func _render_view(app, popup: PopupPanel, id: String, locked: bool, preview_form: String, selected_tab: String, return_parent_id: String) -> void:
	for child in popup.get_children():
		popup.remove_child(child)
		child.queue_free()

	var definition: Dictionary = Catalog.card(id) if app.page == "gallery" else app.run.card_definition(id)
	if not preview_form.is_empty():
		definition = app.run.card_definition(id, preview_form)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	popup.add_child(margin)

	var shell := VBoxContainer.new()
	shell.custom_minimum_size = PAGE_SIZE
	shell.add_theme_constant_override("separation", 10)
	margin.add_child(shell)

	var children: Array = CardRelations.derived_cards(id)
	if not locked and not children.is_empty():
		var tabs := HBoxContainer.new()
		tabs.name = "CardRelatedTabs"
		tabs.add_theme_constant_override("separation", 8)
		tabs.add_child(app.button("卡牌详情", func():
			_render_view(app, popup, id, locked, preview_form, "detail", return_parent_id)))
		tabs.add_child(app.button("衍生物", func():
			_render_view(app, popup, id, locked, preview_form, "derivatives", return_parent_id)))
		shell.add_child(tabs)

	var scroll := ScrollContainer.new()
	scroll.name = "CardDetailScroll"
	scroll.custom_minimum_size = Vector2(PAGE_SIZE.x, 720)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	shell.add_child(scroll)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)

	if selected_tab == "derivatives" and not locked:
		_fill_derivatives(app, popup, content, id, children, return_parent_id)
	else:
		_fill_card(app, popup, content, definition, locked, preview_form, return_parent_id)

	var close_label := "返回主卡" if not return_parent_id.is_empty() else "返回"
	var close: Button = app.button(close_label, func():
		if not return_parent_id.is_empty():
			_render_view(app, popup, return_parent_id, false, "", "detail", "")
		else:
			popup.queue_free())
	close.name = "CardDetailReturn"
	close.custom_minimum_size.y = 64
	shell.add_child(close)
	if popup.visible:
		popup.popup_centered(Vector2i(580, 940))

static func _portrait(app, content: VBoxContainer, definition: Dictionary, dimensions: Vector2, locked: bool) -> void:
	var center := CenterContainer.new()
	center.add_child(app.make_card(definition.id, dimensions, locked, definition))
	content.add_child(center)

static func _fill_card(app, popup: PopupPanel, content: VBoxContainer, definition: Dictionary, locked: bool, preview_form: String, return_parent_id: String) -> void:
	if definition.get("boss", false) and not locked:
		var forms := HBoxContainer.new()
		forms.add_theme_constant_override("separation", 8)
		var form_titles := {"base": "基础", "contract": "契约", "trophy": "战利品"}
		for form in form_titles:
			forms.add_child(app.button(form_titles[form], func():
				_render_view(app, popup, definition.id, false, "" if form == "base" else form, "detail", return_parent_id)))
		content.add_child(forms)

	_portrait(app, content, definition, Vector2(200, 282), locked)
	content.add_child(app.label_text("未击败的首领" if locked else definition.name, 30, app.GOLD))
	if locked:
		content.add_child(app.label_text("亲自击败这个 Boss 后，才能查看卡面与记述。本局卡池仍需本局亲自击败。", 24))
		return
	content.add_child(app.label_text(definition.text, 24))
	_add_related_recipes(app, content, definition.id)
	if Catalog.is_token(definition.id):
		content.add_child(app.label_text("本场战斗的衍生物；死亡或回手时消失，不能收编或带入永久牌组。", 21, Color("a4b5d4")))
	var ownership := "已收集" if app.profile.data.owned.has(definition.id) else "尚未收集"
	var rarity: String = {"common": "普通", "rare": "稀有", "boss": "首领", "spell": "法术"}.get(Catalog.rarity(definition.id), "未知")
	content.add_child(app.label_text("%s · %s类 · 行动费用 %d · 矿石价值 %d · %s" % [rarity, Catalog.family(definition.id), definition.cost, Catalog.card_value(definition.id), ownership], 21, Color("a4b5d4")))
	if definition.get("boss", false):
		content.add_child(app.label_text("形态预览不会改变本次远征的选择。", 20, Color("9eb7d5")))
	var entry := Lore.get_entry(definition.id)
	content.add_child(app.label_text("余烬札记 · " + entry.title, 26, app.GOLD))
	content.add_child(app.label_text(entry.body, 23, Color("d4cbb7")))

static func _fill_derivatives(app, popup: PopupPanel, content: VBoxContainer, parent_id: String, children: Array, return_parent_id: String) -> void:
	content.add_child(app.label_text("衍生物", 30, app.GOLD))
	content.add_child(app.label_text("与「%s」相关的衍生卡牌；图鉴展示静态定义。" % Catalog.CARDS[parent_id].name, 21, Color("a4b5d4")))
	for child_id_value in children:
		var child_id := str(child_id_value)
		if not Catalog.CARDS.has(child_id):
			continue
		var definition := Catalog.card(child_id)
		var card_row := HBoxContainer.new()
		card_row.add_theme_constant_override("separation", 12)
		var portrait := CenterContainer.new()
		portrait.custom_minimum_size = Vector2(150, 215)
		portrait.add_child(app.make_card(child_id, Vector2(145, 205), false, definition))
		card_row.add_child(portrait)
		var details := VBoxContainer.new()
		details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		details.add_child(app.label_text(definition.name, 24, app.GOLD))
		details.add_child(app.label_text(definition.text, 19, Color("d4cbb7")))
		var open: Button = app.button("查看衍生卡", func():
			_render_view(app, popup, child_id, false, "", "detail", parent_id))
		open.name = "RelatedCard_" + child_id
		details.add_child(open)
		card_row.add_child(details)
		content.add_child(card_row)

static func _add_related_recipes(app, content: VBoxContainer, card_id: String) -> void:
	var related: Array = []
	for recipe in Catalog.fusion_recipes():
		var matches := str(recipe.get("id", "")) == card_id
		for slot in recipe.get("slots", []):
			if slot.has("id") and str(slot.id) == card_id:
				matches = true
			elif slot.has("tag") and Catalog.has_tag(card_id, str(slot.tag)):
				matches = true
		if matches:
			related.append(recipe)
	if related.is_empty():
		return
	content.add_child(app.label_text("相关融合配方", 26, app.GOLD))
	for recipe in related:
		var output_id := str(recipe.get("id", ""))
		var output_name := str(Catalog.card(output_id).get("name", output_id))
		content.add_child(app.label_text("%s：%s" % [output_name, str(recipe.get("description", "按卡槽提示放入材料"))], 22, Color("9fd1bd")))

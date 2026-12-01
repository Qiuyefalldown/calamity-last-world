extends RefCounted
## Show two starter-pack covers. The confirmation lives on each pack's detail popup.

const StarterDecks = preload("res://scripts/starter_decks.gd")
const PackCoverArt = preload("res://scripts/pack_cover_art.gd")

static func render(app) -> void:
	app.heading("选择起始牌包", "先查看介绍，再点一次封面确定。")
	var eligibility_note := "上一场已完成远征可提供一张继承卡；进行中的远征或普通退出不提供继承。"
	if app.pending_inheritance_source.is_empty():
		eligibility_note = "没有符合条件的上一场已完成远征；本次不提供继承卡。进行中的旧局仍会保留到新局确认。"
	app.root_box.add_child(app.label_text(eligibility_note, 16, Color("9babae")))
	var options := HBoxContainer.new()
	options.name = "StarterPackOptions"
	options.add_theme_constant_override("separation", 16)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options.size_flags_vertical = Control.SIZE_EXPAND_FILL
	app.root_box.add_child(options)
	for definition in StarterDecks.list_decks():
		var starter_id := str(definition.get("id", ""))
		var cover_id := str(definition.get("cover_id", "classic"))
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 8)
		options.add_child(column)
		var cover := _make_cover(app, cover_id, Vector2(226, 310), "StarterCover_" + starter_id)
		column.add_child(cover)
		var name: Label = app.label_text(str(definition.get("name", "起始牌包")), 24, app.GOLD)
		name.name = "StarterPackName_" + starter_id
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(name)
		var chosen_id := starter_id
		cover.pressed.connect(func(): _show_detail(app, chosen_id))
	var navigation: HBoxContainer = app.row()
	navigation.add_child(app.button("返回菜单", func():
		app.page = "menu"
		app.render()
	))

static func _make_cover(app, cover_id: String, dimensions: Vector2, node_name: String) -> Button:
	var cover := Button.new()
	cover.name = node_name
	cover.text = ""
	cover.custom_minimum_size = dimensions
	cover.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cover.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cover.focus_mode = Control.FOCUS_NONE
	cover.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for status in ["normal", "hover", "pressed", "disabled", "focus"]:
		var empty_style := StyleBoxEmpty.new()
		cover.add_theme_stylebox_override(status, empty_style)
	cover.draw.connect(func(): _draw_cover(cover, cover_id))
	return cover

static func _draw_cover(cover: Control, cover_id: String) -> void:
	var rect := Rect2(Vector2.ZERO, cover.size)
	if cover_id == "slime_series":
		PackCoverArt.draw_cover(cover, cover_id, rect)
		return
	cover.draw_rect(rect, Color("141e33"))
	cover.draw_rect(rect, Color("d7b97d"), false, 4)
	cover.draw_rect(rect.grow(-10), Color("263653"), false, 2)
	var center := rect.get_center()
	var crest := PackedVector2Array([center + Vector2(0, -82), center + Vector2(58, 0), center + Vector2(0, 82), center + Vector2(-58, 0)])
	cover.draw_colored_polygon(crest, Color("b18c56"))
	cover.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -62), center + Vector2(42, 0), center + Vector2(0, 62), center + Vector2(-42, 0)]), Color("1b2b49"))
	cover.draw_line(center + Vector2(-64, 112), center + Vector2(64, 112), Color("d7b97d"), 3)
	cover.draw_line(center + Vector2(-48, 124), center + Vector2(48, 124), Color("8f7654"), 2)

static func _show_detail(app, starter_id: String) -> void:
	var definition := StarterDecks.definition(starter_id)
	if definition.is_empty():
		return
	var viewport_size: Vector2 = app.get_viewport_rect().size
	var popup_width := mini(540, maxi(320, int(viewport_size.x) - 40))
	var popup_height := mini(900, maxi(520, int(viewport_size.y) - 80))
	var popup := Control.new()
	popup.name = "StarterPackDetailPopup"
	popup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	popup.z_index = 200
	popup.mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.name = "StarterPackDetailShade"
	shade.color = Color(0.025, 0.045, 0.08, 0.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	popup.add_child(shade)
	var center := CenterContainer.new()
	center.name = "StarterPackDetailCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_STOP
	popup.add_child(center)
	var panel := PanelContainer.new()
	panel.name = "StarterPackDetailPanel"
	panel.custom_minimum_size = Vector2(popup_width, popup_height)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.clip_contents = true
	panel.add_theme_stylebox_override("panel", app.pixel_style(Color("101827"), Color("d7b97d")))
	center.add_child(panel)
	var frame := MarginContainer.new()
	frame.name = "StarterPackDetail"
	frame.custom_minimum_size = Vector2(popup_width - 24, popup_height - 24)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for edge in ["left", "right", "top", "bottom"]:
		frame.add_theme_constant_override("margin_" + edge, 12)
	panel.add_child(frame)
	var content := VBoxContainer.new()
	content.name = "StarterPackDetailContent"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	frame.add_child(content)
	var cover_box := CenterContainer.new()
	cover_box.custom_minimum_size.y = minf(300.0, float(popup_height) * 0.34)
	cover_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	content.add_child(cover_box)
	var cover_id := str(definition.get("cover_id", "classic"))
	var cover_height := minf(296.0, cover_box.custom_minimum_size.y - 4.0)
	var cover_width := minf(224.0, cover_height * 0.76)
	var cover := _make_cover(app, cover_id, Vector2(cover_width, cover_height), "StarterDetailCover_" + starter_id)
	cover_box.add_child(cover)
	cover.pressed.connect(func(): app.call_deferred("choose_starter", starter_id))
	var name: Label = app.label_text(str(definition.get("name", "起始牌包")), 26, app.GOLD)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(name)
	var description_scroll := ScrollContainer.new()
	description_scroll.name = "StarterDescriptionScroll"
	description_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	description_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	description_scroll.custom_minimum_size = Vector2(0, 112)
	description_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(description_scroll)
	var description: Label = app.label_text(str(definition.get("description", "")), 18, Color("c2ccda"))
	description.name = "StarterPackDescription"
	description.custom_minimum_size = Vector2(popup_width - 64, 0)
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description_scroll.add_child(description)
	var hint: Label = app.label_text("再次点封面确定", 18, Color("9babae"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(hint)
	var cancel: Button = app.button("返回牌包", popup.queue_free)
	cancel.name = "StarterPackCancel"
	cancel.custom_minimum_size.y = 48 * app.profile.data.settings.text_scale
	content.add_child(cancel)
	app.add_child(popup)

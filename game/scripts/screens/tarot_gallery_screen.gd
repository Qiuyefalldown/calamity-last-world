extends RefCounted
## Read-only Tarot artwork and sealed-card-back preview.

const Tarot = preload("res://scripts/tarot_art_catalog.gd")

static func render(app) -> void:
	var package := Tarot.package_definition()
	var tab := str(app.tarot_gallery_tab)
	if tab not in ["cards", "backs"]: tab = "cards"
	app.heading(str(package.name), "%s · %d 矿" % [package.status_text, int(package.ore_price)])
	var nav: HBoxContainer = app.row()
	nav.add_child(app.button("返回卡包展览馆", func():
		app.gallery_package_id = ""
		app.render()
	))
	nav.add_child(app.button("返回菜单", func(): app.page = "menu"; app.render()))
	var tabs: HBoxContainer = app.row()
	var cards_tab: Button = app.button("大阿卡纳" + (" ●" if tab == "cards" else ""), func():
		app.tarot_gallery_tab = "cards"
		app.render()
	)
	cards_tab.name = "TarotCardsTab"
	tabs.add_child(cards_tab)
	var backs_tab: Button = app.button("牌背" + (" ●" if tab == "backs" else ""), func():
		app.tarot_gallery_tab = "backs"
		app.render()
	)
	backs_tab.name = "TarotCardBacksTab"
	tabs.add_child(backs_tab)
	if tab == "cards":
		_render_cards(app)
	else:
		_render_backs(app)

static func _render_cards(app) -> void:
	var selected := Tarot.card(str(app.tarot_selected_id))
	if selected.is_empty():
		selected = Tarot.cards()[0]
		app.tarot_selected_id = str(selected.id)
	var image_id := "tarot_back" if bool(app.tarot_gallery_flipped) else str(selected.id)
	var image := Tarot.texture(image_id)
	var preview := _image_view(image, Vector2(192, 320), "TarotPreview_" + image_id)
	preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	app.root_box.add_child(preview)
	var title := "%s · %s" % [str(selected.roman), str(selected.name)]
	if bool(app.tarot_gallery_flipped): title = "塔罗卡背"
	var caption: Label = app.label_text(title, 23, Color("eee4cf"))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	app.root_box.add_child(caption)
	var actions: HBoxContainer = app.row()
	var flip_button: Button = app.button("翻到" + ("正面" if bool(app.tarot_gallery_flipped) else "背面"), func():
		app.tarot_gallery_flipped = not bool(app.tarot_gallery_flipped)
		app.render()
	)
	flip_button.name = "TarotFlipCard"
	actions.add_child(flip_button)
	var grid := GridContainer.new()
	grid.name = "TarotMajorArcanaGrid"
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	app.root_box.add_child(grid)
	for definition in Tarot.cards():
		var id := str(definition.id)
		var button: Button = app.button("%s\n%s" % [str(definition.roman), str(definition.name)], func():
			app.tarot_selected_id = id
			app.tarot_gallery_flipped = false
			app.render()
		)
		button.name = "TarotCard_" + id
		button.custom_minimum_size.y = 48 * float(app.profile.data.settings.text_scale)
		grid.add_child(button)

static func _render_backs(app) -> void:
	var grid := GridContainer.new()
	grid.name = "TarotCardBackGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	app.root_box.add_child(grid)
	for definition in Tarot.backs():
		var id := str(definition.id)
		var item := VBoxContainer.new()
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(item)
		var dimensions := Vector2(192, 320) if id == "tarot_back" else Vector2(200, 282)
		var view := _image_view(Tarot.texture(id), dimensions, "CardBackPreview_" + id)
		view.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		item.add_child(view)
		var label: Label = app.label_text(str(definition.name), 20, Color("eee4cf"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.add_child(label)
		if Tarot.texture(id) == null:
			item.add_child(app.label_text("美术资源待接入", 16, Color("b9a181")))

static func _image_view(image: Texture2D, dimensions: Vector2, node_name: String) -> TextureRect:
	var view := TextureRect.new()
	view.name = node_name
	view.custom_minimum_size = dimensions
	view.size = dimensions
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.texture = image
	return view

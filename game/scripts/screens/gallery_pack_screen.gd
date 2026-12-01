extends RefCounted
## Package directory and static card gallery. Run progress only controls Boss locks.

const CardGalleryData = preload("res://scripts/card_gallery_data.gd")
const CardPacks = preload("res://scripts/card_packs.gd")
const Catalog = preload("res://scripts/catalog.gd")
const TarotArt = preload("res://scripts/tarot_art_catalog.gd")
const TarotGalleryScreen = preload("res://scripts/screens/tarot_gallery_screen.gd")

class PackageCover extends Control:
	signal activated
	const Cover = preload("res://scripts/pack_cover_art.gd")
	var pack_id := ""
	var pointer_down := false
	var press_position := Vector2.ZERO
	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	func _draw() -> void:
		if pack_id == TarotArt.TAROT_PACKAGE_ID:
			var rect := Rect2(Vector2.ZERO, size)
			draw_rect(rect, Color("101a2d"))
			draw_rect(rect.grow(-3.0), Color("b99251"), false, 3.0)
			var image := TarotArt.texture("tarot_back")
			if image != null:
				var native := image.get_size()
				var scale := minf((rect.size.x - 24.0) / native.x, (rect.size.y - 24.0) / native.y)
				var fitted := native * scale
				draw_texture_rect(image, Rect2((rect.get_center() - fitted * 0.5).round(), fitted.round()), false)
			return
		Cover.draw_cover(self, pack_id, Rect2(Vector2.ZERO, size))
	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				pointer_down = true
				press_position = event.position
			elif pointer_down:
				pointer_down = false
				if press_position.distance_to(event.position) <= 12.0:
					activated.emit()
		elif event is InputEventMouseMotion and pointer_down and press_position.distance_to(event.position) > 12.0:
			pointer_down = false
		elif event is InputEventScreenTouch:
			if event.pressed:
				pointer_down = true
				press_position = event.position
			elif pointer_down:
				pointer_down = false
				if press_position.distance_to(event.position) <= 12.0:
					activated.emit()
		elif event is InputEventScreenDrag and pointer_down and press_position.distance_to(event.position) > 12.0:
			pointer_down = false

static func render_directory(app) -> void:
	app.heading("卡牌包", "查看各地补给与塔罗卡面")
	app.root_box.add_child(app.label_text("当前远征不会隐藏未击败的 Boss；未击败者会以锁定卡面展示。", 19, Color("a5b5c9")))
	var grid := GridContainer.new()
	grid.name = "GalleryPackageDirectory"
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	app.root_box.add_child(grid)
	for package in CardGalleryData.package_filters():
		var pack_id: String = str(package.id)
		var item := VBoxContainer.new()
		item.name = "GalleryPackage_" + pack_id
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.add_theme_constant_override("separation", 4)
		grid.add_child(item)
		var cover := PackageCover.new()
		cover.name = "GalleryPackageCover_" + pack_id
		cover.pack_id = pack_id
		cover.custom_minimum_size = Vector2(132, 152)
		cover.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cover.mouse_filter = Control.MOUSE_FILTER_PASS
		cover.activated.connect(func():
			app.gallery_package_id = pack_id
			app.render()
		)
		item.add_child(cover)
		var open: Button = app.button(str(package.name), func():
			app.gallery_package_id = pack_id
			app.render()
		)
		open.custom_minimum_size.y = 42 * app.profile.data.settings.text_scale
		open.add_theme_font_size_override("font_size", 19)
		item.add_child(open)
		var count := CardGalleryData.cards_for_package(pack_id).size()
		var count_label: Label = app.label_text("%d 张" % count, 17, Color("a5b5c9"))
		count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.add_child(count_label)
	_render_tarot_tile(app, grid)

static func _render_tarot_tile(app, grid: GridContainer) -> void:
	var pack: Dictionary = TarotArt.package_definition()
	var item := VBoxContainer.new()
	item.name = "GalleryPackage_tarot_preview"
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.add_theme_constant_override("separation", 4)
	grid.add_child(item)
	var cover := PackageCover.new()
	cover.name = "GalleryPackageCover_tarot_preview"
	cover.pack_id = TarotArt.TAROT_PACKAGE_ID
	cover.custom_minimum_size = Vector2(132, 152)
	cover.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cover.mouse_filter = Control.MOUSE_FILTER_PASS
	cover.activated.connect(func():
		app.gallery_package_id = TarotArt.TAROT_PACKAGE_ID
		app.render()
	)
	item.add_child(cover)
	var open: Button = app.button(str(pack.name), func():
		app.gallery_package_id = TarotArt.TAROT_PACKAGE_ID
		app.render()
	)
	open.name = "GalleryPackageOpen_tarot_preview"
	open.custom_minimum_size.y = 42 * app.profile.data.settings.text_scale
	open.add_theme_font_size_override("font_size", 19)
	item.add_child(open)
	var note: Label = app.label_text("22 张 · %d 矿" % int(pack.ore_price), 16, Color("b9a181"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.add_child(note)

static func render_package(app, pack_id: String) -> void:
	if pack_id == TarotArt.TAROT_PACKAGE_ID:
		TarotGalleryScreen.render(app)
		return
	var definition: Dictionary = CardPacks.catalog(pack_id)
	if definition.is_empty():
		app.gallery_package_id = ""
		render_directory(app)
		return
	var package_name: String = str(definition.get("name", "卡牌包"))
	app.heading(package_name, "%s · %s" % [str(definition.get("region", "远征")), str(definition.get("theme", "卡牌图鉴"))])
	var navigation := HBoxContainer.new()
	navigation.add_child(app.button("返回卡包封面", func():
		app.gallery_package_id = ""
		app.render()
	))
	navigation.add_child(app.button("返回菜单", func(): app.page = "menu"; app.render()))
	app.root_box.add_child(navigation)
	app.root_box.add_child(app.label_text("卡包静态内容预览；Boss 候选始终列出，未击败者保持锁定。", 18, Color("a5b5c9")))
	var card_ids: Array = CardGalleryData.cards_for_package(pack_id)
	var grid := GridContainer.new()
	grid.name = "GalleryPackageCards"
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 12)
	app.root_box.add_child(grid)
	for card_id in card_ids:
		var id: String = str(card_id)
		var is_locked: bool = Catalog.requires_boss_defeat(id) and not app.profile.data.bosses.has(id)
		var holder := CenterContainer.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(holder)
		var card: Control = app.make_card(id, Vector2(190, 268), is_locked, Catalog.card(id))
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(func(event):
			if not is_locked and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
				app.show_card_details(id)
		)
		holder.add_child(card)

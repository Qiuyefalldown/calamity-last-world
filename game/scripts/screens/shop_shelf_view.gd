extends Control
## Fixed-screen shop display. MarketScreen supplies items and authoritative Run callbacks.

const Art = preload("res://scripts/card_art.gd")
const PackCoverArt = preload("res://scripts/pack_cover_art.gd")

signal leave_requested
signal continue_requested
signal card_requested(index: int, id: String)
signal pack_requested(id: String)
signal details_requested(id: String)

var app
var offers: Array = []
var packs: Array = []
var pending := false
var page := 0
var card_art: Array[Control] = []
var card_detail_buttons: Array[Button] = []
var price_buttons: Array[Button] = []
var names: Array[Label] = []
var merchant_texture: Texture2D
var layout_pending := false

func configure(owner, card_ids: Array, pack_definitions: Array, has_pending: bool) -> void:
	app = owner
	offers = card_ids.duplicate()
	packs = pack_definitions.duplicate(true)
	pending = has_pending
	merchant_texture = Art.texture("merchant")
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(0, 720)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_controls()
	resized.connect(_queue_layout)
	_queue_layout()

func _build_controls() -> void:
	var top := HBoxContainer.new()
	top.name = "ShopActions"
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 64
	top.add_theme_constant_override("separation", 12)
	add_child(top)
	var action_button: Button = app.button("继续拆包与选牌" if pending else "离开商店", func(): _emit_leave_or_continue())
	action_button.name = "ShopLeaveOrContinue"
	action_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	action_button.custom_minimum_size.y = 56
	top.add_child(action_button)

	for index in range(mini(3, offers.size())):
		var id: String = offers[index]
		var offer_index := index
		var offer_id := id
		var portrait: Control = app.make_card(id, Vector2(160, 226))
		portrait.name = "ShopCardArt%d" % index
		add_child(portrait)
		card_art.append(portrait)
		var details := Button.new()
		details.name = "ShopCardDetails%d" % index
		details.flat = true
		details.focus_mode = Control.FOCUS_NONE
		var details_empty := StyleBoxEmpty.new()
		for state_name in ["normal", "hover", "pressed", "focus"]: details.add_theme_stylebox_override(state_name, details_empty)
		details.tooltip_text = "查看「%s」详情" % app.Catalog.CARDS[id].name
		details.pressed.connect(func(): details_requested.emit(offer_id))
		add_child(details)
		card_detail_buttons.append(details)
		var title := Label.new()
		title.name = "ShopCardName%d" % index
		title.text = app.Catalog.CARDS[id].name
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_theme_font_size_override("font_size", int(18 * app.profile.data.settings.text_scale))
		title.add_theme_color_override("font_color", app.GOLD)
		add_child(title)
		names.append(title)
		var tag := _make_price_tag("ShopPriceCard%d" % index)
		tag.text = "%d 矿\n购买" % app.Catalog.card_value(id)
		tag.disabled = pending or app.run.state.ore < app.Catalog.card_value(id)
		tag.pressed.connect(func(): card_requested.emit(offer_index, offer_id))
		add_child(tag)
		price_buttons.append(tag)
	if packs.size() > 1:
		var pager := HBoxContainer.new()
		pager.name = "ShopPackPager"
		pager.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		pager.add_theme_constant_override("separation", 8)
		add_child(pager)
		var previous := Button.new()
		previous.name = "ShopPreviousPack"
		previous.text = "‹"
		previous.custom_minimum_size = Vector2(56, 44)
		previous.pressed.connect(func(): _set_page(page - 1))
		if is_instance_valid(app.motion): app.motion.bind_button(previous)
		previous.pressed.connect(func(): app.audio.click())
		pager.add_child(previous)
		var counter := Label.new()
		counter.name = "ShopPackPage"
		counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		counter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		counter.add_theme_color_override("font_color", app.GOLD)
		pager.add_child(counter)
		var next := Button.new()
		next.name = "ShopNextPack"
		next.text = "›"
		next.custom_minimum_size = Vector2(56, 44)
		next.pressed.connect(func(): _set_page(page + 1))
		if is_instance_valid(app.motion): app.motion.bind_button(next)
		next.pressed.connect(func(): app.audio.click())
		pager.add_child(next)
		pager.set_meta("counter", counter)
		pager.set_meta("previous", previous)
		pager.set_meta("next", next)
	if not packs.is_empty():
		var definition: Dictionary = packs[0]
		var pack_tag := _make_price_tag("ShopPricePack")
		pack_tag.text = "%d 矿\n购买" % int(definition.get("ore_price", 0))
		pack_tag.disabled = pending or app.run.state.ore < int(definition.get("ore_price", 0))
		pack_tag.pressed.connect(func(): pack_requested.emit(str(packs[page].id)))
		add_child(pack_tag)
		price_buttons.append(pack_tag)
		var cover := _make_pack_cover(definition)
		cover.name = "ShopPackCover"
		add_child(cover)
		var cover_buy := Button.new()
		cover_buy.name = "ShopPackBuy"
		cover_buy.flat = true
		cover_buy.focus_mode = Control.FOCUS_NONE
		cover_buy.disabled = pending or app.run.state.ore < int(definition.get("ore_price", 0))
		cover_buy.tooltip_text = "购买这个补给包"
		var cover_empty := StyleBoxEmpty.new()
		for state_name in ["normal", "hover", "pressed", "focus"]: cover_buy.add_theme_stylebox_override(state_name, cover_empty)
		cover_buy.pressed.connect(func(): pack_requested.emit(str(packs[page].id)))
		add_child(cover_buy)
		var pack_title := Label.new()
		pack_title.name = "ShopPackName"
		pack_title.text = str(definition.get("name", "主题补给包"))
		pack_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pack_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pack_title.add_theme_color_override("font_color", app.GOLD)
		pack_title.add_theme_font_size_override("font_size", int(18 * app.profile.data.settings.text_scale))
		add_child(pack_title)
		var pack_theme := Label.new()
		pack_theme.name = "ShopPackTheme"
		pack_theme.text = str(definition.get("theme", ""))
		pack_theme.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		pack_theme.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pack_theme.add_theme_font_size_override("font_size", int(15 * app.profile.data.settings.text_scale))
		add_child(pack_theme)
	_queue_layout()

func _emit_leave_or_continue() -> void:
	if pending: continue_requested.emit()
	else: leave_requested.emit()

func _make_price_tag(control_name: String) -> Button:
	var button := Button.new()
	button.name = control_name
	button.custom_minimum_size = Vector2(100, 56)
	button.add_theme_font_size_override("font_size", int(16 * app.profile.data.settings.text_scale))
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("e6d3a8")
	paper.border_color = Color("805635")
	paper.set_border_width_all(3)
	paper.set_corner_radius_all(2)
	paper.content_margin_left = 4
	paper.content_margin_right = 4
	paper.content_margin_top = 2
	paper.content_margin_bottom = 2
	var hover := paper.duplicate()
	hover.bg_color = Color("f3e3bd")
	button.add_theme_stylebox_override("normal", paper)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", paper)
	button.add_theme_stylebox_override("disabled", paper)
	button.add_theme_color_override("font_color", Color("33291f"))
	button.add_theme_color_override("font_hover_color", Color("241b15"))
	button.add_theme_color_override("font_disabled_color", Color("71634b"))
	if is_instance_valid(app.motion): app.motion.bind_button(button)
	button.pressed.connect(func(): app.audio.click())
	return button

func _make_pack_cover(definition: Dictionary) -> Control:
	var cover := Control.new()
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.set_meta("pack_id", str(definition.get("id", "")))
	cover.set_meta("title", str(definition.get("name", "主题补给")))
	cover.set_meta("accent", Color(str(app.Biomes.for_stage(app.run.state.stage).get("palette", {}).get("accent", "d7b97d"))))
	cover.draw.connect(func():
		var box := Rect2(Vector2.ZERO, cover.size)
		var accent: Color = cover.get_meta("accent")
		var pack_id := str(cover.get_meta("pack_id", ""))
		if pack_id == "slime_series":
			PackCoverArt.draw_cover(cover, pack_id, box)
		else:
			cover.draw_rect(box, Color("18243a"))
			cover.draw_rect(box, accent.darkened(0.25), false, 4)
			cover.draw_rect(box.grow(-9), accent.darkened(0.65), false, 2)
			var center := box.get_center()
			cover.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -34), center + Vector2(29, 0), center + Vector2(0, 34), center + Vector2(-29, 0)]), accent)
			cover.draw_rect(Rect2(center - Vector2(9, 18), Vector2(18, 36)), Color("17233a"))
			cover.draw_string(ThemeDB.fallback_font, Vector2(8, box.end.y - 12), cover.get_meta("title"), HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 16, 15, Color("eee4cf")))
	return cover

func _set_page(value: int) -> void:
	page = clampi(value, 0, packs.size() - 1)
	if is_instance_valid(app.motion): app.motion.fade_content(self)
	_queue_layout()

func _queue_layout() -> void:
	if layout_pending: return
	layout_pending = true
	call_deferred("_layout")

func _layout() -> void:
	layout_pending = false
	if not is_inside_tree() or size.x <= 0 or size.y <= 0: return
	var scale_factor := float(app.profile.data.settings.text_scale)
	var top := 76.0
	var footer := 54.0 if packs.size() > 1 else 12.0
	var merchant_width := clampf(size.x * 0.20, 110, 190)
	var shelf_left := merchant_width + 12
	var shelf_width := maxf(10, size.x - shelf_left - 8)
	var shelf_top := top + 8
	var shelf_height := maxf(100, size.y - shelf_top - footer)
	var cell_gap := 8.0
	var cell_width := (shelf_width - cell_gap) * 0.5
	var cell_height := (shelf_height - cell_gap) * 0.5
	for index in range(card_art.size()):
		var row := index / 2
		var column := index % 2
		var origin := Vector2(shelf_left + column * (cell_width + cell_gap), shelf_top + row * (cell_height + cell_gap))
		var card_height := minf(cell_height - 100 * scale_factor, cell_width * 1.38)
		card_height = maxf(86, card_height)
		var card_width := card_height * 200.0 / 282.0
		var card_top := maxf(origin.y + 70 * scale_factor, origin.y + cell_height - card_height - 36 * scale_factor)
		var card_pos := Vector2(origin.x + (cell_width - card_width) * 0.5, card_top)
		card_art[index].position = card_pos
		card_art[index].size = Vector2(card_width, card_height)
		card_art[index].custom_minimum_size = Vector2(card_width, card_height)
		card_detail_buttons[index].position = card_pos
		card_detail_buttons[index].size = Vector2(card_width, card_height)
		var tag_size := Vector2(minf(cell_width - 12, 116 * scale_factor), 52 * scale_factor)
		price_buttons[index].position = Vector2(origin.x + (cell_width - tag_size.x) * 0.5, origin.y + 12)
		price_buttons[index].size = tag_size
		var title_pos := Vector2(origin.x + 4, card_pos.y + card_height + 3)
		names[index].position = title_pos
		names[index].size = Vector2(cell_width - 8, 28 * scale_factor)
	var pack_slot := Vector2(shelf_left + cell_width + cell_gap, shelf_top + cell_height + cell_gap)
	if packs.size() > 1:
		var pager := get_node_or_null("ShopPackPager")
		if pager != null:
			pager.position = Vector2(shelf_left, size.y - 50)
			pager.size = Vector2(shelf_width, 46)
			pager.get_meta("counter").text = "%d / %d" % [page + 1, packs.size()]
			pager.get_meta("previous").disabled = page <= 0
			pager.get_meta("next").disabled = page >= packs.size() - 1
	if not packs.is_empty():
		var pack_tag: Button = get_node_or_null("ShopPricePack")
		var pack_cover: Control = get_node_or_null("ShopPackCover")
		var pack_buy: Button = get_node_or_null("ShopPackBuy")
		var pack_title: Label = get_node_or_null("ShopPackName")
		var pack_theme: Label = get_node_or_null("ShopPackTheme")
		var tag_size := Vector2(minf(cell_width - 12, 116 * scale_factor), 52 * scale_factor)
		pack_tag.position = Vector2(pack_slot.x + (cell_width - tag_size.x) * 0.5, pack_slot.y + 12)
		pack_tag.size = tag_size
		var cover_height := minf(cell_height - 112 * scale_factor, cell_width * 1.35)
		cover_height = maxf(100, cover_height)
		var cover_width := cover_height * 0.72
		var cover_top := maxf(pack_slot.y + 70 * scale_factor, pack_slot.y + cell_height - cover_height - 72 * scale_factor)
		var cover_pos := Vector2(pack_slot.x + (cell_width - cover_width) * 0.5, cover_top)
		pack_cover.position = cover_pos
		pack_cover.size = Vector2(cover_width, cover_height)
		pack_buy.position = cover_pos
		pack_buy.size = Vector2(cover_width, cover_height)
		pack_title.position = Vector2(pack_slot.x + 4, cover_pos.y + cover_height + 2)
		pack_title.size = Vector2(cell_width - 8, 26 * scale_factor)
		pack_theme.position = Vector2(pack_slot.x + 4, pack_title.position.y + 24 * scale_factor)
		pack_theme.size = Vector2(cell_width - 8, 24 * scale_factor)
		var definition: Dictionary = packs[page]
		pack_tag.text = "%d 矿\n购买" % int(definition.get("ore_price", 0))
		pack_tag.disabled = pending or app.run.state.ore < int(definition.get("ore_price", 0))
		pack_buy.disabled = pack_tag.disabled
		pack_title.text = str(definition.get("name", "主题补给包"))
		pack_theme.text = str(definition.get("theme", ""))
		pack_cover.set_meta("pack_id", str(definition.get("id", "")))
		pack_cover.set_meta("title", str(definition.get("name", "主题补给包")))
		pack_cover.set_meta("accent", Color(str(app.Biomes.get_theme(definition.get("biome", "")).get("palette", {}).get("accent", "d7b97d"))))
		pack_cover.queue_redraw()
	queue_redraw()

func _draw() -> void:
	if size.x <= 0 or size.y <= 0: return
	var scale_factor := float(app.profile.data.settings.text_scale)
	var merchant_width := clampf(size.x * 0.20, 110, 190)
	var shelf_left := merchant_width + 12
	var shelf_width := maxf(10, size.x - shelf_left - 8)
	var top := 84.0
	var footer := 54.0 if packs.size() > 1 else 12.0
	var shelf_height := maxf(100, size.y - top - footer)
	var cell_gap := 8.0
	var cell_width := (shelf_width - cell_gap) * 0.5
	var cell_height := (shelf_height - cell_gap) * 0.5
	draw_rect(Rect2(Vector2(merchant_width - 8, top), Vector2(shelf_width + 16, shelf_height)), Color("30241b"))
	draw_rect(Rect2(Vector2(merchant_width - 4, top + 4), Vector2(shelf_width + 8, shelf_height - 8)), Color("705238"))
	for row in range(2):
		var y := top + row * (cell_height + cell_gap) + cell_height - 8
		draw_rect(Rect2(Vector2(shelf_left, y), Vector2(shelf_width, 14)), Color("b17b43"))
		draw_rect(Rect2(Vector2(shelf_left, y + 12), Vector2(shelf_width, 5)), Color("603b29"))
	var slots: Array[Vector2] = [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)]
	if not packs.is_empty(): slots.append(Vector2(1, 1))
	for slot in slots:
		var x := shelf_left + slot.x * (cell_width + cell_gap)
		var y := top + slot.y * (cell_height + cell_gap)
		var tag_width := minf(cell_width - 12, 116 * scale_factor)
		var tag_center := x + cell_width * 0.5
		var tag_top := y + 12
		draw_line(Vector2(tag_center - tag_width * 0.31, y), Vector2(tag_center - tag_width * 0.31, tag_top), Color("4e3728"), 2)
		draw_line(Vector2(tag_center + tag_width * 0.31, y), Vector2(tag_center + tag_width * 0.31, tag_top), Color("4e3728"), 2)
	for column in range(3):
		var x := shelf_left + column * (cell_width + cell_gap) - 4
		draw_rect(Rect2(Vector2(x, top), Vector2(7, shelf_height)), Color("a36e3e"))
		draw_rect(Rect2(Vector2(x + 7, top), Vector2(3, shelf_height)), Color("593a2c"))
	var counter_y := top + (shelf_height - cell_gap) * 0.5 - 8
	var sprite_height := minf(merchant_width * 1.58, counter_y - top - 130 * scale_factor)
	var sprite_rect := Rect2(Vector2(8, counter_y - sprite_height), Vector2(merchant_width - 16, sprite_height))
	if merchant_texture != null:
		var source := merchant_texture.get_size()
		var fitted := Vector2(sprite_rect.size.x, sprite_rect.size.x * source.y / source.x)
		if fitted.y > sprite_rect.size.y:
			fitted = Vector2(sprite_rect.size.y * source.x / source.y, sprite_rect.size.y)
		draw_texture_rect(merchant_texture, Rect2(sprite_rect.get_center() - fitted * 0.5, fitted), false)
	else:
		var center := sprite_rect.get_center()
		draw_rect(Rect2(center - Vector2(25, 60), Vector2(50, 60)), Color("4d8b85"))
		draw_rect(Rect2(center - Vector2(22, 98), Vector2(44, 40)), Color("d0ad83"))
		draw_rect(Rect2(center - Vector2(23, 107), Vector2(46, 12)), Color("a27d54"))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(8, top + 30), "商人", HORIZONTAL_ALIGNMENT_CENTER, merchant_width - 12, int(22 * scale_factor), Color("f0d78f"))
	draw_rect(Rect2(Vector2(7, top + 46), Vector2(merchant_width - 14, 68)), Color("dfc99d"))
	draw_rect(Rect2(Vector2(7, top + 46), Vector2(merchant_width - 14, 68)), Color("6b4a31"), false, 3)
	draw_string(font, Vector2(14, top + 72), "看看货架，", HORIZONTAL_ALIGNMENT_CENTER, merchant_width - 28, int(16 * scale_factor), Color("302a27"))
	draw_string(font, Vector2(14, top + 96), "挑件喜欢的", HORIZONTAL_ALIGNMENT_CENTER, merchant_width - 28, int(16 * scale_factor), Color("302a27"))
	draw_rect(Rect2(Vector2(4, counter_y), Vector2(merchant_width - 8, 26)), Color("96613b"))
	draw_rect(Rect2(Vector2(4, counter_y + 26), Vector2(merchant_width - 8, 7)), Color("573a2e"))

extends SceneTree
## Real viewport navigation, card flip and non-purchasable Tarot preview checks.

const SAVE := "user://tarot_gallery_isolated.json"
const TarotArt = preload("res://scripts/tarot_art_catalog.gd")
const CardPacks = preload("res://scripts/card_packs.gd")

var checks := 0
var failures := 0
var app

func _initialize() -> void:
	call_deferred("exercise")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func settle() -> void:
	for _frame in range(6): await process_frame

func click_control(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	if control.get_window() != root:
		point += Vector2(control.get_window().position)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = point
		root.push_input(event, true)
		await process_frame
	await settle()

func control_named(node_name: String) -> Control:
	return app.find_child(node_name, true, false) as Control

func exercise() -> void:
	root.content_scale_size = Vector2i(720, 1280)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.gui_embed_subwindows = true
	root.size = Vector2i(720, 1280)
	app = load("res://main.tscn").instantiate()
	app.save_path = SAVE
	root.add_child(app)
	await settle()
	app.run.new_run(94722)
	app.page = "gallery"
	app.gallery_filter = "卡牌包"
	app.profile.data.settings.text_scale = 1.0
	app.build_theme()
	app.render()
	await settle()
	app.body_scroll.scroll_vertical = int(app.body_scroll.get_v_scroll_bar().max_value)
	await settle()
	var ore_before: int = int(app.run.state.ore)
	var deck_before: Array = app.run.state.deck.duplicate()
	var tarot_entry := control_named("GalleryPackageOpen_tarot_preview")
	check(tarot_entry != null, "The Tarot preview is reachable from the card-pack gallery")
	if tarot_entry != null: await click_control(tarot_entry)
	check(app.gallery_package_id == TarotArt.TAROT_PACKAGE_ID and app.find_child("TarotMajorArcanaGrid", true, false) != null,
		"Opening the Tarot entry displays the separate Major Arcana gallery")
	check(CardPacks.catalog(TarotArt.TAROT_PACKAGE_ID).is_empty() and int(app.run.state.ore) == ore_before
		and app.run.state.deck == deck_before, "Preview metadata is absent from paid packs and browsing leaves ore and deck unchanged")
	check(app.find_children("TarotCard_*", "Button", true, false).size() == 22, "All 22 named Arcana are listed without entering the collectible catalog")
	for definition in TarotArt.cards():
		var texture := TarotArt.texture(str(definition.id))
		check(texture != null and texture.get_size() == Vector2(96, 160),
			"%s loads at its authored 96×160 native size" % str(definition.id))
	for back in TarotArt.backs():
		var back_texture := TarotArt.texture(str(back.id))
		var expected_size := Vector2(96, 160) if str(back.id) == "tarot_back" else Vector2(100, 141)
		check(back_texture != null and back_texture.get_size() == expected_size,
			"%s loads at its authored native size" % str(back.id))
	var face := control_named("TarotPreview_tarot_fool") as TextureRect
	check(face != null and face.texture != null, "The selected Fool artwork loads as a non-cropped gallery texture")
	app.body_scroll.scroll_vertical = int(app.body_scroll.get_v_scroll_bar().max_value)
	await settle()
	var world_button := control_named("TarotCard_tarot_world")
	check(world_button != null, "The final World card is reachable in the Arcana directory")
	if world_button != null: await click_control(world_button)
	var world_face := control_named("TarotPreview_tarot_world") as TextureRect
	check(app.tarot_selected_id == "tarot_world" and world_face != null and world_face.texture != null,
		"Viewport input selects and displays the final World card using its own texture")
	var flip := control_named("TarotFlipCard")
	if flip != null: await click_control(flip)
	var back_face := control_named("TarotPreview_tarot_back") as TextureRect
	check(back_face != null and back_face.texture != null, "Viewport input flips the selected Tarot card to its real back art")
	var backs_tab := control_named("TarotCardBacksTab")
	if backs_tab != null: await click_control(backs_tab)
	var tarot_back := control_named("CardBackPreview_tarot_back") as TextureRect
	var ordinary_back := control_named("CardBackPreview_ordinary_back") as TextureRect
	check(tarot_back != null and tarot_back.texture != null and ordinary_back != null and ordinary_back.texture != null,
		"The back catalog displays the Tarot and ordinary card backs")
	check(int(app.run.state.ore) == ore_before and app.run.state.deck == deck_before,
		"Card flipping and back browsing have no purchase or deck side effects")

	root.size = Vector2i(720, 1610)
	app.profile.data.settings.text_scale = 1.25
	app.build_theme()
	app.page = "gallery"
	app.gallery_filter = "卡牌包"
	app.gallery_package_id = ""
	app.render()
	await settle()
	app.body_scroll.scroll_vertical = int(app.body_scroll.get_v_scroll_bar().max_value)
	await settle()
	var tarot_tile := control_named("GalleryPackage_tarot_preview")
	var note_label: Label = null
	if tarot_tile != null:
		for child in tarot_tile.get_children():
			if child is Label and child.text.begins_with("22 张"): note_label = child
	check(tarot_tile != null and note_label != null and note_label.size.x <= tarot_tile.size.x + 1,
		"At 125% text, the Tarot package tile wraps its card count and price within its column")
	app.gallery_package_id = TarotArt.TAROT_PACKAGE_ID
	app.tarot_gallery_tab = "cards"
	app.render()
	await settle()
	check(app.root_box.size.x <= app.body_scroll.size.x + 1 and app.body_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		"At 720×1610 and 125% text, the Tarot card gallery stays within its scroll viewport")
	for control in app.root_box.find_children("*", "Control", true, false):
		var rect: Rect2 = control.get_global_rect()
		check(rect.position.x >= -1 and rect.end.x <= root.size.x + 1,
			"Card gallery control %s stays within the long viewport horizontally" % control.name)
	app.gallery_package_id = TarotArt.TAROT_PACKAGE_ID
	app.tarot_gallery_tab = "backs"
	app.render()
	await settle()
	check(app.root_box.size.x <= app.body_scroll.size.x + 1 and app.body_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		"At 720×1610 and 125% text, the back gallery stays within its scroll viewport")
	for control in app.root_box.find_children("*", "Control", true, false):
		var rect: Rect2 = control.get_global_rect()
		check(rect.position.x >= -1 and rect.end.x <= root.size.x + 1,
			"%s stays within the long viewport horizontally" % control.name)

	app.queue_free()
	await settle()
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		if FileAccess.file_exists(SAVE + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + suffix))
	print("TAROT GALLERY UI TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

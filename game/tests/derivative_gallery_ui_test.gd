extends SceneTree
## Exercises related-card navigation using real viewport-dispatched pointer input.

const SAVE := "user://derivative_gallery_isolated.json"
const Catalog = preload("res://scripts/catalog.gd")
const Relations = preload("res://scripts/card_relations.gd")
const Lore = preload("res://scripts/card_lore.gd")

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

func find_button(name: String) -> Button:
	return app.find_child(name, true, false) as Button

func has_label(text: String) -> bool:
	for label in app.find_children("*", "Label", true, false):
		if label.text == text: return true
	return false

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
	app.run.new_run(73101)
	app.page = "gallery"
	app.profile.data.settings.text_scale = 1.0
	app.build_theme()
	app.render()
	await settle()
	var before: Dictionary = app.run.state.duplicate(true)
	var displayed_cards: Array = app.find_children("WorldCard", "", true, false)
	var expected_count := 0
	for id in Catalog.CARDS:
		if Catalog.is_legacy_alias(id) or Relations.is_grouped_derivative(str(id)): continue
		expected_count += 1
	check(displayed_cards.size() == expected_count, "The main gallery omits grouped derivatives and legacy aliases only")
	check(Relations.is_grouped_derivative("scenery_tree") == false and Relations.is_grouped_derivative("scenery_stone") == false,
		"Unowned-by-parent tree and stone scenery cards remain independently listed")

	for parent_id in Relations.RELATED:
		app.show_card_details(str(parent_id), false)
		await settle()
		var tabs: Node = app.find_child("CardRelatedTabs", true, false)
		check(tabs != null, str(parent_id) + " exposes its derivative tab")
		if tabs == null: continue
		var derived_tab: Button = null
		for child in tabs.get_children():
			if child is Button and child.text == "衍生物": derived_tab = child
		if derived_tab == null:
			check(false, str(parent_id) + " derivative tab is reachable")
			continue
		await click_control(derived_tab)
		for child_id in Relations.derived_cards(str(parent_id)):
			check(app.find_child("RelatedCard_" + str(child_id), true, false) != null,
				"%s is reachable from %s" % [str(child_id), str(parent_id)])
		var popup := app.get_node_or_null("CardDetails") as PopupPanel
		check(popup != null and popup.size.x <= root.size.x and popup.size.y <= root.size.y,
			str(parent_id) + " detail stays within the standard viewport")
		if popup != null: popup.queue_free()
		await settle()

	app.show_card_details("calamitas")
	await settle()
	var popup := app.get_node("CardDetails") as PopupPanel
	var popup_id := popup.get_instance_id()
	var old_detail_tab: Button = null
	var tabs: Node = app.find_child("CardRelatedTabs", true, false)
	if tabs != null:
		for child in tabs.get_children():
			if child is Button and child.text == "衍生物": old_detail_tab = child
	check(old_detail_tab != null, "Calamitas offers its related-card tab")
	if old_detail_tab != null: await click_control(old_detail_tab)
	check(app.find_child("RelatedCard_token_cataclysm", true, false) != null, "The calamity brother has an open action")
	var open_brother := find_button("RelatedCard_token_cataclysm")
	if open_brother != null: await click_control(open_brother)
	check(app.get_node_or_null("CardDetails") != null and app.get_node("CardDetails").get_instance_id() == popup_id,
		"Opening a derivative reuses the same popup window")
	check(has_label("灾难"), "The derivative detail displays its own static card name")
	var back := find_button("CardDetailReturn")
	check(back != null and back.text == "返回主卡", "The derivative detail offers a fixed return-to-parent button")
	if back != null: await click_control(back)
	check(has_label("至尊灾厄"), "The return action restores the owning Calamitas detail")
	var effect := has_label(Catalog.CARDS.calamitas.text)
	var lore := has_label(Lore.get_entry("calamitas").body)
	var scroll := app.find_child("CardDetailScroll", true, false) as ScrollContainer
	check(effect and lore and scroll != null, "Parent effects and lore remain together in the detail page")
	check(not app.run.state.is_empty() and app.run.state == before, "Gallery browsing does not change the expedition")
	popup.queue_free()
	await settle()

	app.show_card_details("calamitas", true)
	await settle()
	var locked_popup := app.get_node("CardDetails") as PopupPanel
	check(locked_popup.find_child("CardRelatedTabs", true, false) == null,
		"A locked Boss does not expose the derivative tab")
	check(locked_popup.find_child("RelatedCard_token_cataclysm", true, false) == null
		and not has_label(Lore.get_entry("calamitas").body), "A locked Boss cannot leak derivative faces or lore")
	locked_popup.queue_free()
	await settle()

	root.size = Vector2i(720, 1610)
	await settle()
	app.profile.data.settings.text_scale = 1.25
	app.build_theme()
	app.show_card_details("elemental_heart")
	await settle()
	var long_popup := app.get_node("CardDetails") as PopupPanel
	check(long_popup.size.x <= root.size.x and long_popup.size.y <= root.size.y,
		"The 720×1610 large-text popup stays within the long viewport")
	var related_tabs: Node = long_popup.find_child("CardRelatedTabs", true, false)
	if related_tabs != null:
		for control in long_popup.find_children("*", "Control", true, false):
			# ScrollContainer owns clipped internal edge textures, not authored content.
			if not control.get_parent().get_children().has(control): continue
			var rect: Rect2 = control.get_global_rect()
			check(rect.position.x >= -1 and rect.end.x <= root.size.x + 1,
				"%s stays within the long viewport horizontally" % control.name)
	long_popup.queue_free()
	app.queue_free()
	await settle()
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		var path := SAVE + str(suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("DERIVATIVE GALLERY UI TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

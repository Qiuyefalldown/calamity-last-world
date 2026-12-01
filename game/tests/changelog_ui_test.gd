extends SceneTree
## Menu navigation and long-screen layout checks for the current update log.

const SAVE := "user://changelog_ui_fixture.json"
const Changelog = preload("res://scripts/changelog.gd")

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
	for _frame in range(7): await process_frame

func click_control(control: Control) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = control.get_global_rect().get_center()
		root.push_input(event, true)
		await process_frame
	await settle()

func find_button(text: String) -> Button:
	for button in app.find_children("*", "Button", true, false):
		if button.text == text: return button
	return null

func exercise() -> void:
	root.content_scale_size = Vector2i(720, 1280)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.size = Vector2i(720, 1280)
	app = load("res://main.tscn").instantiate()
	app.save_path = SAVE
	root.add_child(app)
	await settle()
	var current_version := str(ProjectSettings.get_setting("application/config/version", ""))
	check(not current_version.is_empty(), "The project has a current version")
	check(app.page == "menu", "The isolated app opens on its main menu")
	var menu_entry: Control = app.find_child("ChangelogEntry", true, false) as Control
	_check_entry_button(menu_entry, "1280px menu")
	if menu_entry != null: await click_control(menu_entry)
	check(app.page == "changelog", "Viewport input opens the update log")
	check(not Changelog.ENTRIES.is_empty() and Changelog.ENTRIES[0].version == current_version,
		"The newest log entry matches the current project version")
	var has_037_history := false
	var expected_item_count := 0
	for entry in Changelog.ENTRIES:
		if entry.version == "0.37": has_037_history = true
		expected_item_count += entry.items.size()
	check(has_037_history, "The update log retains its 0.37 history starting point")
	var entry_panels: Array = app.find_children("ChangelogEntry_*", "PanelContainer", true, false)
	var version_labels: Array = app.find_children("ChangelogVersion_*", "Label", true, false)
	check(entry_panels.size() == Changelog.ENTRIES.size() and version_labels.size() == Changelog.ENTRIES.size(),
		"The page presents every update-log entry")
	var displayed_items := 0
	var displayed_title_count := 0
	for entry in Changelog.ENTRIES:
		var version_found := false
		for label in version_labels:
			if label.text == "版本 " + str(entry.version): version_found = true
		check(version_found, "The page displays version " + str(entry.version))
		for label in app.find_children("*", "Label", true, false):
			if label.text == str(entry.title): displayed_title_count += 1
			for item in entry.items:
				if label.text == "• " + str(item): displayed_items += 1
	check(displayed_title_count == Changelog.ENTRIES.size(), "The page displays every update-log title")
	check(displayed_items == expected_item_count, "The page displays every update-log item")
	var back := find_button("返回首页")
	check(back != null, "The update log provides a return action")
	if back != null: await click_control(back)
	check(app.page == "menu", "Viewport input returns to the main menu")

	root.size = Vector2i(720, 1610)
	app.profile.data.settings.text_scale = 1.25
	app.build_theme()
	app.page = "menu"
	app.render()
	await settle()
	menu_entry = app.find_child("ChangelogEntry", true, false) as Control
	_check_entry_button(menu_entry, "1610px menu at 1.25×")
	if menu_entry != null: await click_control(menu_entry)
	check(app.page == "changelog", "The long-screen info button opens the log through viewport input")
	app.page = "changelog"
	app.render()
	await settle()
	check(app.body_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO,
		"The long update log uses the menu's scrolling content area")
	check(app.body_scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
		"The update log does not allow horizontal scrolling")
	check(app.root_box.size.x <= app.body_scroll.size.x + 1, "The update log fits its long-screen content width")
	var current_version_found := false
	for label in app.find_children("*", "Label", true, false):
		if label.text == "当前版本 · " + current_version: current_version_found = true
	check(current_version_found, "The page reads its current version from project settings")
	# Check authored log content; ScrollContainer clips its engine-owned edge textures.
	for control in app.root_box.find_children("*", "Control", true, false):
		var rect: Rect2 = control.get_global_rect()
		check(rect.position.x >= -1 and rect.end.x <= root.size.x + 1,
			"%s stays inside the viewport horizontally (%s)" % [control.get_path(), rect])
	app.queue_free()
	await settle()
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		if FileAccess.file_exists(SAVE + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + suffix))
	print("CHANGELOG UI TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _check_entry_button(entry: Control, context: String) -> void:
	check(entry != null, context + " has the update-log info button")
	if entry == null: return
	var rect: Rect2 = entry.get_global_rect()
	var button := entry as Button
	check(button != null and button.text == "i" and button.tooltip_text == "更新日志", context + " uses the labeled info square")
	check(is_equal_approx(rect.size.x, 52) and is_equal_approx(rect.size.y, 52), context + " keeps the info square 52×52")
	check(rect.position.x >= 0 and rect.position.x <= 52 and rect.end.y <= root.size.y and rect.position.y >= root.size.y - 100,
		context + " keeps the fixed button at the lower-left edge")
	check(entry.get_parent() == app, context + " keeps the info button outside the scrolling menu")

extends RefCounted
## Presentation for the player's update-log page.

const Changelog = preload("res://scripts/changelog.gd")

static func render(app) -> void:
	var game_version := str(ProjectSettings.get_setting("application/config/version", ""))
	app.heading("更新日志", "当前版本 · " + game_version)
	app.root_box.add_child(app.button("返回首页", func(): app.page = app.return_page; app.render()))
	for entry in Changelog.ENTRIES:
		var panel := PanelContainer.new()
		panel.name = "ChangelogEntry_" + str(entry.version).replace(".", "_")
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var style: StyleBoxFlat = app.pixel_style(Color("19263e"), Color("67576b"))
		style.set_content_margin_all(16)
		panel.add_theme_stylebox_override("panel", style)
		app.root_box.add_child(panel)
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 12)
		panel.add_child(content)
		var version_label: Label = app.label_text("版本 " + str(entry.version), 27, app.GOLD)
		version_label.name = "ChangelogVersion_" + str(entry.version).replace(".", "_")
		content.add_child(version_label)
		content.add_child(app.label_text(str(entry.title), 24, Color("c5d3d3")))
		for item in entry.items:
			var note: Label = app.label_text("• " + str(item), 21, app.INK)
			note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			content.add_child(note)

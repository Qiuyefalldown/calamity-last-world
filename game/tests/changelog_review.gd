extends SceneTree
## Isolated GPU captures of the main-menu info button and current update log.

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("capture")

func settle(seconds: float = 0.25) -> void:
	await create_timer(seconds).timeout
	for _frame in range(8): await process_frame

func capture() -> void:
	var output := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("output="): output = argument.trim_prefix("output=")
	if output.is_empty():
		push_error("Pass output=<directory> for update-log review captures.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	for pair in [["standard", Vector2i(720, 1280), 1.0], ["long-large", Vector2i(720, 1610), 1.25]]:
		var mode: String = pair[0]
		var viewport := SubViewport.new()
		viewport.size = pair[1]
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var app = load("res://main.tscn").instantiate()
		app.save_path = "user://changelog_review_fixture.json"
		viewport.add_child(app)
		await settle()
		app.profile.data.settings.text_scale = float(pair[2])
		app.build_theme()
		app.page = "menu"
		app.render()
		await settle()
		await _save_viewport(viewport, output, "menu-info-" + mode)
		app.page = "changelog"
		app.render()
		await settle()
		await _save_viewport(viewport, output, "changelog-" + mode)
		viewport.queue_free()
		await process_frame
	print("CHANGELOG REVIEW CAPTURES: 4 screenshots")
	quit()

func _save_viewport(viewport: SubViewport, output: String, name: String) -> void:
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	RenderingServer.force_draw(true, 0.016)
	var picture: Image = viewport.get_texture().get_image()
	if picture == null:
		push_error("No GPU texture for " + name)
		return
	var path := output.path_join(name + ".png")
	picture.save_png(path)
	print("REVIEW: " + path)

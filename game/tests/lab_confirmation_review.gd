extends SceneTree
## Render the actual final-protocol dialog without touching player saves or focus.
const AppScene = preload("res://main.tscn")
const SAVE := "user://lab-confirmation-review-isolated.json"

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("capture")

func settle() -> void:
	for _frame in range(8): await process_frame

func capture() -> void:
	var output := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("output="): output = argument.trim_prefix("output=")
	if output.is_empty():
		push_error("Pass output=<directory> for the protocol dialog review.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var cases := [
		{"name":"standard", "size":Vector2i(720, 1280), "scale":1.0},
		{"name":"phone-3220x1440", "size":Vector2i(720, 1610), "scale":1.0},
		{"name":"large-text", "size":Vector2i(720, 1280), "scale":1.25}
	]
	for mode in cases:
		var viewport := SubViewport.new()
		viewport.size = mode.size
		viewport.gui_embed_subwindows = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var app = AppScene.instantiate()
		app.save_path = SAVE
		viewport.add_child(app)
		await settle()
		app.profile.data.settings.text_scale = float(mode.scale)
		app.profile.data.settings.reduced_motion = true
		app.build_theme()
		app.run.new_run(36030)
		app.run.state.stage = 3
		app.run.state.experiment = 2
		app.run.state.ore = 100
		app.run.state.materials.scrap = 10
		app.run.state.flags.lab_discovered = true
		app.run.state.route_destination = "lab"
		app.page = "lab"
		app.render()
		await settle()
		app.confirm_experiment()
		await settle()
		RenderingServer.force_draw(true, 0.016)
		await process_frame
		var image := viewport.get_texture().get_image()
		var error := image.save_png(output.path_join(str(mode.name) + ".png"))
		if error != OK:
			push_error("Could not save protocol dialog review.")
			quit(1)
			return
		print("LAB CONFIRMATION REVIEW: ", mode.name)
		viewport.queue_free()
		await settle()
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		var path := SAVE + str(suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(0)

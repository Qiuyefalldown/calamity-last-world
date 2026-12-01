extends SceneTree
## Isolated, minimized SubViewport captures of the derivative gallery.

const AppScene = preload("res://main.tscn")
const SAVE := "user://derivative-gallery-review-isolated.json"

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("capture")

func settle() -> void:
	for _frame in range(8): await process_frame

func capture() -> void:
	var output := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("output="):
			output = argument.trim_prefix("output=")
	if output.is_empty():
		push_error("Pass output=<directory> for derivative gallery captures.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var modes := [
		{"name": "standard", "size": Vector2i(720, 1280), "scale": 1.0},
		{"name": "long-large-text", "size": Vector2i(720, 1610), "scale": 1.25}
	]
	for mode in modes:
		var viewport := SubViewport.new()
		viewport.size = mode.size
		viewport.gui_embed_subwindows = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var app = AppScene.instantiate()
		app.save_path = SAVE
		viewport.add_child(app)
		await settle()
		app.run.new_run(73201)
		app.page = "gallery"
		app.profile.data.settings.text_scale = float(mode.scale)
		app.profile.data.settings.reduced_motion = true
		app.build_theme()
		app.render()
		app.show_card_details("calamitas")
		await settle()
		if not (await _save(viewport, output, str(mode.name) + "-detail")):
			quit(1)
			return
		var tabs: Node = app.find_child("CardRelatedTabs", true, false)
		if tabs == null:
			push_error("Calamitas derivative tab is missing from the review capture.")
			quit(1)
			return
		for child in tabs.get_children():
			if child is Button and child.text == "衍生物":
				child.pressed.emit()
				break
		await settle()
		if not (await _save(viewport, output, str(mode.name) + "-derivatives")):
			quit(1)
			return
		viewport.queue_free()
		await settle()
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		var path := SAVE + str(suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(0)

func _save(viewport: SubViewport, output: String, name: String) -> bool:
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	var image := viewport.get_texture().get_image()
	var error := image.save_png(output.path_join(name + ".png"))
	if error != OK:
		push_error("Could not save derivative gallery capture: " + name)
		return false
	print("DERIVATIVE GALLERY REVIEW: ", name)
	return true

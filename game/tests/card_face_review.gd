extends SceneTree
## Isolated, unfocusable capture of an existing card face, using its real renderer.
const AppScene = preload("res://main.tscn")
const SAVE := "user://card-face-review-isolated.json"

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("capture")

func capture() -> void:
	var card_id := "token_sandstorm"
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("card="): card_id = arg.trim_prefix("card=")
		if arg.begins_with("output="): output = arg.trim_prefix("output=")
	if output.is_empty(): quit(1); return
	var viewport := SubViewport.new()
	viewport.size = Vector2i(280, 388)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var app = AppScene.instantiate()
	app.save_path = SAVE
	viewport.add_child(app)
	for _i in range(5): await process_frame
	var backdrop := ColorRect.new()
	backdrop.color = Color("0b1220")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	app.add_child(backdrop)
	var card = app.make_card(card_id, Vector2(240, 338))
	card.position = Vector2(20, 25)
	app.add_child(card)
	for _i in range(5): await process_frame
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var error := viewport.get_texture().get_image().save_png(output)
	app.queue_free()
	viewport.queue_free()
	await process_frame
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		var path: String = SAVE + str(suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("CARD FACE REVIEW: ", output)
	quit(0 if error == OK else 1)

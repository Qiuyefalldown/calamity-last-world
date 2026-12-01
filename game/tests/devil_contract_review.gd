extends SceneTree
const AppScene = preload("res://main.tscn")
const SAVE := "user://devil-contract-review-save.json"
const PROFILE := "user://devil-contract-review-profile.json"
func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("capture")
func capture() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("output="): output = arg.trim_prefix("output=")
	if output.is_empty():
		push_error("Pass output=<directory> for devil contract UI review.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	for layout in [{"name":"standard","size":Vector2i(720,1280),"scale":1.0},{"name":"long-125","size":Vector2i(720,1610),"scale":1.25}]:
		var viewport := SubViewport.new()
		viewport.size = layout.size
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var app = AppScene.instantiate()
		app.save_path = SAVE
		app.profile.path = PROFILE
		viewport.add_child(app)
		await _settle()
		app.run.new_run(20261101)
		app.profile.data.settings.text_scale = float(layout.scale)
		app.profile.data.settings.reduced_motion = true
		app.build_theme()
		app.run.state.route_destination = "devil_contract"
		app.page = "devil_contract"
		app.render()
		await _save(viewport, output, str(layout.name) + "-folios")
		app.set_meta("devil_contract_selected", "blood_tithe")
		app.render()
		await _settle()
		await _save(viewport, output, str(layout.name) + "-confirm")
		app.set_meta("devil_contract_selected", "")
		app.run.state.devil_contract_id = "sealed_net"
		app.run.state.devil_contract_stage = int(app.run.state.stage)
		app.render()
		await _settle()
		await _save(viewport, output, str(layout.name) + "-active")
		app.run.clear_route_destination()
		app.run.start_battle(false)
		app.page = "game"
		app.mode = "play"
		app.render()
		await _settle()
		await _save(viewport, output, str(layout.name) + "-battle")
		viewport.queue_free()
		await _settle()
	_cleanup()
	quit(0)
func _settle() -> void:
	for _frame in range(8): await process_frame
func _save(viewport: SubViewport, output: String, name: String) -> void:
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	var err := viewport.get_texture().get_image().save_png(output.path_join(name + ".png"))
	if err != OK: push_error("Failed to save " + name)
	else: print("DEVIL CONTRACT REVIEW: " + name)
func _cleanup() -> void:
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		for path in [SAVE + suffix, PROFILE + suffix]:
			var absolute := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(absolute): DirAccess.remove_absolute(absolute)

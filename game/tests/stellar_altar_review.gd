extends SceneTree
## Isolated, minimized SubViewport captures for altar flow and route icon review.

const AppScene = preload("res://main.tscn")
const Run = preload("res://scripts/run.gd")
const SAVE := "user://stellar-altar-review-isolated.json"
const PROFILE := "user://stellar-altar-review-profile.json"

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("capture")

func _settle() -> void:
	for _frame in range(8): await process_frame

func capture() -> void:
	var output := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("output="): output = argument.trim_prefix("output=")
	if output.is_empty():
		push_error("Pass output=<directory> for stellar altar review captures.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var layouts := [
		{"name": "standard", "size": Vector2i(720, 1280), "scale": 1.0},
		{"name": "long-large-text", "size": Vector2i(720, 1610), "scale": 1.25}
	]
	for layout in layouts:
		var viewport := SubViewport.new()
		viewport.size = layout.size
		viewport.gui_embed_subwindows = true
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
		app.run.state.route_destination = "stellar_altar"
		app.page = "stellar_altar"
		app.message = ""
		app.set_meta("stellar_altar_selected_index", -1)
		app.render()
		await _settle()
		if not await _save(viewport, output, str(layout.name) + "-altar-select"): return
		app.set_meta("stellar_altar_selected_index", 0)
		app.render()
		await _settle()
		if not await _save(viewport, output, str(layout.name) + "-altar-confirm"): return
		app.run.state.stellar_altar_used = true
		app.run.state.stellar_energy_bonus = 1
		app.message = "已献祭「蓝史莱姆」：开局能量上限与初始能量 +1，今后每场战斗生效。"
		app.render()
		await _settle()
		if not await _save(viewport, output, str(layout.name) + "-altar-complete"): return
		if layout.name == "standard":
			var seed := _seed_with_first_layer_altar()
			app.run.new_run(seed)
			var altar_id := ""
			for node in app.run.available_route_nodes():
				if str(node.type) == "stellar_altar": altar_id = str(node.id)
			if altar_id.is_empty():
				push_error("Could not find a generated first-layer altar for map capture.")
				quit(1)
				return
			app.run.choose_route_node(altar_id)
			app.page = "map"
			app.message = ""
			app.render()
			await _settle()
			if not await _save(viewport, output, "standard-route-star-icon"): return
		viewport.queue_free()
		await _settle()
	_cleanup()
	quit(0)

func _seed_with_first_layer_altar() -> int:
	for seed in range(10000, 11000):
		var route_run := Run.new()
		route_run.new_run(seed)
		for node in route_run.available_route_nodes():
			if str(node.type) == "stellar_altar":
				return seed
	return -1

func _save(viewport: SubViewport, output: String, filename: String) -> bool:
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	var image := viewport.get_texture().get_image()
	var error := image.save_png(output.path_join(filename + ".png"))
	if error != OK:
		push_error("Could not save stellar altar review capture: " + filename)
		quit(1)
		return false
	print("STELLAR ALTAR REVIEW: ", filename)
	return true

func _cleanup() -> void:
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		for path in [SAVE + suffix, PROFILE + suffix]:
			if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

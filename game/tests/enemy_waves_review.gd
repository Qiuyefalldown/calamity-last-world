extends SceneTree

const AppScene = preload("res://main.tscn")
const SAVE := "user://enemy-waves-review-save.json"
const PROFILE := "user://enemy-waves-review-profile.json"
var viewport: SubViewport
var app: Control
var output_dir := ""

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("_capture")

func _capture() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("output="): output_dir = arg.trim_prefix("output=")
	if output_dir.is_empty():
		push_error("Pass output=<directory> for enemy wave screenshots.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output_dir)
	viewport = SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	app = AppScene.instantiate()
	app.save_path = SAVE
	app.profile.path = PROFILE
	viewport.add_child(app)
	await _settle()
	for layout in [{"name":"standard","size":Vector2i(720,1280),"scale":1.0},{"name":"long125","size":Vector2i(720,1610),"scale":1.25}]:
		for state in ["double", "blocked", "rest"]:
			await _capture_state(4, layout, state)
	await _capture_state(5, {"name":"standard","size":Vector2i(720,1280),"scale":1.0}, "double")
	_finish()

func _capture_state(lanes: int, layout: Dictionary, state: String) -> void:
	viewport.size = layout.size
	await _settle()
	app.profile.data.settings.text_scale = float(layout.scale)
	app.profile.data.settings.reduced_motion = true
	app.build_theme()
	app.run.new_run(20261101 + lanes)
	app.run.start_battle(false, lanes)
	app.page = "game"
	app.mode = "play"
	var battle: Dictionary = app.run.state.battle
	battle.enemy_queue = app.run.enemy_reinforcements().map(func(_unit): return null)
	if state != "rest":
		var ids := ["zombie", "skeleton", "baby", "blue_slime"]
		for lane in range(2 if state == "double" else mini(4, lanes)):
			battle.enemy_queue[lane] = app.run.unit(ids[lane], false)
		if state == "blocked": battle.enemy[1] = app.run.unit("zombie", false)
	app.render()
	await _settle()
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	var name := ("five-lane-" if lanes == 5 else str(layout.name) + "-") + state
	var err := viewport.get_texture().get_image().save_png(output_dir.path_join(name + ".png"))
	if err != OK: push_error("Could not save screenshot: " + name)
	else: print("ENEMY WAVES REVIEW: " + name)

func _settle() -> void:
	for _frame in range(8): await process_frame

func _finish() -> void:
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		for path in [SAVE + suffix, PROFILE + suffix]:
			var absolute := ProjectSettings.globalize_path(path)
			if FileAccess.file_exists(absolute): DirAccess.remove_absolute(absolute)
	quit(0)

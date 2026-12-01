extends SceneTree
## Isolated GPU review of five-column engraved battle slots.
const AppScene = preload("res://main.tscn")
const SAVE := "user://battle_slot_style_review_isolated.json"

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("capture")

func settle() -> void:
	for _frame in range(10): await process_frame

func capture() -> void:
	var output := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("output="): output = argument.trim_prefix("output=")
	if output.is_empty():
		push_error("Pass output=<directory> for battle slot review captures.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var cases := [
		{"name":"normal-4lane-standard-desert", "size":Vector2i(720,1280), "scale":1.0, "stage":0, "lanes":4, "boss":false, "capture":false, "contrast":false},
		{"name":"normal-4lane-long-large-corruption", "size":Vector2i(720,1610), "scale":1.25, "stage":1, "lanes":4, "boss":false, "capture":false, "contrast":false},
		{"name":"boss-entity-5lane-desert", "size":Vector2i(720,1280), "scale":1.0, "stage":0, "lanes":5, "boss":true, "capture":true, "contrast":false},
		{"name":"boss-entity-4lane-long-large", "size":Vector2i(720,1610), "scale":1.25, "stage":0, "lanes":4, "boss":true, "capture":true, "contrast":false},
		{"name":"high-contrast-4lane-underworld", "size":Vector2i(720,1280), "scale":1.0, "stage":2, "lanes":4, "boss":false, "capture":false, "contrast":true}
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
		app.profile.data.settings.high_contrast = bool(mode.contrast)
		app.build_theme()
		app.run.new_run(88052 + int(mode.stage))
		app.run.state.stage = int(mode.stage)
		app.run.start_battle(bool(mode.boss), int(mode.lanes))
		var battle: Dictionary = app.run.state.battle
		battle.boss = bool(mode.boss)
		if bool(mode.boss):
			battle.boss_id = "desert"
			battle.boss_health_mode = 1
			battle.enemy[0] = app.run.unit("desert", false)
			battle.enemy[0].boss_entity = true
			battle.enemy[0].hp = 16
			battle.enemy[0].max_hp = 16
			battle.boss_entity_uid = battle.enemy[0].unit_uid
			battle.enemy_hp = 16
			battle.enemy_max_hp = 16
		battle.board[1] = app.run.unit("blue_slime")
		battle.fusion_stacks[1] = [{"id":"red_slime", "inherited":false, "paid_energy":1, "source":"hand", "origin_lane":-1, "unit":{}}]
		var capture_lane := mini(3, int(mode.lanes) - 1)
		battle.enemy[capture_lane] = app.run.unit("zombie", false)
		if bool(mode.capture): battle.enemy[capture_lane].hp = 1
		battle.enemy_max_hp = 25 if not bool(mode.boss) else 16
		battle.enemy_hp = battle.enemy_max_hp if not bool(mode.boss) else 16
		app.mode = "capture" if bool(mode.capture) else "play"
		app.page = "game"
		app.render()
		await settle()
		RenderingServer.force_draw(true, 0.016)
		await process_frame
		var image: Image = viewport.get_texture().get_image()
		var path := output.path_join(str(mode.name) + ".png")
		var error := image.save_png(path)
		if error != OK: push_error("Could not save battle slot review: " + path)
		else: print("BATTLE SLOT REVIEW: " + path)
		viewport.queue_free()
		await settle()
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		var save_path: String = SAVE + suffix
		if FileAccess.file_exists(save_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	quit(0)

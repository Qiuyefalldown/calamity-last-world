extends SceneTree
## Isolated, unfocusable GPU captures of health chasing and healing particles.
const AppScene = preload("res://main.tscn")
const QA_SAVE := "user://healing-visual-isolated.json"
var output := ""
var viewport: SubViewport
var app

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("capture")

func wait_frames(count: int = 6) -> void:
	for _i in range(count): await process_frame

func picture(name: String) -> void:
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	viewport.get_texture().get_image().save_png(output.path_join(name + ".png"))
	print("HEALING REVIEW: ", name)

func capture() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("output="): output = argument.trim_prefix("output=")
	if output.is_empty(): push_error("output= is required"); quit(1); return
	DirAccess.make_dir_recursive_absolute(output)
	viewport = SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.gui_embed_subwindows = true
	root.add_child(viewport)
	app = AppScene.instantiate()
	app.save_path = QA_SAVE
	viewport.add_child(app)
	await wait_frames()
	app.run.new_run(49962)
	app.run.start_battle()
	app.profile.data.settings.reduced_motion = false
	var b: Dictionary = app.run.state.battle
	b.board.fill(null)
	b.enemy.fill(null)
	b.enemy_queue.fill(null)
	b.enemy_hp = 30
	b.enemy_max_hp = 50
	app.run.state.hp = 20
	app.run.state.max_hp = 36
	b.board[0] = app.run.unit("zombie")
	b.board[1] = app.run.unit("zombie")
	b.board[2] = app.run.unit("mushroom")
	b.enemy[3] = app.run.unit("mushroom", false)
	app.page = "game"
	app.render()
	await wait_frames()
	app.finish_turn()
	var caught := {"board": false, "enemy": false, "damage": false}
	var deadline := Time.get_ticks_msec() + 10000
	while app.animating and Time.get_ticks_msec() < deadline:
		var playback = app.combat_playback
		if is_instance_valid(playback) and playback.cursor < playback.events.size():
			var event: Dictionary = playback.events[playback.cursor]
			if not caught.damage and playback.phase == "return" and event.get("kind", "attack") == "attack":
				caught.damage = true
				await picture("health-chasing-after-hit")
			if not playback.healing_fx.is_empty():
				var steps: Array = event.get("vital_steps", [])
				if not steps.is_empty():
					var owner := str(steps[0].owner)
					if caught.has(owner) and not caught[owner]:
						caught[owner] = true
						await create_timer(0.12).timeout
						await picture("healing-crosses-" + owner)
		await process_frame
	if app.animating or not caught.board or not caught.enemy or not caught.damage:
		push_error("Did not capture all live health effects: " + str(caught))
		cleanup()
		quit(1)
		return
	await picture("health-final")
	# The same healing animation must originate from a played healing card.
	b = app.run.state.battle
	app.run.state.hp = 20
	app.run.state.max_hp = 36
	b.hand = ["heal"]
	b.hand_inherited = [false]
	app.render()
	await wait_frames()
	app.selected = 0
	app.selected_origin = app.find_child("HandCards", true, false).get_child(0).get_global_rect().get_center()
	if not app.choose_lane(0, false): push_error("Healing card could not be cast"); cleanup(); quit(1); return
	await create_timer(0.15).timeout
	await picture("healing-crosses-hand")
	while app.animating: await process_frame
	cleanup()
	print("HEALING VISUAL REVIEW COMPLETE")
	quit(0)

func cleanup() -> void:
	if is_instance_valid(app): app.queue_free()
	if is_instance_valid(viewport): viewport.queue_free()
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		var path: String = QA_SAVE + suffix
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

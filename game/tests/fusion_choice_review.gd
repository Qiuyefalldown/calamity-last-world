extends SceneTree
## Captures real battle choice cards in isolated, non-focusable GPU viewports.
const AppScene = preload("res://main.tscn")
const RunScript = preload("res://scripts/run.gd")
const ChoicePopup = preload("res://scripts/screens/fusion_choice_popup.gd")
const SAVE := "user://fusion-choice-review-isolated.json"

class TestRun extends RunScript:
	func fusion_lane_snapshot(lane: int) -> Dictionary:
		var snapshot: Dictionary = super.fusion_lane_snapshot(lane)
		if lane == 0 and bool(snapshot.get("choice_required", false)):
			for id in ["token_slimelet","token_king_slime","token_slime_god","ebonian_blight_slime","crimulan_blight_slime"]:
				snapshot.candidates.append({"id":id,"description":"候选布局展示测试","matched":2,"required":2,"remaining":0})
		return snapshot

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("capture")

func capture() -> void:
	var output := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("output="): output = argument.trim_prefix("output=")
	if output.is_empty():
		push_error("Pass output=<directory> for fusion choice screenshots.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var cases := [
		{"name":"standard-4lanes", "size":Vector2i(720,1280), "scale":1.0, "lanes":4},
		{"name":"long-screen-4lanes", "size":Vector2i(720,1610), "scale":1.0, "lanes":4},
		{"name":"large-text-125-4lanes", "size":Vector2i(720,1280), "scale":1.25, "lanes":4},
		{"name":"standard-5lanes", "size":Vector2i(720,1280), "scale":1.0, "lanes":5}
	]
	for mode in cases:
		var viewport := SubViewport.new()
		viewport.size = mode.size
		viewport.gui_embed_subwindows = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var app = AppScene.instantiate()
		app.save_path = SAVE
		app.profile.path = SAVE + ".profile"
		viewport.add_child(app)
		await _settle()
		app.run = TestRun.new()
		app.profile.data.settings.text_scale = float(mode.scale)
		app.profile.data.settings.reduced_motion = true
		app.build_theme()
		app.run.new_run(44770+int(mode.lanes))
		app.run.start_battle(false,int(mode.lanes))
		var battle: Dictionary = app.run.state.battle
		battle.board[0] = app.run.unit("ebonian_blight_slime")
		battle.hand = ["crimulan_blight_slime"]
		battle.hand_inherited = [false]
		app.run.fusion_drop_hand(0,0)
		app.page = "game"
		app.render()
		ChoicePopup.show_popup(app,0,app.run.fusion_lane_snapshot(0).candidates)
		await _settle()
		RenderingServer.force_draw(true,0.016)
		await process_frame
		var image := viewport.get_texture().get_image()
		var error := image.save_png(output.path_join(str(mode.name)+".png"))
		if error != OK:
			push_error("Could not save fusion choice review: "+str(mode.name))
			quit(1)
			return
		print("FUSION CHOICE REVIEW: ",mode.name)
		viewport.queue_free()
		await _settle()
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		var path := SAVE+str(suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(0)

func _settle() -> void:
	for _frame in range(8): await process_frame

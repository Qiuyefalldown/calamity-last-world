extends SceneTree
## Isolated unfocusable GPU captures for elemental cards, trait labels and status badges.

const AppScene = preload("res://main.tscn")
const CARD_IDS := [
	"earth_elemental", "cloud_elemental", "anahita", "brimstone_elemental", "oasis_elemental",
	"token_cataclysm", "token_catastrophe", "calamitas"
]
const SAND_CARD_IDS := ["sand_elemental", "token_sandstorm"]
const QA_SAVE := "user://elemental-traits-visual-review.json"
var output_dir := ""

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	root.size = Vector2i(64, 64)
	call_deferred("capture")

func capture() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--output="):
			output_dir = argument.trim_prefix("--output=")
		elif argument.begins_with("output="):
			output_dir = argument.trim_prefix("output=")
	if output_dir.is_empty():
		push_error("Pass --output=<directory> for elemental visual review captures.")
		quit(1)
		return
	if not output_dir.is_absolute_path():
		output_dir = ProjectSettings.globalize_path("res://").path_join(output_dir)
	if DirAccess.make_dir_recursive_absolute(output_dir) != OK:
		push_error("Could not create visual review directory: " + output_dir)
		quit(1)
		return
	if not await _capture_atlas() or not await _capture_sand_atlas():
		quit(1)
		return
	var modes := [
		{"name":"720x1280", "size":Vector2i(720, 1280), "scale":1.0, "safe_top":16, "safe_bottom":16},
		{"name":"720x1610", "size":Vector2i(720, 1610), "scale":1.0, "safe_top":64, "safe_bottom":32},
		{"name":"large-text", "size":Vector2i(720, 1280), "scale":1.25, "safe_top":80, "safe_bottom":48}
	]
	for mode in modes:
		var viewport := SubViewport.new()
		viewport.size = mode.size
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		viewport.gui_embed_subwindows = true
		root.add_child(viewport)
		var app = AppScene.instantiate()
		app.save_path = QA_SAVE
		viewport.add_child(app)
		await _settle()
		app.profile.data.settings.text_scale = float(mode.scale)
		app.build_theme()
		_apply_margins(app, int(mode.safe_top), int(mode.safe_bottom))
		if not await _capture_battle(app, viewport, str(mode.name)):
			await _close(app, viewport)
			quit(1)
			return
		if not await _capture_gallery(app, viewport, str(mode.name)):
			await _close(app, viewport)
			quit(1)
			return
		await _close(app, viewport)
	var five_viewport := SubViewport.new()
	five_viewport.size = Vector2i(720, 1280)
	five_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	five_viewport.gui_embed_subwindows = true
	root.add_child(five_viewport)
	var five_app = AppScene.instantiate()
	five_app.save_path = QA_SAVE
	five_viewport.add_child(five_app)
	await _settle()
	five_app.profile.data.settings.text_scale = 1.0
	five_app.build_theme()
	_apply_margins(five_app, 16, 16)
	if not await _capture_battle(five_app, five_viewport, "five-lane"):
		await _close(five_app, five_viewport)
		quit(1)
		return
	await _close(five_app, five_viewport)
	_cleanup_qa_files()
	print("ELEMENTAL TRAIT REVIEW READY: 8-card atlas, sand pair, four battle layouts and three gallery layouts at ", output_dir)
	quit(0)

func _capture_atlas() -> bool:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.gui_embed_subwindows = true
	root.add_child(viewport)
	var app = AppScene.instantiate()
	app.save_path = QA_SAVE
	viewport.add_child(app)
	await _settle()
	var backdrop := ColorRect.new()
	backdrop.color = Color("0b1220")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	app.add_child(backdrop)
	var atlas := GridContainer.new()
	atlas.name = "ElementalCardAtlas"
	atlas.columns = 3
	atlas.add_theme_constant_override("h_separation", 10)
	atlas.add_theme_constant_override("v_separation", 10)
	atlas.position = Vector2(37, 175)
	atlas.size = Vector2(646, 930)
	atlas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	atlas.z_index = 10
	app.add_child(atlas)
	for id in CARD_IDS:
		var definition: Dictionary = app.run.card_definition(id)
		atlas.add_child(app.make_card(id, Vector2(208, 294), false, definition))
	await _settle(0.2)
	var success := await _picture(viewport, "elemental-cards-atlas")
	await _close(app, viewport)
	return success

func _capture_sand_atlas() -> bool:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.gui_embed_subwindows = true
	root.add_child(viewport)
	var app = AppScene.instantiate()
	app.save_path = QA_SAVE
	viewport.add_child(app)
	await _settle()
	var backdrop := ColorRect.new()
	backdrop.color = Color("0b1220")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	app.add_child(backdrop)
	var title: Label = app.label_text("沙尘精与远古风暴", 30, Color("d7b97d"))
	title.position = Vector2(0, 118)
	title.size = Vector2(720, 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.z_index = 10
	app.add_child(title)
	var cards := HBoxContainer.new()
	cards.name = "SandElementalCardAtlas"
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 24)
	cards.position = Vector2(48, 300)
	cards.size = Vector2(624, 480)
	cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cards.z_index = 10
	app.add_child(cards)
	for id in SAND_CARD_IDS:
		var definition: Dictionary = app.run.card_definition(id)
		var face: Control = app.make_card(id, Vector2(286, 402), false, definition)
		face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		cards.add_child(face)
	await _settle(0.2)
	var success := await _picture(viewport, "sand-elemental-cards-atlas")
	await _close(app, viewport)
	return success

func _capture_battle(app, viewport: SubViewport, mode_name: String) -> bool:
	app.run.new_run(86301)
	var lane_count := 5 if mode_name == "five-lane" else 4
	if not app.run.start_battle(false, lane_count):
		push_error("Could not start isolated elemental visual-review battle.")
		return false
	var battle: Dictionary = app.run.state.battle
	battle.board.fill(null)
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.board[0] = app.run.unit("calamitas", true)
	battle.board[0].unit_uid = 101
	battle.board[0].statuses = {"sulfur_burn":{"next_tick":battle.turn + 1}, "weak_hex":{"next_tick":battle.turn + 1}}
	battle.board[1] = app.run.unit("anahita", true)
	battle.board[1].unit_uid = 102
	battle.enemy[2] = app.run.unit("brimstone_elemental", false)
	battle.enemy[2].unit_uid = 203
	battle.enemy[2].statuses = {"sulfur_burn":{"next_tick":battle.turn + 1}}
	battle.owner_statuses = {
		"board":{"sulfur_burn":{"next_tick":battle.turn + 1}},
		"enemy":{"weak_hex":{"next_tick":battle.turn + 1}}
	}
	app.page = "game"
	app.mode = "play"
	app.message = ""
	app.render()
	await _settle()
	for side in ["board", "enemy"]:
		var slots: Array = app.ally_slots if side == "board" else app.enemy_slots
		for lane in range(slots.size()):
			var trait_label := slots[lane].find_child("TraitValue", true, false) as Label
			if trait_label != null:
				print("TRAIT REVIEW ", mode_name, " ", side, " lane ", lane, " visible=", trait_label.is_visible_in_tree(), " rect=", trait_label.get_global_rect(), " text=", trait_label.text)
	return await _picture(viewport, "battle-traits-status-" + mode_name)

func _capture_gallery(app, viewport: SubViewport, mode_name: String) -> bool:
	app.page = "gallery"
	app.gallery_query = ""
	app.gallery_filter = "elemental_spirits"
	app.render()
	await _settle()
	var found_filter := false
	for button in app.find_children("*", "Button", true, false):
		if button.text == "元素之灵卡牌包":
			found_filter = true
			break
	if not found_filter:
		push_error("Elemental pack filter is missing from the gallery.")
		return false
	return await _picture(viewport, "gallery-elemental-pack-" + mode_name)

func _apply_margins(app, top: int, bottom: int) -> void:
	var margin := app.body_scroll.get_parent() as MarginContainer
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_bottom", bottom)

func _settle(seconds: float = 0.2) -> void:
	await create_timer(seconds).timeout
	for _index in range(6):
		await process_frame

func _picture(viewport: SubViewport, name: String) -> bool:
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	RenderingServer.force_draw(true, 0.016)
	var image := viewport.get_texture().get_image()
	if image == null:
		push_error("Could not capture GPU image for " + name)
		return false
	var path := output_dir.path_join(name + ".png")
	var error := image.save_png(path)
	if error != OK:
		push_error("Could not write visual-review image: " + path)
		return false
	print("ELEMENTAL REVIEW: ", path)
	return true

func _close(app, viewport: SubViewport) -> void:
	if is_instance_valid(app):
		app.queue_free()
	if is_instance_valid(viewport):
		viewport.queue_free()
	await process_frame
	_cleanup_qa_files()

func _cleanup_qa_files() -> void:
	for path in [QA_SAVE, QA_SAVE + ".tmp", QA_SAVE + ".profile", QA_SAVE + ".profile.tmp"]:
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			if error != OK:
				push_error("Could not remove isolated visual-review file: " + path)

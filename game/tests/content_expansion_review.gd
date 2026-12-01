extends SceneTree
## Minimized, isolated GPU captures for forest scenery and the elemental pack.

const AppScene = preload("res://main.tscn")
const SceneryRules = preload("res://scripts/scenery_rules.gd")
const PackCoverArt = preload("res://scripts/pack_cover_art.gd")
const QA_SAVE := "user://content_expansion_review.json"
const ATLAS_IDS := [
	"elemental_heart", "scenery_tree", "scenery_stone",
	"earth_elemental", "cloud_elemental", "anahita", "brimstone_elemental", "oasis_elemental", "sand_elemental",
	"token_temp_earth_elemental", "token_temp_cloud_elemental", "token_temp_anahita",
	"token_temp_brimstone_elemental", "token_temp_oasis_elemental", "token_temp_sand_elemental"
]
var output_dir := ""

class CoverPreview:
	extends Control
	const Cover = preload("res://scripts/pack_cover_art.gd")
	var pack_id := "elemental_spirits"
	func _draw() -> void:
		Cover.draw_cover(self, pack_id, Rect2(Vector2.ZERO, size))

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
		push_error("Pass --output=<directory> for content expansion review captures.")
		quit(1)
		return
	if not output_dir.is_absolute_path():
		output_dir = ProjectSettings.globalize_path("res://").path_join(output_dir)
	if DirAccess.make_dir_recursive_absolute(output_dir) != OK:
		push_error("Could not create review directory: " + output_dir)
		quit(1)
		return
	if not await _capture_atlas() or not await _capture_cover():
		quit(1)
		return
	for lanes in [4, 5]:
		if not await _capture_forest(lanes):
			quit(1)
			return
	var modes := [
		{"name":"standard", "size":Vector2i(720, 1280), "scale":1.0, "safe_top":16, "safe_bottom":16},
		{"name":"long", "size":Vector2i(720, 1610), "scale":1.0, "safe_top":64, "safe_bottom":32},
		{"name":"large-text", "size":Vector2i(720, 1280), "scale":1.25, "safe_top":80, "safe_bottom":48}
	]
	for mode in modes:
		if not await _capture_package_gallery(mode):
			quit(1)
			return
	_cleanup_qa_files()
	print("CONTENT EXPANSION REVIEW READY: 15-card atlas, Heart cover, 4/5-lane forest openings, and three elemental-pack gallery layouts at ", output_dir)
	quit(0)

func _capture_atlas() -> bool:
	var viewport := _viewport(Vector2i(720, 1280))
	var app = AppScene.instantiate()
	app.save_path = QA_SAVE
	viewport.add_child(app)
	await _settle()
	var backdrop := ColorRect.new()
	backdrop.color = Color("0b1220")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	app.add_child(backdrop)
	var title: Label = app.label_text("元灵之心与森林场景", 30, Color("d7b97d"))
	title.position = Vector2(0, 60)
	title.size = Vector2(720, 52)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.z_index = 10
	app.add_child(title)
	var atlas := GridContainer.new()
	atlas.name = "ContentExpansionCardAtlas"
	atlas.columns = 4
	atlas.add_theme_constant_override("h_separation", 8)
	atlas.add_theme_constant_override("v_separation", 8)
	atlas.position = Vector2(32, 130)
	atlas.size = Vector2(656, 1040)
	atlas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	atlas.z_index = 10
	app.add_child(atlas)
	for id in ATLAS_IDS:
		atlas.add_child(app.make_card(id, Vector2(158, 222), false, app.run.card_definition(id)))
	await _settle(0.2)
	var ok := await _picture(viewport, "card-art-atlas")
	await _close(app, viewport)
	return ok

func _capture_cover() -> bool:
	var viewport := _viewport(Vector2i(720, 800))
	var app = AppScene.instantiate()
	app.save_path = QA_SAVE
	viewport.add_child(app)
	await _settle()
	var bg := ColorRect.new()
	bg.color = Color("0b1220")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	app.add_child(bg)
	var title: Label = app.label_text("元素之灵卡牌包", 32, Color("d7b97d"))
	title.position = Vector2(0, 72)
	title.size = Vector2(720, 54)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.z_index = 5
	app.add_child(title)
	var cover := CoverPreview.new()
	cover.name = "ElementalPackCover"
	cover.position = Vector2(180, 160)
	cover.size = Vector2(360, 520)
	cover.z_index = 10
	app.add_child(cover)
	await _settle(0.2)
	var ok := await _picture(viewport, "elemental-pack-cover")
	await _close(app, viewport)
	return ok

func _capture_forest(lanes: int) -> bool:
	var viewport := _viewport(Vector2i(720, 1280))
	var app = AppScene.instantiate()
	app.save_path = QA_SAVE
	viewport.add_child(app)
	await _settle()
	app.run.new_run(20261031 + lanes)
	if not app.run.start_battle(false, lanes):
		push_error("Could not start isolated forest review battle.")
		await _close(app, viewport)
		return false
	var battle: Dictionary = app.run.state.battle
	battle.enemy.fill(null)
	if battle.has("enemy_queue"):
		battle.enemy_queue.fill(null)
	# Choose a deterministic seed whose first 0..99 roll is within the 25% band.
	var selected_seed := 1
	for seed in range(1, 200):
		var probe := RandomNumberGenerator.new()
		probe.seed = seed
		if probe.randi_range(0, 99) < 25:
			selected_seed = seed
			break
	app.run.rng.seed = selected_seed
	var placed: Array = SceneryRules.populate(app.run, "grassland", false)
	if placed.is_empty():
		push_error("Deterministic forest review seed did not produce a scenery template.")
		await _close(app, viewport)
		return false
	app.page = "game"
	app.mode = "play"
	app.message = ""
	app.render()
	await _settle(0.2)
	var ok := await _picture(viewport, "forest-opening-%d-lanes" % lanes)
	await _close(app, viewport)
	return ok

func _capture_package_gallery(mode: Dictionary) -> bool:
	var viewport := _viewport(mode.size)
	var app = AppScene.instantiate()
	app.save_path = QA_SAVE
	viewport.add_child(app)
	await _settle()
	app.profile.data.settings.text_scale = float(mode.scale)
	app.build_theme()
	var margin := app.body_scroll.get_parent() as MarginContainer
	margin.add_theme_constant_override("margin_top", int(mode.safe_top))
	margin.add_theme_constant_override("margin_bottom", int(mode.safe_bottom))
	app.page = "gallery"
	app.gallery_query = ""
	app.gallery_filter = "卡牌包"
	app.gallery_package_id = ""
	app.render()
	await _settle(0.2)
	var package_button: Button
	for button in app.find_children("*", "Button", true, false):
		if button.text == "元素之灵卡牌包":
			package_button = button
			break
	if package_button == null:
		push_error("Gallery package directory is missing the elemental spirits entry.")
		await _close(app, viewport)
		return false
	if not await _picture(viewport, "gallery-package-directory-" + str(mode.name)):
		await _close(app, viewport)
		return false
	package_button.pressed.emit()
	await _settle(0.2)
	if str(app.gallery_package_id) != "elemental_spirits":
		push_error("Selecting the elemental package did not open its static contents.")
		await _close(app, viewport)
		return false
	var ok := await _picture(viewport, "gallery-elemental-package-" + str(mode.name))
	await _close(app, viewport)
	return ok

func _viewport(size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.gui_embed_subwindows = true
	root.add_child(viewport)
	return viewport

func _settle(seconds: float = 0.2) -> void:
	await create_timer(seconds).timeout
	for _i in range(6):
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
		push_error("Could not write review image: " + path)
		return false
	print("CONTENT REVIEW: ", path)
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
				push_error("Could not remove isolated review file: " + path)

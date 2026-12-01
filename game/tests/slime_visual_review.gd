extends SceneTree
## Minimized, isolated GPU screenshots for the slime battle/fusion/shop UI.

const AppScene = preload("res://main.tscn")
const BattleScreen = preload("res://scripts/screens/battle_screen.gd")
const FusionPopup = preload("res://scripts/screens/fusion_popup.gd")
const StarterScreen = preload("res://scripts/screens/starter_screen.gd")
const PackCoverArt = preload("res://scripts/pack_cover_art.gd")
const QA_SAVE := "user://slime_visual_review.json"
const SLIME_CARD_ATLAS_IDS := [
	"token_gel", "token_slimelet", "token_king_slime", "token_ebonian_paladin", "token_crimulan_paladin",
	"token_slime_god", "blue_slime", "token_blue_slime", "red_slime", "yellow_slime",
	"green_slime", "purple_slime", "ebonian_blight_slime", "crimulan_blight_slime", "gelpick",
	"purified_gel", "blighted_gel", "slime_puppet_staff", "overloaded_sludge", "gel_dart",
	"gelitic_blade", "statigel_armor", "electrolyte_gel_pack", "jelly_charged_battery", "life_jelly", "net"
]
var output_dir := ""
var capture_phase := "all"

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	root.size = Vector2i(64, 64)
	call_deferred("capture")

func _settle(seconds: float = 0.2) -> void:
	await create_timer(seconds).timeout
	for _i in range(6):
		await process_frame

func capture() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("output="):
			output_dir = argument.trim_prefix("output=")
		elif argument.begins_with("--output="):
			output_dir = argument.trim_prefix("--output=")
		elif argument.begins_with("phase="):
			capture_phase = argument.trim_prefix("phase=")
		elif argument.begins_with("--phase="):
			capture_phase = argument.trim_prefix("--phase=")
	if output_dir.is_empty():
		push_error("Pass --output=<directory> for visual review captures.")
		quit(1)
		return
	if not output_dir.is_absolute_path():
		output_dir = ProjectSettings.globalize_path("res://").path_join(output_dir)
	if DirAccess.make_dir_recursive_absolute(output_dir) != OK:
		push_error("Could not create visual review directory: " + output_dir)
		quit(1)
		return
	if capture_phase in ["all", "atlas"]:
		if not await _capture_cover_preview() or not await _capture_card_atlas():
			_cleanup_qa_files()
			quit(1)
			return
	if capture_phase == "atlas":
		_cleanup_qa_files()
		print("SLIME ATLAS REVIEW READY: cover preview and 26-card atlas in ", output_dir)
		quit(0)
		return
	var modes := [
		{"name": "base", "size": Vector2i(720, 1280), "scale": 1.0, "safe_top": 16, "safe_bottom": 16},
		{"name": "phone", "size": Vector2i(720, 1610), "scale": 1.0, "safe_top": 64, "safe_bottom": 32},
		{"name": "large", "size": Vector2i(720, 1280), "scale": 1.25, "safe_top": 80, "safe_bottom": 48}
	]
	if capture_phase == "starters":
		for mode in modes:
			if not await _capture_starter_mode(mode):
				_cleanup_qa_files()
				quit(1)
				return
		_cleanup_qa_files()
		print("STARTER REVIEW READY: selection and both pack details at three layouts in ", output_dir)
		quit(0)
		return
	for mode in modes:
		var viewport := SubViewport.new()
		viewport.name = "SlimeReviewViewport"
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
		app.set_meta("review_safe_top", int(mode.safe_top))
		app.set_meta("review_safe_bottom", int(mode.safe_bottom))
		var capture_ok: bool = await _capture_battle(app, viewport, str(mode.name))
		if not capture_ok:
			await _close_isolated(app, viewport)
			_cleanup_qa_files()
			quit(1)
			return
		capture_ok = await _capture_fusion_stack(app, viewport, str(mode.name), 4)
		if not capture_ok:
			await _close_isolated(app, viewport)
			_cleanup_qa_files()
			quit(1)
			return
		capture_ok = await _capture_slime_shop(app, viewport, str(mode.name))
		if not capture_ok:
			await _close_isolated(app, viewport)
			_cleanup_qa_files()
			quit(1)
			return
		capture_ok = await _capture_pack_tear(app, viewport, str(mode.name))
		if not capture_ok:
			await _close_isolated(app, viewport)
			_cleanup_qa_files()
			quit(1)
			return
		await _close_isolated(app, viewport)
	var five_viewport := SubViewport.new()
	five_viewport.name = "FusionStackFiveLaneViewport"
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
	five_app.set_meta("review_safe_top", 16)
	five_app.set_meta("review_safe_bottom", 16)
	if not await _capture_fusion_stack(five_app, five_viewport, "five-lane", 5):
		await _close_isolated(five_app, five_viewport)
		_cleanup_qa_files()
		quit(1)
		return
	await _close_isolated(five_app, five_viewport)
	_cleanup_qa_files()
	print("SLIME VISUAL REVIEW READY: battle, four/five-lane stacks, shops and pack tears in ", output_dir)
	quit(0)

func _new_battle(app, seed_value: int) -> bool:
	app.run.new_run(seed_value)
	if not app.run.start_battle():
		push_error("Could not start an isolated visual review battle.")
		return false
	app.page = "game"
	app.mode = "play"
	app.message = ""
	return true

func _capture_starter_mode(mode: Dictionary) -> bool:
	var viewport := SubViewport.new()
	viewport.name = "StarterReviewViewport"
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
	app.run.new_run(7310, "classic")
	app.page = "starter"
	app.render()
	_apply_safe_margins(app, int(mode.safe_top), int(mode.safe_bottom))
	await _settle(0.08)
	var mode_name := str(mode.name)
	var success: bool = await _picture(viewport, "starter-selection-" + mode_name)
	if not success:
		await _close_isolated(app, viewport)
		return false
	for starter_id in ["classic", "slime"]:
		StarterScreen._show_detail(app, starter_id)
		await _settle(0.08)
		success = await _picture(viewport, "starter-" + starter_id + "-detail-" + mode_name)
		var popup := app.get_node_or_null("StarterPackDetailPopup")
		if is_instance_valid(popup):
			popup.queue_free()
		await process_frame
		if not success:
			await _close_isolated(app, viewport)
			return false
	await _close_isolated(app, viewport)
	return true

func _capture_battle(app, viewport: SubViewport, mode_name: String) -> bool:
	if not _new_battle(app, 7301):
		return false
	var battle: Dictionary = app.run.state.battle
	battle.hand = ["gel_dart", "token_gel", "statigel_armor", "token_slimelet", "life_jelly"]
	battle.hand_inherited = [false, false, false, false, false]
	battle.board[0] = app.run.unit("slime")
	battle.enemy[0] = app.run.unit("zombie", false)
	battle.energy = int(battle.get("energy_cap", 2))
	app.use_gel = false
	app.render()
	await _settle()
	_apply_review_margins(app)
	_refit_battle_for_review(app)
	await _settle(0.05)
	_refit_battle_for_review(app)
	await _settle(0.05)
	_force_review_bounds(app)
	await process_frame
	if app.find_child("UseGelToggle", true, false) == null:
		push_error("Battle capture must show the optional gel toggle.")
		return false
	return await _picture(viewport, "battle-" + mode_name)

func _capture_fusion_stack(app, viewport: SubViewport, mode_name: String, lane_count: int) -> bool:
	app.run.new_run(7311 + lane_count)
	if not app.run.start_battle(false, lane_count):
		push_error("Could not start the isolated fusion-stack review battle.")
		return false
	var battle: Dictionary = app.run.state.battle
	battle.board.fill(null)
	battle.enemy.fill(null)
	battle.board[0] = app.run.unit("blue_slime")
	battle.hand = ["red_slime"]
	battle.hand_inherited = [false]
	battle.energy = 2
	var staged: Dictionary = app.run.fusion_drop_hand(0, 0)
	if not bool(staged.get("success", false)) or str(staged.get("kind", "")) != "stacked":
		push_error("Could not stage one ingredient for the fusion-stack review.")
		return false
	battle.hand = ["token_gel", "token_slimelet"]
	battle.hand_inherited = [false, false]
	app.page = "game"
	app.mode = "play"
	app.message = ""
	app.render()
	await _settle()
	_apply_review_margins(app)
	_refit_battle_for_review(app)
	await _settle(0.05)
	_refit_battle_for_review(app)
	await _settle(0.05)
	_force_review_bounds(app)
	await process_frame
	var strip := app.ally_slots[0].find_child("FusionStackStrip", true, false) as Control
	if strip == null or strip.get_child_count() != 1:
		push_error("Fusion stack card was not visible in lane " + mode_name)
		return false
	var portrait_shell := app.ally_slots[0].find_child("PortraitShell", true, false) as Control
	var attack_value := app.ally_slots[0].find_child("AttackValue", true, false) as Control
	var health_value := app.ally_slots[0].find_child("HealthValue", true, false) as Control
	var staged_card := strip.get_child(0) as Control
	var staged_rect := staged_card.get_global_rect()
	if portrait_shell == null or attack_value == null or health_value == null:
		push_error("Fusion stack review could not find the portrait or stat bounds in " + mode_name)
		return false
	var portrait_rect := portrait_shell.get_global_rect()
	if staged_rect.position.y < portrait_rect.position.y - 1.0 or staged_rect.end.y > portrait_rect.end.y + 1.0:
		print("FUSION CARD BOUNDS ", mode_name, " card=", staged_rect, " portrait=", portrait_rect)
		push_error("Fusion stack card escaped its portrait area in " + mode_name)
		return false
	if staged_rect.intersects(attack_value.get_global_rect()) or staged_rect.intersects(health_value.get_global_rect()):
		push_error("Fusion stack card overlaps attack or health in " + mode_name)
		return false
	var hand_card := app.find_child("HandCards", true, false).get_child(0) as Control
	var body_bottom: float = app.body_scroll.get_global_rect().end.y
	var safe_bottom: float = float(viewport.size.y - int(app.get_meta("review_safe_bottom", 16)))
	if body_bottom > safe_bottom + 1.0 or hand_card.get_global_rect().end.y > body_bottom + 1.0:
		print("STACK CLIPPED ", mode_name, " body=", app.body_scroll.get_global_rect(), " safe_bottom=", safe_bottom, " card=", hand_card.get_global_rect(), " slots=", app.ally_slots[0].custom_minimum_size, " rootmin=", app.root_box.get_combined_minimum_size())
		push_error("Fusion stack layout clips the hand row under safe-bottom layout " + mode_name)
		return false
	if mode_name == "large":
		var scene := app.find_child("BattleScene", true, false) as Control
		var hand_scroll := app.find_child("HandScroll", true, false) as Control
		print("STACK LARGE body=", app.body_scroll.get_global_rect(), " hand=", hand_scroll.get_global_rect(), " card=", hand_card.get_global_rect(), " slot=", app.ally_slots[0].get_global_rect())
	return await _picture(viewport, "fusion-stack-" + mode_name)

func _refit_battle_for_review(app) -> void:
	var scene := app.find_child("BattleScene", true, false) as Control
	var enemy_row := app.find_child("EnemyFieldRow", true, false) as Control
	var ally_row := app.find_child("AllyFieldRow", true, false) as Control
	var slots: Array = []
	slots.append_array(app.enemy_slots)
	slots.append_array(app.ally_slots)
	BattleScreen._fit_field_height(app, scene, enemy_row, ally_row, slots, 230.0)
	scene.update_minimum_size()
	app.root_box.update_minimum_size()
	app.body_scroll.update_minimum_size()
	var margin := app.body_scroll.get_parent() as Container
	margin.update_minimum_size()
	margin.queue_sort()
	app.body_scroll.queue_sort()
	app.root_box.queue_sort()
	scene.queue_sort()
	enemy_row.queue_sort()
	ally_row.queue_sort()

func _force_review_bounds(app) -> void:
	var top := int(app.get_meta("review_safe_top", 16))
	var bottom := int(app.get_meta("review_safe_bottom", 16))
	app.body_scroll.position = Vector2(16.0, float(top))
	app.body_scroll.size = Vector2(maxf(0.0, app.size.x - 32.0), maxf(0.0, app.size.y - float(top + bottom)))
	app.body_scroll.custom_minimum_size = Vector2.ZERO
	app.root_box.size = app.body_scroll.size

func _capture_fusion(app, viewport: SubViewport, mode_name: String, show_last: bool) -> bool:
	if not _new_battle(app, 7302):
		return false
	var battle: Dictionary = app.run.state.battle
	if show_last:
		battle.hand = ["token_ebonian_paladin", "token_crimulan_paladin", "token_king_slime"]
	else:
		battle.hand = ["token_gel", "token_gel"]
	battle.hand_inherited = []
	for _i in range(battle.hand.size()):
		battle.hand_inherited.append(false)
	app.render()
	await _settle()
	_apply_review_margins(app)
	await _settle(0.05)
	FusionPopup.show_popup(app)
	await _settle(0.12)
	if show_last:
		for _i in range(6):
			var next := app.find_child("NextRecipe", true, false) as Button
			if next == null or next.disabled:
				push_error("Fusion pager did not reach its final recipe.")
				return false
			next.pressed.emit()
			await _settle(0.05)
	var counter := app.find_child("RecipeCounter", true, false) as Label
	var expected_page := "融合配方 · 7 / 7" if show_last else "融合配方 · 1 / 7"
	if counter == null or counter.text != expected_page:
		push_error("Fusion visual review is on the wrong recipe page.")
		return false
	return await _picture(viewport, "fusion-" + ("last" if show_last else "first") + "-" + mode_name)

func _capture_slime_shop(app, viewport: SubViewport, mode_name: String) -> bool:
	app.run.new_run(7303)
	app.run.state.stage = 1
	app.run.state.erase("route_graph_snapshot")
	app.run.ensure_campaign_data()
	app.run.state.homes = 2
	app.run.state.ore = 100
	if not app.run.open_shop():
		push_error("Could not open the isolated shop for the slime series pack.")
		return false
	app.page = "shop"
	app.render()
	await _settle()
	_apply_review_margins(app)
	await _settle(0.05)
	for _i in range(6):
		var title := app.find_child("ShopPackName", true, false) as Label
		if title != null and title.text == "史莱姆卡牌包":
			return await _picture(viewport, "slime-series-shop-" + mode_name)
		var next := app.find_child("ShopNextPack", true, false) as Button
		if next == null or next.disabled:
			break
		next.pressed.emit()
		await _settle(0.08)
	push_error("Slime series pack was not present in the Corruption Border shop.")
	return false

func _capture_pack_tear(app, viewport: SubViewport, mode_name: String) -> bool:
	app.pack_revealed_id = ""
	if not app.run.buy_card_pack("slime_series"):
		push_error("Could not open the selected slime series pack for its tear-cover capture.")
		return false
	app.page = "pack"
	app.render()
	await _settle()
	_apply_review_margins(app)
	await _settle(0.05)
	var tear := app.find_child("PackTear", true, false) as Control
	if tear == null or str(tear.get("pack_id")) != "slime_series" or str(tear.get("title_text")) != "史莱姆卡牌包":
		push_error("The slime series pack tear view does not show the expected cover ID and title.")
		return false
	return await _picture(viewport, "pack-tear-" + mode_name)

func _capture_cover_preview() -> bool:
	var viewport := SubViewport.new()
	viewport.name = "SlimeCoverPreviewViewport"
	viewport.size = Vector2i(720, 1280)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var preview := Control.new()
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(preview)
	var background := ColorRect.new()
	background.color = Color("101827")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview.add_child(background)
	var cover := Control.new()
	cover.name = "SlimeSeriesPackCoverPreview"
	cover.position = Vector2(190, 200)
	cover.size = Vector2(340, 500)
	cover.draw.connect(func(): PackCoverArt.draw_cover(cover, "slime_series", Rect2(Vector2.ZERO, cover.size)))
	preview.add_child(cover)
	var title := Label.new()
	title.text = "史莱姆卡牌包"
	title.position = Vector2(80, 740)
	title.size = Vector2(560, 60)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color("eee4cf"))
	preview.add_child(title)
	var theme_label := Label.new()
	theme_label.text = "凝胶与融合"
	theme_label.position = Vector2(80, 806)
	theme_label.size = Vector2(560, 40)
	theme_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	theme_label.add_theme_font_size_override("font_size", 22)
	theme_label.add_theme_color_override("font_color", Color("a8c3d1"))
	preview.add_child(theme_label)
	await _settle(0.25)
	var success := await _picture(viewport, "slime-series-cover-preview")
	viewport.queue_free()
	await process_frame
	return success

func _capture_card_atlas() -> bool:
	var viewport := SubViewport.new()
	viewport.name = "SlimeCardAtlasViewport"
	viewport.size = Vector2i(1000, 1692)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.gui_embed_subwindows = true
	root.add_child(viewport)
	var app = AppScene.instantiate()
	app.save_path = QA_SAVE
	viewport.add_child(app)
	await _settle()
	app.run.new_run(7300)
	app.profile.data.settings.text_scale = 1.0
	app.build_theme()
	var atlas := GridContainer.new()
	atlas.name = "SlimeCardAtlas"
	atlas.columns = 5
	atlas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	atlas.custom_minimum_size = Vector2(1000, 1692)
	atlas.add_theme_constant_override("h_separation", 0)
	atlas.add_theme_constant_override("v_separation", 0)
	atlas.z_index = 500
	app.add_child(atlas)
	for id in SLIME_CARD_ATLAS_IDS:
		var definition: Dictionary = app.run.card_definition(id)
		var card: Control = app.make_card(id, Vector2(200, 282), false, definition)
		atlas.add_child(card)
	await _settle(0.25)
	print("SLIME CARD ATLAS ORDER: ", ", ".join(SLIME_CARD_ATLAS_IDS))
	var success := await _picture(viewport, "slime-series-cards-atlas")
	app.queue_free()
	viewport.queue_free()
	await process_frame
	_cleanup_qa_files()
	return success

func _apply_safe_margins(app, top: int, bottom: int) -> void:
	var margin := app.body_scroll.get_parent() as MarginContainer
	margin.add_theme_constant_override("margin_top", top)
	margin.add_theme_constant_override("margin_bottom", bottom)

func _apply_review_margins(app) -> void:
	_apply_safe_margins(app, int(app.get_meta("review_safe_top", 16)), int(app.get_meta("review_safe_bottom", 16)))

func _picture(viewport: SubViewport, name: String) -> bool:
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	RenderingServer.force_draw(true, 0.016)
	var image := viewport.get_texture().get_image()
	if image == null:
		push_error("Could not capture GPU image for " + name)
		return false
	var path := output_dir.path_join("slime-" + name + ".png")
	var error := image.save_png(path)
	if error != OK:
		push_error("Could not write GPU image: " + path)
		return false
	print("REVIEW: ", path)
	return true

func _close_isolated(app, viewport: SubViewport) -> void:
	app.queue_free()
	viewport.queue_free()
	await process_frame
	_cleanup_qa_files()

func _cleanup_qa_files() -> void:
	for path in [QA_SAVE, QA_SAVE + ".tmp", QA_SAVE + ".profile", QA_SAVE + ".profile.tmp"]:
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			if error != OK:
				push_error("Could not remove isolated visual-review file: " + path)

extends SceneTree
## Isolated, minimized captures of the Tarot gallery and the real pack-opening page.

const AppScene = preload("res://main.tscn")
const TarotArt = preload("res://scripts/tarot_art_catalog.gd")
const SAVE := "user://tarot-gallery-review-isolated.json"

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("capture")

func settle() -> void:
	for _frame in range(8): await process_frame

func capture() -> void:
	var output := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("output="): output = argument.trim_prefix("output=")
	if output.is_empty():
		push_error("Pass output=<directory> for the Tarot gallery captures.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var cases := [
		{"name":"standard", "size":Vector2i(720, 1280), "scale":1.0},
		{"name":"long-large-text", "size":Vector2i(720, 1610), "scale":1.25}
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
		app.run.new_run(94812)
		app.profile.data.settings.text_scale = float(mode.scale)
		app.profile.data.settings.reduced_motion = true
		app.build_theme()
		app.page = "gallery"
		app.gallery_filter = "卡牌包"
		app.gallery_package_id = ""
		app.render()
		await settle()
		app.body_scroll.scroll_vertical = int(app.body_scroll.get_v_scroll_bar().max_value)
		await settle()
		if not (await _save(viewport, output, str(mode.name) + "-pack-directory")):
			quit(1)
			return
		app.gallery_package_id = TarotArt.TAROT_PACKAGE_ID
		app.tarot_gallery_tab = "cards"
		app.tarot_selected_id = "tarot_fool"
		app.tarot_gallery_flipped = false
		app.render()
		await settle()
		app.body_scroll.scroll_vertical = 0
		await settle()
		if not (await _save(viewport, output, str(mode.name) + "-tarot-cards")):
			quit(1)
			return
		app.tarot_gallery_tab = "backs"
		app.render()
		await settle()
		if not (await _save(viewport, output, str(mode.name) + "-card-backs")):
			quit(1)
			return
		if mode.name == "standard":
			app.run.state.homes = 2
			app.run.state.ore = 60
			app.run.state.route_destination = "map"
			if not app.run.open_shop() or app.run.state.shop_pack_offers.is_empty():
				push_error("Could not prepare an isolated paid pack for the sealed-card review.")
				quit(1)
				return
			var pack_id := str(app.run.state.shop_pack_offers[0])
			if not app.run.buy_card_pack(pack_id):
				push_error("Could not buy an isolated pack for the sealed-card review.")
				quit(1)
				return
			app.page = "pack"
			app.render()
			await settle()
			var tear := app.find_child("PackTear", true, false) as Control
			if tear == null:
				push_error("The actual pack opening screen did not create its tear view.")
				quit(1)
				return
			if not (await _save(viewport, output, "standard-pack-sealed")):
				quit(1)
				return
			tear.set("progress", 1.0)
			await settle()
			if not (await _save(viewport, output, "standard-pack-torn-card-back")):
				quit(1)
				return
			# Visual-only cover fixture: the paid pending pack and its candidates
			# remain untouched while checking the series wrapper underneath.
			tear.set("pack_id", "slime_series")
			tear.set("title_text", "史莱姆卡牌包")
			tear.set("progress", 0.0)
			tear.queue_redraw()
			await settle()
			if not (await _save(viewport, output, "standard-series-pack-sealed")):
				quit(1)
				return
			tear.set("progress", 1.0)
			await settle()
			if not (await _save(viewport, output, "standard-series-pack-torn-card-back")):
				quit(1)
				return
		viewport.queue_free()
		await settle()
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		var path := SAVE + str(suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(0)

func _save(viewport: SubViewport, output: String, name: String) -> bool:
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	var texture := viewport.get_texture()
	if texture == null:
		push_error("The renderer did not produce a Tarot review texture: " + name)
		return false
	var image := texture.get_image()
	var error := image.save_png(output.path_join(name + ".png"))
	if error != OK:
		push_error("Could not save Tarot review capture: " + name)
		return false
	print("TAROT GALLERY REVIEW: ", name)
	return true

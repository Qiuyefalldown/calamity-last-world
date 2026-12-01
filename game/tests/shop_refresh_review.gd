extends SceneTree
## Isolated GPU capture of the refreshed shop and its paid deck-removal page.

func _initialize() -> void:
	root.mode = Window.MODE_MINIMIZED
	root.unfocusable = true
	call_deferred("capture")

func settle(seconds: float = 0.25) -> void:
	await create_timer(seconds).timeout
	for _frame in range(8): await process_frame

func capture() -> void:
	var output := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("output="): output = argument.trim_prefix("output=")
	if output.is_empty():
		push_error("Pass output=<directory> for shop review captures.")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(output)
	var extra_pack := {"id":"review_shop_pack_one", "name":"视觉校对补给一", "region":"荒漠", "theme":"扩展主题一",
		"allowed_rarities":["common"], "card_ids":["slime", "zombie", "turtle"], "draw_count":3, "choose_count":1, "ore_price":2}
	var second_pack: Dictionary = extra_pack.duplicate(true)
	second_pack.id = "review_shop_pack_two"
	second_pack.name = "视觉校对补给二"
	second_pack.theme = "扩展主题二"
	for pair in [["phone", Vector2i(720, 1280), 1.0], ["long-large", Vector2i(720, 1610), 1.25]]:
		var mode: String = pair[0]
		var viewport := SubViewport.new()
		viewport.size = pair[1]
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(viewport)
		var app = load("res://main.tscn").instantiate()
		app.save_path = "user://shop_refresh_review.json"
		viewport.add_child(app)
		await settle()
		app.CardPacks.register_pack(extra_pack)
		app.CardPacks.register_pack(second_pack)
		app.run.new_run(840)
		app.run.state.homes = 2
		app.run.state.ore = 100
		app.run.open_shop()
		app.profile.data.settings.text_scale = float(pair[2])
		app.build_theme()
		app.page = "shop"
		app.render()
		await settle()
		await _save_viewport(viewport, output, "shop-shelf-" + mode)
		app.run.refresh_shop()
		app.render()
		await settle()
		await _save_viewport(viewport, output, "shop-refreshed-" + mode)
		app.shop_removing_cards = true
		app.shop_remove_page = 0
		app.render()
		await settle()
		await _save_viewport(viewport, output, "shop-remove-cards-" + mode)
		viewport.queue_free()
		await process_frame
	print("SHOP REVIEW CAPTURES: 6 screenshots")
	quit()

func _save_viewport(viewport: SubViewport, output: String, name: String) -> void:
	RenderingServer.force_draw(true, 0.016)
	await process_frame
	RenderingServer.force_draw(true, 0.016)
	var picture: Image = viewport.get_texture().get_image()
	if picture == null:
		push_error("No GPU texture for " + name)
		return
	var path := output.path_join(name + ".png")
	picture.save_png(path)
	print("REVIEW: " + path)

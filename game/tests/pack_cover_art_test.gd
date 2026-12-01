extends SceneTree

const AppScene = preload("res://main.tscn")
const PackCoverArt = preload("res://scripts/pack_cover_art.gd")
const CardArt = preload("res://scripts/card_art.gd")
const QA_SAVE := "user://pack_cover_art_test.json"
var app: Control
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_cleanup()
	app = AppScene.instantiate()
	app.save_path = QA_SAVE
	root.add_child(app)
	await _settle()
	app.run.new_run(20261029)
	app.run.state.stage = 1
	app.run.state.erase("route_graph_snapshot")
	app.run.ensure_campaign_data()
	app.run.state.homes = 2
	app.run.state.ore = 100
	check(app.run.open_shop(), "Can open the Corruption Border shop with the isolated run.")
	app.page = "shop"
	app.render()
	await _settle()
	var pack_title := app.find_child("ShopPackName", true, false) as Label
	var shop_cover := app.find_child("ShopPackCover", true, false) as Control
	var next := app.find_child("ShopNextPack", true, false) as Button
	check(pack_title != null and shop_cover != null and next != null, "The paged shop exposes its pack title, cover, and next-page button.")
	if pack_title == null or shop_cover == null or next == null:
		_finish()
		return
	var found_slime_pack := false
	for _i in range(6):
		if str(shop_cover.get_meta("pack_id", "")) == "slime_series":
			found_slime_pack = true
			break
		next.pressed.emit()
		await _settle()
		pack_title = app.find_child("ShopPackName", true, false) as Label
		shop_cover = app.find_child("ShopPackCover", true, false) as Control
		next = app.find_child("ShopNextPack", true, false) as Button
		if next == null: break
	check(found_slime_pack, "Using the real shop pager reaches the slime series pack.")
	check(shop_cover.get_meta("pack_id", "") == "slime_series", "The shop cover metadata follows the selected pack.")
	check(pack_title.text == "史莱姆卡牌包", "The slime pack uses its official display name.")
	var rng_before: int = app.run.rng.state
	var composition: Array = PackCoverArt.composition(str(shop_cover.get_meta("pack_id", "")))
	check(composition.size() == 18, "The slime pack art has eighteen fixed sprite placements.")
	check(composition == PackCoverArt.composition("slime_series"), "The composition is deterministic across shop and tear views.")
	check(app.run.rng.state == rng_before, "Reading cover composition does not consume run RNG.")
	var required := ["red_slime", "yellow_slime", "blue_slime", "green_slime", "purple_slime", "ebonian_blight_slime", "crimulan_blight_slime"]
	for id in required:
		check(composition.has(id), "Cover composition includes " + id + ".")
		check(CardArt.texture(id) != null, "The original Wiki sprite exists for " + id + ".")
	check(app.run.buy_card_pack("slime_series"), "The selected slime series pack can be opened.")
	app.page = "pack"
	app.render()
	await _settle()
	var tear := app.find_child("PackTear", true, false) as Control
	check(tear != null, "Opening the selected pack renders the tear cover.")
	if tear != null:
		check(str(tear.get("pack_id")) == "slime_series", "The tear view receives the selected pack ID.")
		check(str(tear.get("title_text")) == "史莱姆卡牌包", "The tear cover uses the official pack name.")
		check(PackCoverArt.composition(str(tear.get("pack_id"))) == composition, "The tear cover uses the same deterministic sprite composition.")
	_finish()

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func _settle() -> void:
	for _i in range(4): await process_frame

func _finish() -> void:
	print("PACK COVER ART TESTS: %d checks, %d failures" % [checks, failures])
	if is_instance_valid(app): app.queue_free()
	await process_frame
	_cleanup()
	quit(1 if failures else 0)

func _cleanup() -> void:
	for path in [QA_SAVE, QA_SAVE + ".tmp", QA_SAVE + ".profile", QA_SAVE + ".profile.tmp"]:
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			if error != OK: push_error("Could not remove isolated cover test file: " + path)

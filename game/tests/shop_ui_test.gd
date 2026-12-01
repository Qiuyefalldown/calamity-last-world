extends SceneTree

const SAVE := "user://shop_ui_fixture.json"
const Packs = preload("res://scripts/card_packs.gd")
const Art = preload("res://scripts/card_art.gd")

var checks := 0
var failures := 0
var app

func _initialize() -> void:
	call_deferred("exercise")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func settle() -> void:
	for _frame in range(6): await process_frame

func click(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = point
		root.push_input(event, true)
		await process_frame
	await settle()

func click_control(control: Control) -> void:
	await click(control.get_global_rect().get_center())

func prepare() -> void:
	app.run.new_run(840)
	app.run.state.homes = 2
	app.run.state.ore = 100
	app.run.open_shop()
	app.page = "shop"
	app.shop_tab = "cards" # Retained for old callers; the shelf always shows both item types.
	app.render()
	await settle()

func check_fits(label: String) -> void:
	check(app.root_box.size.y <= app.body_scroll.size.y + 1, label + " fits the available screen height")
	check(app.root_box.size.x <= app.body_scroll.size.x + 1, label + " fits the available screen width")
	check(app.body_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, label + " remains a fixed-screen shop")
	var shelf: Control = app.find_child("ShopShelfView", true, false)
	check(shelf != null, label + " displays the merchant shelf")
	if shelf != null:
		for name in ["ShopPriceCard0", "ShopPriceCard1", "ShopPriceCard2", "ShopPricePack"]:
			var item: Control = shelf.get_node_or_null(name)
			if item != null:
				var rect := item.get_global_rect()
				check(rect.position.x >= 0 and rect.position.y >= 0 and rect.end.x <= root.size.x + 1 and rect.end.y <= root.size.y + 1,
					label + " keeps " + name + " inside the viewport")
	for name in ["ShopRefreshStock", "ShopRemoveCards"]:
		var button: Control = app.find_child(name, true, false)
		check(button != null, label + " displays " + name)
		if button != null:
			var rect := button.get_global_rect()
			check(rect.position.x >= 0 and rect.position.y >= 0 and rect.end.x <= root.size.x + 1 and rect.end.y <= root.size.y + 1,
				label + " keeps " + name + " inside the viewport")
	if shelf != null:
		var leave: Control = shelf.get_node_or_null("ShopActions/ShopLeaveOrContinue")
		check(leave != null, label + " displays the shop leave control")
		if leave != null:
			var rect := leave.get_global_rect()
			check(rect.position.x >= 0 and rect.position.y >= 0 and rect.end.x <= root.size.x + 1 and rect.end.y <= root.size.y + 1,
				label + " keeps the leave control inside the viewport")

func apply_safe_margins() -> void:
	var margin: MarginContainer = app.body_scroll.get_parent()
	margin.add_theme_constant_override("margin_top", 80)
	margin.add_theme_constant_override("margin_bottom", 48)
	await settle()

func exercise() -> void:
	root.content_scale_size = Vector2i(720, 1280)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.size = Vector2i(720, 1280)
	app = load("res://main.tscn").instantiate()
	app.save_path = SAVE
	root.add_child(app)
	await settle()
	var extra := {"id":"mod_shelf_one","name":"Mod补给一","region":"荒漠","theme":"扩展主题一",
		"allowed_rarities":["common"],"card_ids":["blue_slime","zombie","turtle"],"draw_count":3,"choose_count":1,"ore_price":2}
	var extra_two: Dictionary = extra.duplicate(true)
	extra_two.id = "mod_shelf_two"
	extra_two.name = "Mod补给二"
	extra_two.theme = "扩展主题二"
	check(Packs.register_pack(extra) and Packs.register_pack(extra_two), "Extra regional packs can be displayed from the Mod catalog")
	await prepare()
	await apply_safe_margins()
	check(Art.texture("merchant") != null, "The original merchant sprite is used when present")
	check_fits("720×1280 at 1×")
	check(app.run.state.shop_pack_offers.size() == 3, "The open shop snapshots all three package offers")
	var shelf: Control = app.find_child("ShopShelfView", true, false)
	var sprite: Texture2D = shelf.merchant_texture
	shelf.merchant_texture = null
	shelf.queue_redraw()
	await settle()
	check(shelf.is_visible_in_tree(), "The shop remains visible when the merchant texture is unavailable")
	shelf.merchant_texture = sprite
	shelf.queue_redraw()
	check(shelf.get_node("ShopPackName").text == "荒漠补给包", "The current region's card pack shares the shelf with three single-card offers")
	check(shelf.get_node("ShopPackPager/ShopPackPage").text == "1 / 3", "Multiple regional packs receive a fixed shelf pager")
	await click_control(shelf.get_node("ShopPackPager/ShopNextPack"))
	check(app.find_child("ShopPackName", true, false).text == "Mod补给一", "Viewport input pages the saved package offers")
	app.render()
	await settle()
	var before_refresh_cards: Array = app.run.state.shop_offers.duplicate(true)
	var before_refresh_packs: Array = app.run.state.shop_pack_offers.duplicate(true)
	var before_refresh_ore: int = app.run.state.ore
	await click_control(app.find_child("ShopRefreshStock", true, false))
	check(app.run.state.ore == before_refresh_ore - 3 and app.run.state.shop_refresh_used,
		"Viewport input refreshes all shop goods for exactly three ore")
	check(app.run.state.shop_offers.size() == 3 and app.run.state.shop_pack_offers.size() == 2
		and app.run.state.shop_offers != before_refresh_cards and app.run.state.shop_pack_offers != before_refresh_packs,
		"The refresh replaces all single-card and package offers")
	check(app.find_child("ShopRefreshStock", true, false).disabled,
		"The shop refresh action becomes unavailable after its single use")
	await settle()
	shelf = app.find_child("ShopShelfView", true, false)
	check_fits("720×1280 after refresh")
	var card_price: Button = shelf.get_node("ShopPriceCard0")
	check(card_price.get_theme_stylebox("normal").bg_color == Color("e6d3a8"), "Single-card prices use hanging paper tags")
	var details: Button = shelf.get_node("ShopCardDetails0")
	await click_control(details)
	check(app.find_child("CardDetails", true, false) != null, "Tapping a card opens the existing detail popup")
	var close: Button = app.find_child("CardDetailReturn", true, false)
	await click_control(close)
	app.render()
	await settle()
	shelf = app.find_child("ShopShelfView", true, false)
	var previous_ore: int = app.run.state.ore
	var previous_deck: int = app.run.state.deck.size()
	var card_id: String = app.run.state.shop_offers[0]
	await click_control(shelf.get_node("ShopPriceCard0"))
	check(app.run.state.ore == previous_ore - app.Catalog.card_value(card_id), "Viewport input on a single-card tag completes the normal Run purchase")
	check(app.run.state.deck.size() == previous_deck + 1, "The bought card enters the expedition deck")
	check(app.page == "shop", "Buying a card leaves the player on the shop screen")
	shelf = app.find_child("ShopShelfView", true, false)
	var ore_before_removal: int = app.run.state.ore
	var deck_before_removal: int = app.run.state.deck.size()
	await click_control(app.find_child("ShopRemoveCards", true, false))
	var remove_footer: Control = app.find_child("PagedCardFooter", true, false)
	check(remove_footer != null, "Paid deck cleanup uses the shared fixed pagination footer")
	if remove_footer != null:
		var footer_rect := remove_footer.get_global_rect()
		check(footer_rect.end.y <= root.size.y + 1, "The removal page footer stays inside the viewport")
	await click_control(app.find_child("ShopRemoveCard0", true, false))
	check(app.run.state.ore == ore_before_removal - 3 and app.run.state.deck.size() == deck_before_removal - 1,
		"Viewport input removes one selected card for exactly three ore")
	await click_control(app.find_child("ShopRemoveBack", true, false))
	await settle()
	shelf = app.find_child("ShopShelfView", true, false)
	previous_ore = app.run.state.ore
	await click_control(shelf.get_node("ShopPricePack"))
	check(app.page == "pack" and not app.run.pending_card_pack().is_empty(), "Buying the pack opens its existing tear-and-choose flow")
	check(app.run.state.ore < previous_ore and app.run.pending_card_pack().draw_version == 4 and app.run.pending_card_pack().source_rarities.size() == app.run.pending_card_pack().source_pool.size(), "The pack purchase charges once and stores its saved draw and source pool")
	app.page = "shop"
	app.render()
	await settle()
	shelf = app.find_child("ShopShelfView", true, false)
	check(shelf.get_node("ShopActions/ShopLeaveOrContinue").text == "继续拆包与选牌", "A pending pack changes the exit control into a continue action")
	check(shelf.get_node("ShopPriceCard0").disabled and shelf.get_node("ShopPricePack").disabled, "A pending pack locks all ordinary purchases")
	await click_control(shelf.get_node("ShopActions/ShopLeaveOrContinue"))
	check(app.page == "pack", "The pending-pack continue action returns to the saved opening")
	app.run.skip_pack()
	app.page = "shop"
	app.render()
	await settle()
	await click_control(app.find_child("ShopPricePack", true, false))
	check(not app.run.pending_card_pack().is_empty() and app.page == "pack", "The refreshed package offer buys and opens normally")

	for dimensions in [Vector2i(720, 1610), Vector2i(1440, 3200)]:
		root.size = dimensions
		await settle()
		for scale_factor in [1.0, 1.25]:
			app.profile.data.settings.text_scale = scale_factor
			app.build_theme()
			app.page = "shop"
			app.render()
			await apply_safe_margins()
			check_fits("%s at %s×" % [dimensions, scale_factor])

	app.queue_free()
	await settle()
	for suffix in ["", ".tmp", ".profile", ".profile.tmp"]:
		if FileAccess.file_exists(SAVE + suffix): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE + suffix))
	print("SHOP UI TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

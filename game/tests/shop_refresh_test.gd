extends SceneTree

const Catalog = preload("res://scripts/catalog.gd")
const Economy = preload("res://scripts/expedition_economy.gd")
const Expedition = preload("res://scripts/expedition.gd")
const Run = preload("res://scripts/run.gd")
const ShopRefresh = preload("res://scripts/shop_refresh.gd")

const SAVE_PATH := "user://shop_refresh_migration.json"

var checks := 0
var failures := 0

func _initialize() -> void:
	check_deterministic_stock()
	check_refresh_transaction()
	check_legacy_shop_migration()
	_remove_files()
	print("SHOP REFRESH TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(description)

func check_deterministic_stock() -> void:
	var card_pool := Economy.current_shop_pool()
	var pack_pool := ShopRefresh.package_pool()
	var base_cards: Array = Economy.offers_for("refresh-fixture", 0, 3, card_pool)
	var base_packages: Array = ShopRefresh.packages_for_region(0, pack_pool)
	var refreshed_cards := ShopRefresh.refresh_cards("refresh-fixture", 0, card_pool, base_cards)
	var refreshed_packages := ShopRefresh.refresh_packages("refresh-fixture", 0, pack_pool, base_packages)
	check(base_cards.size() == 3 and refreshed_cards.size() == 3 and refreshed_packages.size() == 2,
		"A refresh generates three cards and two package offers")
	check(not card_pool.has("slime") and not card_pool.has("brimstone_elemental")
		and not base_cards.has("slime") and not base_cards.has("brimstone_elemental")
		and not refreshed_cards.has("slime") and not refreshed_cards.has("brimstone_elemental"),
		"Current shelves and refreshes exclude the retired alias and Boss cards")
	check(refreshed_cards == ShopRefresh.refresh_cards("refresh-fixture", 0, card_pool, base_cards)
		and refreshed_packages == ShopRefresh.refresh_packages("refresh-fixture", 0, pack_pool, base_packages),
		"Refresh stock is deterministic for a saved seed, stage, and one-time index")
	for id in refreshed_cards: check(not base_cards.has(id), "Refreshed cards replace every previous single-card offer")
	for id in refreshed_packages: check(not base_packages.has(id), "Refreshed packs replace every previous package offer")

func check_refresh_transaction() -> void:
	var run := Run.new()
	check(run.new_run(8123), "A new expedition can open a shop")
	run.state.homes = 2
	run.state.ore = 40
	check(run.open_shop(), "The shop opens with saved regional package stock")
	var base_cards: Array = run.state.shop_offers.duplicate(true)
	var base_packages: Array = run.state.shop_pack_offers.duplicate(true)
	check(not base_packages.is_empty() and run.state.shop_pack_pool.size() >= base_packages.size(),
		"An open shop saves its regional package offers and full refresh source pool")
	var ore_before: int = run.state.ore
	run.state.ore = 2
	check(not run.can_refresh_shop() and not run.refresh_shop() and run.state.ore == 2 and run.state.shop_offers == base_cards,
		"An unaffordable refresh fails without changing stock or charging ore")
	run.state.ore = ore_before
	check(run.buy_card_pack(base_packages[0]), "An offered regional pack can be purchased before a refresh")
	var pending_offers: Array = run.state.shop_offers.duplicate(true)
	var pending_ore: int = run.state.ore
	check(not run.can_refresh_shop() and not run.refresh_shop() and run.state.ore == pending_ore
		and run.state.shop_offers == pending_offers,
		"A refresh cannot disrupt a paid pack that is waiting for a card choice")
	check(run.skip_pack(), "The paid pack choice can be settled before the refresh")
	var refresh_ore: int = run.state.ore
	check(run.can_refresh_shop() and run.refresh_shop(), "The eligible shop refresh succeeds")
	check(run.state.ore == refresh_ore - 3 and run.state.shop_refresh_used,
		"The successful refresh atomically costs three ore and persists its used flag")
	check(run.state.shop_offers.size() == 3 and run.state.shop_pack_offers.size() == 2,
		"The refresh replaces both the three-card shelf and two package slots")
	check(not run.can_refresh_shop() and not run.refresh_shop() and run.state.ore == refresh_ore - 3,
		"A shop cannot charge for a second refresh")
	check(run.save_to(SAVE_PATH), "A refreshed shop can be saved")
	var restored := Run.new()
	check(restored.load_from(SAVE_PATH) and restored.state.shop_refresh_used
		and restored.state.shop_offers == run.state.shop_offers
		and restored.state.shop_pack_offers == run.state.shop_pack_offers,
		"Reloading preserves the refreshed stock and prevents a free retry")
	var tampered: Dictionary = run.state.duplicate(true)
	tampered.shop_offers[0] = base_cards[0]
	check(not Expedition.valid_campaign_data(tampered), "Save validation rejects refreshed stock that does not match its deterministic snapshot")

func check_legacy_shop_migration() -> void:
	var legacy := Run.new()
	legacy.new_run(9441)
	legacy.state.homes = 2
	legacy.state.ore = 30
	check(legacy.open_shop(), "A legacy shop fixture can be prepared")
	legacy.state.shop_offer_version = 2
	legacy.state.shop_offer_pool = []
	legacy.state.shop_offers = Economy.offers_for(legacy.state.seed, int(legacy.state.stage), 2)
	var original_cards: Array = legacy.state.shop_offers.duplicate(true)
	check(legacy.save_to(SAVE_PATH), "A version-two shop can be serialized before refresh fields existed")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	for key in ["shop_pack_pool", "shop_pack_offers", "shop_refresh_card_pool", "shop_refresh_used"]: raw.erase(key)
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	var restored := Run.new()
	check(restored.load_from(SAVE_PATH), "An active pre-refresh shop save still loads")
	check(restored.state.shop_offers == original_cards and not restored.state.shop_refresh_used,
		"Legacy single-card stock is kept exactly and receives one available refresh")
	check(restored.state.shop_pack_offers == ShopRefresh.packages_for_region(0, restored.state.shop_pack_pool),
		"Legacy shop migration initializes its package offer snapshot without rerolling the cards")
	var old_pool: Array = Economy.LEGACY_SHOP_V2_POOL.duplicate()
	check(Economy.shop_offer_pool_is_valid(old_pool), "The legacy v2 shop pool remains valid with its historical slime alias")
	var shop_state := {"phase":"camp", "route_destination":"shop", "shop_stages":[0], "stage":0,
		"shop_offers":["slime", "brimstone_elemental", "zombie"], "ore":100, "deck":Catalog.starter()}
	check(Economy.buy_shop_card(shop_state, 0, func(_message): pass)
		and shop_state.deck.back() == "blue_slime", "Buying an old slime shelf offer stores the canonical blue slime")
	check(Economy.buy_shop_card(shop_state, 1, func(_message): pass)
		and shop_state.deck.back() == "brimstone_elemental", "An old snapshot Brimstone offer can be bought at its current price")
	check(not Economy.buy_shop_card(shop_state, 1, func(_message): pass), "An old shelf cannot sell a duplicate Boss")

func _remove_files() -> void:
	for suffix in ["", ".tmp"]:
		var path: String = SAVE_PATH + suffix
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

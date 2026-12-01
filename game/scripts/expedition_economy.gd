extends RefCounted
## Run-local shop and monument transactions. All purchases are validated before
## mutating ore, deck, or per-act usage state.

const Catalog = preload("res://scripts/catalog.gd")
const ShopRefresh = preload("res://scripts/shop_refresh.gd")
const LEGACY_SHOP_V1_POOL := [
	"slime", "zombie", "eye", "turtle", "wulfrum", "mushroom", "skeleton", "hornet", "heal", "bolt",
	"granite", "spider", "drone", "imp", "flinx", "crab", "pixie", "crystal", "shield", "flare",
	"spore", "battery", "net", "recall"
]
const LEGACY_SHOP_V2_POOL := LEGACY_SHOP_V1_POOL + [
	"blue_slime", "red_slime", "yellow_slime", "green_slime",
	"purple_slime", "ebonian_blight_slime", "crimulan_blight_slime", "gelpick", "purified_gel", "blighted_gel",
	"slime_puppet_staff", "overloaded_sludge", "gel_dart", "gelitic_blade", "statigel_armor",
	"electrolyte_gel_pack", "jelly_charged_battery", "life_jelly"
]

static func open_shop(state: Dictionary, notify: Callable) -> bool:
	if state.phase != "camp" or state.get("route_destination", "map") not in ["map", "boss"] or int(state.homes) < 2 or state.shop_stages.has(int(state.stage)): return false
	var pool := _current_shop_pool()
	state.shop_offer_pool = pool.duplicate(true)
	state.shop_offers = offers_for(state.seed, int(state.stage), 3, pool)
	state["shop_offer_version"] = 3
	state.shop_refresh_card_pool = pool.duplicate(true)
	state.shop_pack_pool = ShopRefresh.package_pool()
	state.shop_pack_offers = ShopRefresh.packages_for_region(int(state.stage), state.shop_pack_pool)
	state.shop_refresh_used = false
	state.shop_stages.append(int(state.stage))
	notify.call("商人摆出了三张卡牌。本幕只能进入商店一次，可以在离开前购买多张。")
	return true

static func can_refresh_shop(state: Dictionary) -> bool:
	if (state.get("phase", "") != "camp" or state.get("route_destination", "") != "shop"
		or not state.get("shop_stages", []) is Array or not state.shop_stages.has(int(state.get("stage", -1)))
		or bool(state.get("shop_refresh_used", false)) or int(state.get("ore", 0)) < 3):
		return false
	var pending: Variant = state.get("pending_pack", {})
	if pending is Dictionary and not pending.is_empty():
		return false
	var card_pool: Variant = state.get("shop_refresh_card_pool", [])
	var pack_pool: Variant = state.get("shop_pack_pool", [])
	if not card_pool is Array or not ShopRefresh.valid_package_pool(pack_pool):
		return false
	var cards := ShopRefresh.refresh_cards(state.get("seed", "0"), int(state.get("stage", -1)), card_pool, state.get("shop_offers", []))
	var packages := ShopRefresh.refresh_packages(state.get("seed", "0"), int(state.get("stage", -1)), pack_pool, state.get("shop_pack_offers", []))
	return cards.size() == ShopRefresh.REFRESH_CARD_COUNT and packages.size() == ShopRefresh.REFRESH_PACK_COUNT

static func refresh_shop(state: Dictionary, notify: Callable) -> bool:
	if not can_refresh_shop(state): return false
	var refreshed_cards := ShopRefresh.refresh_cards(state.seed, int(state.stage), state.shop_refresh_card_pool, state.shop_offers)
	var refreshed_packages := ShopRefresh.refresh_packages(state.seed, int(state.stage), state.shop_pack_pool, state.shop_pack_offers)
	if refreshed_cards.size() != ShopRefresh.REFRESH_CARD_COUNT or refreshed_packages.size() != ShopRefresh.REFRESH_PACK_COUNT:
		return false
	state.ore -= 3
	state.shop_offers = refreshed_cards
	state.shop_pack_offers = refreshed_packages
	state.shop_refresh_used = true
	notify.call("商人已用 3 矿石刷新全部货架；本店刷新次数已用完。")
	return true

static func offers_for(seed_value: Variant, stage: int, version: int = 3, pool_override: Array = []) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("merchant:%s:%d" % [str(seed_value), stage])
	var pool: Array = []
	match version:
		1: pool = LEGACY_SHOP_V1_POOL.duplicate()
		2: pool = LEGACY_SHOP_V2_POOL.duplicate()
		3: pool = pool_override.duplicate() if not pool_override.is_empty() else _current_shop_pool()
		_: return []
	var offers: Array[String] = []
	while offers.size() < 3 and not pool.is_empty():
		var index := rng.randi_range(0, pool.size() - 1)
		offers.append(pool[index])
		pool.remove_at(index)
	return offers

static func shop_offer_pool_is_valid(value: Variant) -> bool:
	if not value is Array or value.size() < LEGACY_SHOP_V2_POOL.size() or value.size() > 1000:
		return false
	var seen: Dictionary = {}
	for id in value:
		var legacy_snapshot_card: bool = id is String and (Catalog.is_legacy_alias(id) or id == "brimstone_elemental")
		if not id is String or (not Catalog.is_collectible(id) and not legacy_snapshot_card) or (Catalog.CARDS[id].get("boss", false) and id != "brimstone_elemental") or seen.has(id):
			return false
		seen[id] = true
	for id in LEGACY_SHOP_V2_POOL:
		if id == "slime" and seen.has("blue_slime"): continue
		if not seen.has(id): return false
	return true

static func shop_snapshot_card_is_valid(id: String) -> bool:
	return Catalog.is_collectible(id) or Catalog.is_legacy_alias(id) or id == "brimstone_elemental"

static func _current_shop_pool() -> Array:
	var pool: Array = []
	for id in Catalog.CARDS:
		if Catalog.is_collectible(id) and not Catalog.CARDS[id].get("boss", false):
			pool.append(id)
	return pool

static func current_shop_pool() -> Array:
	return _current_shop_pool()

static func shop_card_price(id: String) -> int:
	return Catalog.card_value(id)

static func buy_shop_card(state: Dictionary, offer_index: int, notify: Callable) -> bool:
	if state.phase != "camp" or state.get("route_destination", "") != "shop" or not state.shop_stages.has(int(state.stage)) or offer_index < 0 or offer_index >= state.shop_offers.size(): return false
	var id: String = state.shop_offers[offer_index]
	if not shop_snapshot_card_is_valid(id): return false
	var canonical_id := str(Catalog.canonical_id(id))
	var price := shop_card_price(id)
	if price <= 0 or state.ore < price: return false
	if Catalog.CARDS[id].get("boss", false) and (not id == "brimstone_elemental" or state.deck.has(canonical_id)): return false
	state.ore -= price
	state.deck.append(canonical_id)
	notify.call("你从商人处购入「%s」，消耗 %d 矿石。" % [Catalog.CARDS[id].name, price])
	return true

static func buy_boss_card(state: Dictionary, id: String, replacement_index: int, price: int, notify: Callable) -> bool:
	if state.phase != "camp" or price <= 0 or not Catalog.CARDS.has(id) or not Catalog.CARDS[id].get("boss", false) or not state.defeated.has(id): return false
	if replacement_index != -1 or state.deck.has(id) or state.ore < price: return false
	state.ore -= price
	state.deck.append(id)
	notify.call("从纪念碑取回「%s」，消耗 %d 矿石。" % [Catalog.CARDS[id].name, price])
	return true

static func buy_map_monument_card(state: Dictionary, id: String, replacement_index: int, notify: Callable) -> bool:
	if state.route_destination != "monument" or bool(state.monument_event_used): return false
	if not buy_boss_card(state, id, replacement_index, 2, notify): return false
	state.monument_event_used = true
	return true

static func buy_camp_monument_card(state: Dictionary, id: String, replacement_index: int, notify: Callable) -> bool:
	return buy_boss_card(state, id, replacement_index, 15, notify)

static func can_remove_deck_card(state: Dictionary, deck_index: int) -> bool:
	return (state.get("phase", "") == "camp" and state.get("route_destination", "") == "shop"
		and state.get("shop_stages", []) is Array and state.shop_stages.has(int(state.get("stage", -1)))
		and state.get("pending_pack", {}).is_empty()
		and state.get("deck", []) is Array and state.deck.size() > 8
		and deck_index >= 0 and deck_index < state.deck.size() and state.get("ore", 0) >= 3)

static func apply_remove_deck_card(state: Dictionary, deck_index: int, notify: Callable) -> bool:
	if not can_remove_deck_card(state, deck_index): return false
	var id: String = state.deck[deck_index]
	state.ore -= 3
	state.deck.remove_at(deck_index)
	notify.call("你以 3 矿石清除了「%s」的记录。" % Catalog.CARDS.get(id, {}).get("name", id))
	return true

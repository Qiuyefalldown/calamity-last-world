extends SceneTree

const Catalog = preload("res://scripts/catalog.gd")
const CardPacks = preload("res://scripts/card_packs.gd")
const Economy = preload("res://scripts/expedition_economy.gd")
const Expedition = preload("res://scripts/expedition.gd")
const RouteGraph = preload("res://scripts/route_graph.gd")
const Run = preload("res://scripts/run.gd")

const SAVE_PATH := "user://old_v2_facility_migration.json"

var checks := 0
var failures := 0

func _initialize() -> void:
	check_catalog_values()
	check_v3_route_distribution()
	check_save_migration_and_bounds()
	check_economy_transactions()
	check_shop_offer_pool_migration()
	check_first_free_map_events()
	check_card_pack_interface()
	check_old_v2_facility_migration()
	print("EXPEDITION ECONOMY TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func check_catalog_values() -> void:
	check(Catalog.card_value("heal") == 4 and Catalog.rarity("heal") == "spell", "Spells have the explicit four-ore value")
	check(Catalog.card_value("zombie") == 3 and Catalog.rarity("zombie") == "common", "Common cards have the explicit three-ore value")
	check(Catalog.card_value("hornet") == 6 and Catalog.rarity("hornet") == "rare", "The explicit rare list has six-ore value")
	check(Catalog.card_value("desert") == 15 and Catalog.rarity("desert") == "boss", "Boss cards have fifteen-ore value")
	check(Catalog.card_value("not-a-card") == 0, "Unknown card IDs have no value")

func check_v3_route_distribution() -> void:
	check(RouteGraph.WEIGHTS == {"mine":40,"lab":40,"hunt":40,"home":15,"forge":15,"rest":24,"monument":3,"stellar_altar":3,"devil_contract":3},
		"Map weights include altar and devil contract at Monument weight")
	var counts := {}
	for kind in RouteGraph.NODE_TYPES: counts[kind] = 0
	var final_counts := {"rest": 0, "forge": 0}
	var observations := 0
	for seed_value in range(1, 501):
		var graph := RouteGraph.generate(seed_value, seed_value % Catalog.BOSSES.size())
		check(graph.version == 3 and graph.layers.size() == 5, "V3 builds five layers")
		for layer_index in range(4):
			check(graph.layers[layer_index].size() in [2, 3], "V3 middle rows contain two or three nodes")
			for node in graph.layers[layer_index]:
				counts[node.type] += 1
				observations += 1
				check(node.type != "ruins", "V3 removes ruins from the new route protocol")
				check(not graph.edges[node.id].is_empty(), "Every event before the last row can reach the next row")
		var final_nodes: Array = graph.layers[4]
		check(final_nodes.size() in [2, 3, 4], "Boss approach row keeps two to four occupied positions")
		for node in final_nodes:
			check(node.type in ["rest", "forge"], "Boss approach row only contains rest or forge")
			final_counts[node.type] += 1
		for node in graph.layers[3]:
			var reaches_final := false
			for next_id in graph.edges[node.id]:
				if graph.nodes[next_id].layer == 4: reaches_final = true
			check(reaches_final, "Every penultimate route choice can reach the Boss approach row")
		check(graph == RouteGraph.generate(seed_value, seed_value % Catalog.BOSSES.size()), "New maps are deterministic per seed and stage")
	# Distribution is sampled away from the special final row, whose event set is
	# intentionally restricted to rest/forge by the route rules.
	for kind in RouteGraph.NODE_TYPES:
		var observed: int = counts[kind]
		var total_weight := 0
		for weight in RouteGraph.WEIGHTS.values(): total_weight += int(weight)
		var expected := float(observations) * float(RouteGraph.WEIGHTS[kind]) / float(total_weight)
		check(absf(float(observed) - expected) <= maxf(30.0, expected * 0.13), "V3 event frequency stays near its configured weight: %s" % kind)
	var final_total: int = final_counts.rest + final_counts.forge
	check(final_total > 0 and absf(float(final_counts.rest) / final_total - 8.0 / 13.0) < 0.04,
		"Boss approach rest and forge keep their requested 8 to 5 relative weight")

func check_save_migration_and_bounds() -> void:
	var old_state := {"route_version": 2, "route_step": 1, "route_history": [{"stage": 0, "step": 0, "choice": "mine", "node_id": "l0-c0"}]}
	Expedition.ensure_campaign_data(old_state)
	check(old_state.route_version == 2 and old_state.route_step == 1, "V2 saves keep their active route protocol during migration")
	check(old_state.node_free_uses.is_empty(), "Older saves receive a safe per-node free-use ledger")
	check(old_state.active_forge_node == "" and old_state.shop_stages.is_empty(), "Older saves receive safe defaults for economy context")
	var v2_history_graph := RouteGraph.generate(77, 0)
	var v2_node: Dictionary = v2_history_graph.layers[0][0]
	var upgraded_save := {"seed": "77", "stage": 1, "route_version": 3, "route_step": 0,
		"route_history": [{"stage": 0, "step": 0, "choice": v2_node.type, "node_id": v2_node.id, "route_version": 2}]}
	Expedition.ensure_campaign_data(upgraded_save)
	check(Expedition.valid_campaign_data(upgraded_save), "A new act can use v3 while preserving the prior act's v2 history")
	var bad := upgraded_save.duplicate(true)
	bad.forge_node_uses = 3
	check(not Expedition.valid_campaign_data(bad), "Save validation rejects more than two forge uses at one node")
	bad = upgraded_save.duplicate(true)
	bad.free_event_uses.extra = true
	check(not Expedition.valid_campaign_data(bad), "Save validation rejects unexpected nested free-event fields")
	bad = upgraded_save.duplicate(true)
	bad.node_free_uses = {"0:l0-c0": true}
	check(not Expedition.valid_campaign_data(bad), "Save validation rejects free-use entries for nodes absent from route history")
	bad = upgraded_save.duplicate(true)
	bad.upgrades = {"blue_slime": {"attack": 10001, "health": 0}}
	check(not Expedition.valid_campaign_data(bad), "Save validation keeps a finite upper bound for unlimited per-card upgrades")
	var rest_node := {}
	for seed_value in range(1, 1000):
		for node in RouteGraph.generate(seed_value, 0).layers[0]:
			if node.type == "rest": rest_node = {"seed": seed_value, "node": node}; break
		if not rest_node.is_empty(): break
	if not rest_node.is_empty():
		var legacy_used := {"seed": str(rest_node.seed), "stage": 0, "route_version": 3, "route_step": 1,
			"route_history": [{"stage": 0, "step": 0, "choice": "rest", "node_id": rest_node.node.id, "route_version": 3}],
			"free_event_uses": {"rest": true, "home": false, "forge": false}}
		Expedition.ensure_campaign_data(legacy_used)
		check(legacy_used.node_free_uses.has("0:%s" % rest_node.node.id),
			"Legacy global free-use progress migrates onto the visited node without resetting it")

func check_economy_transactions() -> void:
	var state := {"phase": "camp", "seed": "321", "stage": 0, "homes": 0,
		"shop_stages": [], "shop_offers": [], "route_destination": "map", "monument_event_used": false, "ore": 30,
		"deck": Catalog.starter(), "defeated": [], "free_event_uses": {"rest": false, "home": false, "forge": false},
		"active_forge_node": "", "forge_node_uses": 0,
		"materials": {"wood": 2, "crystal": 0, "scrap": 0}, "upgrades": {}, "gear": ""}
	var notices: Array[String] = []
	var note := func(message: String) -> void: notices.append(message)
	state.homes = 2
	state.ore = 30
	check(Expedition.open_shop(state, note), "A merchant resident can open the shop once in the act")
	var offers: Array = state.shop_offers.duplicate()
	check(offers.size() == 3 and offers == Economy.offers_for(state.seed, state.stage), "Shop offers are fixed and reproducible for the act")
	var price: int = Catalog.card_value(offers[0])
	var previous_deck_size: int = state.deck.size()
	var ore_before: int = state.ore
	check(Economy.buy_shop_card(state, 0, note), "An offered card can be purchased")
	check(state.deck.size() == previous_deck_size + 1 and state.ore == ore_before - price, "Shop purchase adds its card and charges its catalog value")
	var after_purchase_ore: int = state.ore
	Expedition.clear_route_destination(state)
	check(not Economy.buy_shop_card(state, 0, note) and state.ore == after_purchase_ore, "Shop purchases are only allowed while the shop is open")
	check(not Expedition.open_shop(state, note), "Leaving the shop prevents a second visit this act")

	state.phase = "camp"
	state.route_destination = "forge"
	state.active_forge_node = "l0-c0"
	state.forge_node_uses = 0
	state.node_free_uses = {}
	state.route_history = [{"stage": 0, "step": 0, "choice": "forge", "node_id": "l0-c0"}]
	state.ore = 0
	state.materials.crystal = 0
	check(Expedition.forge_card(state, "blue_slime", "attack", note), "The first forge upgrade at a map node is free")
	check(Expedition.forge_uses_left(state) == 1 and state.ore == 0 and state.materials.crystal == 0, "A successful free forge use increments only the node counter")
	state.ore = 100
	state.materials.crystal = 2
	check(Expedition.forge_card(state, "blue_slime", "health", note), "A second upgrade is allowed at the same forge node")
	check(Expedition.forge_uses_left(state) == 0, "Two successful upgrades exhaust the node")
	var no_more_ore: int = state.ore
	check(not Expedition.forge_card(state, "zombie", "attack", note) and state.ore == no_more_ore, "A third forge upgrade is rejected without charging")
	state.active_forge_node = "l1-c0"
	state.forge_node_uses = 0
	state.route_history.append({"stage": 0, "step": 1, "choice": "forge", "node_id": "l1-c0"})
	state.materials.crystal = 3
	check(Expedition.forge_card(state, "blue_slime", "attack", note) and state.upgrades.blue_slime.attack == 2,
		"A second workbench node receives its own first-use free upgrade")
	state.active_forge_node = "l2-c0"
	state.forge_node_uses = 0
	state.route_history.append({"stage": 0, "step": 2, "choice": "forge", "node_id": "l2-c0"})
	state.ore = 0
	state.materials.wood = 0
	state.materials.scrap = 0
	check(Expedition.craft_gear(state, "amulet", note) and state.gear == "amulet" and state.ore == 0,
		"Equipment shares and consumes a workbench node's first-success free use")
	state.route_destination = "map"
	check(not Expedition.forge_card(state, "zombie", "attack", note), "Forge upgrades are rejected outside a map forge node")

	state.route_destination = "monument"
	state.defeated = ["desert"]
	state.deck = Catalog.starter()
	state.ore = 2
	check(Economy.buy_map_monument_card(state, "desert", -1, note), "A map monument sells a defeated Boss for two ore")
	check(state.ore == 0 and state.deck.has("desert"), "Map monument purchase charges only after the card is acquired")
	var no_charge: int = state.ore
	check(not Economy.buy_map_monument_card(state, "desert", -1, note) and state.ore == no_charge, "A map monument purchase cannot be repeated")
	state.route_destination = "map"
	state.ore = 45
	check(Economy.buy_camp_monument_card(state, "wall", -1, note) == false, "An undefeated Boss cannot be withdrawn from the monument")
	state.defeated.append("wall")
	state.deck.append("wall")
	state.defeated.append("ravager")
	check(Economy.buy_camp_monument_card(state, "ravager", -1, note), "The camp monument can add a third Boss without replacing a card")
	state.defeated.append("dog")
	check(Economy.buy_camp_monument_card(state, "dog", -1, note) and state.deck.count("dog") == 1,
		"The camp monument can add a fourth distinct Boss")
	check(not Economy.buy_camp_monument_card(state, "desert", -1, note), "The monument refuses a duplicate Boss card")
	check(not Economy.buy_camp_monument_card(state, "not_a_boss", -1, note), "The monument refuses an unknown Boss ID")
	check(not Economy.buy_camp_monument_card(state, "exo", -1, note), "The monument refuses an undefeated Boss")
	state.defeated.append("calamitas")
	state.ore = 15
	var prior_deck_size: int = state.deck.size()
	check(Economy.buy_camp_monument_card(state, "calamitas", -1, note), "A distinct defeated Boss is added without a deck-size replacement")
	check(state.deck.size() == prior_deck_size + 1 and state.deck.back() == "calamitas" and state.ore == 0,
		"Boss rewards can grow the deck beyond its former limit")
	state.ore = 15
	check(not Economy.buy_camp_monument_card(state, "desert", 0, note) and state.ore == 15,
		"Boss rewards reject the old replacement-index path")

	state.route_destination = "shop"
	state.ore = 3
	var before_remove: int = state.deck.size()
	check(Economy.can_remove_deck_card(state, 0) and Economy.apply_remove_deck_card(state, 0, note),
		"Shop removal validates a selected index and succeeds for three ore")
	check(state.deck.size() == before_remove - 1 and state.ore == 0, "Shop removal costs three ore and removes exactly one card")
	state.deck = Catalog.starter().slice(0, 8)
	state.ore = 30
	check(not Economy.can_remove_deck_card(state, 0), "Shop removal preserves the eight-card minimum")
	state.deck.append("blue_slime")
	state.route_destination = "map"
	check(not Economy.can_remove_deck_card(state, 0), "Deck removal is unavailable away from the shop")

func check_shop_offer_pool_migration() -> void:
	var path := "user://shop_offer_pool_migration.json"
	for old_version in [1, 2]:
		var legacy = Run.new()
		legacy.new_run(4700 + old_version)
		legacy.state.stage = 1
		legacy.state.erase("route_graph_snapshot")
		legacy.ensure_campaign_data()
		legacy.state.homes = 2
		legacy.state.route_destination = "shop"
		legacy.state.shop_stages = [1]
		legacy.state.shop_offer_version = old_version
		legacy.state.shop_offer_pool = []
		legacy.state.shop_offers = Economy.offers_for(legacy.state.seed, 1, old_version)
		for key in ["shop_pack_pool", "shop_pack_offers", "shop_refresh_card_pool", "shop_refresh_used"]:
			legacy.state.erase(key)
		legacy.ensure_campaign_data()
		var old_offers: Array = legacy.state.shop_offers.duplicate(true)
		check(not old_offers.has("earth_elemental") and not old_offers.has("cloud_elemental")
			and not old_offers.has("anahita") and not old_offers.has("brimstone_elemental")
			and not old_offers.has("oasis_elemental"), "Legacy v%d shops exclude the five newer Elementals" % old_version)
		check(legacy.save_to(path), "An active legacy v%d shop can be saved" % old_version)
		var restored = Run.new()
		check(restored.load_from(path) and restored.state.shop_offers == old_offers
			and int(restored.state.shop_offer_version) == old_version,
			"An active v%d shop loads without rerolling its shelf" % old_version)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if FileAccess.file_exists(path + ".tmp"): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))

	var current = Run.new()
	current.new_run(8891)
	current.state.stage = 1
	current.state.erase("route_graph_snapshot")
	current.ensure_campaign_data()
	current.state.homes = 2
	check(current.open_shop() and current.state.shop_offer_version == 3
		and Economy.shop_offer_pool_is_valid(current.state.shop_offer_pool),
		"New shops save a complete validated version-three pool")
	var saved_pool: Array = current.state.shop_offer_pool.duplicate(true)
	var saved_offers: Array = current.state.shop_offers.duplicate(true)
	check(current.save_to(path), "A version-three shop can be saved")
	Catalog.CARDS["future_shop_card"] = {"name":"Future card", "cost":1, "atk":1, "hp":1, "sigil":"", "text":"Future", "color":"ffffff"}
	check(Economy.offers_for(current.state.seed, 1, 3, saved_pool) == saved_offers,
		"A saved pool keeps its shelf stable after catalog additions")
	var restored = Run.new()
	check(restored.load_from(path) and restored.state.shop_offers == saved_offers
		and restored.state.shop_offer_pool == saved_pool,
		"An older version-three pool remains loadable as a subset after catalog additions")
	var invalid: Dictionary = current.state.duplicate(true)
	invalid.shop_offer_pool = saved_offers.duplicate(true)
	check(not Expedition.valid_campaign_data(invalid), "A three-card offer list cannot stand in for the complete version-three pool")
	invalid = current.state.duplicate(true)
	invalid.shop_offer_pool[0] = invalid.shop_offer_pool[1]
	check(not Expedition.valid_campaign_data(invalid), "Version-three pools reject duplicate IDs")
	invalid = current.state.duplicate(true)
	invalid.shop_offer_pool[-1] = "not_a_card"
	check(not Expedition.valid_campaign_data(invalid), "Version-three pools reject unknown IDs")
	invalid = current.state.duplicate(true)
	invalid.shop_offer_pool[-1] = "desert"
	check(not Expedition.valid_campaign_data(invalid), "Version-three pools reject Boss cards")
	var original_catalog: Dictionary = Catalog.CARDS.duplicate(true)
	Catalog.CARDS.clear()
	var catalog_ids: Array = original_catalog.keys()
	catalog_ids.reverse()
	for id in catalog_ids:
		Catalog.CARDS[id] = original_catalog[id]
	check(Economy.offers_for(current.state.seed, 1, 3, saved_pool) == saved_offers
		and Economy.shop_offer_pool_is_valid(saved_pool),
		"A saved pool keeps its shelf stable when catalog definition order changes")
	Catalog.CARDS.clear()
	Catalog.CARDS.merge(original_catalog, true)
	Expedition.clear_route_destination(current.state)
	check(current.state.shop_offers.is_empty() and current.state.shop_offer_pool.is_empty(),
		"Leaving the shop clears offers and their saved pool")
	Catalog.CARDS.erase("future_shop_card")
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if FileAccess.file_exists(path + ".tmp"): DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp"))

func check_first_free_map_events() -> void:
	for kind in ["rest", "home"]:
		var selected := {}
		for seed_value in range(1, 10000):
			for node in RouteGraph.generate(seed_value, 0).layers[0]:
				if node.type == kind:
					selected = {"seed": seed_value, "node": node}
					break
			if not selected.is_empty(): break
		check(not selected.is_empty(), "A seeded map exposes a %s node" % kind)
		if selected.is_empty(): continue
		var state := {"phase": "camp", "seed": str(selected.seed), "stage": 0, "route_version": 3,
			"route_step": 0, "route_history": [], "route_destination": "map", "ore": 0,
			"hp": 10 if kind == "rest" else 20, "max_hp": 20, "homes": 0,
			"materials": {"wood": 2, "crystal": 0, "scrap": 0}, "flags": {"lab_discovered": false},
			"free_event_uses": {"rest": false, "home": false, "forge": false}, "node_free_uses": {}, "active_forge_node": "",
			"forge_node_uses": 0, "upgrades": {}, "deck": Catalog.starter(), "defeated": [], "experiment": 0}
		var success := Expedition.choose_route_node(state, selected.node.id, Callable(self, "_notify"), Callable(self, "_start_battle"), Callable(self, "_camp_action"))
		if kind == "rest":
			check(success and state.hp == state.max_hp and state.ore == 0 and state.node_free_uses.has("0:%s" % selected.node.id),
				"A map rest heals without resources and records its stage/node free use")
		else:
			check(success and state.homes == 1 and state.max_hp == 22 and state.ore == 0 and state.node_free_uses.has("0:%s" % selected.node.id),
				"A map home builds without resources and records its stage/node free use")

func _notify(_message: String) -> void:
	pass

func _start_battle(_is_boss: bool) -> bool:
	return true

func _camp_action(_action: String) -> bool:
	return true

func check_card_pack_interface() -> void:
	check(CardPacks.list_packs().size() == 8, "The pack catalog exposes eight pack slots")
	check(CardPacks.catalog("unknown").is_empty(), "Unknown pack IDs have no catalog entry")
	var state := {"seed": "771", "stage": 2, "defeated": [], "ore": 20, "rng": "123", "deck": Catalog.starter()}
	var pool: Array = CardPacks.pool(state, "desert")
	var contains_undefeated_boss := false
	for id in pool:
		if Catalog.CARDS[id].get("boss", false): contains_undefeated_boss = true
	check(not contains_undefeated_boss, "Undefeated Boss cards are excluded from every pack pool")
	state.defeated = ["desert"]
	check(CardPacks.pool(state, "desert").has("desert"), "A defeated Boss card may enter the pack pool")
	var cards_before: Array = state.deck.duplicate()
	check(CardPacks.open_pack(state, "desert").is_empty(), "Pack opening stays unavailable while its content is not ready for sale")
	check(state.rng == "123" and state.ore == 20 and state.deck == cards_before, "An unavailable pack has no battle-RNG, ore, or deck side effects")
	check(not CardPacks.pool(state, "desert").has("baby"), "Summoned baby cards are excluded from pack pools")

func check_old_v2_facility_migration() -> void:
	for facility in ["forge", "lab"]:
		var fixture := _find_v2_node(facility)
		check(not fixture.is_empty(), "A v2 map fixture can reach a %s node" % facility)
		if fixture.is_empty(): continue
		var run = Run.new()
		run.new_run(int(fixture.seed))
		run.state.route_version = 2
		run.state.route_graph_snapshot.version = 2
		# Historical v2 snapshots cannot contain nodes introduced after that protocol.
		for layer in run.state.route_graph_snapshot.layers:
			for node in layer:
				if node.type == "stellar_altar": node.type = "monument"
		for node in run.state.route_graph_snapshot.nodes.values():
			if node.type == "stellar_altar": node.type = "monument"
		check(run.choose_route_node(fixture.node.id), "A v2 %s event can be occupied before migration" % facility)
		check(run.save_to(SAVE_PATH), "Old v2 %s context can be serialized" % facility)
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
		for key in ["free_event_uses", "active_forge_node", "forge_node_uses", "shop_stages", "shop_offers", "monument_event_used"]: raw.erase(key)
		var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		file.store_string(JSON.stringify(raw))
		file.close()
		var restored = Run.new()
		check(restored.load_from(SAVE_PATH), "A pre-v3 v2 %s save still loads" % facility)
		check(restored.state.route_version == 2 and restored.route_destination() == facility,
			"The active v2 %s facility stays available on the current stage" % facility)
		if facility == "forge":
			check(restored.state.active_forge_node == fixture.node.id and restored.forge_uses_left() == 2,
				"Missing v0.31 forge context is reconstructed from the v2 route history")
	if FileAccess.file_exists(SAVE_PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

func _find_v2_node(kind: String) -> Dictionary:
	for seed_value in range(1, 10000):
		var graph := RouteGraph.generate(seed_value, 0)
		# v2 stored at most three nodes in every row, including the Boss approach.
		if graph.layers.back().size() > 3: continue
		for node in graph.layers[0]:
			if node.type == kind: return {"seed": seed_value, "node": node}
	return {}

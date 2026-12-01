extends SceneTree

const Catalog = preload("res://scripts/catalog.gd")
const CardPacks = preload("res://scripts/card_packs.gd")
const Economy = preload("res://scripts/expedition_economy.gd")
const PackRewards = preload("res://scripts/pack_rewards.gd")
const Run = preload("res://scripts/run.gd")
const SaveValidation = preload("res://scripts/save_validation.gd")
const TarotArt = preload("res://scripts/tarot_art_catalog.gd")

const SAVE_PATH := "user://card_pack_roundtrip.json"
var checks := 0
var failures := 0

func _initialize() -> void:
	check_catalog_and_configuration()
	check_weighted_draws()
	check_pending_snapshot_compatibility()
	check_transaction_and_rng()
	check_pending_roundtrip_and_claim()
	check_explicit_replacement_and_records()
	check_skip_and_validation()
	if FileAccess.file_exists(SAVE_PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	print("CARD PACK TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func check_catalog_and_configuration() -> void:
	var packs := CardPacks.all_packs()
	check(packs.size() == 12 and CardPacks.catalog("slime_series").id == "slime_series"
		and CardPacks.catalog("elemental_spirits").id == "elemental_spirits",
		"The region, snow/grass, Slime Series, and elemental-spirit packs are registered")
	var real_pack_prices_are_six := true
	for definition in packs:
		if int(definition.get("ore_price", -1)) != 6: real_pack_prices_are_six = false
	var tarot_preview := TarotArt.package_definition()
	check(real_pack_prices_are_six and packs.size() == 12 and CardPacks.catalog(TarotArt.TAROT_PACKAGE_ID).is_empty()
		and TarotArt.cards().size() == 22 and tarot_preview.preview_only and int(tarot_preview.ore_price) == 12,
		"Real card packs cost six; the 22-card Tarot preview remains separate and non-purchasable at its displayed 12-ore preview price")
	check(CardPacks.catalog("snow").theme == "冰息与护甲" and CardPacks.catalog("grass").draw_count == 3,
		"Snow and grass pack definitions are available through the catalog")
	check(CardPacks.pool({}, "desert") != CardPacks.pool({}, "exo"), "The region packs use distinct card pools")
	var shared_bosses := {"defeated":["desert","slimegod"],"deck":Catalog.starter()}
	var shared_pool := CardPacks.pool(shared_bosses, "polter")
	check(shared_pool.has("desert") and shared_pool.has("slimegod") and not shared_pool.has("polter"),
		"A later region pack can draw any valid Boss defeated earlier this run")
	var legacy_pool := CardPacks.pool(shared_bosses, "polter", false)
	check(not legacy_pool.has("desert") and not legacy_pool.has("slimegod"),
		"The legacy pool option preserves a pack's original regional Boss list")
	var undefeated_pool := CardPacks.pool({"defeated":["desert"],"deck":Catalog.starter()}, "polter")
	check(undefeated_pool.has("desert") and not undefeated_pool.has("slimegod") and not undefeated_pool.has("wall"),
		"The shared Boss pool excludes undefeated Bosses")
	var non_boss_packs_are_clean := true
	for pack_id in ["snow", "grass"]:
		for id in CardPacks.pool(shared_bosses, pack_id):
			if Catalog.CARDS[id].get("boss", false): non_boss_packs_are_clean = false
	check(non_boss_packs_are_clean, "Snow and grass packs that disallow Boss rarity receive no shared Boss cards")
	check(not CardPacks.register_pack({"id":"bad","name":"Bad","region":"x","theme":"x",
		"allowed_rarities":["common"],"card_ids":["baby"],"draw_count":3,"choose_count":1,"ore_price":12}),
		"A pack that exposes the summoned token card is rejected")
	var trait_pack := {"id":"trait_tag_test","name":"Trait tags","region":"test","theme":"traits",
		"allowed_rarities":["boss"],"tags":["血脉相连"],"draw_count":3,"choose_count":1,"ore_price":0,
		"defeated_boss_pool":false}
	check(CardPacks.register_pack(trait_pack)
		and CardPacks.pool({"defeated":["calamitas"]}, "trait_tag_test") == ["calamitas"],
		"Pack tag queries match each entry in a multi-trait card's trait array")
	var registered := {"id":"mod_test","name":"Mod","region":"test","theme":"modded",
		"allowed_rarities":["common"],"card_ids":["blue_slime","zombie","turtle"],"draw_count":3,"choose_count":1,"ore_price":12}
	check(CardPacks.register_pack(registered), "A valid Mod pack can be registered without editing the base catalog")
	check(not CardPacks.register_pack(registered), "Duplicate pack IDs cannot replace registered content")
	registered.name = "Mod replacement"
	check(CardPacks.register_pack(registered, true) and CardPacks.catalog("mod_test").get("name") == "Mod replacement",
		"The Mod loader can explicitly replace an existing pack ID")
	var boss_fallback := {"id":"boss_fallback_test","name":"Boss fallback","region":"test","theme":"fallback",
		"allowed_rarities":["boss"],"card_ids":["desert","wall"],"draw_count":3,"choose_count":1,
		"ore_price":12,"fallback_non_boss":true}
	check(CardPacks.register_pack(boss_fallback), "A Boss-focused pack definition can be registered")
	var fallback_cards := PackRewards.draw_candidates({"seed":"55","defeated":[],"deck":Catalog.starter()}, "boss_fallback_test", 0)
	var all_non_boss := fallback_cards.size() == 3
	for id in fallback_cards:
		if Catalog.CARDS[id].get("boss", false): all_non_boss = false
	check(all_non_boss, "The explicit fallback fills a three-card opening with non-Boss cards")
	var disabled_boss_sharing := {"id":"disabled_shared_bosses","name":"Isolated Bosses","region":"test","theme":"isolated",
		"allowed_rarities":["common","boss"],"card_ids":["blue_slime","desert"],"draw_count":3,"choose_count":1,
		"ore_price":12,"defeated_boss_pool":false}
	check(CardPacks.register_pack(disabled_boss_sharing), "A pack may disable the shared defeated-Boss pool")
	check(not CardPacks.pool(shared_bosses, "disabled_shared_bosses").has("slimegod"),
		"A per-pack false override blocks shared Bosses")
	var invalid_shared_boss_flag := disabled_boss_sharing.duplicate(true)
	invalid_shared_boss_flag.id = "bad_shared_boss_flag"
	invalid_shared_boss_flag.defeated_boss_pool = 1
	check(not CardPacks.register_pack(invalid_shared_boss_flag), "The per-pack defeated-Boss switch must be boolean")
	check(CardPacks.valid_rarity_weights({"common":1,"rare":0.75,"spell":0.5,"boss":0.09}),
		"Complete positive finite rarity weights are accepted")
	for invalid_weights in [
		{"common":1,"rare":0.75,"spell":0.5},
		{"common":1,"rare":0.75,"spell":0.5,"boss":0,"extra":1},
		{"common":1,"rare":0.75,"spell":NAN,"boss":0.09},
		{"common":1,"rare":0.75,"spell":0.5,"boss":1001},
	]:
		check(not CardPacks.valid_rarity_weights(invalid_weights), "Incomplete, non-finite, non-positive, or oversized weights are rejected")
	var global_weights := CardPacks.rarity_weights()
	check(global_weights == {"common":1.0,"rare":0.75,"spell":0.5,"boss":0.09}, "Configured global weights include Rare at 0.75")
	global_weights.common = 1000
	check(CardPacks.rarity_weights().common == 1.0, "Returned rarity weights cannot mutate catalog configuration")
	var bad_override := registered.duplicate(true)
	bad_override.id = "bad_weights"
	bad_override.rarity_weights = {"common":1}
	check(not CardPacks.register_pack(bad_override), "A pack override must contain all four valid rarity weights")
	var override := registered.duplicate(true)
	override.id = "weighted_override"
	override.rarity_weights = {"common":1,"rare":0.75,"spell":0.5,"boss":10}
	check(CardPacks.register_pack(override) and CardPacks.rarity_weights("weighted_override").boss == 10,
		"A valid pack override is available through a defensive copy")

func check_weighted_draws() -> void:
	var fixture := {"id":"rarity_fixture","name":"Fixture","region":"Fixture","theme":"test",
		"allowed_rarities":["common","spell","rare","boss"],"card_ids":["blue_slime","heal","hornet","desert"],
		"draw_count":3,"choose_count":1,"ore_price":0}
	check(CardPacks.register_pack(fixture), "A four-rarity draw fixture can be registered")
	var state := {"seed":"0","defeated":["desert"],"deck":Catalog.starter()}
	var counts := {"common":0,"spell":0,"rare":0,"boss":0}
	for seed in range(600):
		state.seed = str(seed)
		var draw := PackRewards.draw_candidates(state, "rarity_fixture", 0)
		if not draw.is_empty(): counts[Catalog.rarity(draw[0])] += 1
	check(counts.common > 210 and counts.common < 300 and counts.spell > 90 and counts.spell < 170
		and counts.rare > 140 and counts.rare < 230 and counts.boss > 8 and counts.boss < 42,
		"Category weights produce expected common, spell, Rare, and Boss frequencies")
	var many_commons := fixture.duplicate(true)
	many_commons.id = "many_commons_fixture"
	many_commons.card_ids = ["blue_slime","zombie","eye","turtle","wulfrum","mushroom","skeleton","crab","heal","hornet","desert"]
	check(CardPacks.register_pack(many_commons), "A fixture with many common cards can be registered")
	var base_common := 0
	var expanded_common := 0
	for seed in range(200):
		state.seed = str(seed)
		if Catalog.rarity(PackRewards.draw_candidates(state, "rarity_fixture", 0)[0]) == "common": base_common += 1
		if Catalog.rarity(PackRewards.draw_candidates(state, "many_commons_fixture", 0)[0]) == "common": expanded_common += 1
	check(base_common == expanded_common, "Adding common cards does not increase the common category's draw weight")
	var boss_heavy := fixture.duplicate(true)
	boss_heavy.id = "boss_weight_fixture"
	boss_heavy.rarity_weights = {"common":0.001,"rare":0.001,"spell":0.001,"boss":1000}
	check(CardPacks.register_pack(boss_heavy), "A Boss-weighted fixture can be registered")
	var boss_first := 0
	for seed in range(200):
		state.seed = str(seed)
		if Catalog.rarity(PackRewards.draw_candidates(state, "boss_weight_fixture", 0)[0]) == "boss": boss_first += 1
	check(boss_first > 190, "A large Boss weight makes Boss the first rarity in nearly every opening")
	var owned_boss_state := state.duplicate(true)
	owned_boss_state.deck.append("desert")
	check(not PackRewards.draw_candidates(owned_boss_state, "rarity_fixture", 0).has("desert"),
		"Only defeated and unowned Boss cards remain eligible")
	var cross_region_state := {"seed":"0","stage":0,"defeated":["desert"],"deck":Catalog.starter()}
	var new_shared_draw := []
	for seed in range(1, 600):
		cross_region_state.seed = str(seed)
		new_shared_draw = PackRewards.draw_candidates(cross_region_state, "slimegod", 0, 2)
		if new_shared_draw.has("desert"): break
	check(new_shared_draw.has("desert"), "A new weighted opening can surface a defeated Boss from an earlier region")
	var old_regional_draw := PackRewards.draw_candidates(cross_region_state, "slimegod", 0, 1)
	check(not old_regional_draw.has("desert") and PackRewards.valid_pending({"pack_id":"slimegod",
		"candidates":old_regional_draw,"opening_index":0,"stage":0}, cross_region_state),
		"Legacy four-field pending choices remain valid without gaining newly shared Bosses")
	check(PackRewards.draw_candidates(state, "rarity_fixture", 0, 1) == PackRewards.draw_candidates(state, "rarity_fixture", 0, 1),
		"Legacy uniform draws remain deterministic")
	CardPacks.reset_catalog()

func check_pending_snapshot_compatibility() -> void:
	var state := {"seed":"old-pack-state", "stage":0, "deck":Catalog.starter(), "defeated":[]}
	for version in [1, 2]:
		var old_candidates := PackRewards.draw_candidates(state, "elemental_spirits", 0, version, PackRewards.LEGACY_EXCLUDED_IDS)
		var legacy_pending := {"pack_id":"elemental_spirits", "candidates":old_candidates,
			"opening_index":0, "stage":0}
		if version == 2: legacy_pending["draw_version"] = 2
		check(not old_candidates.has("sand_elemental") and PackRewards.valid_pending(legacy_pending, state),
			"Legacy v%d pending choices validate by replaying the same algorithm over the pre-Sand pool" % version)

	var snapshot := PackRewards.make_pending(state, "elemental_spirits", 0)
	check(snapshot.draw_version == 4 and snapshot.source_pool.has("earth_elemental")
		and snapshot.source_pool.has("sand_elemental") and snapshot.source_rarities.size() == snapshot.source_pool.size()
		and PackRewards.valid_pending(snapshot, state),
		"New version-four pending choices save source rarity classes and validate the ordered eligible pool")
	var old_snapshot := snapshot.duplicate(true)
	old_snapshot.source_pool.erase("sand_elemental")
	old_snapshot.source_rarities.erase("sand_elemental")
	old_snapshot.candidates = PackRewards._draw_from_pool(state, "elemental_spirits", 0, old_snapshot.source_pool, 2)
	check(PackRewards.valid_pending(old_snapshot, state),
		"A saved source pool remains valid as a subset after the current pack pool expands")
	var tampered := snapshot.duplicate(true)
	tampered.source_pool = ["granite", "spider", "imp"]
	tampered.candidates = PackRewards._draw_from_pool(state, "elemental_spirits", 0, tampered.source_pool, 2)
	check(not PackRewards.valid_pending(tampered, state),
		"A version-four snapshot cannot substitute unrelated Rare cards from another pack")
	var forged_rarity := snapshot.duplicate(true)
	forged_rarity.source_rarities[forged_rarity.source_pool[0]] = "common" if Catalog.rarity(forged_rarity.source_pool[0]) != "common" else "rare"
	check(not PackRewards.valid_pending(forged_rarity, state), "Version-four rarity snapshots cannot change a card's current rarity")
	var missing_rarity := snapshot.duplicate(true)
	missing_rarity.source_rarities.erase(missing_rarity.source_pool[0])
	check(not PackRewards.valid_pending(missing_rarity, state), "Version-four snapshots reject incomplete source rarity maps")
	var unknown_rarity := snapshot.duplicate(true)
	unknown_rarity.source_rarities[unknown_rarity.source_pool[0]] = "mythic"
	check(not PackRewards.valid_pending(unknown_rarity, state), "Version-four snapshots reject unknown rarity categories")

	var elemental := state.duplicate(true)
	elemental.defeated = ["brimstone_elemental"]
	var legacy_source: Array = CardPacks.pool(elemental, "elemental_spirits", true)
	var legacy_candidates: Array = []
	var legacy_seed := ""
	for seed in range(1, 5000):
		elemental.seed = str(seed)
		legacy_candidates = PackRewards._draw_from_pool(elemental, "elemental_spirits", 3, legacy_source, 2)
		if legacy_candidates.has("brimstone_elemental"):
			legacy_seed = str(seed)
			break
	elemental.seed = legacy_seed
	var paid_v3 := {"pack_id":"elemental_spirits", "candidates":legacy_candidates,
		"opening_index":3, "stage":0, "draw_version":3, "source_pool":legacy_source}
	check(not legacy_seed.is_empty() and PackRewards.valid_pending(paid_v3, elemental),
		"A paid version-three elemental choice keeps the same candidate after Brimstone becomes a Boss")
	var forged_v3: Dictionary = paid_v3.duplicate(true)
	var forged_index: int = forged_v3.source_pool.find("earth_elemental")
	if forged_index >= 0:
		forged_v3.source_pool[forged_index] = "zombie"
		forged_v3.candidates = PackRewards._draw_from_pool(elemental, "elemental_spirits", 3, forged_v3.source_pool, 2)
		check(not PackRewards.valid_pending(forged_v3, elemental), "A v3 source snapshot cannot substitute a non-pack card of the same rarity")
	forged_v3 = paid_v3.duplicate(true)
	forged_index = forged_v3.source_pool.find("earth_elemental")
	if forged_index >= 0:
		forged_v3.source_pool[forged_index] = "desert"
		forged_v3.candidates = PackRewards._draw_from_pool(elemental, "elemental_spirits", 3, forged_v3.source_pool, 2)
		check(not PackRewards.valid_pending(forged_v3, elemental), "A v3 source snapshot cannot add an undefeated unrelated Boss")
	var new_brimstone_pending: Dictionary = {}
	for seed in range(1, 5000):
		elemental.seed = str(seed)
		new_brimstone_pending = PackRewards.make_pending(elemental, "elemental_spirits", 4)
		if new_brimstone_pending.get("candidates", []).has("brimstone_elemental"): break
	check(new_brimstone_pending.get("candidates", []).has("brimstone_elemental")
		and PackRewards.valid_pending(new_brimstone_pending, elemental),
		"A new v4 elemental snapshot can contain the unlocked Boss card")
	elemental.pending_pack = new_brimstone_pending
	if new_brimstone_pending.get("candidates", []).has("brimstone_elemental"):
		check(PackRewards.can_claim(elemental, new_brimstone_pending.candidates.find("brimstone_elemental")),
			"The newly unlocked Boss can be claimed from its v4 paid snapshot")
	var forged_source: Dictionary = new_brimstone_pending.duplicate(true)
	if not forged_source.is_empty():
		var replace_index: int = forged_source.source_pool.find("earth_elemental")
		if replace_index >= 0:
			forged_source.source_pool[replace_index] = "zombie"
			forged_source.source_rarities.erase("earth_elemental")
			forged_source.source_rarities["zombie"] = Catalog.rarity("zombie")
			forged_source.candidates = PackRewards._draw_from_pool(elemental, "elemental_spirits", 4, forged_source.source_pool, 2, forged_source.source_rarities)
			check(not PackRewards.valid_pending(forged_source, elemental), "A v4 source snapshot cannot add an unrelated card with a matching rarity")

	var alias_state := {"seed":"legacy-slime", "stage":0, "deck":["zombie"], "defeated":[]}
	var alias_candidates: Array = []
	for seed in range(1, 10000):
		alias_state.seed = str(seed)
		alias_candidates = PackRewards.draw_candidates(alias_state, "slimegod", 0, 1)
		if alias_candidates.has("slime"): break
	var alias_pending := {"pack_id":"slimegod", "candidates":alias_candidates, "opening_index":0, "stage":0}
	alias_state.pending_pack = alias_pending
	check(alias_candidates.has("slime") and PackRewards.valid_pending(alias_pending, alias_state)
		and PackRewards.can_claim(alias_state, alias_candidates.find("slime")),
		"A historical slime pack choice remains claimable using its old card identity")
	if alias_candidates.has("slime"):
		var claim_result: Dictionary = PackRewards.apply_claim(alias_state, alias_candidates.find("slime"))
		check(claim_result.get("id", "") == "blue_slime" and alias_state.deck.back() == "blue_slime",
			"Claiming a historical slime choice records the replacement card without redrawing")

func _shop_run(seed_value: int = 318) -> RefCounted:
	var run = Run.new()
	run.new_run(seed_value)
	run.state.ore = 30
	run.state.homes = 2
	run.open_shop()
	return run

func check_transaction_and_rng() -> void:
	var run = _shop_run()
	var battle_rng: int = run.rng.state
	var before_ore: int = run.state.ore
	var before_deck: Array = run.state.deck.duplicate()
	check(not run.buy_card_pack(TarotArt.TAROT_PACKAGE_ID) and run.state.ore == before_ore
		and run.state.deck == before_deck and run.pending_card_pack().is_empty(),
		"The Tarot preview cannot enter a paid purchase or affect ore, deck, and pending state")
	check(not run.buy_card_pack("exo"), "A pack from another region cannot be bought")
	check(run.state.ore == before_ore and run.state.get("pending_pack", {}).is_empty(), "A rejected pack purchase has no side effects")
	run.state.ore = 5
	check(not run.buy_card_pack("desert"), "The purchase fails cleanly when funds are insufficient")
	check(run.state.ore == 5 and run.rng.state == battle_rng, "Pack purchasing does not consume combat RNG or charge on failure")
	run.state.ore = 30
	check(run.buy_card_pack("desert"), "The matching region pack can be bought from the shop")
	var pending: Dictionary = run.pending_card_pack()
	check(pending.candidates.size() == 3 and pending.opening_index == 0 and pending.stage == 0 and pending.draw_version == 4 and pending.source_pool.size() >= 3,
		"The pack stores three deterministic choices, source rarities, and version-four opening context")
	check(run.state.ore == 24 and run.rng.state == battle_rng, "A real pack costs six ore and leaves battle RNG untouched")
	check(not run.buy_card_pack("desert"), "A shop can sell at most one pack per region visit")
	run.clear_route_destination()
	check(run.route_destination() == "shop", "A pending pack keeps the run inside its shop")

func check_pending_roundtrip_and_claim() -> void:
	var run = _shop_run(571)
	check(run.buy_card_pack("desert"), "A pack can be opened before saving")
	var saved_choices: Array = run.pending_card_pack().candidates.duplicate()
	check(run.save_to(SAVE_PATH), "A pending pack can be saved")
	var restored = Run.new()
	check(restored.load_from(SAVE_PATH), "The pending pack save passes load validation")
	check(restored.pending_card_pack().candidates == saved_choices and restored.pending_card_pack().opening_index == 0
		and int(restored.state.ore) == int(run.state.ore),
		"Loading restores the exact choices and paid balance rather than rerolling or charging again")
	var deck_before: Array = restored.state.deck.duplicate()
	var picked: String = saved_choices[0]
	check(restored.claim_pack_card(0), "The selected pack card can be claimed")
	check(restored.state.deck.size() == deck_before.size() + 1 and restored.state.deck.back() == picked,
		"Claiming adds exactly the chosen card to this run")
	check(restored.pending_card_pack().is_empty(), "Claiming clears the pending choice")
	check(restored.state.stats.acquired.get(picked, 0) >= 1, "The claim updates run acquisition records")
	check(not restored.claim_pack_card(0), "The same pending choice cannot be claimed twice")
	check(restored.buy_card_pack("desert") and restored.pending_card_pack().opening_index == 1,
		"The same shop can sell another pack after the first choice is settled")
	var historical_paid := _shop_run(572)
	check(historical_paid.buy_card_pack("desert"), "A previously paid pack can be prepared for the price migration check")
	var historical_candidates: Array = historical_paid.pending_card_pack().candidates.duplicate()
	# A historical 12-ore payment from the 30-ore fixture leaves 18 ore. The
	# pending payload contains no price field and must remain settled on load.
	historical_paid.state.ore = 18
	check(historical_paid.save_to(SAVE_PATH), "The historical 12-ore paid pack fixture can be saved")
	var historical_loaded = Run.new()
	check(historical_loaded.load_from(SAVE_PATH)
		and historical_loaded.pending_card_pack().candidates == historical_candidates
		and int(historical_loaded.state.ore) == 18,
		"A legacy 12-ore paid snapshot keeps its original candidates and balance without a second charge")
	check(historical_loaded.claim_pack_card(0) and int(historical_loaded.state.ore) == 18,
		"Claiming from a historical paid snapshot does not charge again")
	if FileAccess.file_exists(SAVE_PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

func check_explicit_replacement_and_records() -> void:
	var run = _shop_run(918)
	run.state.deck = Catalog.starter().duplicate()
	while run.state.deck.size() < 30: run.state.deck.append("blue_slime")
	check(run.buy_card_pack("desert"), "A deck above the former limit may buy a pack")
	var pending: Dictionary = run.pending_card_pack()
	var card_index := 0
	var old_size: int = run.state.deck.size()
	check(not run.claim_pack_card(card_index, 0), "Pack claims reject replacement indices now that deck replacement is removed")
	check(run.claim_pack_card(card_index), "A pack card can be claimed without replacing a deck card")
	check(run.state.deck.size() == old_size + 1 and run.state.deck.back() == pending.candidates[card_index], "Claiming grows a deck beyond the former limit")
	check(run.state.stats.acquired.get(pending.candidates[card_index], 0) >= 1, "Replacement records the acquired instance")
	var normal_run := _shop_run(994)
	normal_run.state.deck = []
	for _i in range(22): normal_run.state.deck.append("blue_slime")
	normal_run.state.deck.append_array(["slimegod", "wall"])
	check(normal_run.buy_card_pack("desert"), "A large deck with multiple Bosses can open a pack")
	check(normal_run.claim_pack_card(0) and normal_run.state.deck.has("slimegod") and normal_run.state.deck.has("wall"),
		"A normal card can be added without removing any Boss")
	var boss_run := _shop_run(1)
	boss_run.state.deck.append_array(["slimegod", "wall"])
	boss_run.state.defeated = ["desert"]
	for candidate_seed in range(1, 500):
		boss_run.state.seed = str(candidate_seed)
		if PackRewards.draw_candidates(boss_run.state, "desert", 0).has("desert"): break
	check(boss_run.buy_card_pack("desert"), "A defeated Boss can appear in the region pack")
	var boss_index: int = boss_run.pending_card_pack().candidates.find("desert")
	check(boss_index >= 0, "The pack stores its defeated Boss candidate")
	var before_boss_reward: int = boss_run.state.deck.size()
	check(boss_run.claim_pack_card(boss_index), "A third Boss can join a non-full deck without replacement")
	check(boss_run.boss_count() == 3 and boss_run.state.deck.size() == before_boss_reward + 1,
		"Pack rewards allow three Bosses while preserving the rest of the deck")

func check_skip_and_validation() -> void:
	var run = _shop_run(121)
	check(run.buy_card_pack("desert"), "A pack can be purchased before skipping")
	var spent_ore: int = run.state.ore
	check(run.skip_pack() and run.state.ore == spent_ore and run.pending_card_pack().is_empty(),
		"Skipping clears the pending pack without a refund")
	check(run.buy_card_pack("desert") and run.pending_card_pack().opening_index == 1,
		"Skipping settles one pack, allowing another purchase while funds remain")
	check(run.skip_pack(), "A second pack choice can be independently settled")
	var legacy: Dictionary = run.state.duplicate(true)
	legacy.seed = str(run.rng.seed)
	legacy.rng = str(run.rng.state)
	legacy.erase("pack_openings")
	legacy.erase("pack_shop_stages")
	check(SaveValidation.valid_state(legacy), "A legacy save without pack fields remains valid")
	var legacy_file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	legacy_file.store_string(JSON.stringify(legacy))
	legacy_file.close()
	var migrated = Run.new()
	check(migrated.load_from(SAVE_PATH) and migrated.state.pack_openings == 0 and migrated.state.pack_shop_stages.is_empty(),
		"Loading a legacy run initializes pack counters without changing the existing run")
	var old_run := _shop_run(303)
	check(old_run.buy_card_pack("desert"), "A pending opening can be prepared for old-format compatibility")
	var old_state: Dictionary = old_run.state.duplicate(true)
	old_state.seed = str(old_run.rng.seed)
	old_state.rng = str(old_run.rng.state)
	var old_candidates := PackRewards.draw_candidates(old_state, "desert", 0, 1)
	old_state.pending_pack = {"pack_id":"desert","candidates":old_candidates,"opening_index":0,"stage":0}
	check(SaveValidation.valid_state(old_state), "Legacy four-field pending choices validate with the old uniform draw")
	var old_file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	old_file.store_string(JSON.stringify(old_state))
	old_file.close()
	var old_loaded = Run.new()
	check(old_loaded.load_from(SAVE_PATH) and old_loaded.pending_card_pack().candidates == old_candidates,
		"A saved old-format pending pack survives a JSON save/load roundtrip")
	var tampered_old := old_state.duplicate(true)
	tampered_old.pending_pack.candidates[0] = "unknown_card"
	check(not SaveValidation.valid_state(tampered_old), "A modified legacy pending choice is rejected")
	var invalid: Dictionary = old_state.duplicate(true)
	invalid.pending_pack = {"pack_id":"desert","candidates":["slime", {"bad":"nested"}, "eye"],"opening_index":0,"stage":0}
	check(not SaveValidation.valid_state(invalid), "Nested or malformed pack choices are rejected")
	invalid = old_state.duplicate(true)
	invalid.pending_pack.draw_version = 3
	check(not SaveValidation.valid_state(invalid), "Unsupported draw versions are rejected")
	invalid = run.state.duplicate(true)
	invalid.pack_openings = 1.5
	check(not SaveValidation.valid_state(invalid), "Fractional pack opening counters are rejected")
	check(Catalog.CARDS.has("slime"), "Test fixture catalog remains valid")


extends SceneTree

const Run = preload("res://scripts/run.gd")
const Catalog = preload("res://scripts/catalog.gd")
const SlimeRules = preload("res://scripts/slime_rules.gd")
const Energy = preload("res://scripts/battle_energy.gd")
const Validation = preload("res://scripts/save_validation.gd")
const Economy = preload("res://scripts/expedition_economy.gd")
const Packs = preload("res://scripts/card_packs.gd")
var checks := 0
var failures := 0

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(description)

func fixture():
	var run = Run.new()
	run.new_run(36711)
	run.start_battle()
	var b: Dictionary = run.state.battle
	b.enemy.fill(null)
	b.enemy_queue.fill(null)
	b.enemy_hp = 10000
	b.enemy_max_hp = 10000
	b.draw.clear()
	b.draw_inherited.clear()
	b.discard.clear()
	b.discard_inherited.clear()
	run.increase_energy_cap(8, true)
	set_hand(run, [])
	return run

func set_hand(run, cards: Array) -> void:
	run.state.battle.hand = cards.duplicate()
	run.state.battle.hand_inherited = []
	for _id in cards: run.state.battle.hand_inherited.append(false)

func _initialize() -> void:
	_energy()
	_fusion()
	_lifecycle()
	_drops_and_overflow()
	_spells()
	_persistence()
	_acquisition()
	print("SLIME_RULES: %d checks / %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _energy() -> void:
	var run = Run.new()
	run.new_run(327)
	run.start_battle()
	var b: Dictionary = run.state.battle
	check(b.energy == 2 and b.energy_cap == 2, "First turn ceiling and current energy are two")
	set_hand(run, ["eye", "imp", "battery"])
	check(not run.play(1, 0), "Three-cost card cannot bypass opening ceiling")
	check(run.play(2, 0) and b.energy == 2, "Legacy battery respects ceiling")
	b.enemy.fill(null)
	b.enemy_queue.fill(null)
	check(run.end_turn() and b.energy_cap == 3 and b.energy == 3, "Each new turn raises ceiling then refills")
	check(run.increase_energy_cap(2) and b.energy_cap == 5 and b.energy == 3, "Ramp interface can raise ceiling without free energy")
	check(run.increase_energy_cap(1, true) and b.energy_cap == 6 and b.energy == 4, "Ramp interface optionally grants only increase")
	var before := b.duplicate(true)
	check(not run.increase_energy_cap(-1) and not run.increase_energy_cap(Energy.MAX_CAP) and b == before, "Invalid ramp is atomic")
	Energy.gain(b, 100)
	check(b.energy == 6, "All recovery clamps at current ceiling")
	check(not run.increase_energy_cap(1, true) and b.energy_cap == 6 and b.energy == 6,
		"Ramp gains cannot raise the cap or energy beyond six")
	b.board[0] = run.unit("wulfrum")
	b.enemy.fill(null)
	b.enemy_queue.fill(null)
	check(run.end_turn() and b.energy_cap == 6 and b.energy == 6, "Resource engine stays capped at six after natural turn growth")
	var natural := {"energy_cap":2,"energy":2,"turn":1}
	for expected_cap in [3, 4, 5, 6, 6]:
		Energy.next_turn(natural)
		check(natural.energy_cap == expected_cap and natural.energy == expected_cap,
			"Natural growth raises and refills energy through the six-point cap")
	var partial := {"energy_cap":5,"energy":5,"turn":4}
	check(Energy.raise_cap(partial, 3, true) and partial.energy_cap == 6 and partial.energy == 6,
		"A ramp near the boundary grants only the remaining cap increase")
	var old_values := {"energy_cap":12,"energy":9,"turn":8}
	Energy.normalize(old_values)
	check(old_values.energy_cap == 6 and old_values.energy == 6,
		"Valid legacy energy values above six normalize to the new ceiling")

func _fusion() -> void:
	var run = fixture()
	var b: Dictionary = run.state.battle
	set_hand(run, ["token_gel"])
	b.board[0] = run.unit("token_gel")
	var before := b.duplicate(true)
	check(not run.fuse("token_slimelet") and b == before, "Legacy direct fusion entry is disabled")
	var staged := run.fusion_drop_hand(0, 0)
	check(staged.success and staged.kind == "fused" and staged.output_id == "token_slimelet" and b.board[0].id == "token_slimelet", "Two physical gels fuse into a new battlefield slimelet")
	check(b.energy == 6 and b.fused_this_turn and b.exiled == ["token_gel", "token_gel"] and b.discard.is_empty(), "Fusion consumes no result energy, exiles materials, and triggers no death drop")
	var cases := [
		["ebonian_blight_slime", ["token_slimelet", "blue_slime"]],
		["crimulan_blight_slime", ["token_gel", "token_gel", "red_slime"]],
		["token_ebonian_paladin", ["blue_slime", "ebonian_blight_slime"]],
		["token_crimulan_paladin", ["crimulan_blight_slime", "red_slime"]],
		["token_king_slime", ["blue_slime", "red_slime", "green_slime"]],
		["token_slime_god", ["token_king_slime", "token_crimulan_paladin", "token_ebonian_paladin"]]
	]
	for pair in cases:
		set_hand(run, pair[1].slice(1))
		b.board.fill(null)
		var base_id: String = pair[1][0]
		if pair[0] == "crimulan_blight_slime": base_id = "red_slime"
		elif pair[0] == "token_slime_god": base_id = "token_ebonian_paladin"
		b.board[0] = run.unit(base_id)
		var remaining: Array = pair[1].duplicate()
		remaining.erase(base_id)
		if pair[0] == "token_slime_god":
			remaining = ["token_king_slime"]
			b.board[1] = run.unit("token_crimulan_paladin")
		set_hand(run, remaining)
		b.energy = 6
		if pair[0] == "token_slime_god":
			var field_result: Dictionary = run.fusion_drop_unit(1, 0)
			check(field_result.success and field_result.kind == "stacked" and field_result.paid_energy == 0, "A field unit joins a partial fusion stack without paying its historic cost")
		for index in range(remaining.size()):
			var result: Dictionary = run.fusion_drop_hand(0, 0)
			check(result.success and result.output_id == (pair[0] if index == remaining.size() - 1 else ""), "Staging and completing recipe through the drag API: " + pair[0])
		check(b.board[0] != null and b.board[0].id == pair[0], "Fusion result replaces its lane base: " + pair[0])
	b.board.fill(null)
	set_hand(run, ["token_blue_slime", "red_slime"])
	b.board[0] = run.unit("blue_slime")
	b.energy = 6
	var invalid := run.fusion_drop_hand(0, 0)
	check(not invalid.success and invalid.reason == "not_candidate" and b.hand.size() == 2 and b.energy == 6, "Canonical duplicate names cannot enter the King Slime stack")
	b.board.fill(null)
	set_hand(run, ["blue_slime"])
	b.board[0] = run.unit("ebonian_blight_slime")
	var product_stack: Dictionary = run.fusion_lane_snapshot(0)
	check(product_stack.candidates.all(func(candidate: Dictionary) -> bool: return candidate.id != "ebonian_blight_slime"), "A product cannot satisfy its own recipe's any-slime slot")
	b.board.fill(null)
	set_hand(run, ["eye", "eye", "eye", "eye", "eye", "eye", "eye", "eye"])
	b.board[0] = run.unit("red_slime")
	b.board[1] = run.unit("token_gel")
	var available := run.fusion_drop_unit(1, 0)
	check(not available.success and available.reason == "hand_reservation" and b.hand.size() == 8, "Incomplete field materials cannot consume the hand space reserved for their return")

func _lifecycle() -> void:
	var run = fixture()
	var b: Dictionary = run.state.battle
	set_hand(run, ["blue_slime"])
	check(run.play(0, 0) and b.board[0].collapse_turn == 2, "Collapse deadline set at entry")
	b.draw = ["zombie"]
	b.draw_inherited = [false]
	check(run.end_turn() and b.board[0] == null and b.hand.has("token_gel") and b.discard.has("blue_slime"), "Collapse is death and gives drop")
	check(not b.fused_this_turn, "Fusion flag resets on next player turn")
	set_hand(run, ["token_king_slime"])
	b.energy = b.energy_cap
	check(run.play(0, 0), "King enters")
	check(b.board[1].id == "token_blue_slime" and b.board[3].id == "token_blue_slime", "King fills every free lane with temporary blue slimes")
	run.kill_unit("board", 0)
	check(b.hand.count("token_slimelet") == 2 and not b.discard.has("token_king_slime"), "King death drops two slimelets and token vanishes")
	run.kill_unit("board", 1)
	check(b.hand.has("token_gel") and not b.discard.has("token_blue_slime"), "Token death drops but never recycles")
	b.board.fill(null)
	set_hand(run, ["token_slime_god"])
	b.energy = b.energy_cap
	check(run.play(0, 0) and b.board[1].id == "token_ebonian_paladin" and b.board[2].id == "token_crimulan_paladin", "Slime God entry summons both paladins")
	check(b.draw.count("token_ebonian_paladin") == 5 and b.draw.count("token_crimulan_paladin") == 5 and b.draw_inherited.size() == b.draw.size(), "God inserts ten correctly tracked tokens")
	check(run.damage_unit("board", 0, 1) == 0 and b.board[0].hp == 6, "Fusion God actually has armor")
	run.kill_unit("board", 1)
	run.kill_unit("board", 2)
	SlimeRules.start_turn(run, "board")
	check(b.board[1].id == "token_ebonian_paladin" and b.board[2].id == "token_crimulan_paladin", "Player summon searches draw pile into empty lanes")
	SlimeRules.start_turn(run, "board")
	check(b.draw.count("token_ebonian_paladin") == 4, "Same-name summon does not duplicate an existing paladin")
	b.enemy.fill(null)
	b.enemy_queue.fill(null)
	b.enemy_draw = ["zombie"]
	b.enemy[0] = run.unit("token_slime_god", false)
	run.apply_entry("enemy", 0)
	check(b.enemy_draw.size() == 11 and b.enemy_draw.count("token_ebonian_paladin") == 5, "Enemy God inserts into pending spawn deck")
	check(not b.has("enemy_hand") and not b.has("enemy_energy"), "No enemy hand or resource system introduced")
	b.enemy.fill(null)
	SlimeRules.start_turn(run, "enemy")
	check(b.enemy.count(null) == 4 and b.enemy_draw.size() == 11, "Enemy never performs automatic player summons")
	b.board.fill(null)
	b.board[0] = run.unit("blue_slime")
	b.board[1] = run.unit("ebonian_blight_slime")
	b.board[2] = run.unit("crimulan_blight_slime")
	check(run.damage_unit("board", 0, 1) == 0 and b.board[0].hp == 2, "Black slime aura reduces slime damage")
	check(run.attack_damage("board", b.board[0]) == 2 and b.board[0].atk == 1, "Red slime aura is derived without mutating permanent attack")
	b.board[3] = run.unit("zombie")
	check(run.attack_damage("board", b.board[3]) == 2 and run.damage_unit("board", 3, 1) == 1, "Auras only affect slime-tagged units")
	run.kill_unit("board", 2)
	check(run.attack_damage("board", b.board[0]) == 1, "Aura ends immediately on source death")
	b.enemy[0] = run.unit("token_gel", false)
	check(not run.capture(0), "Temporary cards cannot enter permanent deck through capture")
	# Death-triggered damage can end a battle during a legacy spell, too.
	set_hand(run, ["bolt"])
	b.energy = b.energy_cap
	b.enemy[0] = run.unit("token_crimulan_paladin", false)
	run.state.hp = 3
	check(run.play(0, 0) and run.state.phase == "ending" and run.state.hp == 0, "Enemy paladin death checks defeat during any spell")

func _drops_and_overflow() -> void:
	var run = fixture()
	var b: Dictionary = run.state.battle
	run.state.max_hp = 30
	run.state.hp = 20
	b.board[0] = run.unit("token_ebonian_paladin")
	run.kill_unit("board", 0)
	check(run.state.hp == 23, "Friendly Ebonian death heals its owner three")
	b.board[0] = run.unit("token_crimulan_paladin")
	run.kill_unit("board", 0)
	check(b.enemy_hp == 9997, "Friendly Crimulan death damages opposing owner three")
	b.enemy_hp = 9990
	b.enemy[0] = run.unit("token_ebonian_paladin", false)
	run.kill_unit("enemy", 0)
	check(b.enemy_hp == 9993 and run.state.hp == 23, "Enemy Ebonian heals enemy owner, not player")
	b.enemy[0] = run.unit("token_crimulan_paladin", false)
	run.kill_unit("enemy", 0)
	check(run.state.hp == 20, "Enemy Crimulan damages player by three")
	b.enemy[0] = run.unit("blue_slime", false)
	run.kill_unit("enemy", 0)
	check(b.hand.is_empty() and not b.has("enemy_hand"), "Enemy hand drops do not invent an enemy hand")
	set_hand(run, ["blue_slime", "red_slime", "green_slime", "yellow_slime", "purple_slime", "heal", "gelpick", "bolt"])
	b.board[0] = run.unit("blue_slime")
	run.kill_unit("board", 0)
	check(b.hand.size() == 8 and not b.hand.has("token_gel"), "Hand limit is retained when a death generates gel")
	check("消散" in str(run.state.log.back()), "Overflow generated token disappearance is visible in log")
	SlimeRules.add_hand(run, "ebonian_blight_slime")
	check(b.hand.size() == 8 and b.discard.has("ebonian_blight_slime") and b.discard.size() == b.discard_inherited.size(), "Overflow collectible generation is safely tracked in battle discard")
	set_hand(run, ["token_gel", "token_gel"])
	b.board[0] = run.unit("red_slime")
	var mark_count: int = b.exiled.size()
	check(run.fusion_drop_hand(0, 0).success and run.fusion_drop_hand(0, 0).success and b.board[0].id == "crimulan_blight_slime" and b.exiled.size() == mark_count + 3, "Any-slime recipe supports an upgraded branch through staged field fusion")

func _spells() -> void:
	var run = fixture()
	var b: Dictionary = run.state.battle
	set_hand(run, ["gelpick"])
	check(run.play(0, 0) and b.hand.count("token_gel") == 2 and b.discard.has("gelpick"), "Gelpick creates two ingredients")
	set_hand(run, ["purified_gel"])
	check(run.play(0, 0) and b.hand == ["token_gel"] and b.draw.has("purified_gel") and not b.discard.has("purified_gel"), "Purified gel returns to draw after resolution")
	b.fused_this_turn = true
	set_hand(run, ["purified_gel"])
	check(run.play(0, 0) and b.hand.count("token_gel") == 2, "Purified gel receives fusion bonus")
	set_hand(run, ["blighted_gel"])
	var hp: int = b.enemy_hp
	check(run.play(0, 0) and b.enemy_hp == hp - 1 and b.hand == ["token_gel"], "Blighted gel gets fusion direct damage")
	set_hand(run, ["gel_dart", "token_gel"])
	b.enemy[0] = run.unit("zombie", false)
	var before := b.duplicate(true)
	check(not run.play(0, 1, true) and b == before, "Invalid enhanced target cannot consume gel or energy")
	check(run.play(0, 0, true) and b.enemy[0] == null and not b.hand.has("token_gel") and b.exiled.has("token_gel"), "Enhanced dart consumes and exiles gel for three damage")
	set_hand(run, ["gel_dart"])
	b.enemy[0] = run.unit("zombie", false)
	check(run.play(0, 0) and b.enemy[0].hp == 2, "Unenhanced dart deals one damage")
	set_hand(run, ["gelitic_blade"])
	b.energy = b.energy_cap
	check(run.play(0, 0) and b.hand == ["token_gel"], "Blade lethal hit gives gel")
	b.board[0] = run.unit("zombie")
	set_hand(run, ["statigel_armor", "token_gel"])
	check(run.play(0, 0, true) and b.board[0].atk == 4 and b.board[0].hp == 5 and b.board[0].max_hp == 5, "Enhanced armor buffs attack and health by two")
	b.draw.clear()
	b.draw_inherited.clear()
	b.discard.clear()
	b.discard_inherited.clear()
	set_hand(run, ["electrolyte_gel_pack", "token_gel"])
	b.energy = b.energy_cap
	check(run.play(0, 0, true) and b.energy == b.energy_cap and b.draw == ["electrolyte_gel_pack"], "Gel energy obeys ceiling and recycled spell cannot draw itself")
	set_hand(run, ["jelly_charged_battery", "token_gel"])
	b.draw = ["blue_slime", "red_slime", "green_slime"]
	b.draw_inherited = [false, false, false]
	check(run.play(0, 0, true) and b.hand.size() == 3 and b.draw == ["jelly_charged_battery"], "Fusion battery draws three and returns only afterwards")
	set_hand(run, ["life_jelly"])
	before = b.duplicate(true)
	check(not run.play(0, 0) and b == before, "Life jelly requires gel atomically")
	set_hand(run, ["life_jelly", "token_gel"])
	run.state.max_hp = 30
	run.state.hp = 20
	check(run.play(0, 0) and run.state.hp == 23 and b.hand.is_empty(), "Life jelly consumes gel and heals three")
	set_hand(run, ["slime_puppet_staff"])
	b.energy = b.energy_cap
	b.draw = ["red_slime"]
	b.draw_inherited = [false]
	check(run.play(0, 0) and b.hand == ["token_slimelet", "red_slime"], "Staff grants slimelet and one draw")
	set_hand(run, ["overloaded_sludge"])
	b.draw = ["blue_slime"]
	b.draw_inherited = [false]
	check(run.play(0, 0) and b.hand.count("token_gel") == 3 and b.hand.has("blue_slime"), "Sludge creates three gels and draws once")
	set_hand(run, ["recall"])
	b.board[0] = run.unit("token_king_slime")
	check(run.play(0, 0) and b.hand.is_empty() and not b.discard.has("token_king_slime"), "Recall makes tokens vanish without death drops")

func _persistence() -> void:
	var run = fixture()
	var b: Dictionary = run.state.battle
	# Inherited materials remain tracked while part of the staged recipe and
	# after their eventual exile, without gaining a second copy on reload.
	run.state.deck.append("blue_slime")
	run.state.inheritance = {"id":"blue_slime", "attack":1, "health":2, "form":"", "effect":"", "spell":false, "deck_index":run.state.deck.size()-1}
	set_hand(run, ["red_slime", "green_slime"])
	b.board[0] = run.unit("blue_slime", true, true)
	check(run.fusion_drop_hand(0, 0).success and b.fusion_stacks[0].size() == 1, "A partial stack preserves staged materials before save")
	check(run.fusion_drop_hand(0, 0).success and b.board[0].id == "token_king_slime" and b.exiled_inherited.count(true) == 1, "Inherited base identity survives fusion into exile")
	b.enemy_draw = ["token_ebonian_paladin", "zombie"]
	var path := "user://slime-rules-isolated.json"
	check(run.save_to(path), "New slime battle schema saves")
	var restored = Run.new()
	check(restored.load_from(path), "Slime battle JSON round trip loads")
	check(restored.state.battle == b and restored.rng.state == run.rng.state, "All piles, marks, ramp ceiling and RNG survive round trip")
	var stored := JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary
	var bad := stored.duplicate(true)
	bad.battle.enemy_draw = ["heal"]
	check(not Validation.valid_state(bad), "Enemy spawn deck rejects spells")
	bad = stored.duplicate(true)
	bad.battle.exiled_inherited = [true]
	check(not Validation.valid_state(bad), "Nested exile mark mismatch rejected")
	bad = stored.duplicate(true)
	bad.battle.energy_cap = 2.5
	check(not Validation.valid_state(bad), "Fractional energy ceiling rejected")
	bad = stored.duplicate(true)
	bad.battle.energy = bad.battle.energy_cap + 1
	check(not Validation.valid_state(bad), "Energy cannot exceed saved ceiling")
	bad = stored.duplicate(true)
	bad.battle.turn = 100
	bad.battle.energy_cap = 2
	bad.battle.energy = 2
	check(not Validation.valid_state(bad), "Saved ceiling must include natural growth")
	bad = stored.duplicate(true)
	bad.deck[0] = "token_gel"
	check(not Validation.valid_state(bad), "New tokens rejected in permanent saved deck")
	bad = stored.duplicate(true)
	bad.battle.board[0] = run.unit("blue_slime")
	check(not Validation.valid_state(bad), "An entered collapsing unit needs a deadline")
	bad.battle.board[0].collapse_turn = 99
	check(not Validation.valid_state(bad), "Collapse deadline cannot be delayed by arbitrary turns")
	bad.battle.board[0] = run.unit("zombie")
	bad.battle.board[0].collapse_turn = 2
	check(not Validation.valid_state(bad), "Unrelated units cannot acquire collapse metadata")
	var legacy = fixture()
	check(legacy.save_to(path), "Legacy migration fixture saves")
	stored = JSON.parse_string(FileAccess.get_file_as_string(path))
	for field in ["energy_cap", "fused_this_turn", "exiled", "exiled_inherited", "enemy_draw", "fusion_stacks"]: stored.battle.erase(field)
	stored.battle.energy = 3
	check(Validation.migrate_legacy_definitions(stored) and Validation.valid_state(stored), "Old mid-battle save without new fields migrates and remains valid")
	Validation.normalize_state(stored)
	check(stored.battle.energy_cap == 3 and stored.battle.exiled == [] and stored.battle.exiled_inherited == [] and stored.battle.fusion_stacks.size() == 4 and not stored.battle.fused_this_turn, "Old fields normalized without discarding active battle")
	stored.battle.erase("draw_inherited")
	stored.battle.erase("hand_inherited")
	stored.battle.erase("discard_inherited")
	stored.battle.exiled = ["token_gel"]
	stored.battle.exiled_inherited = [true]
	check(not Validation.valid_state(stored), "Exile-only inherited marker cannot bypass no-inheritance validation")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _acquisition() -> void:
	var run = Run.new()
	run.new_run(661)
	run.state.stage = 1
	run.state.erase("route_graph_snapshot")
	run.ensure_campaign_data()
	run.state.homes = 2
	run.state.ore = 100
	check(run.open_shop() and run.state.shop_offer_version == 3 and not run.state.shop_offer_pool.is_empty(), "New shops save their complete expanded card pool")
	check(run.buy_card_pack("slime_series") and run.state.ore == 88, "Slime series pack is actually purchasable in corruption shop")
	var pending: Dictionary = run.pending_card_pack()
	check(pending.candidates.size() == 3, "Slime pack presents three choices")
	for id in pending.candidates:
		check(Catalog.is_collectible(id) and Packs.catalog("slime_series").card_ids.has(id), "Pack candidates are collectible series cards")
	var chosen: String = pending.candidates[0]
	check(run.claim_pack_card(0) and run.state.deck.has(chosen), "Chosen slime card joins permanent deck")
	var path := "user://slime-acquisition-isolated.json"
	check(run.save_to(path), "Expanded shop and pack selection save")
	# An already-generated 0.35 shelf had no version and used only base cards.
	run.state.erase("shop_offer_version")
	run.state.shop_offer_pool = []
	run.state.shop_offers = Economy.offers_for(run.state.seed, 1, 1)
	check(run.save_to(path), "Old shelf input pool remains valid without replacing offers")
	var restored = Run.new()
	var shop_loaded := restored.load_from(path)
	check(shop_loaded and restored.state.shop_offers == run.state.shop_offers, "Old active shop survives round trip unchanged")
	var seen := {}
	for seed_value in range(100):
		for id in Economy.offers_for(seed_value, 1):
			check(Catalog.is_collectible(id), "No token can leak into merchant offers")
			if Packs.catalog("slime_series").card_ids.has(id): seen[id] = true
	check(seen.size() == 18, "All eighteen collectible series cards occur in ordinary merchant pool")
	run.state.phase = "card_reward"
	run.state.rewards = ["token_gel", "blue_slime", "gelpick"]
	check(not run.claim_card("token_gel"), "Forged reward cannot grant a permanent token")
	run.state.phase = "camp"
	check(not run.inherit_card([{"id":"token_gel","attack":0,"health":1}], "token_gel"), "Inheritance API rejects temporary card")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

extends SceneTree

const Profile = preload("res://scripts/profile.gd")
const Records = preload("res://scripts/expedition_records.gd")
const Inheritance = preload("res://scripts/inheritance.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Run = preload("res://scripts/run.gd")
const FIXTURE := "user://qa_expedition_records.json"
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func eligible_source(ids: Array) -> Dictionary:
	return {"run_id":"eligible-source", "seed":"41", "started_at":100, "phase":"ending", "ending":"金色继承人", "hp":36, "stage":0, "deck":ids.duplicate(), "upgrades":{}, "inheritance":{}, "boss_forms":{}, "flags":{}, "defeated":[], "route_history":[]}

func _run() -> void:
	_remove(FIXTURE)
	var legacy := FileAccess.open(FIXTURE, FileAccess.WRITE)
	legacy.store_string(JSON.stringify({"version": 1, "owned": ["zombie"], "seen": ["zombie"], "settings": {"music": 0.2}}))
	legacy.close()
	var profile := Profile.new()
	profile.path = FIXTURE
	profile.load_profile()
	check(profile.data.owned.has("zombie") and is_equal_approx(profile.data.settings.music, 0.2), "Legacy profile collection and settings survive runs migration")
	check(profile.data.runs.is_empty(), "Legacy profile starts with an empty history")

	var state := {"deck": ["zombie", "zombie", "heal", "mushroom"], "upgrades": {"zombie": {"attack": 1, "health": 1}}, "boss_forms": {"desert": "trophy"}, "defeated": [], "phase": "camp", "hp": 20, "ending": ""}
	Records.ensure_stats(state)
	state.run_id = "records-test-1"
	Records.record_card_event(state, "zombie", "played", 3)
	Records.record_card_event(state, "zombie", "upgraded")
	Records.record_card_event(state, "heal", "acquired", 2)
	Records.record_card_event(state, "slime", "discarded")
	Records.record_battle(state, true)
	Records.record_battle(state, false)
	Records.record_stage(state, 0)
	Records.add_seconds(state, 5.75)
	check(Records.validate_state(state), "Live counters and fractional elapsed time validate")
	var normalized := state.duplicate(true)
	Records.normalize_state(normalized)
	check(normalized.stats.played.zombie == 3 and normalized.valid_seconds == 5.75, "Counter normalization preserves valid values")
	var invalid := state.duplicate(true)
	invalid.stats.played = {"zombie": {"nested": 1}}
	check(not Records.validate_state(invalid), "Nested counter data is rejected")
	invalid = state.duplicate(true)
	invalid.stats.played.zombie = 1.5
	check(not Records.validate_state(invalid), "Fractional card counters are rejected")

	profile.record_run(state)
	check(profile.data.runs.size() == 0, "Nonterminal checkpoints do not create a run record")
	state.phase = "ending"
	state.ending = "未被写完的世界"
	check(profile.archive_run(state), "Completed run is archived")
	check(not profile.archive_run(state), "Repeated checkpoint with the same run id is idempotent")
	check(profile.data.runs.size() == 1 and profile.data.runs[0].card_counts.played.zombie == 3, "History stores per-card totals and battle metrics")
	check(not Records.valid_run_records([profile.data.runs[0], profile.data.runs[0].duplicate(true)]), "Duplicate run ids fail strict history validation")
	var fractional_record: Dictionary = profile.data.runs[0].duplicate(true)
	fractional_record.boss_battles = 1.5
	check(not Records.valid_run_record(fractional_record), "Fractional integer fields in stored records are rejected")
	check(profile.inheritance_candidates().size() == 3, "Latest run exposes unique-card inheritance options")
	check(profile.save(), "Profile with expedition history saves")
	var restored := Profile.new()
	restored.path = FIXTURE
	restored.load_profile()
	check(restored.data.owned.has("zombie") and restored.data.runs.size() == 1, "Profile collections and history survive a full round trip")

	var malformed := FileAccess.open(FIXTURE, FileAccess.WRITE)
	var bad_record: Dictionary = profile.data.runs[0].duplicate(true)
	bad_record.card_counts.played.zombie = {"bad": true}
	malformed.store_string(JSON.stringify({"version": 1, "runs": [bad_record, profile.data.runs[0]], "owned": ["slime"]}))
	malformed.close()
	var sanitized := Profile.new()
	sanitized.path = FIXTURE
	sanitized.load_profile()
	check(sanitized.data.runs.size() == 1, "Invalid nested record is dropped and duplicate ids keep one valid history record")
	check(sanitized.data.owned.has("blue_slime"), "Damaged history does not discard the card collection and migrates legacy identity")

	var previous := {"deck": ["zombie", "mushroom", "heal", "desert"], "upgrades": {"zombie": {"attack": 1, "health": 1}}, "boss_forms": {"desert": "trophy"}}
	var options := Inheritance.snapshot(previous)
	var new_state := {"deck": Catalog.starter()}
	check(Inheritance.apply(new_state, options, "zombie"), "A prior run card can be selected for inheritance")
	var inherited: Dictionary = new_state.inheritance
	var zombie := Catalog.card("zombie")
	var pre_wall := Inheritance.apply_to_card(zombie, inherited, false)
	check(pre_wall.atk == 2 and pre_wall.hp == 3 and pre_wall.max_hp == 3, "Pre-Wall inheritance attack and health are rounded up after halving")
	var post_wall := Inheritance.apply_to_card(zombie, inherited, true)
	check(post_wall.atk == 3 and post_wall.hp == 5 and post_wall.max_hp == 5, "After Wall victory the complete inheritance returns")
	var zero_attack := Inheritance.apply_to_card(Catalog.card("mushroom"), {"id": "mushroom", "attack": 0, "health": 4}, false)
	check(zero_attack.atk == 0 and zero_attack.hp == 2, "Zero attack remains zero and inherited health is halved")
	var spell := Inheritance.apply_to_card(Catalog.card("heal"), {"id": "heal", "attack": 0, "health": 0, "effect": "heal", "spell": true}, false)
	check(spell.effect == "heal", "Spell inheritance retains its effect")
	var boss_form := Inheritance.apply_to_card(Catalog.card("desert"), {"id": "desert", "attack": 4, "health": 8, "form": "trophy", "effect": "", "spell": false}, true)
	check(boss_form.form == "trophy", "Inherited Boss form is retained")

	var game := Run.new()
	game.new_run(41)
	game.state.flags.hardmode = true
	var prior_source := eligible_source(["zombie"])
	prior_source.upgrades = {"zombie":{"attack":1,"health":1}}
	var prior_options: Array = Inheritance.snapshot(prior_source)
	check(game.inherit_card(prior_options, "zombie", prior_source), "Selected card from a qualified completed source is appended as one tracked deck instance")
	var rejected_source := prior_source.duplicate(true)
	rejected_source.hp = 0
	var rejected_run := Run.new()
	rejected_run.new_run(42)
	check(not rejected_run.inherit_card(prior_options, "zombie", rejected_source), "A death result cannot grant inheritance even with copied valid options")
	var record_run := Run.new()
	record_run.new_run(43)
	var valid_record: Dictionary = Records.make_record(prior_source, "victory")
	var record_options: Array = valid_record.inheritance.duplicate(true)
	check(Records.valid_run_record(valid_record) and record_run.inherit_card(record_options, "zombie", valid_record), "A verified completed run record is accepted as an inheritance source")
	var option_forgery := Run.new()
	option_forgery.new_run(44)
	check(not option_forgery.inherit_card(prior_options, "zombie"), "An options array without its eligible source cannot bypass inheritance qualification")
	var inherited_index: int = game.state.inheritance.deck_index
	check(game.deck_card_definition(inherited_index).atk == 3 and game.deck_card_definition(3).atk == 2, "Only the marked same-id deck copy carries inherited stats")
	game.state.route_destination = "shop"
	game.state.shop_stages = [0]
	game.state.ore = 6
	check(game.shop_remove_card(0) and game.state.ore == 3 and game.state.inheritance.deck_index == inherited_index - 1,
		"Paid shop removal costs three ore and shifts the marked deck index")
	game.state.route_destination = "map"
	var replacement_state := {"deck": ["slime", "zombie", "eye"], "inheritance": {"id": "zombie", "deck_index": 1}}
	Inheritance.on_deck_replaced(replacement_state, 0)
	check(replacement_state.inheritance.deck_index == 1, "Replacing an earlier slot preserves the selected card index")
	Inheritance.on_deck_replaced(replacement_state, 1)
	check(replacement_state.inheritance.is_empty(), "Replacing the selected physical instance clears inheritance")
	check(game.start_battle(false), "Tracked inherited card enters battle")
	while not game.state.battle.hand_inherited.has(true) and not game.state.battle.draw.is_empty():
		if game.state.battle.hand.size() >= 8:
			if game.state.battle.hand_inherited.back(): break
			game.state.battle.hand.pop_back()
			game.state.battle.hand_inherited.pop_back()
		game.draw_card()
	var marked_hand: int = game.state.battle.hand_inherited.find(true)
	check(marked_hand >= 0 and game.hand_card_definition(marked_hand).atk == 3, "The inherited hand instance retains its mark and only its own bonus")
	var marked_id: String = game.state.battle.hand[marked_hand]
	check(game.play(marked_hand, 0) and game.state.battle.board[0].get("inherited", false), "Playing the tracked card transfers its mark to the board unit")
	var record_card: String = game.state.battle.board[0].id
	game.state.battle.hand.append("recall")
	game.state.battle.hand_inherited.append(false)
	var recall_index: int = game.state.battle.hand.find("recall")
	check(game.play(recall_index, 0) and game.state.battle.hand.back() == record_card and game.state.battle.hand_inherited.back(), "Recall transfers the board marker back to that physical hand instance")
	check(Inheritance.valid_instance_tracking(game.state), "A live tracked instance passes structural validation")
	check(marked_id == "zombie", "The inherited marker remains attached to the selected card identity")
	var inherited_save := "user://qa_inheritance_instance.json"
	check(game.save_to(inherited_save), "A live inherited instance can be saved midbattle")
	var midbattle := Run.new()
	check(midbattle.load_from(inherited_save) and Inheritance.valid_instance_tracking(midbattle.state), "Midbattle reload preserves the inherited marker in its exact zone")
	_remove(inherited_save)
	game.state.phase = "camp"
	game.state.route_destination = "map"
	game.state.shop_stages = []
	game.state.homes = 2
	game.state.ore = 3
	check(game.open_shop(), "The inheritance removal checkpoint uses an initialized shop snapshot")
	var chosen_deck_index: int = game.state.inheritance.deck_index
	check(game.shop_remove_card(chosen_deck_index) and game.state.inheritance.is_empty(), "Paid shop removal of the exact inherited deck instance clears its inheritance")
	check(Inheritance.valid_instance_tracking(game.state), "Removing inheritance also clears stale battle markers before saving")
	check(game.save_to(inherited_save), "A camp checkpoint immediately after removing the inherited card saves")
	var after_remove := Run.new()
	check(after_remove.load_from(inherited_save) and after_remove.state.inheritance.is_empty(), "A checkpoint after inheritance removal reloads without resurrecting its battle marker")
	_remove(inherited_save)

	var forced_wulfrum = null
	for seed_value in range(1, 80):
		var candidate := Run.new()
		candidate.new_run(seed_value)
		candidate.state.deck = ["slime", "zombie", "eye", "mushroom"]
		var wulfrum_source := eligible_source(["wulfrum"])
		var wulfrum_option: Array = Inheritance.snapshot(wulfrum_source)
		candidate.inherit_card(wulfrum_option, "wulfrum", wulfrum_source)
		var simulation_rng := RandomNumberGenerator.new()
		simulation_rng.seed = candidate.rng.seed
		simulation_rng.state = candidate.rng.state
		var simulated_deck: Array = candidate.state.deck.duplicate()
		var simulated_state: Dictionary = candidate.state.duplicate(true)
		var simulated_tracking := Inheritance.initialize_battle_tracking(simulated_state, simulated_deck, simulation_rng)
		var opening: Array = []
		for _i in range(4): opening.append(simulated_deck.pop_back())
		if opening.has("wulfrum"): continue
		forced_wulfrum = candidate
		break
	check(forced_wulfrum != null and forced_wulfrum.start_battle(false), "A deterministic fixture exercises the forced Wulfrum opening swap")
	if forced_wulfrum != null:
		check(forced_wulfrum.state.battle.hand.has("wulfrum") and forced_wulfrum.state.battle.hand_inherited.has(true), "Forced Wulfrum movement carries the inherited marker with it")
		check(Inheritance.valid_instance_tracking(forced_wulfrum.state), "Forced opening swap keeps all parallel instance zones valid")

	var duplicate_boss := Run.new()
	duplicate_boss.new_run(73)
	duplicate_boss.state.deck.append("desert")
	duplicate_boss.state.defeated.append("desert")
	duplicate_boss.state.phase = "boss_reward"
	duplicate_boss.state.battle = {"boss_id": "desert"}
	duplicate_boss.state.stage = 1
	Records.record_card_event(duplicate_boss.state, "desert", "acquired")
	var desert_acquired: int = duplicate_boss.state.stats.acquired.get("desert", 0)
	check(duplicate_boss.claim_boss(false) and duplicate_boss.state.deck.count("desert") == 1, "Claiming an already inherited Boss updates its form without adding another card")
	check(duplicate_boss.state.stats.acquired.get("desert", 0) == desert_acquired and duplicate_boss.state.boss_forms.desert == "trophy", "An owned Boss form change does not double-count acquisition")

	var inherited_spell_game := Run.new()
	inherited_spell_game.new_run(91)
	var heal_source := eligible_source(["heal"])
	var heal_option: Array = Inheritance.snapshot(heal_source)
	inherited_spell_game.inherit_card(heal_option, "heal", heal_source)
	inherited_spell_game.start_battle(false)
	while not inherited_spell_game.state.battle.hand_inherited.has(true) and not inherited_spell_game.state.battle.draw.is_empty():
		if inherited_spell_game.state.battle.hand.size() >= 8:
			if inherited_spell_game.state.battle.hand_inherited.back(): break
			inherited_spell_game.state.battle.hand.pop_back()
			inherited_spell_game.state.battle.hand_inherited.pop_back()
		inherited_spell_game.draw_card()
	var inherited_spell_index: int = inherited_spell_game.state.battle.hand_inherited.find(true)
	check(inherited_spell_index >= 0 and inherited_spell_game.hand_card_definition(inherited_spell_index).effect == "heal", "The selected spell instance keeps its annotated effect in hand")
	if inherited_spell_index >= 0:
		check(inherited_spell_game.play(inherited_spell_index, 0) and inherited_spell_game.state.battle.discard_inherited.has(true), "Playing an inherited spell transfers its marker into discard")
		inherited_spell_game.state.battle.draw.clear()
		inherited_spell_game.state.battle.draw_inherited.clear()
		inherited_spell_game.draw_card()
		check(inherited_spell_game.state.battle.hand_inherited.has(true), "Reshuffling discard back into draw preserves and returns the inherited spell marker")

	var doomed := Run.new()
	doomed.new_run(109)
	doomed.state.flags.hardmode = true
	doomed.inherit_card(prior_options, "zombie", prior_source)
	doomed.start_battle(false)
	while not doomed.state.battle.hand_inherited.has(true) and not doomed.state.battle.draw.is_empty():
		if doomed.state.battle.hand.size() >= 8:
			if doomed.state.battle.hand_inherited.back(): break
			doomed.state.battle.hand.pop_back()
			doomed.state.battle.hand_inherited.pop_back()
		doomed.draw_card()
	var doomed_index: int = doomed.state.battle.hand_inherited.find(true)
	check(doomed_index >= 0 and doomed.play(doomed_index, 0), "An inherited unit can be summoned before testing its death")
	if doomed_index >= 0:
		doomed.damage_unit("board", 0, 99)
		check(doomed.state.battle.discard_inherited.has(true), "A killed inherited unit transfers its marker into discard")

	_remove(FIXTURE)
	_remove(FIXTURE + ".tmp")
	print("EXPEDITION RECORD TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _remove(path: String) -> void:
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

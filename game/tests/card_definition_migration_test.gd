extends SceneTree

const Run = preload("res://scripts/run.gd")
const Catalog = preload("res://scripts/catalog.gd")
const SaveValidation = preload("res://scripts/save_validation.gd")
const Migration = preload("res://scripts/card_definition_migration.gd")
const ExpeditionRecords = preload("res://scripts/expedition_records.gd")
const Profile = preload("res://scripts/profile.gd")

const SAVE_PATH := "user://card_definition_migration_test.json"
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_remove_test_files()
	check_upgrade_damage_and_roundtrip()
	check_contract_and_critical_damage()
	check_inherited_definition_rebase()
	check_other_trait_migrations()
	check_invalid_legacy_and_new_data()
	check_profile_archive_rebase()
	_remove_test_files()
	print("CARD DEFINITION MIGRATION TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _fresh_battle(seed_value: int) -> Run:
	var run := Run.new()
	run.new_run(seed_value)
	run.start_battle()
	return run

func _oldify_battle(run: Run) -> Dictionary:
	var state: Dictionary = run.state.duplicate(true)
	state.erase("card_rules_version")
	state.seed = str(run.rng.seed)
	state.rng = str(run.rng.state)
	var battle: Dictionary = state.battle
	battle.erase("next_unit_uid")
	battle.erase("owner_statuses")
	for field in ["board", "enemy", "enemy_queue"]:
		if not battle.get(field, []) is Array:
			continue
		for unit in battle[field]:
			if unit is Dictionary:
				unit.erase("unit_uid")
				unit.erase("statuses")
				unit.erase("traits")
	for lane in range(battle.get("enemy_queue", []).size()):
		battle.enemy_queue[lane] = null
	return state

func _legacy_unit(id: String, cost: int, attack: int, base_attack: int, hp: int, max_hp: int,
	legacy_sigil: String, legacy_text: String, form: String = "", inherited: bool = false,
	include_old_traits: bool = false) -> Dictionary:
	var unit: Dictionary = Catalog.card(id)
	unit.cost = cost
	unit.atk = attack
	unit.base_atk = base_attack
	unit.hp = hp
	unit.max_hp = max_hp
	unit.sigil = legacy_sigil
	unit.text = legacy_text
	unit.erase("entry")
	unit.erase("unit_uid")
	unit.erase("statuses")
	unit.erase("traits")
	if include_old_traits:
		unit.traits = [legacy_sigil]
	if not form.is_empty(): unit.form = form
	if inherited: unit.inherited = true
	return unit

func _write_state(state: Dictionary) -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(state))
	file.flush()
	file.close()

func _load_state() -> Run:
	var run := Run.new()
	check(run.load_from(SAVE_PATH), "The isolated migration fixture loads through Run.load_from")
	return run

func check_upgrade_damage_and_roundtrip() -> void:
	var run := _fresh_battle(9001)
	var state := _oldify_battle(run)
	state.upgrades["slimegod"] = {"attack":1, "health":2}
	state.battle.board[0] = _legacy_unit("slimegod", 4, 4, 3, 6, 14, "双生", "入场时，在空位召唤两个小史莱姆。")
	_write_state(state)
	var loaded := _load_state()
	if loaded.state.is_empty(): return
	var god: Dictionary = loaded.state.battle.board[0]
	check(god.cost == 6 and god.atk == 8 and god.base_atk == 7, "Upgrades and attack/base_atk deltas survive the Slime God rebasing")
	check(god.max_hp == 11 and god.hp == 3, "Max-health bonuses and eight lost HP survive rebasing")
	check(god.traits == ["护甲"] and god.sigil == "护甲" and god.get("entry", "") == "paladins",
		"Old Twin Sigil becomes the current Armor/Paladin definition")
	var token_summoned := false
	for unit in loaded.state.battle.board:
		if unit is Dictionary and unit.id in ["token_ebonian_paladin", "token_crimulan_paladin"]: token_summoned = true
	check(not token_summoned, "Rewriting the entry definition never runs its summon effect")
	check(god.boss and Catalog.is_collectible(god.id) and loaded.state.card_rules_version == 2,
		"Migration preserves Slime God identity and marks card rules version two")
	var ids := {}
	var max_uid := 0
	for side in ["board", "enemy", "enemy_queue"]:
		for unit in loaded.state.battle.get(side, []):
			if not unit is Dictionary: continue
			check(not ids.has(int(unit.unit_uid)), "Assigned unit UIDs are unique")
			ids[int(unit.unit_uid)] = true
			max_uid = maxi(max_uid, int(unit.unit_uid))
	check(loaded.state.battle.next_unit_uid > max_uid, "Migrated next UID exceeds every board, enemy, and queue UID")
	check(loaded.save_to(SAVE_PATH), "Migrated state saves in the current schema")
	var reloaded := Run.new()
	check(reloaded.load_from(SAVE_PATH), "The migrated state reloads successfully")
	if not reloaded.state.is_empty():
		check(reloaded.state.battle.board[0].hp == 3 and reloaded.state.battle.board[0].max_hp == 11,
			"A second load does not reapply the definition migration")
		check(reloaded.state.upgrades.slimegod == {"attack":1, "health":2}, "The saved upgrade table remains unchanged")

func check_contract_and_critical_damage() -> void:
	var contracted := _fresh_battle(9002)
	contracted.state.boss_forms["slimegod"] = "contract"
	var contract_state := _oldify_battle(contracted)
	contract_state.boss_forms["slimegod"] = "contract"
	contract_state.battle.board[0] = _legacy_unit("slimegod", 3, 1, 1, 9, 9, "双生",
		"入场时，在空位召唤两个小史莱姆。\n契约：费用 -1，攻击 -1。", "契约")
	_write_state(contract_state)
	var contract_loaded := _load_state()
	if not contract_loaded.state.is_empty():
		var god: Dictionary = contract_loaded.state.battle.board[0]
		check(god.cost == 5 and god.atk == 5 and god.base_atk == 5 and god.form == "契约",
			"Contract discounts and attack penalties survive the new Slime God baseline")
		check(god.hp == 6 and god.max_hp == 6, "The contract unit uses the new six-point baseline health")
	var trophy := _fresh_battle(9010)
	trophy.state.boss_forms["slimegod"] = "trophy"
	var trophy_state := _oldify_battle(trophy)
	trophy_state.boss_forms["slimegod"] = "trophy"
	trophy_state.battle.board[0] = _legacy_unit("slimegod", 4, 3, 3, 9, 9, "双生",
		"入场时，在空位召唤两个小史莱姆。\n战利品：攻击 +1，召唤时支付 2 生命，不能因此死亡。", "战利品")
	trophy_state.battle.board[0].life_cost = 2
	_write_state(trophy_state)
	var trophy_loaded := _load_state()
	if not trophy_loaded.state.is_empty():
		var god: Dictionary = trophy_loaded.state.battle.board[0]
		check(god.cost == 6 and god.atk == 7 and god.base_atk == 7 and god.form == "战利品" and god.life_cost == 2,
			"Trophy form, attack bonus, and summoning cost survive rebasing")
	var critical := _fresh_battle(9003)
	var critical_state := _oldify_battle(critical)
	critical_state.battle.board[0] = _legacy_unit("slimegod", 4, 2, 2, 1, 9, "双生", "入场时，在空位召唤两个小史莱姆。")
	_write_state(critical_state)
	var critical_loaded := _load_state()
	if not critical_loaded.state.is_empty():
		var wounded: Dictionary = critical_loaded.state.battle.board[0]
		check(wounded.hp == 1 and wounded.max_hp == 6,
			"A critically wounded legacy unit remains alive at one HP without triggering entry effects")

func check_inherited_definition_rebase() -> void:
	var run := _fresh_battle(9004)
	var deck_index: int = run.state.deck.find("slimegod")
	if deck_index < 0:
		deck_index = 0
		run.state.deck[deck_index] = "slimegod"
	run.state.inheritance = {"id":"slimegod", "attack":4, "health":13, "form":"", "deck_index":deck_index, "effect":"", "spell":false}
	var state := _oldify_battle(run)
	state.inheritance = {"id":"slimegod", "attack":4, "health":13, "form":"", "deck_index":deck_index, "effect":"", "spell":false}
	for pair in [["draw", "draw_inherited"], ["hand", "hand_inherited"], ["discard", "discard_inherited"], ["exiled", "exiled_inherited"]]:
		if not state.battle.has(pair[0]): state.battle[pair[0]] = []
		var marks: Array = []
		for _i in range(state.battle[pair[0]].size()): marks.append(false)
		state.battle[pair[1]] = marks
	state.battle.board[0] = _legacy_unit("slimegod", 4, 2, 2, 6, 7, "双生", "入场时，在空位召唤两个小史莱姆。", "", true)
	_write_state(state)
	var loaded := _load_state()
	if loaded.state.is_empty(): return
	var god: Dictionary = loaded.state.battle.board[0]
	check(god.get("inherited", false) and god.atk == 4 and god.base_atk == 4,
		"Pre-endgame inherited Slime God preserves its half-strength attack")
	check(god.max_hp == 5 and god.hp == 4, "Inherited health bonus and lost HP rebase from old 2/9 to new 6/6")
	check(loaded.state.inheritance.attack == 8 and loaded.state.inheritance.health == 10,
		"Run inheritance metadata rebases once while retaining prior attack/health bonuses")
	check(loaded.save_to(SAVE_PATH), "Rebased inherited metadata saves")
	var reloaded := Run.new()
	check(reloaded.load_from(SAVE_PATH) and reloaded.state.inheritance.attack == 8 and reloaded.state.inheritance.health == 10,
		"The second load preserves rebased inheritance totals without migration drift")

func check_other_trait_migrations() -> void:
	var run := _fresh_battle(9005)
	var state := _oldify_battle(run)
	state.battle.board[0] = _legacy_unit("imp", 3, 3, 3, 3, 3, "硫火", "攻击后，对其他敌方单位各造成 1 点伤害。", "", false, true)
	state.battle.board[1] = _legacy_unit("calamitas", 5, 5, 5, 9, 9, "硫火", "攻击后，对其他敌方单位各造成 1 点伤害。", "", false, true)
	_write_state(state)
	var loaded := _load_state()
	if loaded.state.is_empty(): return
	check(loaded.state.battle.board[0].traits == ["狱火"] and loaded.state.battle.board[0].sigil == "狱火",
		"The old Imp Sulfur trait migrates to Hellfire")
	check(loaded.state.battle.board[1].traits == ["孱弱巫咒", "血脉相连"]
		and loaded.state.battle.board[1].sigil == "孱弱巫咒·血脉相连",
		"The old Calamitas signature migrates to both current traits")

func check_invalid_legacy_and_new_data() -> void:
	var run := _fresh_battle(9006)
	var bad := _oldify_battle(run)
	bad.battle.board[0] = _legacy_unit("slimegod", 4, 2, 2, 9, 9, "双生", "入场时，在空位召唤两个小史莱姆。")
	bad.battle.board[0].entry = "paladins"
	var before := bad.duplicate(true)
	check(not Migration.migrate_legacy_definitions(bad) and bad == before,
		"An injected current entry field cannot pass as a historical signature, and failed migration does not mutate input")
	bad = _oldify_battle(run)
	bad.battle.board[0] = _legacy_unit("slimegod", 4, 2, 2, 10, 9, "双生", "入场时，在空位召唤两个小史莱姆。", "", false, true)
	check(not Migration.migrate_legacy_definitions(bad), "Legacy HP above maximum is rejected before migration")
	bad = _oldify_battle(run)
	bad.battle.board[0] = _legacy_unit("slimegod", 4, 2, 2, 9, 9, "双生", "入场时，在空位召唤两个小史莱姆。", "", false, true)
	bad.battle.board[0].traits = ["护甲"]
	check(not Migration.migrate_legacy_definitions(bad), "A legacy trait array must exactly match the original single sigil")

	var current := _fresh_battle(9007)
	current.state.battle.board[0] = current.unit("earth_elemental")
	var state: Dictionary = current.state.duplicate(true)
	state.seed = str(current.rng.seed)
	state.rng = str(current.rng.state)
	check(SaveValidation.valid_state(state), "A complete current battle schema validates")
	var invalid := state.duplicate(true)
	invalid.battle.board[0].traits = ["大地护身", "大地护身"]
	check(not SaveValidation.valid_state(invalid), "Duplicate traits are rejected")
	invalid = state.duplicate(true)
	invalid.battle.board[0].traits = ["unknown_trait"]
	check(not SaveValidation.valid_state(invalid), "Unknown or mismatched traits are rejected")
	invalid = state.duplicate(true)
	invalid.battle.board[0].statuses = {"future_burn":{"next_tick":2}}
	check(not SaveValidation.valid_state(invalid), "Unknown nested unit statuses are rejected")
	invalid = state.duplicate(true)
	invalid.battle.board[0].statuses = {"sulfur_burn":{"next_tick":2,"stacks":1}}
	check(not SaveValidation.valid_state(invalid), "Nested status payloads accept only next_tick")
	invalid = state.duplicate(true)
	invalid.battle.board[0].statuses = {"sulfur_burn":{"next_tick":1000002}}
	check(not SaveValidation.valid_state(invalid), "Status deadlines above MAX_BATTLE_TURNS + 1 are rejected")
	invalid = state.duplicate(true)
	invalid.battle.board[0].bloodline_triggered = true
	check(not SaveValidation.valid_state(invalid), "A trait-specific boolean cannot be injected onto an unrelated unit")
	invalid = state.duplicate(true)
	invalid.battle.board[0].earth_shield_used = true
	check(SaveValidation.valid_state(invalid), "Earth shield usage is legal only on a card with the matching trait")
	invalid.battle.board[0] = current.unit("anahita")
	invalid.battle.next_unit_uid = int(current.state.battle.next_unit_uid)
	invalid.battle.board[0].tidal_active = true
	check(SaveValidation.valid_state(invalid), "Tidal field metadata is allowed on Anahita's trait")
	invalid = state.duplicate(true)
	invalid.battle.owner_statuses["board"] = {"weak_hex":{"next_tick":2}}
	invalid.battle.owner_statuses["unknown"] = {}
	check(not SaveValidation.valid_state(invalid), "Unknown owner-status sides are rejected")
	invalid = state.duplicate(true)
	for lane in range(invalid.battle.enemy_queue.size()): invalid.battle.enemy_queue[lane] = null
	invalid.battle.enemy_queue[0] = current.unit("zombie", false)
	invalid.battle.enemy_queue[0].unit_uid = invalid.battle.board[0].unit_uid
	check(not SaveValidation.valid_state(invalid), "Duplicate UIDs across board and queue are rejected")
	invalid = state.duplicate(true)
	invalid.battle.next_unit_uid = invalid.battle.board[0].unit_uid
	check(not SaveValidation.valid_state(invalid), "The next UID must exceed every active unit UID")
	var float_ids := state.duplicate(true)
	float_ids.battle.board[0].unit_uid = float(float_ids.battle.board[0].unit_uid)
	float_ids.battle.next_unit_uid = float(float_ids.battle.next_unit_uid)
	float_ids.battle.board[0].statuses = {"sulfur_burn":{"next_tick":3.0}}
	check(SaveValidation.valid_state(float_ids), "Whole-valued JSON float UIDs and status ticks are accepted")
	SaveValidation.normalize_state(float_ids)
	check(float_ids.battle.board[0].unit_uid is int and float_ids.battle.board[0].statuses.sulfur_burn.next_tick is int,
		"Valid JSON numeric fields normalize back to integers")

func check_profile_archive_rebase() -> void:
	var source := Run.new()
	source.new_run(9008)
	if not source.state.deck.has("slimegod"): source.state.deck[0] = "slimegod"
	source.state.upgrades["slimegod"] = {"attack":2, "health":1}
	var old_record := ExpeditionRecords.make_record(source.state, "left")
	var old_option: Dictionary = {}
	for option in old_record.inheritance:
		if option.id == "slimegod": old_option = option
	if old_option.is_empty():
		check(false, "Profile fixture includes a Slime God inheritance option")
		return
	old_option.attack = 4
	old_option.health = 11
	var original := old_record.duplicate(true)
	var profile := Profile.new()
	var migrated_runs: Array = profile._valid_runs([old_record])
	check(migrated_runs.size() == 1, "An otherwise valid legacy Profile run survives old Slime God option migration")
	if migrated_runs.is_empty(): return
	var migrated_record: Dictionary = migrated_runs[0]
	var migrated_option: Dictionary = {}
	for option in migrated_record.inheritance:
		if option.id == "slimegod": migrated_option = option
	check(migrated_option.attack == 8 and migrated_option.health == 8,
		"Profile inheritance option strictly rebases old 2/9 plus its saved upgrades")
	check(old_record == original, "Profile validation migrates a copy without mutating stored source data")
	for key in ["id", "card_counts", "acquired", "discarded", "boss_battles", "normal_battles", "stages", "steps"]:
		check(migrated_record[key] == original[key], "Profile migration preserves archived %s" % key)
	var repeated: Array = profile._valid_runs(migrated_runs)
	check(repeated.size() == 1 and repeated[0].inheritance == migrated_record.inheritance,
		"Reloading an already migrated Profile does not apply the rebase twice")
	var malformed := original.duplicate(true)
	for option in malformed.inheritance:
		if option.id == "slimegod": option.attack = 5
	check(profile._valid_runs([malformed]).is_empty(), "Invalid old Slime God archive signatures are not silently normalized")

func _remove_test_files() -> void:
	for path in [SAVE_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

extends SceneTree

const Run = preload("res://scripts/run.gd")
const Afflictions = preload("res://scripts/combat_afflictions.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("exercise")

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func fresh(seed_value: int = 4201) -> Run:
	var run := Run.new()
	run.new_run(seed_value)
	run.start_battle(false, 4)
	var battle: Dictionary = run.state.battle
	battle.board.fill(null)
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.enemy_hp = 30
	battle.enemy_max_hp = 30
	run.state.max_hp = 100
	run.state.hp = 100
	return run

func exercise() -> void:
	_test_schema_and_normalization()
	_test_turn_start_timing_and_nonstacking()
	_test_board_next_turn_timing()
	_test_combined_status_bypasses_defenses()
	_test_owner_hex_bypasses_ward_and_does_not_reset()
	_test_status_uid_and_trait_flags_save_roundtrip()
	_test_death_drops_merge_into_status_event()
	print("COMBAT AFFLICTIONS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _test_schema_and_normalization() -> void:
	check(Afflictions.valid_statuses({}), "An empty unit status map is valid")
	check(Afflictions.valid_statuses({"sulfur_burn":{"next_tick":2.0}, "weak_hex":{"next_tick":1000001}}), "Status ticks accept whole JSON floats and the maximum saved tick")
	check(not Afflictions.valid_statuses({"poison":{"next_tick":2}}), "Unknown status ids are rejected")
	check(not Afflictions.valid_statuses({"weak_hex":{"next_tick":2, "stacks":2}}), "Status records reject extra stacking fields")
	check(not Afflictions.valid_statuses({"weak_hex":{"next_tick":2.5}}), "Fractional status ticks are rejected")
	check(not Afflictions.valid_statuses({"sulfur_burn":{"next_tick":1000002}}), "Ticks past the schema limit are rejected")
	check(not Afflictions.valid_statuses({"sulfur_burn":{"next_tick":1}, "weak_hex":{"next_tick":2}, "unused":{"next_tick":3}}), "More than the supported status set is rejected")
	check(Afflictions.valid_owner_statuses({"board":{"weak_hex":{"next_tick":2}}, "enemy":{}}), "Owner statuses validate independently per side")
	check(not Afflictions.valid_owner_statuses({"other":{}}), "Owner status sides are restricted to board and enemy")
	var normalized := Afflictions.normalize_statuses({"sulfur_burn":{"next_tick":2.0, "ignored":true}, "unknown":{"next_tick":4}})
	check(normalized == {"sulfur_burn":{"next_tick":2}}, "Status normalization canonicalizes ticks and discards unsupported data")
	check(Afflictions.normalize_owner_statuses({"board":{"weak_hex":{"next_tick":3}}}) == {"board":{"weak_hex":{"next_tick":3}}, "enemy":{}}, "Owner status normalization fills both sides")

func _test_turn_start_timing_and_nonstacking() -> void:
	var run := fresh()
	var battle: Dictionary = run.state.battle
	var turtle: Dictionary = run.unit("turtle", false)
	turtle.hp = 7
	battle.enemy[0] = turtle
	check(Afflictions.apply_unit(run, "enemy", 0, "sulfur_burn"), "First application adds enemy burn")
	var first_tick := int(turtle.statuses.sulfur_burn.next_tick)
	check(first_tick == 2 and not Afflictions.apply_unit(run, "enemy", 0, "sulfur_burn"), "Repeated burn does not stack or reset its first tick")
	check(run.end_turn(), "A round can finish while enemy burn waits")
	check(turtle.hp == 7 and turtle.statuses.sulfur_burn.next_tick == 2, "Enemy burn does not tick during the current enemy start")
	check(run.end_turn(), "The following round resolves the scheduled enemy burn")
	check(turtle.hp == 6 and turtle.statuses.sulfur_burn.next_tick == 3, "Enemy burn ticks one direct HP at its next owner turn despite armor")
	var events: Array = run.attack_sequence()
	var tick_event: Dictionary = {}
	for event in events:
		if event.get("kind", "") == "unit_vitals": tick_event = event
	check(not tick_event.is_empty() and tick_event.board_after.size() == 4 and tick_event.enemy_after[0].hp == 6, "Independent status loss carries a complete post-effect board snapshot")
	check(tick_event.get("unit_vital_steps", []).size() == 1 and tick_event.unit_vital_steps[0].target_uid == turtle.unit_uid, "Status event identifies the persistent unit instance")

func _test_board_next_turn_timing() -> void:
	var run := fresh(4202)
	var battle: Dictionary = run.state.battle
	var zombie: Dictionary = run.unit("zombie")
	zombie.hp = 3
	battle.board[0] = zombie
	check(Afflictions.apply_unit(run, "board", 0, "weak_hex"), "Weak hex applies to a board unit")
	check(zombie.statuses.weak_hex.next_tick == 2, "Board status schedules the next player turn")
	check(run.end_turn(), "The enemy phase completes before the next player turn")
	check(zombie.hp == 1 and is_same(battle.board[0], zombie), "Weak hex ticks after enemy attacks when the player side turn begins")
	var events: Array = run.attack_sequence()
	var tick_event: Dictionary = {}
	for event in events:
		if event.get("kind", "") == "unit_vitals": tick_event = event
	check(not tick_event.is_empty() and tick_event.unit_vital_steps[0].amount == 2, "Weak hex deals its direct two-HP loss in the player-turn event")

func _test_combined_status_bypasses_defenses() -> void:
	var run := fresh(4204)
	var battle: Dictionary = run.state.battle
	var granite: Dictionary = run.unit("granite", false)
	granite.hp = 8
	granite.max_hp = 8
	granite.traits.append("护甲")
	battle.enemy[0] = granite
	check(Afflictions.apply_unit(run, "enemy", 0, "sulfur_burn"), "Burn applies to the armored retaliator")
	check(Afflictions.apply_unit(run, "enemy", 0, "weak_hex"), "Weak Hex can coexist with burn on one unit")
	var player_hp := int(run.state.hp)
	var ward := int(battle.get("ward", 0))
	battle.turn = 2
	Afflictions.start_turn(run, "enemy")
	check(granite.hp == 5, "Coexisting burn and Weak Hex remove exactly three HP without armor reduction")
	check(run.state.hp == player_hp and int(battle.get("ward", 0)) == ward, "Direct affliction loss does not trigger retaliation or consume owner ward")

func _test_owner_hex_bypasses_ward_and_does_not_reset() -> void:
	var run := fresh(4205)
	var battle: Dictionary = run.state.battle
	battle.ward = 5
	check(Afflictions.apply_owner(run, "board", "weak_hex"), "Owner Weak Hex applies")
	check(not Afflictions.apply_owner(run, "board", "weak_hex"), "Repeated owner Weak Hex does not stack or reset")
	check(battle.owner_statuses.board.weak_hex.next_tick == 2, "Repeated owner application preserves its scheduled tick")
	var hp_before := int(run.state.hp)
	battle.turn = 2
	Afflictions.start_turn(run, "board")
	check(run.state.hp == hp_before - 2 and battle.ward == 5, "Owner Weak Hex removes two HP directly through ward")
	Afflictions.start_turn(run, "board")
	check(run.state.hp == hp_before - 2 and battle.owner_statuses.board.weak_hex.next_tick == 3, "An already-advanced owner tick cannot resolve twice in one turn")

func _test_status_uid_and_trait_flags_save_roundtrip() -> void:
	var run := fresh(4206)
	var battle: Dictionary = run.state.battle
	var earth: Dictionary = run.unit("earth_elemental")
	var calamitas: Dictionary = run.unit("calamitas", false)
	earth.earth_shield_used = true
	calamitas.bloodline_triggered = true
	earth.statuses = {"sulfur_burn":{"next_tick":2}, "weak_hex":{"next_tick":2}}
	calamitas.statuses = {"weak_hex":{"next_tick":2}}
	battle.board[0] = earth
	battle.enemy[0] = calamitas
	battle.owner_statuses = {"board":{"weak_hex":{"next_tick":2}}, "enemy":{"sulfur_burn":{"next_tick":2}}}
	battle.turn = 2
	battle.energy_cap = 3
	battle.ward = 5
	var path := "user://combat-afflictions-roundtrip-isolated.json"
	check(run.save_to(path), "Live unit flags and afflictions serialize through Run.save_to")
	var restored := Run.new()
	check(restored.load_from(path), "Live unit flags and afflictions deserialize through Run.load_from")
	if restored.state.has("battle"):
		var loaded_battle: Dictionary = restored.state.battle
		var loaded_earth: Dictionary = loaded_battle.board[0]
		var loaded_calamitas: Dictionary = loaded_battle.enemy[0]
		check(loaded_earth.unit_uid == earth.unit_uid and loaded_calamitas.unit_uid == calamitas.unit_uid and loaded_battle.next_unit_uid == battle.next_unit_uid, "Save/load preserves persistent unit identities and UID allocation")
		check(loaded_earth.statuses == earth.statuses and loaded_calamitas.statuses == calamitas.statuses, "Save/load preserves each unit's independent status map")
		check(loaded_earth.earth_shield_used and loaded_calamitas.bloodline_triggered, "Save/load preserves Earth shield and Bloodline one-shot flags")
		check(loaded_battle.owner_statuses == battle.owner_statuses, "Save/load preserves both owner status maps")
		var hp_before := int(restored.state.hp)
		var earth_hp_before := int(loaded_earth.hp)
		Afflictions.start_turn(restored, "board")
		check(restored.state.hp == hp_before - 2 and loaded_earth.hp == earth_hp_before - 3, "Due unit and owner ticks resolve exactly once after loading")
		Afflictions.start_turn(restored, "board")
		check(restored.state.hp == hp_before - 2 and loaded_earth.hp == earth_hp_before - 3, "Reloaded ticks advance their schedule and cannot resolve twice")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _test_death_drops_merge_into_status_event() -> void:
	var run := fresh(4203)
	var battle: Dictionary = run.state.battle
	var paladin: Dictionary = run.unit("token_ebonian_paladin", false)
	paladin.hp = 2
	battle.enemy[0] = paladin
	battle.enemy_hp = 10
	check(Afflictions.apply_unit(run, "enemy", 0, "weak_hex"), "Death-drop fixture receives weak hex")
	check(run.end_turn() and paladin.hp == 2, "The stored tick waits for the enemy's next turn")
	check(run.end_turn(), "The due weak hex resolves through the normal death path")
	check(battle.enemy[0] == null and battle.enemy_hp == 13, "Affliction death removes the paladin and preserves its normal owner-heal drop")
	var event: Dictionary = {}
	for candidate in run.attack_sequence():
		if candidate.get("kind", "") == "unit_vitals": event = candidate
	check(not event.is_empty() and event.unit_vital_steps.size() == 1 and event.unit_vital_steps[0].target_uid == paladin.unit_uid, "The death event identifies the original unit, not a lane replacement")
	check(event.vital_steps.size() == 1 and event.vital_steps[0].kind == "heal" and event.vital_steps[0].after == 13, "The death drop's owner-vital step is merged in order with the unit loss")
	check(event.enemy_after[0] == null, "Merged death event snapshots the cleared slot")

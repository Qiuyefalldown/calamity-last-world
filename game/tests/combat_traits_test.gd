extends SceneTree

const Run = preload("res://scripts/run.gd")
const Traits = preload("res://scripts/combat_traits.gd")
const Elemental = preload("res://scripts/elemental_rules.gd")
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

func fresh(lanes: int = 4, seed_value: int = 51201) -> Run:
	var run := Run.new()
	run.new_run(seed_value)
	run.start_battle(false, lanes)
	var battle: Dictionary = run.state.battle
	battle.board.fill(null)
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.enemy_hp = 100
	battle.enemy_max_hp = 100
	run.state.max_hp = 100
	run.state.hp = 100
	return run

func damaging(run: Run, side: String, lane: int, amount: int) -> void:
	run._recording_action = true
	run.damage_unit(side, lane, amount)
	run._recording_action = false

func exercise() -> void:
	_test_sulfur_primary_and_secondary_attack_gates()
	_test_zero_attack_sulfur_and_weak_hex()
	_test_bloodline_center_replacement_and_once()
	_test_bloodline_brother_protection_tracks_actual_instances()
	_test_bloodline_edge_burst_and_weak_hex()
	_test_nested_bloodlines_preserve_lane_replacement()
	_test_anahita_recall_removes_field_bonus()
	print("COMBAT TRAITS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _test_sulfur_primary_and_secondary_attack_gates() -> void:
	var run := fresh()
	var battle: Dictionary = run.state.battle
	var attacker: Dictionary = run.unit("brimstone_elemental")
	var primary: Dictionary = run.unit("zombie", false)
	var secondary: Dictionary = run.unit("earth_elemental", false)
	attacker.atk = 3
	primary.hp = 5
	primary.max_hp = 5
	secondary.hp = 5
	secondary.max_hp = 5
	battle.board[0] = attacker
	battle.enemy[0] = primary
	battle.enemy[1] = secondary
	run.apply_entry("enemy", 1)
	check(run.end_turn(), "A sulfur elemental attack resolves")
	check(primary.hp == 2 and primary.statuses.sulfur_burn.next_tick == 2, "Sulfur only attaches delayed burn to the surviving primary target that lost HP")
	check(secondary.hp == 5 and secondary.earth_shield_used, "Secondary sulfur damage is an attack and is negated by Earth shield")
	check(run.attack_sequence()[0].damage_dealt == 3, "Blocked secondary attack contributes no phantom playback damage")

func _test_zero_attack_sulfur_and_weak_hex() -> void:
	var run := fresh()
	var battle: Dictionary = run.state.battle
	var brimstone: Dictionary = run.unit("brimstone_elemental")
	var main_target: Dictionary = run.unit("skeleton", false)
	var splash_target: Dictionary = run.unit("zombie", false)
	brimstone.atk = 0
	main_target.hp = 4
	main_target.max_hp = 4
	splash_target.hp = 4
	splash_target.max_hp = 4
	battle.board[0] = brimstone
	battle.enemy[0] = main_target
	battle.enemy[1] = splash_target
	check(run.end_turn(), "A zero-attack sulfur trait resolves its attack rider")
	var sulfur_event: Dictionary = run.attack_sequence()[0]
	check(main_target.hp == 4 and not main_target.statuses.has("sulfur_burn"), "Zero main damage does not apply sulfur burn")
	check(splash_target.hp == 3 and sulfur_event.damage_dealt == 1, "Zero-attack sulfur splash still causes real recorded playback damage")

	run = fresh(4, 51202)
	battle = run.state.battle
	var calamitas: Dictionary = run.unit("calamitas")
	var earth_main: Dictionary = run.unit("earth_elemental", false)
	var earth_other: Dictionary = run.unit("earth_elemental", false)
	calamitas.atk = 1
	calamitas.hp = 9
	calamitas.max_hp = 9
	earth_main.hp = 5
	earth_main.max_hp = 5
	earth_other.hp = 5
	earth_other.max_hp = 5
	battle.board[0] = calamitas
	battle.enemy[0] = earth_main
	battle.enemy[1] = earth_other
	run.apply_entry("enemy", 0)
	run.apply_entry("enemy", 1)
	check(run.end_turn(), "Weak Hex performs its separate unit hit after the blocked main strike")
	var curse_event: Dictionary = run.attack_sequence()[0]
	check(earth_main.hp == 4 and earth_main.earth_shield_used and earth_main.statuses.has("weak_hex"), "The primary Earth shield blocks the main hit, then the independent curse hit damages and hexes it")
	check(earth_other.hp == 5 and earth_other.earth_shield_used, "Weak Hex's separate secondary hit also uses Earth shield")
	check(curse_event.damage_dealt == 1 and curse_event.unit_vital_steps.size() == 1, "A zero post-shield main attack animates only the curse's real damage")

	run = fresh(4, 51203)
	battle = run.state.battle
	calamitas = run.unit("calamitas")
	var skeleton: Dictionary = run.unit("skeleton", false)
	calamitas.atk = 1
	calamitas.hp = 9
	calamitas.max_hp = 9
	skeleton.hp = 5
	skeleton.max_hp = 5
	battle.board[0] = calamitas
	battle.enemy[0] = skeleton
	check(run.end_turn(), "A normal main strike and Weak Hex both resolve")
	var two_hits: Dictionary = run.attack_sequence()[0]
	check(skeleton.hp == 3 and two_hits.unit_vital_steps.size() == 2, "Weak Hex adds a distinct second hit to the primary target")
	check(two_hits.unit_vital_steps[0].amount == 1 and two_hits.unit_vital_steps[1].amount == 1 and two_hits.damage_dealt == 2, "Both independent losses are retained in the attack record")
	check(skeleton.statuses.weak_hex.next_tick == 2, "The extra hit applies Weak Hex at the next enemy turn")

func _test_bloodline_center_replacement_and_once() -> void:
	var run := fresh(5, 51204)
	var battle: Dictionary = run.state.battle
	var calamitas: Dictionary = run.unit("calamitas", false)
	var paladin: Dictionary = run.unit("token_ebonian_paladin", false)
	var zombie: Dictionary = run.unit("zombie", false)
	calamitas.hp = 5
	calamitas.max_hp = 9
	paladin.hp = 2
	paladin.max_hp = 2
	zombie.hp = 2
	zombie.max_hp = 3
	battle.enemy[1] = paladin
	battle.enemy[2] = calamitas
	battle.enemy[3] = zombie
	battle.enemy_hp = 10
	run.state.hp = 30
	damaging(run, "enemy", 2, 1)
	check(calamitas.hp == 4 and calamitas.bloodline_triggered, "Living Calamitas triggers once when it first crosses half health")
	check(battle.enemy[1].id == "token_cataclysm" and battle.enemy[3].id == "token_catastrophe", "Center Bloodline replaces both occupied neighbors with the ordered brothers")
	check(battle.enemy_hp == 13 and run.state.hp == 30, "Forced replacement uses the paladin's ordinary death-heal drop without an in-bounds burst")
	var uids := [battle.enemy[1].unit_uid, battle.enemy[3].unit_uid]
	check(battle.enemy[1].bloodline_source_uid == calamitas.unit_uid and battle.enemy[3].bloodline_source_uid == calamitas.unit_uid,
		"Both summoned brothers are linked to the triggering Calamitas instance")
	damaging(run, "enemy", 2, 1)
	check(battle.enemy[1].unit_uid == uids[0] and battle.enemy[3].unit_uid == uids[1] and battle.enemy_hp == 13, "The one-time Bloodline cannot summon or drop-heal a second time")

	run = fresh(4, 51205)
	battle = run.state.battle
	calamitas = run.unit("calamitas", false)
	calamitas.hp = 1
	calamitas.max_hp = 9
	battle.enemy[1] = calamitas
	damaging(run, "enemy", 1, 1)
	check(battle.enemy[1] == null and battle.enemy[0] == null and battle.enemy[2] == null, "A lethal hit never triggers Bloodline after death")

func _test_bloodline_brother_protection_tracks_actual_instances() -> void:
	var run := fresh(5, 51211)
	var battle: Dictionary = run.state.battle
	var calamitas: Dictionary = run.unit("calamitas")
	var other_calamitas: Dictionary = run.unit("calamitas")
	calamitas.hp = 8
	calamitas.max_hp = 15
	other_calamitas.hp = 15
	other_calamitas.max_hp = 15
	battle.board[1] = calamitas
	battle.board[4] = other_calamitas
	damaging(run, "board", 1, 1)
	var first_brother: Dictionary = battle.board[0]
	var second_brother: Dictionary = battle.board[2]
	check(calamitas.bloodline_triggered and first_brother.get("bloodline_source_uid", -1) == calamitas.unit_uid,
		"Crossing half health binds the summoned sibling to this Calamitas unit UID")
	check(run.damage_unit("board", 1, 3, "enemy", 1, true) == 0 and calamitas.hp == 7,
		"A living linked brother blocks attack damage completely")
	check(run.damage_unit_direct("board", 1, 2) == 0 and calamitas.hp == 7,
		"A living linked brother also blocks direct ongoing damage")
	check(run.move_unit(0, 4) and run.damage_unit_direct("board", 1, 1) == 0 and calamitas.hp == 7,
		"Moving the actual sibling preserves its protection link")

	var unrelated_brother: Dictionary = run.unit("token_cataclysm")
	unrelated_brother["bloodline_source_uid"] = int(calamitas.unit_uid) + 1000
	battle.board[3] = unrelated_brother
	var unrelated_hit: int = run.damage_unit_direct("board", 0, 2)
	check(unrelated_hit == 2 and other_calamitas.hp == 13,
		"An unrelated or same-name brother does not protect another Calamitas")
	run.kill_unit("board", 4)
	check(run.damage_unit_direct("board", 1, 2) == 0 and calamitas.hp == 7,
		"Either living brother is enough to maintain protection")
	run.kill_unit("board", 2)
	check(run.damage_unit_direct("board", 1, 2) == 2 and calamitas.hp == 5,
		"Removing both actual brothers ends protection immediately")

	run = fresh(4, 51212)
	battle = run.state.battle
	calamitas = run.unit("calamitas")
	calamitas.hp = 8
	calamitas.max_hp = 15
	battle.board[1] = calamitas
	battle.next_unit_uid = 2147483648
	damaging(run, "board", 1, 1)
	check(calamitas.bloodline_triggered and battle.board[0] == null and battle.board[2] == null,
		"Exhausted unit UIDs cannot create partially initialized bloodline brothers")

func _test_bloodline_edge_burst_and_weak_hex() -> void:
	var run := fresh(4, 51206)
	var battle: Dictionary = run.state.battle
	var calamitas: Dictionary = run.unit("calamitas", false)
	var zombie: Dictionary = run.unit("zombie")
	var skeleton: Dictionary = run.unit("skeleton")
	calamitas.hp = 5
	calamitas.max_hp = 9
	zombie.hp = 3
	zombie.max_hp = 3
	skeleton.hp = 4
	skeleton.max_hp = 4
	battle.enemy[0] = calamitas
	battle.board[0] = zombie
	battle.board[2] = skeleton
	run.state.hp = 20
	damaging(run, "enemy", 0, 1)
	check(battle.enemy[1].id == "token_catastrophe", "An edge Bloodline summons only the in-bounds catastrophe")
	check(zombie.hp == 2 and skeleton.hp == 3 and run.state.hp == 19, "The out-of-bounds brother bursts for one against every opposing unit and owner")
	check(zombie.statuses.weak_hex.next_tick == 2 and skeleton.statuses.weak_hex.next_tick == 2, "Only units that actually lost burst HP receive Weak Hex")
	check(battle.owner_statuses.board.weak_hex.next_tick == 2, "An owner actually hit by the edge burst receives the owner Weak Hex status")

func _test_nested_bloodlines_preserve_lane_replacement() -> void:
	var run := fresh(4, 51207)
	var battle: Dictionary = run.state.battle
	var board_calamitas: Dictionary = run.unit("calamitas")
	var enemy_calamitas: Dictionary = run.unit("calamitas", false)
	board_calamitas.hp = 2
	board_calamitas.max_hp = 4
	enemy_calamitas.hp = 2
	enemy_calamitas.max_hp = 4
	battle.board[0] = board_calamitas
	battle.enemy[0] = enemy_calamitas
	damaging(run, "enemy", 0, 1)
	check(board_calamitas.bloodline_triggered and enemy_calamitas.bloodline_triggered, "Nested edge bursts can trigger Bloodline on both sides")
	check(battle.enemy[0] == null and battle.enemy[1] == null, "A nested lethal burst cannot finish summoning brothers for its dead source")
	check(battle.board[0] is Dictionary and is_same(battle.board[0], board_calamitas), "The first board Bloodline actor survives in its original entity slot")

func _test_anahita_recall_removes_field_bonus() -> void:
	var run := fresh(4, 51208)
	var battle: Dictionary = run.state.battle
	var anahita: Dictionary = run.unit("anahita")
	var leviathan := {"id":"leviathan", "name":"利维坦占位", "atk":3, "hp":2, "max_hp":4, "unit_uid":999, "statuses":{}, "traits":[]}
	anahita.hp = 4
	anahita.max_hp = 4
	battle.board[0] = anahita
	battle.board[1] = leviathan
	run.apply_entry("board", 0)
	check(anahita.tidal_active and anahita.max_hp == 7 and anahita.hp == 7 and run.attack_damage("board", anahita) == 4, "Anahita receives the field's health and derived attack bonuses")
	battle.hand = ["recall"]
	battle.hand_inherited = [false]
	battle.energy = 3
	check(run.play(0, 1), "Recall removes the placeholder Leviathan through the normal play command")
	check(battle.board[1] == null and not anahita.tidal_active and anahita.max_hp == 4 and anahita.hp == 4, "Leaving the field removes Anahita's bonus and clamps her current HP")
	check(run.attack_damage("board", anahita) == int(anahita.atk), "Anahita's derived attack bonus ends when Leviathan leaves")

extends SceneTree

const Run = preload("res://scripts/run.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Energy = preload("res://scripts/battle_energy.gd")
const Validation = preload("res://scripts/save_validation.gd")
const FusionStacks = preload("res://scripts/fusion_stacks.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("exercise")

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func fresh(seed_value: int = 9310) -> Run:
	var run := Run.new()
	run.new_run(seed_value)
	run.start_battle(false, 4)
	var battle: Dictionary = run.state.battle
	battle.board.fill(null)
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.enemy_hp = 100
	battle.enemy_max_hp = 100
	battle.draw.clear()
	battle.draw_inherited.clear()
	battle.discard.clear()
	battle.discard_inherited.clear()
	battle.energy_cap = 6
	battle.energy = 6
	battle.turn = 5
	run.state.max_hp = 100
	run.state.hp = 100
	set_hand(run, [])
	return run

func set_hand(run: Run, ids: Array, inherited_indices: Array = []) -> void:
	var battle: Dictionary = run.state.battle
	battle.hand = ids.duplicate()
	battle.hand_inherited = []
	for index in range(ids.size()): battle.hand_inherited.append(index in inherited_indices)

func exercise() -> void:
	_test_three_part_recipe_and_exile()
	_test_ambiguous_complete_recipe_choice()
	_test_field_drop_fallback_and_move_guard()
	_test_manual_refund_and_automatic_return()
	_test_field_overlay_returns_to_hand_and_cancel_paths()
	_test_spare_and_death_flush()
	_test_inherited_partial_save_and_validation()
	_test_legacy_energy_load_preparation()
	print("FUSION STACKS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _test_three_part_recipe_and_exile() -> void:
	var run := fresh()
	var battle: Dictionary = run.state.battle
	var base: Dictionary = run.unit("red_slime")
	var field_material: Dictionary = run.unit("token_gel")
	base.hp = 1
	battle.board[0] = base
	run.apply_entry("board", 0)
	battle.board[1] = field_material
	set_hand(run, ["token_gel"])
	var uid_before := int(base.unit_uid)
	var staged: Dictionary = run.fusion_drop_unit(1, 0)
	check(staged.success and staged.kind == "stacked" and staged.paid_energy == 0, "An existing field card stages as free, previously paid material")
	check(battle.board[1] == null and run.fusion_lane_snapshot(0).overlays[0].unit.hp == 1, "Field material leaves play but retains its live unit snapshot while staged")
	var result: Dictionary = run.fusion_drop_hand(0, 0)
	check(result.success and result.kind == "fused" and result.output_id == "crimulan_blight_slime", "Three-part recipe completes immediately from base, field, and hand cards")
	check(battle.board[0].id == "crimulan_blight_slime" and battle.board[0].unit_uid != uid_before, "Fusion creates a new unit in the base lane with a fresh UID")
	check(battle.exiled == ["red_slime", "token_gel", "token_gel"] and battle.discard.is_empty(), "Every ingredient is exiled rather than killed or dropped")
	check(battle.fused_this_turn and battle.energy == 6, "A completed recipe flags the turn without paying an output cost")

func _test_ambiguous_complete_recipe_choice() -> void:
	var run := fresh(9320)
	var battle: Dictionary = run.state.battle
	battle.board[0] = run.unit("ebonian_blight_slime")
	set_hand(run,["crimulan_blight_slime"])
	var result: Dictionary = run.fusion_drop_hand(0,0)
	check(result.success and result.kind == "choose" and result.candidates.size() == 2,"Two full matches stay staged and expose both outputs instead of choosing the first")
	var snapshot: Dictionary = run.fusion_lane_snapshot(0)
	check(snapshot.choice_required and snapshot.candidates.size() == 2 and battle.board[0].id == "ebonian_blight_slime" and battle.hand.is_empty(),"The pending choice is derived from the retained stack without consuming its base")
	check(FusionStacks.is_valid_partial_stack(battle,0),"A fully matched but unresolved multi-result stack remains eligible for save validation")
	check(battle.hand.size() + FusionStacks.overlay_count(battle) <= 8,"Pending choices still reserve space for returning their materials")
	var pending_path := "user://fusion-ambiguous-isolated.json"
	check(run.save_to(pending_path),"An unresolved full multi-result stack can be serialized")
	var restored := Run.new()
	check(restored.load_from(pending_path),"A saved multi-result stack passes normal load validation")
	var chosen: Dictionary = FusionStacks.choose(restored,0,"token_ebonian_paladin")
	var restored_battle: Dictionary = restored.state.battle
	check(chosen.success and chosen.output_id == "token_ebonian_paladin" and restored_battle.board[0].id == "token_ebonian_paladin","Choosing an offered output after load completes only the selected recipe")
	check(restored_battle.fusion_stacks[0].is_empty() and restored_battle.exiled == ["ebonian_blight_slime","crimulan_blight_slime"],"Selected output consumes and exiles the original material stack")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pending_path))

func _test_manual_refund_and_automatic_return() -> void:
	var run := fresh(9311)
	var battle: Dictionary = run.state.battle
	battle.board[0] = run.unit("red_slime")
	set_hand(run, ["blue_slime"])
	battle.energy = 2
	var staged: Dictionary = run.fusion_drop_hand(0, 0)
	check(staged.success and staged.kind == "stacked" and staged.paid_energy == 1 and battle.energy == 1, "A hand material pays its card cost when staged")
	var overlay: Dictionary = run.fusion_lane_snapshot(0).overlays[0]
	check(overlay.source == "hand" and overlay.paid_energy == 1, "UI can read the actual paid cost from the stack record")
	var manual: Dictionary = run.fusion_remove(0, 0)
	check(manual.success and manual.returned_to == "hand" and manual.energy_refund == 1 and battle.energy == 2, "Manually returning a hand overlay refunds the paid cost")
	check(battle.hand == ["blue_slime"] and battle.hand_inherited == [false], "Manual return restores the physical hand card and mark")
	set_hand(run, ["blue_slime"])
	battle.energy = 2
	check(run.fusion_drop_hand(0, 0).success and battle.energy == 1, "The material can be staged again after manual return")
	FusionStacks.return_all(run)
	check(battle.hand == ["blue_slime"] and battle.energy == 1, "The automatic-return primitive preserves hand material without refund")
	check(run.fusion_drop_hand(0, 0).success and battle.energy == 0, "The material can be restaged for end-turn cleanup")
	var enemy_before := int(battle.enemy_hp)
	check(run.end_turn(), "Turn end resolves with an incomplete stack")
	check(battle.hand == ["blue_slime"] and battle.fusion_stacks[0].is_empty(), "Automatic return restores the hand material without discarding it")
	check(battle.enemy_hp == enemy_before - 1, "The restored real base unit attacks normally after cleanup")

func _test_field_drop_fallback_and_move_guard() -> void:
	var run := fresh(9317)
	var battle: Dictionary = run.state.battle
	battle.board[0] = run.unit("zombie")
	battle.board[1] = run.unit("eye")
	var failed: Dictionary = run.fusion_drop_unit(1, 0)
	check(not failed.success and failed.reason == "not_candidate" and failed.fallback_move, "A non-recipe field drop explicitly permits normal-swap fallback")
	check(run.move_unit(1, 0) and battle.board[0].id == "eye" and battle.board[1].id == "zombie", "Existing drag-to-swap behavior remains available without a stack")
	battle.board[0] = run.unit("red_slime")
	battle.board[1] = run.unit("blue_slime")
	battle.moved = false
	check(run.fusion_drop_unit(1, 0).success and run.is_fusion_lane_reserved(0), "A legal partial recipe locks its base against ordinary movement")
	check(not run.move_unit(0, 2) and not run.move_unit(2, 0), "A stacked base cannot be moved out or swapped over")

func _test_field_overlay_returns_to_hand_and_cancel_paths() -> void:
	var run := fresh(9312)
	var battle: Dictionary = run.state.battle
	battle.board[0] = run.unit("red_slime")
	run.apply_entry("board", 0)
	var field: Dictionary = run.unit("blue_slime")
	field.hp = 1
	field.statuses = {"weak_hex":{"next_tick":6}}
	battle.board[1] = field
	var staged: Dictionary = run.fusion_drop_unit(1, 0)
	check(staged.success and battle.board[1] == null and battle.fusion_stacks[0][0].paid_energy == 0, "A field overlay is stored without recharging its historical cost")
	var cancelled: Dictionary = run.fusion_remove(0, 0)
	check(cancelled.success and cancelled.source == "board" and cancelled.energy_refund == 0, "Cancelling a field overlay returns it to hand without energy refund")
	check(battle.hand == ["blue_slime"] and battle.fusion_stacks[0].is_empty(), "Returning a field overlay never restores it to its old lane")
	check(battle.hand[0] == "blue_slime", "Returning a field overlay preserves its card identity")
	set_hand(run, ["green_slime"])
	battle.board[0] = run.unit("red_slime")
	run.apply_entry("board", 0)
	battle.board[1] = run.unit("token_gel")
	check(run.fusion_drop_unit(1, 0).success, "Field material can be staged before the base is removed")
	var energy_before := int(battle.energy)
	run.kill_unit("board", 0)
	check(battle.fusion_stacks[0].is_empty() and battle.hand.count("token_gel") == 2, "Killing the base returns the overlay and then resolves the base's ordinary gel drop")
	check(battle.energy == energy_before, "Base death cleanup does not refund historical material energy")
	set_hand(run, ["recall", "token_gel"])
	battle.board[0] = run.unit("red_slime")
	run.apply_entry("board", 0)
	check(run.fusion_drop_hand(0, 1).success, "A lane can stage a hand overlay before recall")
	check(run.play(0, 0) and battle.board[0] == null and battle.fusion_stacks[0].is_empty() and battle.hand.has("red_slime"), "Recall returns pending overlays before removing their base")
	set_hand(run, ["token_gel"])
	battle.board[0] = run.unit("red_slime")
	run.apply_entry("board", 0)
	check(run.fusion_drop_hand(0, 0).success, "A final-result fixture can hold an incomplete overlay")
	battle.enemy_hp = 0
	check(run.check_result() and run.state.phase == "card_reward" and battle.hand.has("token_gel") and battle.fusion_stacks[0].is_empty(), "A battle-phase result flushes overlays before leaving combat")

func _test_inherited_partial_save_and_validation() -> void:
	var run := fresh(9313)
	var battle: Dictionary = run.state.battle
	run.state.deck.append("blue_slime")
	run.state.inheritance = {"id":"blue_slime", "attack":1, "health":2, "form":"", "effect":"", "spell":false, "deck_index":run.state.deck.size() - 1}
	battle.board[0] = run.unit("red_slime")
	run.apply_entry("board", 0)
	set_hand(run, ["blue_slime", "green_slime"], [0])
	var staged: Dictionary = run.fusion_drop_hand(0, 0)
	check(staged.success and battle.fusion_stacks[0][0].inherited, "Inherited hand identity transfers into the overlay record")
	var path := "user://fusion-stacks-roundtrip-isolated.json"
	check(run.save_to(path), "A partial recipe stack can be saved with its identity markers")
	var restored := Run.new()
	check(restored.load_from(path), "A partial recipe stack passes real load validation")
	if restored.state.has("battle"):
		var loaded: Dictionary = restored.state.battle
		check(loaded.fusion_stacks[0][0].inherited and loaded.fusion_stacks[0][0].paid_energy == 1, "Save/load preserves inherited marker and paid cost")
		check(loaded.hand.size() + FusionStacks.overlay_count(loaded) <= 8, "Saved overlays retain reserved hand space")
		var completed: Dictionary = restored.fusion_drop_hand(0, 0)
		check(completed.success and loaded.board[0].id == "token_king_slime" and loaded.exiled_inherited.count(true) == 1, "Inherited overlay is exiled exactly once when the recipe completes")
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	stored.battle.fusion_stacks[0][0].paid_energy = 99
	check(not Validation.valid_state(stored), "Invalid paid energy in a staged overlay is rejected")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _test_spare_and_death_flush() -> void:
	var dead := fresh(9315)
	var dead_battle: Dictionary = dead.state.battle
	dead_battle.board[0] = dead.unit("red_slime")
	set_hand(dead, ["token_gel"])
	check(dead.fusion_drop_hand(0, 0).success, "A pending overlay is prepared before a death result")
	dead.state.hp = 0
	check(dead.check_result() and dead.state.phase == "ending" and dead_battle.hand == ["token_gel"] and dead_battle.fusion_stacks[0].is_empty(), "Death result returns pending fusion materials before ending")
	var spared := fresh(9316)
	var spared_battle: Dictionary = spared.state.battle
	var calamitas_index := 0
	for index in range(Catalog.BOSSES.size()):
		if Catalog.BOSSES[index].id == "calamitas": calamitas_index = index
	spared.state.stage = calamitas_index
	spared_battle.boss = true
	spared_battle.boss_id = "calamitas"
	spared_battle.can_spare = true
	spared_battle.board[0] = spared.unit("red_slime")
	set_hand(spared, ["token_gel"])
	check(spared.fusion_drop_hand(0, 0).success, "A pending overlay is prepared before sparing Calamitas")
	check(spared.spare_final() and spared.state.phase == "boss_reward" and spared_battle.hand == ["token_gel"] and spared_battle.fusion_stacks[0].is_empty(), "Sparing Calamitas flushes pending materials before its phase transition")

func _test_legacy_energy_load_preparation() -> void:
	var run := fresh(9314)
	var current_without_cap: Dictionary = run.state.duplicate(true)
	current_without_cap.battle.erase("energy_cap")
	current_without_cap.battle.energy = 7
	check(not Validation.valid_state(current_without_cap), "Current saves cannot bypass the six-point cap by omitting its field")
	var malformed_lane: Dictionary = run.state.duplicate(true)
	malformed_lane.battle.erase("fusion_stacks")
	malformed_lane.battle.lane_count = 1000000000
	FusionStacks.migrate_battle(malformed_lane.battle)
	check(not malformed_lane.battle.has("fusion_stacks") and not Validation.valid_state(malformed_lane), "Malformed lane counts are rejected without allocating an attacker-sized stack array")
	var path := "user://fusion-legacy-energy-isolated.json"
	check(run.save_to(path), "Energy migration fixture saves in the current schema")
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	stored.battle.energy_cap = 12
	stored.battle.energy = 9
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(stored))
	file.close()
	var restored := Run.new()
	check(restored.load_from(path) and restored.state.battle.energy_cap == 6 and restored.state.battle.energy == 6, "A valid historical energy ceiling is normalized before current validation")
	stored = JSON.parse_string(FileAccess.get_file_as_string(path))
	stored.battle.erase("energy_cap")
	stored.battle.energy = 3
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(stored))
	file.close()
	var no_cap := Run.new()
	check(no_cap.load_from(path) and no_cap.state.battle.energy_cap == 6 and no_cap.state.battle.energy == 3,
		"A legacy save without an explicit cap infers its original turn-based ceiling before validation")
	stored.battle.energy_cap = 12
	stored.battle.energy = 13
	var before := stored.duplicate(true)
	check(not Energy.prepare_for_load(stored.battle) and stored.battle == before.battle, "Invalid historical energy is rejected atomically before normalization")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

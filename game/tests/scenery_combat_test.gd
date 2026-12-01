extends SceneTree
## Real Run-path tests for deterministic forest scenery and death rewards.

const Run = preload("res://scripts/run.gd")
const Catalog = preload("res://scripts/catalog.gd")
const SaveValidation = preload("res://scripts/save_validation.gd")
const QA_SAVE := "user://scenery_combat_fixture.json"
const SEED_CANDIDATES := [61031, 61032, 61033, 61034, 61035, 61036, 61037, 61038, 61039, 61040, 61041, 61042, 61043, 61044, 61045, 61046, 61047, 61048, 61049, 61050]

var checks := 0
var failures := 0
var _mixed_stage_run

func _initialize() -> void:
	_cleanup_save()
	_test_regular_stages_and_saved_layout()
	_test_flying_targets_and_one_time_mining()
	_test_boss_has_no_forest()
	_cleanup_save()
	print("SCENERY COMBAT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func _run_with_forest(stage: int, lanes: int):
	# Fixed, bounded seed candidates keep this search deterministic and small.
	for seed in SEED_CANDIDATES:
		var candidate := Run.new()
		if not candidate.new_run(int(seed)):
			continue
		candidate.state.stage = stage
		if not candidate.start_battle(false, lanes):
			continue
		var contents: Array = candidate.state.battle.get("scenery_units", [])
		if not contents.is_empty():
			return candidate
	return null

func _test_regular_stages_and_saved_layout() -> void:
	var four_lane_run = _run_with_forest(0, 4)
	_mixed_stage_run = four_lane_run
	check(four_lane_run != null, "A reproducible first-stage regular battle can open a forest template in four lanes.")
	if four_lane_run == null:
		return
	var battle: Dictionary = four_lane_run.state.battle
	var template_id: String = str(battle.scenery_template)
	var opening_layout: Array = battle.scenery_units.duplicate(true)
	print("SCENERY FIXTURE SEED: ", four_lane_run.state.seed, " / stage 0 / 4 lanes / ", template_id)
	var rng_before_save: int = four_lane_run.rng.state
	check(template_id in ["forest_edge", "old_growth", "fallen_path", "rocky_glade"], "The reproducible opening stores one of the four forest layouts.")
	check(four_lane_run.save_to(QA_SAVE), "The authoritative forest opening can be saved.")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(QA_SAVE))
	check(SaveValidation.valid_state(parsed), "The saved opening template passes full run-state validation.")
	var restored := Run.new()
	check(restored.load_from(QA_SAVE), "Loading the saved opening does not require a new template roll.")
	if not restored.state.get("battle", {}).is_empty():
		check(restored.state.battle.scenery_template == template_id and restored.state.battle.scenery_units == opening_layout, "Save/load preserves the exact opening scenery template and lane positions.")
		check(restored.rng.state == rng_before_save, "Loading a saved opening preserves the post-generation authoritative RNG state.")
	var five_lane_run = _run_with_forest(1, 5)
	check(five_lane_run != null, "A later-stage ordinary battle can open a forest template in five lanes.")
	if five_lane_run != null:
		for item in five_lane_run.state.battle.scenery_units:
			check(int(item.lane) >= 0 and int(item.lane) < 5, "The later-stage five-lane forest layout stays in bounds.")

func _test_flying_targets_and_one_time_mining() -> void:
	var run = _mixed_stage_run
	check(run != null, "A forest battle is available for real combat-path checks.")
	if run == null:
		return
	var battle: Dictionary = run.state.battle
	var tree_lane := -1
	var stone_lane := -1
	for item in battle.scenery_units:
		if item.id == "scenery_tree": tree_lane = int(item.lane)
		elif item.id == "scenery_stone": stone_lane = int(item.lane)
	# Supplement a duplicate-type template in the isolated battle fixture so both
	# real Catalog scene units traverse the same Run combat/death entry points.
	if tree_lane < 0 or stone_lane < 0:
		for lane in range(battle.enemy.size()):
			if battle.enemy[lane] != null:
				continue
			var id := "scenery_tree" if tree_lane < 0 else "scenery_stone"
			battle.enemy[lane] = run.unit(id, false)
			battle.scenery_units.append({"lane": lane, "id": id})
			if id == "scenery_tree": tree_lane = lane
			else: stone_lane = lane
			if tree_lane >= 0 and stone_lane >= 0:
				break
	check(tree_lane >= 0 and stone_lane >= 0, "The combat fixture has one real tree and one real stone obstacle.")
	if tree_lane < 0 or stone_lane < 0:
		return
	var deck_before: Array = run.state.deck.duplicate()
	battle.energy = 3
	var tree_flyer: Dictionary = run.unit("eye", true)
	tree_flyer.atk = 1
	battle.board[tree_lane] = tree_flyer
	run.apply_entry("board", tree_lane)
	var stone_flyer: Dictionary = run.unit("eye", true)
	stone_flyer.atk = 1
	battle.board[stone_lane] = stone_flyer
	run.apply_entry("board", stone_lane)
	var boss_hp_before: int = int(battle.enemy_hp)
	run._resolve_side_attacks("board")
	check(int(battle.enemy[tree_lane].hp) == 2 and int(battle.enemy[stone_lane].hp) == 4, "Flying attackers strike the tree and stone through Run's actual lane attack resolver.")
	check(int(battle.enemy_hp) == boss_hp_before, "Scenery blocks flying attacks from directly damaging the Boss or enemy life.")
	battle.enemy[tree_lane].hp = 1
	battle.enemy[stone_lane].hp = 1
	check(not run.capture(tree_lane) and not run.capture(stone_lane), "Neither scenery type can be captured even at capture-ready health.")
	check(run.state.deck == deck_before and not Catalog.is_collectible("scenery_tree") and not Catalog.is_collectible("scenery_stone"), "Scenery never enters the permanent deck.")
	var ore_before: int = int(run.state.ore)
	run.kill_unit("enemy", tree_lane)
	check(int(run.state.ore) == ore_before + 1, "The Run death resolver grants one ore when a tree dies.")
	run.kill_unit("enemy", tree_lane)
	check(int(run.state.ore) == ore_before + 1, "A second kill on an empty tree lane cannot duplicate its ore reward.")
	run.kill_unit("enemy", stone_lane)
	check(int(run.state.ore) == ore_before + 4, "The Run death resolver grants three ore when a stone dies.")
	check(run.state.deck == deck_before, "Killing either scenery card leaves the permanent deck unchanged.")

func _test_boss_has_no_forest() -> void:
	var run := Run.new()
	check(run.new_run(61031), "A deterministic run starts for the Boss scenery check.")
	check(run.start_battle(true, 5), "A five-lane Boss battle starts in isolation.")
	var battle: Dictionary = run.state.battle
	var found_scenery := false
	for side in ["board", "enemy"]:
		for card in battle.get(side, []):
			if card is Dictionary and Catalog.is_scenery(str(card.get("id", ""))):
				found_scenery = true
	check(not found_scenery and battle.get("scenery_units", []).is_empty(), "Boss battles never generate forest cards or saved scenery placements.")

func _cleanup_save() -> void:
	for path in [QA_SAVE, QA_SAVE + ".tmp"]:
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			if error != OK:
				push_error("Could not remove isolated scenery test save: " + path)

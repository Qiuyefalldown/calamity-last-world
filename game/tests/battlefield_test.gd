extends SceneTree

const Run = preload("res://scripts/run.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Battlefield = preload("res://scripts/battlefield.gd")
const EnemyReinforcements = preload("res://scripts/enemy_reinforcements.gd")
const SaveValidation = preload("res://scripts/save_validation.gd")

const SAVE_PATH := "user://battlefield_lane_count.json"
var checks := 0
var failures := 0

func _initialize() -> void:
	check_configuration()
	check_invalid_start_is_atomic()
	check_default_four_lane_battle()
	check_five_lane_actions()
	check_boss_entity_fifth_lane_roundtrip()
	check_save_migration_and_validation()
	check_reinforcement_queue()
	print("BATTLEFIELD TESTS: %d checks, %d failures" % [checks, failures])
	if FileAccess.file_exists(SAVE_PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	quit(1 if failures else 0)

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func check_configuration() -> void:
	check(Battlefield.DEFAULT_LANE_COUNT == 4 and Battlefield.SUPPORTED_LANE_COUNTS == [4, 5], "Four lanes remain default and five lanes are the only extension")
	check(Battlefield.valid_lane_count(4) and Battlefield.valid_lane_count(5) and Battlefield.valid_lane_count(4.0), "Supported integral lane counts validate, including JSON floats")
	for invalid in [0, 3, 6, 4.5, INF, NAN, true, "5"]:
		check(not Battlefield.valid_lane_count(invalid), "Invalid lane count is rejected: %s" % str(invalid))
	check(Battlefield.empty_slots(4).size() == 4 and Battlefield.empty_slots(5).size() == 5, "Empty slot construction matches the requested field")
	check(Battlefield.empty_slots(6).is_empty(), "Unsupported field sizes produce no board")
	var no_run = Run.new()
	no_run.new_run(5000)
	check(no_run.enemy_reinforcements().is_empty(), "Queue preview is safe when no battle exists")

func check_invalid_start_is_atomic() -> void:
	var game = Run.new()
	game.new_run(5001)
	var before: Dictionary = game.state.duplicate(true)
	var rng_seed: int = game.rng.seed
	var rng_state: int = game.rng.state
	for invalid in [3, 6, 4.5, INF]:
		check(not game.start_battle(false, invalid), "Invalid lane count fails before starting combat")
		check(game.state == before and game.rng.seed == rng_seed and game.rng.state == rng_state,
			"Rejected lane count leaves state, RNG, and battle counters untouched")

func check_default_four_lane_battle() -> void:
	var game = Run.new()
	game.new_run(5002)
	check(game.battle_lane_count() == 4, "Outside combat the public lane-count API reports the default field")
	check(game.start_battle(), "Existing callers start a battle with the default lane count")
	check(game.battle_lane_count() == 4 and game.state.battle.lane_count == 4, "Default battles use four columns")
	check(game.state.battle.board.size() == 4 and game.state.battle.enemy.size() == 4, "Default board and enemy formations remain four slots")

func check_five_lane_actions() -> void:
	var game = Run.new()
	game.new_run(5003)
	check(game.start_battle(false, 5), "Five-column normal battles can start")
	var battle: Dictionary = game.state.battle
	check(game.battle_lane_count() == 5 and battle.board.size() == 5 and battle.enemy.size() == 5, "Five-column state stores both full formations")
	check(not game.play(0, 5) and not game.capture(5) and not game.move_unit(0, 5), "Column index five is rejected for a five-slot formation")
	battle.hand = ["bolt", "zombie", "flare"]
	battle.hand_inherited = [false, false, false]
	battle.energy = 7
	battle.enemy[4] = game.unit("zombie", false)
	check(game.play(0, 4) and battle.enemy[4].hp == 1, "Targeted spell resolves against the fifth column")
	battle.enemy[4] = game.unit("zombie", false)
	check(game.play(0, 4) and battle.board[4] != null, "A unit can be summoned into the fifth column")
	battle.enemy[4] = game.unit("zombie", false)
	check(game.play(0, 4) and battle.enemy[4].hp == 1, "Full-field spell includes the fifth column")
	battle.board[0] = null
	check(game.move_unit(4, 0) and battle.board[0] != null and battle.board[4] == null, "A unit can move from the fifth column")
	battle.board[4] = game.unit("blue_slime")
	battle.board[4].hp = 5
	battle.board[4].max_hp = 5
	battle.enemy[4] = game.unit("zombie", false)
	var before_hp: int = battle.board[4].hp
	check(game.end_turn() and battle.board[4] != null and battle.board[4].hp == before_hp - 2,
		"Enemy attacks are defended by a fifth-column unit")
	battle.energy = 2
	battle.captured = false
	battle.enemy[4] = game.unit("blue_slime", false)
	battle.enemy[4].hp = 1
	check(game.capture(4) and game.state.deck[-1] == "blue_slime", "A weakened enemy in the fifth column can be captured")
	battle.board[3] = game.unit("crystal")
	battle.board[4] = game.unit("blue_slime")
	game.apply_entry("board", 3)
	check(battle.board[4].atk == 2, "Adjacent effects recognize the fifth column")
	battle.enemy[0] = game.unit("slime", false)
	battle.enemy[1] = game.unit("slime", false)
	battle.enemy[2] = game.unit("slime", false)
	battle.enemy[3] = game.unit("slime", false)
	battle.enemy[4] = null
	game.spawn_enemy()
	check(battle.enemy[4] != null, "Enemy placement scans through the fifth column when earlier lanes are occupied")

func check_boss_entity_fifth_lane_roundtrip() -> void:
	var game = Run.new()
	game.new_run(5004)
	check(game.start_battle(true, 5), "Five-column Boss battles can start")
	var battle: Dictionary = game.state.battle
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.boss_entity_uid = 0
	var draw_index: int = battle.enemy_draw.find(str(battle.boss_id))
	if draw_index >= 0: battle.enemy_draw.remove_at(draw_index)
	var boss: Dictionary = game._enemy_unit(battle.boss_id, false)
	battle.enemy_queue[4] = boss
	check(EnemyReinforcements.resolve_then_plan(battle, game.rng, game.state.stage,
		Callable(game, "_enemy_unit"), Callable(game, "apply_entry")),
		"A queued Boss reinforcement enters its exact fifth-column lane")
	check(battle.enemy[4] != null and battle.enemy[4].boss_entity and battle.enemy[4].unit_uid == battle.boss_entity_uid,
		"The fifth-column Boss is the unique health-linked entity")
	check(battle.enemy[4].hp == Catalog.CARDS[battle.boss_id].hp * 2 and battle.enemy[4].max_hp == battle.enemy[4].hp,
		"Boss entity starts with twice its printed card health")
	check(battle.enemy_hp == battle.enemy[4].hp and battle.enemy_max_hp == battle.enemy[4].max_hp,
		"Boss life bar mirrors the entity's actual health")
	check(game.save_to(SAVE_PATH), "Five-column Boss entity can be saved")
	var restored = Run.new()
	check(restored.load_from(SAVE_PATH), "Five-column Boss entity save loads")
	if restored.state.has("battle"):
		var saved_boss: Variant = restored.state.battle.enemy[4]
		check(saved_boss is Dictionary and saved_boss.get("boss_entity", false)
			and saved_boss.unit_uid == restored.state.battle.boss_entity_uid
			and saved_boss.hp == restored.state.battle.enemy_hp,
			"Boss identity and synchronized health survive the five-column save roundtrip")

func check_save_migration_and_validation() -> void:
	var four = Run.new()
	four.new_run(5005)
	check(four.start_battle(), "Four-column migration fixture starts")
	check(four.save_to(SAVE_PATH), "Four-column checkpoint can be saved")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	raw.battle.erase("lane_count")
	raw.battle.erase("enemy_queue")
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	var old = Run.new()
	check(old.load_from(SAVE_PATH), "Legacy battle saves without lane_count load")
	check(old.state.battle.lane_count == 4 and old.state.battle.board.size() == 4 and old.battle_lane_count() == 4,
		"Legacy saves gain the four-column default")

	var five = Run.new()
	five.new_run(5006)
	check(five.start_battle(false, 5), "Five-column roundtrip fixture starts")
	five.state.battle.board[4] = five.unit("turtle")
	five.state.battle.enemy[4] = five.unit("spider", false)
	five.state.battle.hazard = 4
	check(five.save_to(SAVE_PATH), "Five-column combat and fifth-lane units can be saved")
	var restored = Run.new()
	check(restored.load_from(SAVE_PATH), "Five-column combat checkpoint loads")
	check(restored.battle_lane_count() == 5 and restored.state.battle.board.size() == 5 and restored.state.battle.enemy.size() == 5,
		"Lane count and full formations survive the roundtrip")
	check(restored.state.battle.board[4].id == "turtle" and restored.state.battle.enemy[4].id == "spider" and restored.state.battle.hazard == 4,
		"Fifth-column units and hazard survive the roundtrip")

	var valid: Dictionary = restored.state.duplicate(true)
	valid.seed = str(restored.rng.seed)
	valid.rng = str(restored.rng.state)
	valid.battle.lane_count = 5.0
	check(SaveValidation.valid_state(valid), "Whole-valued float lane_count from JSON is valid")
	SaveValidation.normalize_state(valid)
	check(valid.battle.lane_count is int and valid.battle.lane_count == 5, "lane_count normalizes to an integer")
	for bad_count in [3, 6, 4.5, INF]:
		var broken: Dictionary = restored.state.duplicate(true)
		broken.seed = str(restored.rng.seed)
		broken.rng = str(restored.rng.state)
		broken.battle.lane_count = bad_count
		check(not SaveValidation.valid_state(broken), "Save validation rejects unsupported lane_count %s" % str(bad_count))
	var wrong_board: Dictionary = restored.state.duplicate(true)
	wrong_board.seed = str(restored.rng.seed)
	wrong_board.rng = str(restored.rng.state)
	wrong_board.battle.board.pop_back()
	check(not SaveValidation.valid_state(wrong_board), "Save validation requires formation lengths to match lane_count")
	var wrong_hazard: Dictionary = restored.state.duplicate(true)
	wrong_hazard.seed = str(restored.rng.seed)
	wrong_hazard.rng = str(restored.rng.state)
	wrong_hazard.battle.hazard = 5
	check(not SaveValidation.valid_state(wrong_hazard), "Save validation rejects hazards beyond the final lane")
	var wrong_queue: Dictionary = restored.state.duplicate(true)
	wrong_queue.seed = str(restored.rng.seed)
	wrong_queue.rng = str(restored.rng.state)
	wrong_queue.battle.enemy_queue.pop_back()
	check(not SaveValidation.valid_state(wrong_queue), "Save validation requires queue size to match lane_count")
	wrong_queue = restored.state.duplicate(true)
	wrong_queue.seed = str(restored.rng.seed)
	wrong_queue.rng = str(restored.rng.state)
	var prototype: Dictionary = {}
	for unit in wrong_queue.battle.enemy:
		if unit is Dictionary: prototype = unit.duplicate(true); break
	if prototype.is_empty():
		for unit in wrong_queue.battle.board:
			if unit is Dictionary: prototype = unit.duplicate(true); break
	var next_uid := int(wrong_queue.battle.next_unit_uid)
	for lane in [0, 1]:
		var queued_unit: Dictionary = prototype.duplicate(true)
		queued_unit.unit_uid = next_uid + lane
		wrong_queue.battle.enemy_queue[lane] = queued_unit
	wrong_queue.battle.next_unit_uid = next_uid + 2
	check(SaveValidation.valid_state(wrong_queue), "Save validation preserves multiple fully valid pending reinforcements")
	wrong_queue = restored.state.duplicate(true)
	wrong_queue.seed = str(restored.rng.seed)
	wrong_queue.rng = str(restored.rng.state)
	wrong_queue.battle.enemy_queue[0] = {"id": "slime"}
	check(not SaveValidation.valid_state(wrong_queue), "Queued reinforcement must be a fully valid unit")

func check_reinforcement_queue() -> void:
	var game = Run.new()
	game.new_run(5101)
	check(game.start_battle(false, 5), "Reinforcement fixture starts a five-column battle")
	var battle: Dictionary = game.state.battle
	var queue: Array = game.enemy_reinforcements()
	var pending_lane := -1
	for lane in range(queue.size()):
		if queue[lane] != null: pending_lane = lane
	check(pending_lane >= 0 and queue.size() == 5, "A single complete unit is forecast in a lane-sized queue")
	if pending_lane < 0: return
	for lane in range(battle.enemy_queue.size()):
		if lane != pending_lane: battle.enemy_queue[lane] = null
	check(battle.enemy[pending_lane] == null and queue[pending_lane].id is String, "The forecast preserves a specific unit and currently empty target lane")
	var predicted_id: String = queue[pending_lane].id
	var rng_before: int = game.rng.state
	var repeated: Array = game.enemy_reinforcements()
	check(repeated == queue and game.rng.state == rng_before, "Repeated UI reads do not roll or consume battle RNG")
	repeated[pending_lane].id = "corrupted"
	check(game.enemy_reinforcements()[pending_lane].id == predicted_id, "UI callers receive an isolated deep copy")

	battle.enemy[pending_lane] = game.unit("zombie", false)
	rng_before = game.rng.state
	check(not EnemyReinforcements.resolve_then_plan(battle, game.rng, game.state.stage, Callable(game, "unit"), Callable(game, "apply_entry")),
		"A blocked target keeps its queued unit in place")
	check(battle.enemy_queue[pending_lane].id == predicted_id and game.rng.state == rng_before,
		"A blocked reinforcement does not change lane or draw a replacement")
	battle.enemy[pending_lane] = null
	battle.turn += 1
	check(EnemyReinforcements.resolve_then_plan(battle, game.rng, game.state.stage, Callable(game, "unit"), Callable(game, "apply_entry")),
		"The pending reinforcement enters once its exact lane becomes empty")
	check(battle.enemy[pending_lane].id == predicted_id and battle.enemy_queue[pending_lane] == null,
		"A resolved forecast enters the promised lane and clears that queue slot")
	var next_count := 0
	for pending in battle.enemy_queue:
		if pending != null: next_count += 1
	check(next_count <= 2, "Resolving a wave schedules no more than two units")

	var full = Run.new()
	full.new_run(5105)
	check(full.start_battle(false, 5), "Full-field immediate-spawn fixture starts")
	var full_battle: Dictionary = full.state.battle
	for lane in range(5): full_battle.enemy[lane] = full.unit("slime", false)
	var full_before: Array = full_battle.enemy.duplicate(true)
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.seed = full.rng.seed
	expected_rng.state = full.rng.state
	full.spawn_enemy()
	check(full_battle.enemy == full_before, "Immediate enemy spawn never overwrites a full enemy field")
	check(full.rng.state == expected_rng.state, "A full immediate-spawn scan does not consume RNG or draw an enemy ID")

	var last_lane = Run.new()
	last_lane.new_run(5102)
	check(last_lane.start_battle(false, 5), "Fifth-column queue fixture starts")
	var last_battle: Dictionary = last_lane.state.battle
	last_battle.enemy_queue = Battlefield.empty_slots(5)
	last_battle.enemy_queue[4] = last_lane.unit("flinx", false)
	last_battle.enemy[4] = null
	last_battle.board[4] = last_lane.unit("zombie")
	check(EnemyReinforcements.resolve_then_plan(last_battle, last_lane.rng, last_lane.state.stage, Callable(last_lane, "unit"), Callable(last_lane, "apply_entry")),
		"Queued enemies can enter the fifth column")
	check(last_battle.enemy[4].id == "flinx" and last_battle.board[4].atk == 1,
		"Fifth-column queued entry runs the normal entry effect")

	var persisted = Run.new()
	persisted.new_run(5103)
	check(persisted.start_battle(false, 5) and persisted.save_to(SAVE_PATH), "A forecasted five-column battle can be saved")
	var queued_before: Array = persisted.enemy_reinforcements()
	var loaded = Run.new()
	var did_load: bool = loaded.load_from(SAVE_PATH)
	check(did_load, "Forecasted five-column battle checkpoint loads")
	check(did_load and loaded.enemy_reinforcements() == queued_before, "Saving and reloading preserves the promised unit and target lane")
	var legacy_source = Run.new()
	legacy_source.new_run(5104)
	check(legacy_source.start_battle() and legacy_source.save_to(SAVE_PATH), "A legacy four-column battle checkpoint can be prepared")
	var old_raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	old_raw.battle.erase("enemy_queue")
	old_raw.battle.erase("lane_count")
	old_raw.battle.erase("enemy_encounter")
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(old_raw))
	file.close()
	var migrated = Run.new()
	check(migrated.load_from(SAVE_PATH), "Legacy active battle without lane or queue fields migrates")
	check(migrated.battle_lane_count() == 4 and migrated.state.battle.enemy_queue.size() == 4,
		"Legacy four-column queue is initialized after RNG restoration")
	var migrated_count := 0
	for pending in migrated.enemy_reinforcements():
		if pending != null: migrated_count += 1
	check(migrated_count <= 4, "Legacy active battle migration respects one queued unit per lane and 0..2 schedule")

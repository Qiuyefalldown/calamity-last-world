extends SceneTree

const EnemyReinforcements = preload("res://scripts/enemy_reinforcements.gd")
const Encounters = preload("res://scripts/enemy_encounters.gd")
const Catalog = preload("res://scripts/catalog.gd")
const SaveValidation = preload("res://scripts/save_validation.gd")
const Run = preload("res://scripts/run.gd")
const SAVE_PATH := "user://enemy_waves_roundtrip.json"
var checks := 0
var failures := 0
var uid := 1
var entry_lanes: Array[int] = []

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	check(Encounters.POOLS.size() == 8 and Encounters.PATTERNS.size() == 8, "All eight regions define pools and two schedules")
	for stage in range(8):
		var pool := Encounters.cards(stage)
		check(not pool.is_empty() and Encounters.pattern_count(stage) == 2, "Region %d has a base pool and two schedules" % stage)
		for id in pool:
			check(Catalog.CARDS.has(id) and Catalog.CARDS[id].get("effect", "") == "" and not Catalog.is_token(id) and not Catalog.is_scenery(id) and not Catalog.CARDS[id].get("boss", false) and not Catalog.CARDS[id].get("temporary", false), "Region %d pool contains only ordinary units (%s)" % [stage, id])
		for p in range(2):
			var pattern := Encounters.pattern(stage, p)
			check(pattern.size() == 6 and pattern.all(func(v): return v is int and v >= 0 and v <= 2), "Region %d schedule %d uses 0..2 waves" % [stage, p])
	check(Encounters.cards(0).has("sand_elemental") and Encounters.cards(5).has("cloud_elemental"), "Regional elementals use ordinary unit IDs")
	_test_determinism_and_idempotence()
	_test_arrival_snapshot_and_occupancy()
	_test_open_lane_priority()
	_test_save_roundtrip()
	_test_insert_atomicity()
	print("enemy_waves_test: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _test_determinism_and_idempotence() -> void:
	var a := _battle(5, 5)
	var b := _battle(5, 5)
	a.enemy_encounter = {"version":1,"stage":5,"pattern":0,"planned_turn":0}
	b.enemy_encounter = a.enemy_encounter.duplicate()
	var ra := _rng(101)
	var rb := _rng(101)
	EnemyReinforcements.initialize_deck(a, ra, 5)
	EnemyReinforcements.initialize_deck(b, rb, 5)
	check(a.enemy_draw == b.enemy_draw, "Same seed yields same region deck")
	var before: int = a.enemy_draw.size()
	check(not EnemyReinforcements.plan_next(a, ra, 5, Callable(self, "_make_unit")), "A template gap schedules zero cards")
	check(a.enemy_draw.size() == before and _pending(a) == 0, "Zero-card wave does not consume deck")
	var empty_turn_rng_state := ra.state
	check(not EnemyReinforcements.plan_next(a, ra, 5, Callable(self, "_make_unit")) and ra.state == empty_turn_rng_state, "Repeated planning is idempotent, including an empty wave")
	a.turn = 2
	check(EnemyReinforcements.plan_next(a, ra, 5, Callable(self, "_make_unit")), "A double wave is planned on its scheduled turn")
	var planned := _queue_ids(a)
	check(_pending(a) == 2 and a.enemy_draw.size() == before - 2, "Two forecast units are consumed into separate lanes")
	var draw_state := ra.state
	check(not EnemyReinforcements.plan_next(a, ra, 5, Callable(self, "_make_unit")) and ra.state == draw_state and _queue_ids(a) == planned, "Repeated double-wave planning leaves queue and RNG unchanged")
	check(EnemyReinforcements.forecast_info(a).queued == 2 and EnemyReinforcements.scheduled_count(a) == 2, "Forecast query reports pending queue and current template count")

func _test_arrival_snapshot_and_occupancy() -> void:
	var b := _battle(4, 1)
	b.enemy_encounter = {"version":1,"stage":0,"pattern":0,"planned_turn":1}
	b.enemy[0] = _make_unit("zombie", false)
	b.enemy_queue[0] = _make_unit("yellow_slime", false)
	b.enemy_queue[1] = _make_unit("flinx", false)
	b.enemy_queue[2] = _make_unit("sand_elemental", false)
	b.turn = 2
	var rng := _rng(44)
	entry_lanes.clear()
	check(EnemyReinforcements.resolve_then_plan(b, rng, 0, Callable(self, "_make_unit"), Callable(self, "_apply_entry")), "Free queue columns arrive while a blocked column remains pending")
	check(b.enemy[0].id == "zombie" and b.enemy_queue[0].id == "yellow_slime", "Occupied column is never overwritten and pending remains")
	check(b.enemy[1].id == "flinx" and b.enemy[2].id == "sand_elemental" and entry_lanes == [1, 2], "Snapshot arrivals resolve left-to-right and trigger entry only upon placement")
	check(not b.enemy_queue[0].has("collapse_turn"), "Waiting slime does not start its entry collapse timer")
	var live_run = Run.new()
	live_run.new_run(20261102)
	live_run.start_battle(false, 4)
	var live: Dictionary = live_run.state.battle
	for lane in range(4): live.enemy[lane] = null; live.enemy_queue[lane] = null; live.board[lane] = null
	live.turn = 2
	live.enemy_queue[0] = live_run.unit("yellow_slime", false)
	live.enemy_queue[1] = live_run.unit("sand_elemental", false)
	check(not live.enemy_queue[0].has("collapse_turn") and live.board[1] == null, "Real queued slime and sand elemental have no pre-arrival effects")
	EnemyReinforcements.resolve_then_plan(live, live_run.rng, 0, Callable(live_run, "unit"), Callable(live_run, "apply_entry"))
	check(int(live.enemy[0].get("collapse_turn", -1)) == 3, "Real slime collapse timer starts on entry")
	check(live.board[1] is Dictionary and live.board[1].id == "token_sandstorm", "Real sand elemental creates its opposing lane storm on entry")
	var four := _battle(4, 3)
	var five := _battle(5, 3)
	four.enemy_encounter = {"version":1,"stage":3,"pattern":0,"planned_turn":0}
	five.enemy_encounter = {"version":1,"stage":3,"pattern":0,"planned_turn":0}
	var r4 := _rng(900)
	var r5 := _rng(900)
	EnemyReinforcements.plan_next(four, r4, 3, Callable(self, "_make_unit"))
	EnemyReinforcements.plan_next(five, r5, 3, Callable(self, "_make_unit"))
	check(_pending(four) <= 4 and _pending(five) <= 5, "Four- and five-lane fields bound queue capacity")

func _test_open_lane_priority() -> void:
	var b := _battle(4, 3)
	b.enemy_encounter = {"version":1,"stage":3,"pattern":0,"planned_turn":0}
	for lane in [0, 2, 3]: b.enemy[lane] = _make_unit("zombie", false)
	var rng := _rng(118)
	check(EnemyReinforcements.plan_next(b, rng, 3, Callable(self, "_make_unit")), "A two-unit wave schedules with one current field opening")
	check(b.enemy_queue[1] != null and _pending(b) == 2, "New predictions use the only open enemy lane before occupied lanes")

func _test_save_roundtrip() -> void:
	var run = Run.new()
	run.new_run(20261101)
	check(run.start_battle(false, 5), "Five-column battle starts")
	var battle: Dictionary = run.state.battle
	check(not battle.has("enemy_hand") and not battle.has("enemy_energy") and not battle.has("enemy_fusion"), "Enemy waves do not create hand, energy, or fusion AI state")
	battle.enemy_queue[1] = run.unit("zombie", false)
	battle.enemy_queue[4] = run.unit("spider", false)
	var saved: Variant = JSON.parse_string(JSON.stringify(run.state))
	check(run.save_to(SAVE_PATH), "Battle with multiple queued units saves through the normal validator")
	var loaded = Run.new()
	check(loaded.load_from(SAVE_PATH), "Multiple queued units load through the normal migration path")
	check(loaded.state.battle.enemy_queue == battle.enemy_queue and loaded.state.battle.enemy_draw == battle.enemy_draw and loaded.state.battle.enemy_encounter == battle.enemy_encounter and loaded.rng.state == run.rng.state, "Full save preserves queue identities, draw pile, encounter plan, and RNG")
	SaveValidation.normalize_state(saved)
	check(saved.battle.enemy_queue[1].unit_uid != saved.battle.enemy_queue[4].unit_uid and saved.battle.enemy_encounter.version == 1, "Queue identities and encounter metadata normalize after load")
	var old_save: Dictionary = run.state.duplicate(true)
	old_save.battle.erase("enemy_encounter")
	old_save.seed = str(old_save.seed)
	old_save.rng = str(old_save.rng)
	var old_roundtrip: Variant = JSON.parse_string(JSON.stringify(old_save))
	check(SaveValidation.valid_battle(old_roundtrip.battle, old_roundtrip, old_roundtrip.phase), "Legacy battle without encounter metadata remains valid")
	check(run.save_to(SAVE_PATH), "Queue checkpoint is ready for a legacy metadata removal test")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	raw.battle.erase("enemy_encounter")
	var legacy_file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	legacy_file.store_string(JSON.stringify(raw))
	legacy_file.close()
	var legacy_loaded = Run.new()
	check(legacy_loaded.load_from(SAVE_PATH), "Legacy checkpoint without encounter metadata loads")
	check(legacy_loaded.state.battle.enemy_queue == run.state.battle.enemy_queue and legacy_loaded.state.battle.enemy_draw == run.state.battle.enemy_draw and legacy_loaded.rng.state == run.rng.state, "Loading a legacy queue does not redraw, replace forecasts, or advance RNG")
	for bad_value in [1.5, INF, -1, 0.25]:
		var bad: Dictionary = run.state.duplicate(true)
		bad.battle.enemy_encounter.planned_turn = bad_value
		var parsed_bad: Variant = bad if is_inf(float(bad_value)) else JSON.parse_string(JSON.stringify(bad))
		check(not SaveValidation.valid_battle(parsed_bad.battle, parsed_bad, parsed_bad.phase), "Invalid nested planned_turn is rejected (%s)" % str(bad_value))
	var wrong_region: Dictionary = run.state.duplicate(true)
	wrong_region.battle.enemy_encounter.stage = 4
	check(not SaveValidation.valid_battle(wrong_region.battle, wrong_region, wrong_region.phase), "Encounter stage must match run stage")
	var boss_run = Run.new()
	boss_run.new_run(20261103)
	boss_run.start_battle(true, 4)
	var boss_battle: Dictionary = boss_run.state.battle
	boss_battle.enemy.fill(null)
	boss_battle.enemy_queue.fill(null)
	boss_battle.boss_entity_uid = 0
	var draw_index: int = boss_battle.enemy_draw.find(str(boss_battle.boss_id))
	if draw_index >= 0: boss_battle.enemy_draw.remove_at(draw_index)
	var entity: Dictionary = boss_run._enemy_unit(str(boss_battle.boss_id), false)
	boss_battle.enemy[0] = entity
	boss_run.damage_unit_direct("enemy", 0, int(entity.hp))
	boss_run.check_result()
	check(boss_run.claim_boss(false), "Boss reward advances to the next region")
	var post_boss: Dictionary = boss_run.state.duplicate(true)
	check(int(post_boss.stage) == 1 and boss_run.save_to(SAVE_PATH), "Completed boss save validates with previous-region encounter metadata")
	var loaded_boss = Run.new()
	check(loaded_boss.load_from(SAVE_PATH) and int(loaded_boss.state.stage) == 1 and loaded_boss.state.battle.enemy_encounter.stage == 0, "Post-boss save roundtrip preserves the previous boss region's encounter metadata")
	if FileAccess.file_exists(SAVE_PATH): DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

func _test_insert_atomicity() -> void:
	var b := _battle(4, 0)
	var rng := _rng(17)
	EnemyReinforcements.initialize_deck(b, rng, 0)
	var before: Array = b.enemy_draw.duplicate()
	var state := rng.state
	check(not EnemyReinforcements.insert_cards(b, ["heal", "zombie"], rng) and b.enemy_draw == before and rng.state == state, "Invalid insertion is atomic and does not consume RNG")
	check(EnemyReinforcements.insert_cards(b, ["baby"], rng), "Ordinary unit can be inserted")
	b.enemy_encounter = {"version":1,"stage":0,"pattern":1,"planned_turn":1}
	b.turn = 2
	var old_queue: Array = b.enemy_queue.duplicate(true)
	EnemyReinforcements.plan_next(b, rng, 0, Callable(self, "_make_unit"))
	check(old_queue != b.enemy_queue, "Insertion does not prevent planning; existing queued previews are independent")

func _battle(lanes: int, stage: int) -> Dictionary:
	var slots: Array = []
	for i in range(lanes): slots.append(null)
	return {"lane_count":lanes,"stage":stage,"turn":1,"enemy":slots.duplicate(),"enemy_queue":slots.duplicate()}

func _make_unit(id: String, _allied: bool = false) -> Dictionary:
	var card := Catalog.card(id)
	card["max_hp"] = int(card.get("hp", 1))
	card["base_atk"] = int(card.get("atk", 0))
	card["unit_uid"] = uid
	uid += 1
	card["statuses"] = {}
	return card

func _apply_entry(_side: String, lane: int) -> void:
	entry_lanes.append(lane)

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

func _pending(battle: Dictionary) -> int:
	var count := 0
	for unit in battle.enemy_queue:
		if unit != null: count += 1
	return count

func _queue_ids(battle: Dictionary) -> Array:
	var ids: Array = []
	for unit in battle.enemy_queue: ids.append(null if unit == null else unit.id)
	return ids

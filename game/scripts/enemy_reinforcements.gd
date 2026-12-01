extends RefCounted
## Region-specific ordinary enemy draw piles and deterministic wave schedules.

const Battlefield = preload("res://scripts/battlefield.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Encounters = preload("res://scripts/enemy_encounters.gd")
const DifficultyRules = preload("res://scripts/difficulty_rules.gd")

static func empty_queue(lane_count: int) -> Array:
	return Battlefield.empty_slots(lane_count)

static func initialize_deck(battle: Dictionary, rng: RandomNumberGenerator, stage: int, boss_id: String = "") -> void:
	if battle.get("enemy_draw") is Array: return
	var deck := Encounters.cards(stage)
	if boss_id != "": deck.append(boss_id)
	_shuffle(deck, rng)
	battle["enemy_draw"] = deck

static func initialize_encounter(battle: Dictionary, stage: int, rng: RandomNumberGenerator) -> void:
	if battle.get("enemy_encounter") is Dictionary: return
	var pattern_index := rng.randi_range(0, Encounters.pattern_count(stage) - 1)
	battle["enemy_encounter"] = {"version": 1, "stage": stage, "pattern": pattern_index, "planned_turn": 0}

static func insert_cards(battle: Dictionary, ids: Array, rng: RandomNumberGenerator) -> bool:
	var current: Variant = battle.get("enemy_draw", [])
	if not current is Array: return false
	var base_size := _base_size(int(battle.get("stage", 0))) if not battle.has("enemy_draw") else 0
	if current.size() + base_size + ids.size() > 1000: return false
	for value in ids:
		if not value is String or not Catalog.CARDS.has(value) or not _is_enemy_unit(value): return false
		if int(battle.get("boss_health_mode", 0)) == DifficultyRules.BOSS_HEALTH_MODE and str(value) == str(battle.get("boss_id", "")): return false
	if ids.is_empty(): return true
	initialize_deck(battle, rng, int(battle.get("stage", 0)))
	if not battle.get("enemy_draw") is Array or battle.enemy_draw.size() + ids.size() > 1000: return false
	battle.enemy_draw.append_array(ids)
	_shuffle(battle.enemy_draw, rng)
	return true

static func spawn_immediate(battle: Dictionary, rng: RandomNumberGenerator, stage: int, make_unit: Callable, apply_entry: Callable) -> bool:
	var available: Array[int] = []
	for lane in range(battle.get("enemy", []).size()):
		if battle.enemy[lane] == null: available.append(lane)
	var target := _choose_lane(available, rng)
	if target < 0: return false
	var id := _draw_enemy_id(battle, rng, stage)
	var created: Variant = make_unit.call(id, false)
	if not created is Dictionary or created.is_empty():
		battle.enemy_draw.append(id)
		return false
	battle.enemy[target] = created
	apply_entry.call("enemy", target)
	return true

static func plan_next(battle: Dictionary, rng: RandomNumberGenerator, stage: int, make_unit: Callable) -> bool:
	if not _valid_queue(battle): return false
	initialize_encounter(battle, stage, rng)
	var encounter: Dictionary = battle.enemy_encounter
	var turn := int(battle.get("turn", 1))
	if int(encounter.get("planned_turn", 0)) == turn: return false
	if int(encounter.get("stage", -1)) != stage: return false
	var pattern := Encounters.pattern(stage, int(encounter.get("pattern", -1)))
	if pattern.is_empty(): return false
	var count := int(pattern[posmod(turn - 1, pattern.size())])
	var free_lanes: Array[int] = []
	var occupied_lanes: Array[int] = []
	for lane in range(battle.enemy_queue.size()):
		if battle.enemy_queue[lane] != null: continue
		if battle.enemy[lane] == null: free_lanes.append(lane)
		else: occupied_lanes.append(lane)
	encounter["planned_turn"] = turn
	var candidates_count := free_lanes.size() + occupied_lanes.size()
	var scheduled := mini(count, candidates_count)
	var spawned_count := 0
	for i in range(scheduled):
		var candidates: Array[int] = free_lanes if not free_lanes.is_empty() else occupied_lanes
		var pick := rng.randi_range(0, candidates.size() - 1)
		var lane := candidates[pick]
		candidates.remove_at(pick)
		var id := _draw_enemy_id(battle, rng, stage)
		var unit: Variant = make_unit.call(id, false)
		if not unit is Dictionary or unit.is_empty():
			# Keep the drawn card recoverable if unit identity allocation fails.
			battle.enemy_draw.append(id)
			break
		battle.enemy_queue[lane] = unit
		spawned_count += 1
	return spawned_count > 0

static func resolve_then_plan(battle: Dictionary, rng: RandomNumberGenerator, stage: int, make_unit: Callable, apply_entry: Callable) -> bool:
	if not _valid_queue(battle): return false
	var arrived := false
	# Snapshot the original wave and process in lane order. Entry effects may fill
	# later lanes, so each target is rechecked immediately before placement.
	var wave_snapshot: Array = battle.enemy_queue.duplicate()
	for lane in range(wave_snapshot.size()):
		var pending: Variant = wave_snapshot[lane]
		if pending == null or battle.enemy[lane] != null: continue
		if not is_same(battle.enemy_queue[lane], pending): continue
		battle.enemy[lane] = pending
		battle.enemy_queue[lane] = null
		arrived = true
		apply_entry.call("enemy", lane)
	plan_next(battle, rng, stage, make_unit)
	return arrived

static func scheduled_count(battle: Dictionary) -> int:
	var encounter: Variant = battle.get("enemy_encounter", {})
	if not encounter is Dictionary: return 0
	var stage := int(encounter.get("stage", -1))
	var pattern := Encounters.pattern(stage, int(encounter.get("pattern", -1)))
	if pattern.is_empty(): return 0
	var turn := int(battle.get("turn", 1))
	return int(pattern[posmod(turn - 1, pattern.size())])

static func forecast_info(battle: Dictionary) -> Dictionary:
	var queued := 0
	for unit in battle.get("enemy_queue", []):
		if unit != null: queued += 1
	var scheduled := scheduled_count(battle)
	return {"scheduled": scheduled, "queued": queued, "planned_turn": int(battle.get("enemy_encounter", {}).get("planned_turn", 0)) if battle.get("enemy_encounter", {}) is Dictionary else 0}

static func _valid_queue(battle: Dictionary) -> bool:
	return battle.has("enemy_queue") and battle.enemy_queue is Array and battle.enemy_queue.size() == int(battle.get("lane_count", 0)) and battle.get("enemy") is Array and battle.enemy.size() == battle.enemy_queue.size()

static func _draw_enemy_id(battle: Dictionary, rng: RandomNumberGenerator, stage: int) -> String:
	initialize_deck(battle, rng, stage)
	if battle.enemy_draw.is_empty(): battle.enemy_draw = _base_deck(rng, stage)
	return str(battle.enemy_draw.pop_back())

static func _is_enemy_unit(id: String) -> bool:
	var card: Dictionary = Catalog.CARDS[id]
	return card.get("effect", "") == ""

static func _base_deck(rng: RandomNumberGenerator, stage: int) -> Array:
	var deck: Array = []
	for id in Encounters.cards(stage): deck.append(id)
	_shuffle(deck, rng)
	return deck

static func _base_size(stage: int) -> int:
	return Encounters.cards(stage).size()

static func _choose_lane(lanes: Array, rng: RandomNumberGenerator) -> int:
	if lanes.is_empty(): return -1
	return int(lanes[rng.randi_range(0, lanes.size() - 1)])

static func _shuffle(cards: Array, rng: RandomNumberGenerator) -> void:
	for i in range(cards.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var value = cards[i]
		cards[i] = cards[j]
		cards[j] = value

extends RefCounted
## Run-scoped counters and validation for the expedition history stored in Profile.

const Catalog = preload("res://scripts/catalog.gd")
const Inheritance = preload("res://scripts/inheritance.gd")
const MAX_COUNT := 1000000
const ENDINGS := ["烛火熄灭", "旅人离席", "无瑕的实验", "未被写完的世界", "灰烬里的房子", "金色继承人", "残页守望者"]

static func empty_stats() -> Dictionary:
	return {"played": {}, "upgraded": {}, "acquired": {}, "discarded": {}, "boss_battles": 0, "normal_battles": 0, "stages": []}

static func ensure_stats(state: Dictionary) -> void:
	if not state.has("run_id") or not state.run_id is String or state.run_id.is_empty():
		state["run_id"] = "run-%d-%d" % [Time.get_unix_time_from_system(), randi()]
	if not state.has("started_at") or not integer_in_range(state.started_at, 0, 10000000000): state["started_at"] = int(Time.get_unix_time_from_system())
	var seconds: Variant = state.get("valid_seconds", 0)
	if not _valid_seconds(seconds): seconds = 0
	state["valid_seconds"] = seconds
	if not state.get("stats") is Dictionary:
		state["stats"] = empty_stats()
		return
	var stats: Dictionary = state.stats
	for key in ["played", "upgraded", "acquired", "discarded"]:
		if not stats.get(key) is Dictionary: stats[key] = {}
	for key in ["boss_battles", "normal_battles"]:
		if not stats.has(key): stats[key] = 0
	if not stats.get("stages") is Array: stats["stages"] = []

static func add_seconds(state: Dictionary, seconds: float) -> void:
	ensure_stats(state)
	if not is_finite(seconds) or seconds <= 0.0: return
	state.valid_seconds = clampf(float(state.valid_seconds) + seconds, 0.0, 31536000.0)

static func validate_state(state: Dictionary) -> bool:
	if state.has("run_id") and (not state.run_id is String or state.run_id.is_empty() or state.run_id.length() > 128): return false
	if state.has("started_at") and not integer_in_range(state.started_at, 0, 10000000000): return false
	if state.has("valid_seconds") and not _valid_seconds(state.valid_seconds): return false
	if not state.has("stats"): return true
	var stats: Variant = state.stats
	if not stats is Dictionary or stats.size() != 7: return false
	for key in ["played", "upgraded", "acquired", "discarded"]:
		if not stats.has(key) or not valid_counter_map(stats[key]): return false
	for key in ["boss_battles", "normal_battles"]:
		if not stats.has(key) or not integer_in_range(stats[key], 0, MAX_COUNT): return false
	if not stats.has("stages") or not stats.stages is Array or stats.stages.size() > Catalog.BOSSES.size(): return false
	var seen := {}
	for stage in stats.stages:
		if not integer_in_range(stage, 0, Catalog.BOSSES.size() - 1) or seen.has(int(stage)): return false
		seen[int(stage)] = true
	return true

static func integer_in_range(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float): return false
	var number := float(value)
	return is_finite(number) and floor(number) == number and number >= minimum and number <= maximum

static func _valid_seconds(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0 and float(value) <= 31536000.0

static func normalize_state(state: Dictionary) -> void:
	ensure_stats(state)
	state.valid_seconds = float(state.valid_seconds)
	for category in ["played", "upgraded", "acquired", "discarded"]:
		var clean := {}
		for id in state.stats[category]:
			var count: Variant = state.stats[category][id]
			if id is String and Catalog.CARDS.has(id) and integer_in_range(count, 0, MAX_COUNT): clean[id] = int(count)
		state.stats[category] = clean
	for key in ["boss_battles", "normal_battles"]: state.stats[key] = int(state.stats[key])
	var clean_stages: Array[int] = []
	for stage in state.stats.stages:
		if integer_in_range(stage, 0, Catalog.BOSSES.size() - 1) and not clean_stages.has(int(stage)): clean_stages.append(int(stage))
	state.stats.stages = clean_stages

static func record_card_event(state: Dictionary, id: String, event: String, amount: int = 1) -> void:
	if not Catalog.CARDS.has(id) or not event in ["played", "upgraded", "acquired", "discarded"] or amount <= 0: return
	ensure_stats(state)
	var counters: Dictionary = state.stats[event]
	counters[id] = mini(MAX_COUNT, int(counters.get(id, 0)) + amount)

static func record_battle(state: Dictionary, is_boss: bool) -> void:
	ensure_stats(state)
	var key := "boss_battles" if is_boss else "normal_battles"
	state.stats[key] = mini(MAX_COUNT, int(state.stats[key]) + 1)

static func record_stage(state: Dictionary, stage: int) -> void:
	ensure_stats(state)
	var normalized: Array[int] = []
	for existing in state.stats.stages:
		if integer_in_range(existing, 0, Catalog.BOSSES.size() - 1) and not normalized.has(int(existing)): normalized.append(int(existing))
	state.stats.stages = normalized
	if stage >= 0 and stage < Catalog.BOSSES.size() and not normalized.has(stage): normalized.append(stage)

static func valid_counter_map(value: Variant) -> bool:
	if not value is Dictionary or value.size() > Catalog.CARDS.size(): return false
	for id in value:
		if not id is String or not Catalog.CARDS.has(id) or not integer_in_range(value[id], 0, MAX_COUNT): return false
	return true

static func valid_run_record(record: Variant) -> bool:
	if not record is Dictionary: return false
	var required := ["id", "result", "valid_seconds", "most_played_card", "most_upgraded_card", "acquired", "discarded", "card_counts", "boss_battles", "normal_battles", "stages", "ending", "inheritance", "seed", "final_stage", "defeated_bosses", "started_at", "ended_at", "steps"]
	for key in required:
		if not record.has(key): return false
	if record.size() != required.size(): return false
	if not record.id is String or record.id.is_empty() or record.id.length() > 128: return false
	if not record.result is String or not record.result in ["victory", "death", "left", "abandoned"]: return false
	if not record.seed is String or not record.seed.is_valid_int() or str(int(record.seed)) != record.seed: return false
	if not integer_in_range(record.final_stage, 0, Catalog.BOSSES.size()): return false
	if not integer_in_range(record.steps, 0, 40): return false
	for key in ["started_at", "ended_at"]:
		if not integer_in_range(record[key], 0, 10000000000): return false
	if record.ended_at < record.started_at: return false
	if not record.defeated_bosses is Array or record.defeated_bosses.size() > Catalog.BOSSES.size(): return false
	var defeated_seen := {}
	for boss_id in record.defeated_bosses:
		if not boss_id is String or not Catalog.CARDS.has(boss_id) or not Catalog.CARDS[boss_id].get("boss", false) or defeated_seen.has(boss_id): return false
		defeated_seen[boss_id] = true
	if not integer_in_range(record.valid_seconds, 0, 31536000): return false
	for key in ["most_played_card", "most_upgraded_card"]:
		if record[key] != "" and (not record[key] is String or not Catalog.CARDS.has(record[key])): return false
	for key in ["acquired", "discarded"]:
		if not integer_in_range(record[key], 0, MAX_COUNT): return false
	if not record.card_counts is Dictionary or record.card_counts.size() != 4: return false
	for key in ["played", "upgraded", "acquired", "discarded"]:
		if not record.card_counts.has(key) or not valid_counter_map(record.card_counts[key]): return false
	for key in ["boss_battles", "normal_battles"]:
		if not integer_in_range(record[key], 0, MAX_COUNT): return false
	if not record.stages is Array or record.stages.size() > Catalog.BOSSES.size(): return false
	var seen := {}
	for stage in record.stages:
		if not integer_in_range(stage, 0, Catalog.BOSSES.size() - 1) or seen.has(int(stage)): return false
		seen[int(stage)] = true
	if not record.ending is String or (record.ending != "" and not ENDINGS.has(record.ending)): return false
	if not record.inheritance is Array or record.inheritance.size() > Catalog.CARDS.size(): return false
	var inherited_seen := {}
	for card in record.inheritance:
		if not valid_inheritance_option(card) or inherited_seen.has(card.id): return false
		inherited_seen[card.id] = true
	return true

static func valid_inheritance_option(card: Variant) -> bool:
	if not card is Dictionary or card.size() != 8: return false
	if not card.get("id", "") is String or not Catalog.CARDS.has(card.id): return false
	var base: Dictionary = Catalog.CARDS[card.id]
	for key in ["attack", "health", "upgrade_attack", "upgrade_health"]:
		if not integer_in_range(card.get(key), 0, MAX_COUNT): return false
	if card.attack != int(base.atk) + card.upgrade_attack or card.health != int(base.hp) + card.upgrade_health * 2: return false
	if not card.get("form", "") is String or not card.form in ["", "contract", "trophy"]: return false
	if not card.get("effect", "") is String or card.effect != str(base.get("effect", "")): return false
	return card.get("spell", false) is bool and card.spell == (base.get("effect", "") != "")

static func valid_run_records(value: Variant) -> bool:
	if not value is Array or value.size() > 10000: return false
	var seen := {}
	for record in value:
		if not valid_run_record(record) or seen.has(record.id): return false
		seen[record.id] = true
	return true

static func make_record(state: Dictionary, result: String, valid_seconds: int = -1) -> Dictionary:
	ensure_stats(state)
	var stats: Dictionary = state.stats
	var played: Dictionary = stats.played
	var upgraded: Dictionary = stats.upgraded
	return {
		"id": str(state.get("run_id", "")), "result": result, "valid_seconds": clampi(int(floor(float(state.get("valid_seconds", 0)))) if valid_seconds < 0 else valid_seconds, 0, 31536000),
		"most_played_card": _most_counted(played), "most_upgraded_card": _most_counted(upgraded),
		"acquired": _sum(stats.acquired), "discarded": _sum(stats.discarded),
		"card_counts": {"played": played.duplicate(true), "upgraded": upgraded.duplicate(true), "acquired": stats.acquired.duplicate(true), "discarded": stats.discarded.duplicate(true)},
		"boss_battles": int(stats.boss_battles), "normal_battles": int(stats.normal_battles),
		"stages": stats.stages.duplicate(), "ending": str(state.get("ending", "")) if result != "abandoned" else "",
		"inheritance": Inheritance.snapshot(state), "seed": str(state.get("seed", "0")),
		"final_stage": clampi(int(state.get("stage", 0)), 0, Catalog.BOSSES.size()),
		"defeated_bosses": state.get("defeated", []).duplicate(),
		"started_at": int(state.get("started_at", int(Time.get_unix_time_from_system()))),
		"ended_at": int(Time.get_unix_time_from_system()), "steps": state.get("route_history", []).size()
	}

static func _most_counted(counts: Dictionary) -> String:
	var best := ""
	var high := 0
	for id in counts:
		if int(counts[id]) > high:
			best = str(id)
			high = int(counts[id])
	return best

static func _sum(counts: Dictionary) -> int:
	var total := 0
	for value in counts.values(): total = mini(MAX_COUNT, total + int(value))
	return total

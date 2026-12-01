extends SceneTree
## Disk roundtrips for new waves, old pending forecasts, and completed boss battles.
const Run = preload("res://scripts/run.gd")
const SaveValidation = preload("res://scripts/save_validation.gd")
const SAVE := "user://enemy-waves-save-isolated.json"
var checks := 0
var failures := 0

func _initialize() -> void:
	var game := Run.new()
	game.new_run(20261112)
	check(game.start_battle(false, 5), "Start a five-lane battle")
	game.state.battle.enemy_queue = [null, game.unit("zombie", false), null, game.unit("spider", false), game.unit("yellow_slime", false)]
	var queue: Array = game.enemy_reinforcements()
	var pile: Array = game.state.battle.enemy_draw.duplicate()
	var encounter: Dictionary = game.state.battle.enemy_encounter.duplicate()
	var rng_before: int = game.rng.state
	check(game.save_to(SAVE), "Save a battle with three queued units")
	var restored := Run.new()
	if check(restored.load_from(SAVE), "Load complete wave checkpoint"):
		check(restored.enemy_reinforcements() == queue, "Preserve queue units, dynamic stats, identities and lanes")
		check(restored.state.battle.enemy_draw == pile and restored.state.battle.enemy_encounter == encounter, "Preserve draw pile and wave cursor")
		check(restored.rng.state == rng_before, "Loading does not consume battle randomness")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	raw.battle.erase("enemy_encounter")
	_write(raw)
	var legacy := Run.new()
	if check(legacy.load_from(SAVE), "Load historical battle lacking wave metadata"):
		check(legacy.enemy_reinforcements() == queue and legacy.state.battle.enemy_draw == pile, "Legacy load leaves existing forecasts and draw order untouched")
		check(legacy.rng.state == rng_before and not legacy.state.battle.has("enemy_encounter"), "Legacy load does not roll a new pattern")
		check(legacy.end_turn(), "Historical battle can advance into regional waves")
		check(legacy.state.battle.has("enemy_encounter") and legacy.save_to(SAVE), "Actual turn advancement initializes and saves new schedule")
	var boss := Run.new()
	boss.new_run(20261113)
	boss.start_battle(true)
	var boss_battle: Dictionary = boss.state.battle
	boss_battle.enemy.fill(null)
	boss_battle.enemy_queue.fill(null)
	boss_battle.boss_entity_uid = 0
	var draw_index: int = boss_battle.enemy_draw.find(str(boss_battle.boss_id))
	if draw_index >= 0: boss_battle.enemy_draw.remove_at(draw_index)
	var entity: Dictionary = boss._enemy_unit(str(boss_battle.boss_id), false)
	boss_battle.enemy[0] = entity
	boss.damage_unit_direct("enemy", 0, int(entity.hp))
	boss.check_result()
	check(boss.claim_boss(false) and boss.state.stage == 1, "Boss victory advances the region")
	check(boss.save_to(SAVE), "Completed previous-region battle remains saveable")
	var next_region := Run.new()
	if check(next_region.load_from(SAVE), "Load after a region transition"):
		check(next_region.state.stage == 1 and next_region.state.battle.enemy_encounter.stage == 0, "Historical battle retains its own region metadata")
		check(next_region.start_battle(false) and next_region.state.battle.enemy_encounter.stage == 1, "Next battle selects the current region schedule")
		check(next_region.save_to(SAVE), "New region battle saves normally")
	var valid: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	for field in ["version", "stage", "pattern", "planned_turn"]:
		for bad in [null, {}, [], "1", true, -1, 0.5]:
			var damaged := valid.duplicate(true)
			damaged.battle.enemy_encounter[field] = bad
			check(not SaveValidation.valid_state(damaged), "Reject malformed nested encounter %s" % field)
	var future := valid.duplicate(true)
	future.battle.enemy_encounter.planned_turn = int(future.battle.turn) + 1
	check(not SaveValidation.valid_state(future), "Reject a forecast cursor beyond current turn")
	for suffix in ["", ".tmp"]:
		var path := ProjectSettings.globalize_path(SAVE + suffix)
		if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	print("ENEMY WAVES SAVE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func _write(data: Dictionary) -> void:
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()

func check(condition: bool, description: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error(description)
	return condition

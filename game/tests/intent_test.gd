extends SceneTree

const Run = preload("res://scripts/run.gd")
var checks := 0
var failures := 0

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func _initialize() -> void:
	_check_boss_has_no_off_field_periodic_effect()
	_check_boss_entity_card_skill_still_resolves()
	print("INTENT TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)

func _check_boss_has_no_off_field_periodic_effect() -> void:
	var game := Run.new()
	game.new_run(51)
	check(game.start_battle(true), "Boss combat starts")
	var battle: Dictionary = game.state.battle
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.board.fill(null)
	battle.boss_id = "desert"
	game.state.hp = game.state.max_hp
	for turn in range(5):
		battle.turn = turn + 1
		battle.enemy.fill(null)
		battle.enemy_queue.fill(null)
		game.end_turn()
		check(game.state.hp == game.state.max_hp, "Bosses without an entity on the field have no periodic off-field attack")
		if game.state.phase != "battle": break

func _check_boss_entity_card_skill_still_resolves() -> void:
	var game := Run.new()
	game.new_run(52)
	check(game.start_battle(false), "Ordinary combat starts for a boss-card fixture")
	var battle: Dictionary = game.state.battle
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.board.fill(null)
	var wall: Dictionary = game.unit("wall", false)
	battle.enemy[0] = wall
	game.apply_entry("enemy", 0)
	battle.turn = 1
	var hp_before: int = game.state.hp
	game.end_turn()
	check(game.state.hp == hp_before - int(wall.atk) - 1,
		"A Boss entity retains its card attack and Pressure skill without global periodic effects")

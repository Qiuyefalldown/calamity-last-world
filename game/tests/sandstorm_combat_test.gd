extends SceneTree

const Run = preload("res://scripts/run.gd")
const SAVE := "user://sandstorm-combat-isolated.json"
var checks := 0
var failures := 0

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func fresh(seed_value: int) -> Run:
	var run := Run.new()
	run.new_run(seed_value)
	run.start_battle()
	var battle: Dictionary = run.state.battle
	battle.board.fill(null)
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.enemy_hp = 100
	battle.enemy_max_hp = 100
	battle.hand = []
	battle.hand_inherited = []
	return run

func _initialize() -> void:
	var run := fresh(84101)
	var battle: Dictionary = run.state.battle
	battle.hand = ["sand_elemental"]
	battle.hand_inherited = [false]
	check(run.play(0, 0) and battle.energy == 0, "Normal play pays two energy and places Sand Elemental")
	check(battle.enemy[0] is Dictionary and battle.enemy[0].id == "token_sandstorm", "The normal entry pipeline places a hostile storm in the open opposing slot")
	var storm: Dictionary = battle.enemy[0]
	var sand: Dictionary = battle.board[0]
	check(run.save_to(SAVE), "A live storm and its summoner save using the production schema")
	var loaded := Run.new()
	check(loaded.load_from(SAVE), "The storm save reloads through normal migrations")
	if loaded.state.has("battle"):
		check(loaded.state.battle.enemy[0].unit_uid == storm.unit_uid and loaded.state.battle.board[0].unit_uid == sand.unit_uid, "Loading preserves both identities without replaying storm creation")
	check(run.end_turn(), "A full player and enemy combat round resolves")
	check(battle.enemy_hp == 97 and storm.hp == 3, "Three attack damage reaches the owner; only the one-point round decay damages the storm")
	check(sand.hp == 2, "The summoner does not inherit the storm's self-decay")
	var hits: Array = run.attack_sequence().filter(func(event): return event.get("kind", "") == "attack" and int(event.get("damage_dealt", 0)) > 0)
	check(hits.size() == 1 and hits[0].source_side == "board" and hits[0].target_lane == 0 and hits[0].damage_dealt == 3, "Only the real owner hit qualifies for an attack animation; the zero-attack storm does not")

	run = fresh(84102)
	battle = run.state.battle
	battle.enemy[0] = run.unit("sand_elemental", false)
	run.apply_entry("enemy", 0)
	storm = battle.board[0]
	battle.ward = 2
	run.state.hp = 20
	check(run.end_turn(), "Enemy-owned Sand Elemental follows the same combat rules")
	check(run.state.hp == 19 and battle.ward == 0 and storm.hp == 3, "Redirected enemy attacks consume player ward once, with no duplicate storm HP damage")
	check(battle.enemy[0].hp == 2, "Enemy Sand Elemental also survives its own round without decaying")

	run = fresh(84103)
	battle = run.state.battle
	battle.board[0] = run.unit("zombie")
	battle.enemy[0] = run.unit("token_sandstorm", false)
	storm = battle.enemy[0]
	run.end_turn()
	check(battle.enemy_hp == 100 and storm.hp == 1, "Other attackers damage the storm itself before its separate round decay")

	run = fresh(84104)
	battle = run.state.battle
	battle.board[0] = run.unit("sand_elemental")
	battle.enemy[0] = run.unit("token_sandstorm", false)
	battle.hand = ["bolt"]
	battle.hand_inherited = [false]
	check(run.play(0, 0) and battle.enemy[0].hp == 2 and battle.enemy_hp == 100, "A spell cast while Sand Elemental is present cannot redirect through the attack-only hook")

	run = fresh(84105)
	battle = run.state.battle
	var occupied: Dictionary = run.unit("zombie", false)
	battle.enemy[0] = occupied
	battle.hand = ["sand_elemental"]
	battle.hand_inherited = [false]
	check(run.play(0, 0) and is_same(battle.enemy[0], occupied), "An occupied enemy slot is never overwritten by entry")
	run.kill_unit("enemy", 0)
	check(battle.enemy[0] == null, "Vacating the opposing slot later does not retry storm creation")
	for path in [SAVE, SAVE + ".tmp"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SANDSTORM COMBAT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

extends SceneTree

const Elemental = preload("res://scripts/elemental_rules.gd")
const Catalog = preload("res://scripts/catalog.gd")
const CardTraits = preload("res://scripts/card_traits.gd")
const Run = preload("res://scripts/run.gd")
const SaveValidation = preload("res://scripts/save_validation.gd")
const QA_SAVE := "user://elemental_heart_roundtrip.json"

class FakeOwner:
	extends RefCounted
	var state: Dictionary = {"battle": {}}
	var notes: Array[String] = []
	var deaths := 0
	func note(message: String) -> void:
		notes.append(message)
	func unit(id: String, _allied: bool = true) -> Dictionary:
		var card: Dictionary = Catalog.card(id)
		card["max_hp"] = int(card.get("hp", 0))
		card["statuses"] = {}
		return card
	func apply_entry(side: String, lane: int) -> void:
		Elemental.on_entry(self, side, lane)
	func damage_unit_direct(side: String, lane: int, amount: int, _source_side: String = "", _source_lane: int = -1) -> int:
		var target: Variant = state.battle[side][lane]
		if not target is Dictionary:
			return 0
		target.hp = int(target.hp) - amount
		if int(target.hp) <= 0:
			state.battle[side][lane] = null
			deaths += 1
		return amount

var checks := 0
var failures := 0

func _initialize() -> void:
	_test_hand_capacity_and_token_definitions()
	_test_three_end_rounds_without_death()
	_test_real_run_cast_and_saved_ttl()
	print("ELEMENTAL HEART: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func _battle(hand: Array, overlays: Array = []) -> Dictionary:
	var board: Array = [null, null, null, null, null]
	var enemy: Array = [null, null, null, null, null]
	var stacks: Array = [[], [], [], [], []]
	for i in range(mini(overlays.size(), stacks.size())):
		stacks[i] = overlays[i]
	return {"hand": hand.duplicate(), "hand_inherited": _false_marks(hand.size()), "board": board, "enemy": enemy, "lane_count": 5, "turn": 1, "fusion_stacks": stacks}

func _false_marks(count: int) -> Array:
	var marks: Array = []
	marks.resize(count)
	marks.fill(false)
	return marks

func _test_hand_capacity_and_token_definitions() -> void:
	var owner := FakeOwner.new()
	owner.state.battle = _battle(["elemental_heart", "slime"])
	check(Elemental.can_cast_heart(owner), "The spell casts when six slots remain after removing it.")
	check(Elemental.cast_heart(owner).size() == 6, "Casting returns all six temporary elemental IDs.")
	owner.state.battle = _battle(["elemental_heart", "slime", "zombie", "eye"])
	check(not Elemental.can_cast_heart(owner), "The spell is rejected when six safe hand slots are unavailable.")
	owner.state.battle = _battle(["elemental_heart", "slime"], [[{"id":"material"}], [{"id":"material"}]])
	check(not Elemental.can_cast_heart(owner), "Reserved fusion returns reduce heart's available hand slots.")
	for id in Elemental.HEART_ELEMENTAL_IDS:
		var source_id: String = str(Catalog.CARDS[id].source_id)
		var token: Dictionary = Catalog.card(id)
		check(Catalog.is_token(id) and not Catalog.is_collectible(id), "Temporary elemental tokens cannot enter permanent collections.")
		check(int(token.cost) == 0 and token.traits == Catalog.card(source_id).traits, "Temporary elementals cost zero and preserve every source trait.")
		check(str(token.source_id) == source_id and bool(token.temporary), "Each temporary ID records its permanent card identity.")
	check(Elemental.TEMPORARY_UNIT_TURNS == 3, "Temporary elemental battlefield life is three round ends.")

func _test_three_end_rounds_without_death() -> void:
	var owner := FakeOwner.new()
	owner.state.battle = _battle([])
	var board: Array = owner.state.battle.board
	var ids := ["token_temp_earth_elemental", "token_temp_anahita", "token_temp_brimstone_elemental", "token_temp_oasis_elemental", "token_temp_sand_elemental"]
	for lane in range(ids.size()):
		var token: Dictionary = Catalog.card(str(ids[lane]))
		token["temporary"] = true
		token["max_hp"] = int(token.hp)
		token["unit_uid"] = lane + 1
		board[lane] = token
		Elemental.on_entry(owner, "board", lane)
	check(int(board[0].temp_rounds_left) == 3, "Entering an unmarked temporary unit starts its three-round countdown.")
	Elemental.end_round(owner)
	check(int(board[0].temp_rounds_left) == 2 and owner.deaths == 0, "Round one shortens life without a death callback.")
	Elemental.end_round(owner)
	check(int(board[0].temp_rounds_left) == 1 and owner.deaths == 0, "Round two leaves the unit in play.")
	Elemental.end_round(owner)
	var all_gone := true
	for lane in range(ids.size()):
		if board[lane] != null:
			all_gone = false
	check(all_gone and owner.deaths == 0, "Round three expires all Heart units without death drops.")

func _test_real_run_cast_and_saved_ttl() -> void:
	_cleanup_save()
	var run := Run.new()
	check(run.new_run(61031), "An isolated run is available for the real spell command.")
	check(run.start_battle(false, 5), "A five-lane isolated battle starts for the Heart integration.")
	var battle: Dictionary = run.state.battle
	battle.board.fill(null)
	battle.enemy.fill(null)
	battle.enemy_queue.fill(null)
	battle.hand = ["elemental_heart", "slime", "zombie", "eye"]
	battle.hand_inherited = [false, false, false, false]
	battle.energy = 3
	var failed_hand: Array = battle.hand.duplicate()
	check(not run.play(0, 0), "The real spell command rejects a cast without six post-removal hand slots.")
	check(int(battle.energy) == 3 and battle.hand == failed_hand and battle.discard.is_empty(), "Rejected Heart cast spends no energy and moves no cards.")
	battle.hand = ["elemental_heart"]
	battle.hand_inherited = [false]
	check(run.play(0, 0), "The real spell command casts Heart of the Elements when space is available.")
	check(battle.hand.size() == 6 and battle.discard.has("elemental_heart") and int(battle.energy) == 0, "Real casting atomically adds all six tokens and pays three energy.")
	check(battle.hand_inherited.size() == 6 and not battle.hand_inherited.has(true), "All six temporary cards enter without inherited-instance marks.")
	var live_ids := ["token_temp_earth_elemental", "token_temp_cloud_elemental", "token_temp_anahita", "token_temp_brimstone_elemental", "token_temp_oasis_elemental"]
	for lane in range(live_ids.size()):
		var card: Dictionary = run.unit(str(live_ids[lane]), true)
		card["atk"] = 0
		card["hp"] = 100
		card["max_hp"] = 100
		battle.board[lane] = card
		run.apply_entry("board", lane)
	check(int(battle.board[0].temp_rounds_left) == 3, "Real unit entry starts each Heart token's saved TTL.")
	check(run.end_turn(), "The first complete player round resolves through Run.end_turn.")
	check(int(battle.board[0].temp_rounds_left) == 2, "The first turn boundary consumes one full round.")
	check(run.save_to(QA_SAVE), "Temporary battlefield tokens with a pending TTL save successfully.")
	var restored := Run.new()
	check(restored.load_from(QA_SAVE), "The saved pending Heart unit TTL loads into a fresh Run.")
	var restored_battle: Dictionary = restored.state.battle
	check(int(restored_battle.board[0].temp_rounds_left) == 2, "Save round trip preserves exact remaining TTL.")
	var unit_ids: Array = []
	var unique_ids := {}
	for lane in range(restored_battle.board.size()):
		if restored_battle.board[lane] is Dictionary and bool(restored_battle.board[lane].get("temporary", false)):
			var unit_uid: int = int(restored_battle.board[lane].unit_uid)
			unit_ids.append(unit_uid)
			unique_ids[unit_uid] = true
	check(unit_ids.size() == 5 and unique_ids.size() == 5, "Cloud movement and save round trip preserve five unique temporary unit identities.")
	check(restored.end_turn() and restored.end_turn(), "The restored battle completes rounds two and three.")
	var expired := true
	for card in restored.state.battle.board:
		if card is Dictionary and bool(card.get("temporary", false)):
			expired = false
	check(expired, "All five fielded Heart units expire after three complete end-turn resolutions.")
	check(restored.save_to(QA_SAVE), "The battle saves after all Heart units expire.")
	var parsed_save: Variant = JSON.parse_string(FileAccess.get_file_as_string(QA_SAVE))
	check(SaveValidation.valid_state(parsed_save), "Canonical JSON after expiry passes complete save validation.")
	var final_restore := Run.new()
	check(final_restore.load_from(QA_SAVE), "The post-expiry battle loads successfully after a second save round trip.")
	_cleanup_save()

func _cleanup_save() -> void:
	for path in [QA_SAVE, QA_SAVE + ".tmp"]:
		if FileAccess.file_exists(path):
			var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
			if error != OK:
				push_error("Could not remove isolated Heart test save: " + path)

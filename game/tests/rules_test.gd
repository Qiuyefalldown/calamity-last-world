extends SceneTree

const Run = preload("res://scripts/run.gd")
const Catalog = preload("res://scripts/catalog.gd")
var failures = 0
var checks = 0

func check(condition: bool, description: String) -> void:
 checks += 1
 if not condition:
  failures += 1
  push_error(description)

func defeat_boss_entity(game: RefCounted) -> void:
 var battle: Dictionary = game.state.battle
 battle.enemy.fill(null)
 battle.enemy_queue.fill(null)
 battle.boss_entity_uid = 0
 var draw_index: int = battle.enemy_draw.find(str(battle.boss_id))
 if draw_index >= 0: battle.enemy_draw.remove_at(draw_index)
 var boss: Dictionary = game._enemy_unit(str(battle.boss_id), false)
 battle.enemy[0] = boss
 game.damage_unit_direct("enemy", 0, int(boss.hp))

func _initialize() -> void:
 var run = Run.new()
 run.new_run(4827)
 check(run.boss_pool().is_empty(), "New runs must not expose unbeaten Bosses")
 check(not run.equip_boss("dog"), "Cannot equip unbeaten Boss")
 var invalid_claim = Run.new()
 invalid_claim.new_run(4828)
 invalid_claim.state.phase = "boss_reward"
 invalid_claim.state.battle = {"boss_id":"unknown_boss"}
 check(not invalid_claim.claim_boss(true), "Unknown Boss reward IDs are rejected")
 invalid_claim.state.battle.boss_id = "desert"
 check(not invalid_claim.claim_boss(true), "An unbeaten Boss cannot be claimed from a forged reward state")
 run.start_battle()
 var b = run.state.battle
 check(b.hand.size() == 4 and b.hand.has("wulfrum"), "Opening hand guarantees a usable resource card")
 check(not run.play(0, -1), "Invalid lane cannot mutate battle")
 b.enemy[0] = run.unit("turtle", false)
 check(not run.capture(0), "Full-health enemy cannot be captured")
 b.enemy[0].hp = 1
 var before = run.state.deck.size()
 var hand_before = b.hand.duplicate()
 check(run.capture(0), "Weakened enemy can be captured")
 check(run.state.deck.size() == before + 1 and b.enemy[0] == null, "Capture transfers exactly one enemy into the persistent deck")
 check(b.hand == hand_before, "Capture must not immediately grant an extra card in hand")
 b.enemy[1] = run.unit("baby")
 b.energy = 5
 check(not run.capture(1), "Cannot capture twice in an encounter")
 b.board[0] = run.unit("turtle")
 b.board[1] = run.unit("eye")
 check(run.move_unit(0,1) and b.board[1].id == "turtle", "Movement exchanges occupied slots")
 check(not run.move_unit(1,2), "Movement limited to once per turn")
 var original_hp = b.board[1].hp
 run.damage_unit("board",1,1)
 check(b.board[1].hp == original_hp, "Armor prevents 1 damage without accidental minimum damage")
 run.state.phase = "camp"
 run.start_battle(true)
 b = run.state.battle
 defeat_boss_entity(run)
 run.check_result()
 check(run.state.phase == "boss_reward" and run.boss_pool() == ["desert"], "First Boss defeat unlocks only that Boss")
 run.claim_boss(true)
 check(run.state.deck.has("desert") and run.state.stage == 1, "First victory immediately grants a playable Boss card")
 check(not run.equip_boss("desert"), "Duplicate Boss cards are forbidden")
 run.start_battle()
 b = run.state.battle
 b.board[0] = run.unit("blue_slime")
 var gel_before: int = b.hand.count("token_gel")
 run.damage_unit("board",0,20)
 check(b.board[0] == null and b.hand.count("token_gel") == gel_before + 1, "Current blue slime dies normally and drops one gel")
 run.damage_player(3)
 check(b.rage == 3 and b.adrenaline == 0, "Player damage charges rage and clears adrenaline")
 var save_path = "user://test_roundtrip.json"
 check(run.save_to(save_path), "Can save mid-battle")
 var restored = Run.new()
 check(restored.load_from(save_path), "Can restore mid-battle")
 check(restored.state.battle.board[0] == null and restored.state.battle.hand.count("token_gel") == gel_before + 1 and restored.state.hp == run.state.hp, "Mid-battle death and gel drop survive save/load")
 check(restored.rng.state == run.rng.state, "Save/load preserves full 64-bit RNG state")
 var a = [1,2,3,4,5,6]
 var c = a.duplicate()
 run.shuffle(a)
 restored.shuffle(c)
 check(a == c, "Future randomness remains deterministic after reload")
 check(not restored.load_from("user://does_not_exist.json"), "Missing save is handled")
 var invalid = run.state.duplicate(true)
 invalid.deck.append("missing_card")
 var invalid_file = FileAccess.open("user://test_invalid.json", FileAccess.WRITE)
 invalid_file.store_string(JSON.stringify(invalid))
 invalid_file.close()
 check(not restored.load_from("user://test_invalid.json"), "Unknown cards in damaged save are rejected")
 DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_invalid.json"))
 DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
 for ending in ["world","home","power","neutral"]:
  run.new_run(1)
  match ending:
   "world": run.state.evidence=3; run.state.homes=2; run.state.mercy=5
   "home": run.state.homes=1; run.state["spared"]=true
   "power": run.state.power=5
  run.finish()
  var expected = {"world":"未被写完的世界","home":"灰烬里的房子","power":"金色继承人","neutral":"残页守望者"}
  check(run.state.ending == expected[ending], "Ending branch: " + ending)
 run.new_run(2)
 run.state.evidence = 1
 run.camp_action("leave")
 check(run.state.ending == "旅人离席", "Early exit is a distinct ending")
 run.new_run(3)
 run.start_battle()
 run.state.hp = 1
 run.damage_player(2)
 run.check_result()
 check(run.state.ending == "烛火熄灭", "Death resolves to a failure ending")
 var three_bosses = Run.new()
 three_bosses.new_run(6)
 three_bosses.state.deck.append_array(["slimegod", "wall"])
 three_bosses.state.defeated = ["slimegod", "wall"]
 three_bosses.start_battle(true)
 defeat_boss_entity(three_bosses)
 three_bosses.check_result()
 check(three_bosses.claim_boss(false) and three_bosses.boss_count() == 3,
  "A third Boss reward joins a non-full deck without replacement")

 run.new_run(7)
 run.state.deck = Catalog.starter() + Catalog.starter().slice(0,14) + ["dog","exo"]
 run.start_battle(true)
 defeat_boss_entity(run)
 run.check_result()
 var deck_size: int = run.state.deck.size()
 check(run.claim_boss(false, 0) == false, "Boss reward rejects the old replacement-index removal path")
 check(run.claim_boss(false), "A Boss reward appends to a deck beyond the former limit")
 check(run.state.deck.size() == deck_size + 1 and run.boss_count() == 3, "Boss reward preserves all old cards and adds a distinct Boss")
 print("RULE TESTS: %d checks, %d failures" % [checks, failures])
 quit(1 if failures else 0)

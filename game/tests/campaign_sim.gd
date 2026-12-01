extends SceneTree

const Run = preload("res://scripts/run.gd")

func _initialize() -> void:
 var clears = 0
 var totals = []
 for seed_value in range(1, 21):
  var game = Run.new()
  game.new_run(seed_value)
  var turns = 0
  while game.state.phase != "ending" and turns < 500:
   if game.state.phase == "camp":
    if game.state.hp < 24 and game.state.ore >= 2: game.camp_action("rest")
    game.start_battle(true)
   elif game.state.phase == "boss_reward":
    game.claim_boss(true)
   elif game.state.phase == "battle":
    var b = game.state.battle
    if b.can_spare:
     game.spare_final()
     continue
    if b.rage >= 6: game.activate_meter("rage")
    if game.state.phase != "battle": continue
    if b.adrenaline >= 3: game.activate_meter("adrenaline")
    var playing = true
    while playing:
     var candidates = []
     for i in range(b.hand.size()):
      var d = game.card_definition(b.hand[i])
      var effect = str(d.get("effect", ""))
      if d.cost > b.energy or game.state.hp <= int(d.get("life_cost", 0)): continue
      if effect == "heal":
       if game.state.hp < game.state.max_hp - 2:
        candidates.append({"index":i,"lane":0,"score":25.0 + minf(10.0,float(game.state.max_hp-game.state.hp)*0.1)})
      elif effect == "bolt":
       for lane in range(4):
        if b.enemy[lane] != null: candidates.append({"index":i,"lane":lane,"score":15.0 + float(b.enemy[lane].atk)})
      elif effect == "ward":
       if b.get("ward",0) < 3: candidates.append({"index":i,"lane":0,"score":8.0})
      elif effect == "flare":
       var enemies = 0
       for enemy in b.enemy:
        if enemy != null: enemies += 1
       if enemies > 0: candidates.append({"index":i,"lane":0,"score":12.0 + enemies * 2.0})
      elif effect in ["spore", "net"]:
       for lane in range(4):
        if b.enemy[lane] != null and b.enemy[lane].atk > 0:
         candidates.append({"index":i,"lane":lane,"score":6.0 + float(b.enemy[lane].atk)})
      elif effect == "battery":
       if not b.get("battery_used",false) and b.energy < 7:
        candidates.append({"index":i,"lane":0,"score":10.0 + float(mini(2,7-b.energy))})
      elif effect == "recall":
       for lane in range(4):
        if b.board[lane] != null: candidates.append({"index":i,"lane":lane,"score":5.0})
      elif effect == "":
       if d.hp <= 0: continue
       for lane in range(4):
        if b.board[lane] != null: continue
        var score = d.atk * 2.0 + d.hp * 0.4
        if d.sigil == "蓄能" and b.turn <= 3: score += 4
        if b.enemy[lane] != null: score += 1
        candidates.append({"index":i,"lane":lane,"score":score})
     candidates.sort_custom(func(a,b_candidate): return a.score > b_candidate.score)
     playing = false
     for candidate in candidates:
      if game.play(candidate.index,candidate.lane):
       playing = true
       break
    game.end_turn()
    turns += 1
  totals.append(game.state.defeated.size())
  if game.state.defeated.size() == 8: clears += 1
 print("CAMPAIGN SIM: 20 seeds, full clears=%d, defeated per run=%s" % [clears,str(totals)])
 # This is a balance diagnostic, not proof of player experience or mobile readiness.
 quit(0)

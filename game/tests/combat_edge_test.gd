extends SceneTree

const Run=preload("res://scripts/run.gd")
var checks=0
var failures=0

func check(value: bool, message: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(message)

func fresh():
 var game=Run.new()
 game.new_run(122)
 game.start_battle()
 game.state.battle.enemy=[null,null,null,null]
 return game

func _initialize() -> void:
 var game=fresh()
 var b=game.state.battle
 b.board[0]=game.unit("exo")
 b.board[0].hp=1
 b.enemy[0]=game.unit("granite")
 var target=b.enemy[0]
 game.end_turn()
 check(b.board[0]==null,"Counterattack kills a fragile double-strike attacker")
 check(target.hp==2,"A dead double-strike attacker cannot deliver a second hit")
 game=fresh()
 b=game.state.battle
 b.board[0]=game.unit("desert")
 b.enemy[0]=game.unit("turtle")
 b.enemy[0].hp=2
 var boss_hp=b.enemy_hp
 game.end_turn()
 check(b.enemy_hp==boss_hp-1,"Piercing overflow subtracts armor before calculating remaining damage")
 game=fresh()
 b=game.state.battle
 b.board[0]=game.unit("polter")
 b.board[0].hp=4
 b.enemy[0]=game.unit("slime")
 b.enemy[0].hp=2
 game.end_turn()
 check(b.board[0].hp>=5,"Soul drain recognizes a killed slime even when a child replaces it")
 game=fresh()
 b=game.state.battle
 b.board[1]=game.unit("zombie")
 b.enemy[1]=game.unit("flinx")
 game.apply_entry("enemy",1)
 check(b.board[1].atk==1,"Enemy frost entry affects the correct opposing side")
 b.enemy[0]=game.unit("zombie")
 b.enemy[2]=game.unit("slime")
 b.enemy[1]=game.unit("crystal")
 game.apply_entry("enemy",1)
 check(b.enemy[0].atk==3 and b.enemy[2].atk==2,"Enemy crystal entry buffs its own neighbors")
 game=fresh()
 b=game.state.battle
 b.enemy_hp=0
 check(game.check_result(),"Victory transitions out of combat")
 var ore=game.state.ore
 var hp=game.state.hp
 var rewards=game.state.rewards.duplicate()
 check(not game.check_result(),"Victory resolution cannot be repeated outside combat")
 check(game.state.ore==ore and game.state.hp==hp and game.state.rewards==rewards,"Repeated resolution cannot farm healing, ore or reroll rewards")
 print("COMBAT EDGE TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)

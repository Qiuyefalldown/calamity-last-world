extends SceneTree

const Run=preload("res://scripts/run.gd")
const Catalog=preload("res://scripts/catalog.gd")
const Profile=preload("res://scripts/profile.gd")
var failures=0
var checks=0

func check(value: bool, text: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(text)

func _initialize() -> void:
 var game=Run.new()
 game.new_run(77)
 game.start_battle()
 var b=game.state.battle
 b.hand=["shield","battery","net","recall","crystal","flinx"]
 b.hand_inherited=[false,false,false,false,false,false]
 check(game.play(0,0),"Shield spell resolves without needing an empty slot")
 var hp=game.state.hp
 game.damage_player(4)
 check(game.state.hp==hp and b.rage==0 and b.ward==1,"Guard absorbs real player damage without granting rage")
 game.damage_player(3)
 check(game.state.hp==hp-2 and b.rage==2,"Damage beyond guard is applied exactly once")
 check(game.play(0,0) and b.energy==4,"Battery grants two action points")
 b.hand.append("battery")
 b.hand_inherited.append(false)
 check(not game.play(b.hand.size()-1,0),"Battery cannot form an infinite recycling energy loop")
 b.enemy[0]=game.unit("turtle")
 b.enemy[0].hp=5
 check(game.play(0,0) and b.enemy[0].get("netted",false),"Capture net marks the chosen enemy")
 check(game.capture(0),"Net allows capturing a target above half health but below 75 percent")
 b.captured=false
 b.energy=7
 b.enemy[0]=game.unit("zombie")
 b.enemy[0].hp=2
 check(not game.capture(0),"Odd maximum HP must not round capture threshold upward")
 b.enemy[0].hp=1
 check(game.capture(0),"Odd maximum HP capture succeeds when actually below half")
 b.energy=7
 b.board[0]=game.unit("zombie")
 b.board[2]=game.unit("slime")
 check(game.play(b.hand.find("crystal"),1),"Crystal can be summoned between allies")
 check(b.board[0].atk==3 and b.board[2].atk==2,"Crystal buffs only adjacent friendly cards")
 var original_size=b.hand.size()
 check(game.play(b.hand.find("recall"),0),"Recall accepts occupied friendly slot")
 check(b.board[0]==null and b.hand.has("zombie") and b.hand.size()==original_size,"Recall replaces the spell with the returned unit")
 b.enemy[0]=game.unit("baby")
 check(game.play(b.hand.find("flinx"),0) and b.enemy[0].atk==0,"Frost attack reduction cannot become negative")
 b.board[3]=game.unit("drone")
 b.hand.clear()
 b.hand_inherited.clear()
 b.draw=["zombie"]
 b.draw_inherited=[false]
 game.damage_unit("board",3,99)
 check(b.hand==["zombie"],"Drone death draws a real card")
 b.enemy[0]=game.unit("granite")
 b.board[0]=game.unit("zombie")
 game.damage_unit("enemy",0,2,"board",0)
 check(b.board[0].hp==2,"Granite retaliates against a unit attack")
 game.damage_unit("enemy",0,1)
 check(b.board[0].hp==2,"Spell damage does not trigger unit-only retaliation")
 b.enemy_hp=0
 game.check_result()
 check(game.state.phase=="card_reward" and game.state.rewards.size()==3,"Ordinary victory presents three reward cards")
 for id in game.state.rewards:check(not Catalog.CARDS[id].get("boss",false),"Ordinary rewards cannot leak unearned Bosses")
 var chosen=game.state.rewards[0]
 check(game.claim_card(chosen) and game.state.deck.has(chosen),"Reward acquisition changes the usable deck")
 var profile=Profile.new()
 profile.path="user://profile_expansion_test.json"
 profile.load_profile()
 profile.discover("granite",true)
 profile.data.settings.reduced_motion=true
 profile.data.settings.music=0.0
 check(profile.save(),"Collection/settings can save independently")
 var loaded=Profile.new()
 loaded.path=profile.path
 loaded.load_profile()
 check(loaded.data.owned.has("granite") and loaded.data.settings.reduced_motion and loaded.data.settings.music==0.0,"Collection, accessibility, and mute survive reload")
 game.new_run(15)
 check(loaded.data.owned.has("granite") and game.boss_pool().is_empty(),"Permanent collection never unlocks unearned Bosses in a fresh run")
 DirAccess.remove_absolute(ProjectSettings.globalize_path(profile.path))
 for id in Catalog.CARDS:
  check(ResourceLoader.exists("res://assets/sprites/"+id+".png"),"Card art must exist: "+id)
 print("EXPANSION TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)

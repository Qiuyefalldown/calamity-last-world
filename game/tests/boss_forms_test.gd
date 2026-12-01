extends SceneTree

const Run=preload("res://scripts/run.gd")
const Catalog=preload("res://scripts/catalog.gd")
var failures=0
var checks=0

func check(value: bool, description: String) -> void:
 checks+=1
 if not value:failures+=1;push_error(description)

func won_boss() -> RefCounted:
 var game=Run.new()
 game.new_run(77)
 game.start_battle(true)
 var battle: Dictionary = game.state.battle
 battle.enemy.fill(null)
 battle.enemy_queue.fill(null)
 battle.boss_entity_uid = 0
 var draw_index: int = battle.enemy_draw.find(str(battle.boss_id))
 if draw_index >= 0: battle.enemy_draw.remove_at(draw_index)
 var boss: Dictionary = game._enemy_unit(str(battle.boss_id), false)
 battle.enemy[0] = boss
 game.damage_unit_direct("enemy", 0, int(boss.hp))
 game.check_result()
 return game

func _initialize() -> void:
 var contract=won_boss()
 check(contract.claim_boss(true),"Boss contract can be claimed after victory")
 var card=contract.card_definition("desert")
 check(card.cost==3 and card.atk==3 and card.sigil=="贯穿","Contract changes cost and power while preserving the original ability")
 check(Catalog.CARDS.desert.cost==4 and Catalog.CARDS.desert.atk==4,"Variants never mutate the global card catalog")
 contract.start_battle()
 contract.state.battle.hand=["desert"]
 contract.state.battle.hand_inherited=[false]
 check(not contract.play(0,0),"Three-cost contract cannot bypass opening energy ceiling")
 contract.increase_energy_cap(1,true)
 check(contract.play(0,0),"Contract Boss is playable when energy reaches three")
 check(contract.state.battle.board[0].atk==3,"Displayed contract stats match the actual summoned unit")
 var trophy=won_boss()
 trophy.claim_boss(false)
 trophy.start_battle()
 var b=trophy.state.battle
 b.hand=["desert"]
 b.hand_inherited=[false]
 trophy.increase_energy_cap(2,true)
 trophy.state.hp=2
 check(not trophy.play(0,0),"Blood payment cannot kill the player")
 check(b.hand==["desert"] and b.energy==4 and b.board[0]==null,"Failed blood payment is transactional")
 trophy.state.hp=3
 b.adrenaline=2
 check(trophy.play(0,0),"Trophy can be summoned when its life payment is affordable")
 check(trophy.state.hp==1 and b.board[0].atk==5,"Trophy adds attack and pays exactly two life")
 check(b.rage==0 and b.adrenaline==2,"Life payment is not damage and cannot manufacture rage")
 var path="user://forms_test.json"
 check(trophy.save_to(path),"Variant battle can be saved")
 var restored=Run.new()
 check(restored.load_from(path) and restored.card_definition("desert").form=="战利品","Chosen variant persists across a save/load")
 check(restored.state.battle.board[0].atk==5,"Already summoned variant survives reload")
 restored.state.phase="camp"
 restored.state.deck.erase("desert")
 restored.state.ore=15
 check(restored.equip_boss("desert") and restored.card_definition("desert").form=="战利品","Re-equipping from the Boss pool preserves the chosen form")
 var legacy=restored.state.duplicate(true)
 legacy.erase("boss_forms")
 legacy.seed=str(restored.rng.seed)
 legacy.rng=str(restored.rng.state)
 var file=FileAccess.open(path,FileAccess.WRITE)
 file.store_string(JSON.stringify(legacy));file.close()
 check(restored.load_from(path) and restored.card_definition("desert").atk==4,"Older saves retain their base Boss card without silently choosing a form")
 legacy.erase("seed")
 file=FileAccess.open(path,FileAccess.WRITE)
 file.store_string(JSON.stringify(legacy));file.close()
 check(not restored.load_from(path),"A damaged save without RNG seed is rejected safely")
 DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
 print("BOSS FORM TESTS: %d checks, %d failures" % [checks,failures])
 quit(1 if failures else 0)

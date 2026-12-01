extends RefCounted

const Catalog = preload("res://scripts/catalog.gd")
const Expedition = preload("res://scripts/expedition.gd")
const SaveValidation = preload("res://scripts/save_validation.gd")
const Records = preload("res://scripts/expedition_records.gd")
const Inheritance = preload("res://scripts/inheritance.gd")
const Battlefield = preload("res://scripts/battlefield.gd")
const EnemyReinforcements = preload("res://scripts/enemy_reinforcements.gd")
const CardPacks = preload("res://scripts/card_packs.gd")
const PackRewards = preload("res://scripts/pack_rewards.gd")
const Economy = preload("res://scripts/expedition_economy.gd")
const CombatSequence = preload("res://scripts/combat_sequence.gd")
const SlimeRules = preload("res://scripts/slime_rules.gd")
const BattleEnergy = preload("res://scripts/battle_energy.gd")
const CardTraits = preload("res://scripts/card_traits.gd")
const SceneryRules = preload("res://scripts/scenery_rules.gd")
const ElementalRules = preload("res://scripts/elemental_rules.gd")
const CombatAfflictions = preload("res://scripts/combat_afflictions.gd")
const CombatTraits = preload("res://scripts/combat_traits.gd")
const FusionStacks = preload("res://scripts/fusion_stacks.gd")
const InheritanceEligibility = preload("res://scripts/inheritance_eligibility.gd")
const StellarAltar = preload("res://scripts/stellar_altar.gd")
const DevilContract = preload("res://scripts/devil_contract.gd")
const DifficultyRules = preload("res://scripts/difficulty_rules.gd")
const MAX_UNIT_UID := 2147483647
var state: Dictionary = {}
var rng = RandomNumberGenerator.new()
var _fallback_unit_uid := 1
# Transient feedback for the most recent turn; healing must not hide a hit.
var last_player_damage=0
var _last_attack_events: Array=[]
var _last_action_events: Array=[]
var _active_strike: Dictionary={}
var _active_field_effect: Dictionary={}
var _recording_turn := false
var _recording_action := false

func new_run(seed_value: int = 0, starter_id: String = "classic") -> bool:
 if not Catalog.StarterDecks.has_deck(starter_id): return false
 _last_attack_events.clear()
 _last_action_events.clear()
 rng.seed = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system())
 _fallback_unit_uid = 1
 state = {"version":1, "card_rules_version":2, "balance_version":1, "difficulty_version":DifficultyRules.VERSION, "starter_id":starter_id, "seed":rng.seed, "rng":rng.state, "stage":0, "phase":"camp", "hp":DifficultyRules.PLAYER_BASE_HP, "max_hp":DifficultyRules.PLAYER_BASE_HP, "ore":3, "mercy":0, "power":0, "evidence":0, "homes":0, "boss_forms":{}, "defeated":[], "deck":Catalog.starter(starter_id), "log":["面具人：坐下吧。先告诉我，你会怎样对待手里的生命。"], "ending":""}
 ensure_campaign_data()
 state.route_version = 3
 ensure_campaign_data()
 state.route_destination = "map"
 state.pack_openings = 0
 state.pack_shop_stages = []
 Records.ensure_stats(state)
 Records.record_stage(state,int(state.stage))
 for id in state.deck: Records.record_card_event(state,id,"acquired")
 return true

func ensure_campaign_data() -> void:
 Expedition.ensure_campaign_data(state)

func note(message: String) -> void:
 state.log.append(message)
 if state.log.size() > 50:
  state.log.pop_front()

func shuffle(cards: Array) -> void:
 for i in range(cards.size() - 1, 0, -1):
  var j = rng.randi_range(0, i)
  var temp = cards[i]
  cards[i] = cards[j]
  cards[j] = temp
 state.rng = rng.state

func unit(id: String, allied: bool = true, inherited_instance: bool = false) -> Dictionary:
 var data = card_definition(id, "", inherited_instance) if allied else Catalog.card(id)
 data["max_hp"] = data.hp
 data["base_atk"] = data.atk
 data["unit_uid"] = _allocate_unit_uid()
 if int(data.unit_uid) < 0: return {}
 data["statuses"] = {}
 if bool(data.get("temporary", false)):
  data["temp_rounds_left"] = ElementalRules.TEMPORARY_UNIT_TURNS
 if allied and inherited_instance:data["inherited"] = true
 return data

func _allocate_unit_uid() -> int:
 var battle: Variant = state.get("battle")
 var next_uid := _fallback_unit_uid
 if battle is Dictionary:
  next_uid = clampi(int(battle.get("next_unit_uid", 1)), 1, MAX_UNIT_UID + 1)
  if next_uid > MAX_UNIT_UID:
   push_error("Battle unit UID space exhausted")
   return -1
  battle["next_unit_uid"] = next_uid + 1
 else:
  if next_uid > MAX_UNIT_UID:
   push_error("Run unit UID space exhausted")
   return -1
  _fallback_unit_uid = next_uid + 1
 return next_uid

func card_definition(id: String, form_override: String = "", inherited_instance: bool = false) -> Dictionary:
 var data=Catalog.card(id)
 var upgrade=state.get("upgrades",{}).get(id,{})
 var attack_bonus=int(upgrade.get("attack",0))
 var health_bonus=int(upgrade.get("health",0))*2
 data.atk+=attack_bonus
 data.hp+=health_bonus
 if attack_bonus+health_bonus>0:data.text+="\n锻造：攻击 +%d，生命 +%d（本次远征）。" % [attack_bonus,health_bonus]
 var inherited=state.get("inheritance",{})
 if data.get("boss",false):
  var inherited_form=inherited.get("form","") if inherited_instance and inherited.get("id","")==id else ""
  var current_form=state.get("boss_forms",{}).get(id,"")
  var form=form_override if form_override!="" else current_form if current_form!="" else inherited_form
  if form=="contract":
   data.cost=maxi(1,data.cost-1)
   data.atk=maxi(0,data.atk-1)
   data["form"]="契约"
   data.text+="\n契约：费用 -1，攻击 -1。"
  elif form=="trophy":
   data.atk+=1
   data["form"]="战利品"
   data["life_cost"]=2
   data.text+="\n战利品：攻击 +1，召唤时支付 2 生命，不能因此死亡。"
 if inherited_instance and inherited.get("id","")==id:
  data=Inheritance.apply_to_card(data,inherited,state.get("flags",{}).get("hardmode",false) or state.get("defeated",[]).has("wall"))
  if data.get("effect","")!="":data.text+="\n承袭法术：保留原有法术效果。"
 return data

func hand_card_definition(index: int) -> Dictionary:
 if index < 0 or index >= state.get("battle", {}).get("hand", []).size(): return {}
 var hand: Array = state.battle.hand
 return card_definition(hand[index], "", Inheritance.is_hand_instance(state.battle, index))

func deck_card_definition(index: int) -> Dictionary:
 if index < 0 or index >= state.get("deck", []).size(): return {}
 var inherited = state.get("inheritance", {}).get("deck_index", -1) == index
 return card_definition(state.deck[index], "", inherited)

func battle_lane_count() -> int:
 var current_battle: Variant = state.get("battle", {})
 return Battlefield.count_for_battle(current_battle) if current_battle is Dictionary else Battlefield.DEFAULT_LANE_COUNT

func start_battle(is_boss: bool = false, lane_count: Variant = Battlefield.DEFAULT_LANE_COUNT) -> bool:
 if not Battlefield.valid_lane_count(lane_count) or state.phase != "camp": return false
 var lanes := int(lane_count)
 var draw_pile = state.deck.duplicate()
 var inherited_tracking = Inheritance.initialize_battle_tracking(state,draw_pile,rng)
 var boss = Catalog.BOSSES[state.stage]
 var enemy_hp := DifficultyRules.boss_entity_hp(boss.id, Catalog.CARDS) if is_boss else DifficultyRules.ORDINARY_ENEMY_HP
 state.battle = {"lane_count": lanes, "boss":is_boss, "boss_id":boss.id if is_boss else "", "enemy_hp":enemy_hp, "enemy_max_hp":enemy_hp, "boss_health_mode":DifficultyRules.BOSS_HEALTH_MODE if is_boss else 0, "boss_entity_uid":0, "turn":1, "next_unit_uid":1, "energy":3, "rage":0, "adrenaline":0, "board":Battlefield.empty_slots(lanes), "enemy":Battlefield.empty_slots(lanes), "hand":[], "draw":draw_pile, "discard":[], "captured":false, "moved":false, "hurt":false, "can_spare":false}
 state.battle["enemy_queue"] = EnemyReinforcements.empty_queue(lanes)
 EnemyReinforcements.initialize_deck(state.battle, rng, int(state.stage), boss.id if is_boss else "")
 SlimeRules.initialize(state.battle)
 FusionStacks.initialize(state.battle)
 CombatAfflictions.initialize_battle(state.battle)
 BattleEnergy.initialize(state.battle, StellarAltar.current_bonus(state))
 state.battle.merge(inherited_tracking,true)
 state.phase = "battle"
 Records.record_battle(state,is_boss)
 Records.record_stage(state,int(state.stage))
 var opening=4+(1 if state.gear=="lens" else 0)+(1 if state.experiment>=1 else 0)
 if DevilContract.active(state):
  if state.devil_contract_id == "thin_hand": opening = maxi(1, opening - 1)
  elif state.devil_contract_id == "blood_tithe": state.hp = maxi(1, int(state.hp) - 3)
 for i in range(opening): draw_card()
 # A resource card is always available in the opening hand.
 if not state.battle.hand.has("wulfrum"):
  var index = state.battle.draw.find("wulfrum")
  if index >= 0:
   var inherited_mark: bool = state.battle.draw_inherited[index]
   state.battle.draw.remove_at(index)
   state.battle.draw_inherited.remove_at(index)
   state.battle.draw.append(state.battle.hand.pop_back())
   state.battle.draw_inherited.append(state.battle.hand_inherited.pop_back())
   state.battle.hand.append("wulfrum")
   state.battle.hand_inherited.append(inherited_mark)
 if not is_boss:
  SceneryRules.populate(self,"grassland",false)
 spawn_enemy()
 if state.battle.has("enemy_draw"):
  EnemyReinforcements.plan_next(state.battle, rng, int(state.stage), Callable(self, "_enemy_unit"))
 state.rng = rng.state
 state.battle["ward"] = (3 if state.gear=="amulet" else 0)+(3 if state.experiment>=2 else 0)
 state.battle["battery_used"] = false
 state.battle["spare_offered"] = false
 note(("挑战：" + boss.name) if is_boss else "远征：黑暗中的卡牌正在苏醒。")
 return true

func draw_card() -> void:
 var b = state.battle
 if FusionStacks.hand_capacity_available(b) <= 0: return
 if b.draw.is_empty():
  b.draw = b.discard.duplicate()
  b.draw_inherited = b.discard_inherited.duplicate()
  b.discard.clear()
  b.discard_inherited.clear()
  Inheritance.shuffle_with_marks(b.draw,b.draw_inherited,rng)
  state.rng = rng.state
 if not b.draw.is_empty():
  b.hand.append(b.draw.pop_back())
  b.hand_inherited.append(b.draw_inherited.pop_back())

func shuffle_battle_draw() -> void:
 Inheritance.shuffle_with_marks(state.battle.draw, state.battle.draw_inherited, rng)
 state.rng = rng.state

func fusion_recipes() -> Array:
 return Catalog.fusion_recipes()

func fusion_options() -> Array:
 if state.phase != "battle": return []
 var result: Array = []
 for lane in range(battle_lane_count()):
  var snapshot := fusion_lane_snapshot(lane)
  if not snapshot.overlays.is_empty(): result.append(snapshot)
 return result

func fuse(id: String, materials: Array = []) -> bool:
 # Kept as a rejected compatibility stub so old callers cannot bypass the
 # drag, energy, refund and lane requirements of the stack interface.
 return false

func fusion_lane_snapshot(lane: int) -> Dictionary:
 return FusionStacks.snapshot(state.get("battle", {}), lane) if state.phase == "battle" else {"lane":lane,"base":{},"overlays":[],"candidates":[]}

func fusion_drop_hand(lane: int, hand_index: int) -> Dictionary:
 if state.phase != "battle": return {"success":false,"reason":"not_battle","fallback_move":false}
 var result: Dictionary = FusionStacks.drop_hand(self, lane, hand_index)
 _record_fusion_result(result)
 return result

func fusion_drop_unit(source_lane: int, target_lane: int) -> Dictionary:
 if state.phase != "battle": return {"success":false,"reason":"not_battle","fallback_move":false}
 var result: Dictionary = FusionStacks.drop_unit(self, source_lane, target_lane)
 _record_fusion_result(result)
 return result

func _record_fusion_result(result: Dictionary) -> void:
 if result.get("success", false) and result.get("kind", "") == "fused":
  Records.record_card_event(state, str(result.get("output_id", "")), "played")

func fusion_remove(lane: int, stack_index: int) -> Dictionary:
 return FusionStacks.remove_to_hand(self, lane, stack_index) if state.phase == "battle" else {"success":false,"reason":"not_battle"}

func fusion_choose(lane: int, id: String) -> Dictionary:
 if state.phase != "battle": return {"success":false,"reason":"not_battle"}
 var result: Dictionary = FusionStacks.choose(self,lane,id)
 _record_fusion_result(result)
 return result

func is_fusion_lane_reserved(lane: int) -> bool:
 return state.phase == "battle" and FusionStacks.is_lane_stacked(state.battle, lane)

func can_consume_gel(index: int) -> bool:
 return state.phase == "battle" and SlimeRules.can_consume_gel(state.battle, index)

func increase_energy_cap(amount: int, grant_difference: bool = false) -> bool:
 return state.phase == "battle" and BattleEnergy.raise_cap(state.battle, amount, grant_difference)

func play(index: int, lane: int, use_gel: bool = false) -> bool:
 _last_action_events.clear()
 _recording_action = true
 var success := _resolve_play(index, lane, use_gel)
 _recording_action = false
 return success

func _resolve_play(index: int, lane: int, use_gel: bool) -> bool:
 if state.phase != "battle" or lane < 0 or lane >= battle_lane_count(): return false
 var b = state.battle
 if index < 0 or index >= b.hand.size(): return false
 var id = b.hand[index]
 var inherited_instance := Inheritance.is_hand_instance(b,index)
 var data = card_definition(id,"",inherited_instance)
 if data.cost > b.energy: return false
 if state.hp <= data.get("life_cost",0): return false
 if SlimeRules.is_spell(id) or id == "elemental_heart":
  if id == "elemental_heart" and not ElementalRules.can_cast_heart(self,true): return false
  if not SlimeRules.can_cast(b, id, lane, use_gel): return false
  # Remove and pay before resolving draws or drops: hand indices and inherited
  # identity cannot shift underneath a spell. Returned spells re-enter only
  # after all their effects (including draws) have finished.
  b.energy -= data.cost
  b.hand.remove_at(index)
  var spell_mark: bool = b.hand_inherited.pop_at(index)
  var destination := "discard"
  if id == "elemental_heart":
   var temporary_ids: Array = ElementalRules.cast_heart(self)
   b.hand.append_array(temporary_ids)
   for _temporary_id in temporary_ids: b.hand_inherited.append(false)
  else:
   destination = SlimeRules.cast(self, id, lane, use_gel)
  b[destination].append(id)
  b[destination + "_inherited"].append(spell_mark)
  if destination == "draw": shuffle_battle_draw()
  Records.record_card_event(state,id,"played")
  note("打出「%s」。" % data.name)
  check_result()
  return true
 if data.get("effect", "") == "battery" and b.get("battery_used",false): return false
 if data.get("effect", "") == "bolt":
  if b.enemy[lane] == null: return false
  damage_unit("enemy", lane, 2)
 elif data.get("effect", "") == "heal":
  heal_owner("board", 7, "hand", index)
 elif data.get("effect", "") == "ward":
  b["ward"] = b.get("ward",0) + 5
 elif data.get("effect", "") == "flare":
  for slot in range(battle_lane_count()): damage_unit("enemy",slot,2)
 elif data.get("effect", "") in ["spore","net"]:
  if b.enemy[lane] == null: return false
  b.enemy[lane].atk = maxi(0,b.enemy[lane].atk - (2 if data.effect == "spore" else 1))
  if data.effect == "net": b.enemy[lane]["netted"] = true
 elif data.get("effect", "") == "battery":
  BattleEnergy.gain(b, 2)
  b["battery_used"] = true
 elif data.get("effect", "") == "recall":
  if b.board[lane] == null: return false
  FusionStacks.return_lane(self, lane)
  var returned = b.board[lane].id
  var returned_inherited: bool = bool(b.board[lane].get("inherited",false))
  b.board[lane] = null
  ElementalRules.sync_field(self)
  if not Catalog.is_token(returned) or bool(Catalog.CARDS.get(returned, {}).get("temporary", false)):
   b.hand.append(returned)
   b.hand_inherited.append(returned_inherited)
 else:
  if b.board[lane] != null: return false
  b.board[lane] = unit(id,true,inherited_instance)
  apply_entry("board",lane)
 b.energy -= data.cost
 state.hp -= data.get("life_cost",0)
 b.hand.remove_at(index)
 var hand_mark: bool = b.hand_inherited.pop_at(index)
 if CardTraits.has_trait(data, "法术"):
  b.discard.append(id)
  b.discard_inherited.append(hand_mark)
 Records.record_card_event(state,id,"played")
 note("打出「%s」。" % data.name)
 check_result()
 return true

func capture(lane: int) -> bool:
 if state.phase != "battle" or lane < 0 or lane >= battle_lane_count(): return false
 var b = state.battle
 var target = b.enemy[lane]
 if DevilContract.is_capture_blocked(state) or b.captured or b.energy < 2 or target == null: return false
 var fraction = 0.75 if target.get("netted",false) else 0.5
 if not Catalog.is_collectible(target.id) or target.get("boss", false) or float(target.hp) > float(target.max_hp) * fraction: return false
 b.energy -= 2
 b.captured = true
 b.enemy[lane] = null
 ElementalRules.sync_field(self)
 state.deck.append(target.id)
 Records.record_card_event(state,target.id,"acquired")
 state.mercy += 1
 note("收编「%s」：已加入远征牌组，下场战斗可用。" % target.name)
 return true

func move_unit(from: int, to: int) -> bool:
 if state.phase != "battle" or from < 0 or from >= battle_lane_count() or to < 0 or to >= battle_lane_count() or from == to: return false
 var b = state.battle
 if FusionStacks.is_lane_stacked(b, from) or FusionStacks.is_lane_stacked(b, to): return false
 if b.moved or b.board[from] == null: return false
 var swap = b.board[to]
 b.board[to] = b.board[from]
 b.board[from] = swap
 b.moved = true
 note("你调整了阵线。")
 return true

func damage_player(amount: int) -> void:
 if amount <= 0: return
 var blocked = mini(amount,state.battle.get("ward",0))
 state.battle["ward"] = state.battle.get("ward",0)-blocked
 amount -= blocked
 if amount <= 0: return
 last_player_damage+=mini(int(state.hp),amount)
 var before := int(state.hp)
 state.hp = maxi(0, state.hp - amount)
 _record_vital_change("board", before, int(state.hp))
 state.battle.hurt = true
 state.battle.rage = mini(6, state.battle.rage + amount)
 state.battle.adrenaline = 0

func damage_enemy(amount: int) -> void:
 if amount <= 0 or _boss_entity_mode_active(): return
 var before := int(state.battle.enemy_hp)
 state.battle.enemy_hp -= amount
 _record_vital_change("enemy", before, int(state.battle.enemy_hp))

func heal_owner(side: String, amount: int, source_side: String = "", source_lane: int = -1) -> int:
 if side not in ["board", "enemy"] or amount <= 0: return 0
 if side == "enemy" and _boss_entity_mode_active():
  var entity := _boss_entity()
  if entity.is_empty() or str(entity.side) != "enemy" or int(entity.unit.hp) <= 0: return 0
  return heal_unit("enemy", int(entity.lane), amount, source_side, source_lane)
 var before: int = int(state.hp) if side == "board" else int(state.battle.enemy_hp)
 var maximum: int = int(state.max_hp) if side == "board" else int(state.battle.enemy_max_hp)
 var after := mini(maximum, before + amount)
 if side == "board": state.hp = after
 else: state.battle.enemy_hp = after
 _record_vital_change(side, before, after, side if source_side.is_empty() else source_side, source_lane)
 return maxi(0, after - before)

func heal_unit(side: String, lane: int, amount: int, source_side: String = "", source_lane: int = -1) -> int:
 if side not in ["board", "enemy"] or lane < 0 or lane >= battle_lane_count() or amount <= 0: return 0
 var target: Variant = state.battle[side][lane]
 if not target is Dictionary: return 0
 var before := maxi(0, int(target.get("hp", 0)))
 var after := mini(int(target.get("max_hp", before)), before + amount)
 if after <= before: return 0
 target.hp = after
 _sync_boss_entity_health(side, target, after, source_side, source_lane)
 _record_unit_vital_change(side, lane, "heal", before, after, source_side, source_lane, target)
 return after - before

func damage_owner_direct(side: String, amount: int, source_side: String = "", source_lane: int = -1) -> int:
 if side not in ["board", "enemy"] or amount <= 0: return 0
 if side == "enemy" and _boss_entity_mode_active(): return 0
 var before := int(state.hp) if side == "board" else int(state.battle.enemy_hp)
 var after := maxi(0, before - amount)
 if side == "board":
  state.hp = after
  last_player_damage += before - after
  state.battle.hurt = true
  state.battle.rage = mini(6, int(state.battle.rage) + before - after)
  state.battle.adrenaline = 0
 else:
  state.battle.enemy_hp = after
 _record_vital_change(side, before, after, source_side, source_lane)
 return before - after

func _boss_entity_mode_active() -> bool:
 return state.get("battle", {}) is Dictionary and int(state.battle.get("boss_health_mode", 0)) == DifficultyRules.BOSS_HEALTH_MODE

func _boss_entity() -> Dictionary:
 if not _boss_entity_mode_active(): return {}
 var battle: Dictionary = state.battle
 var uid := int(battle.get("boss_entity_uid", 0))
 if uid <= 0: return {}
 for side in ["enemy", "enemy_queue"]:
  for lane in range(battle.get(side, []).size()):
   var unit_value: Variant = battle[side][lane]
   if unit_value is Dictionary and bool(unit_value.get("boss_entity", false)) and int(unit_value.get("unit_uid", 0)) == uid:
    return {"unit": unit_value, "side": side, "lane": lane}
 return {}

func _sync_boss_entity_health(side: String, target: Dictionary, after: int, source_side: String, source_lane: int) -> void:
 if (
  side != "enemy"
  or not _boss_entity_mode_active()
  or not bool(target.get("boss_entity", false))
  or int(target.get("unit_uid", 0)) != int(state.battle.get("boss_entity_uid", 0))
 ):
  return
 var hp := maxi(0, after)
 var old_body := int(state.battle.enemy_hp)
 state.battle.enemy_hp = hp
 state.battle.enemy_max_hp = int(target.get("max_hp", state.battle.enemy_max_hp))
 _record_vital_change("enemy", old_body, hp, source_side, source_lane)

## The authoritative mutation already happened. These ordered steps are only
## presentation data; never feed them back into damage/healing commands.
func _record_vital_change(owner: String, before: int, after: int, source_side: String = "", source_lane: int = -1) -> void:
 before = maxi(0, before)
 after = maxi(0, after)
 if before == after or not (_recording_turn or _recording_action): return
 var step := {"owner": owner, "kind": "heal" if after > before else "damage", "before": before, "after": after, "amount": absi(after - before), "source_side": source_side, "source_lane": source_lane}
 if not _active_strike.is_empty():
  _active_strike.vital_steps.append(step)
 elif not _active_field_effect.is_empty():
  _active_field_effect.vital_steps.append(step)
 else:
  var event := CombatSequence.vital_event(state, step)
  if _recording_turn: _last_attack_events.append(event)
  else: _last_action_events.append(event)

func _record_unit_vital_change(side: String, lane: int, kind: String, before: int, after: int, source_side: String, source_lane: int, target: Dictionary) -> void:
 if before == after or not (_recording_turn or _recording_action): return
 var step := {"side":side, "lane":lane, "kind":kind, "before":before, "after":after, "amount":absi(after-before), "source_side":source_side, "source_lane":source_lane, "target_id":str(target.get("id", "")), "target_uid":int(target.get("unit_uid", -1))}
 if not _active_strike.is_empty():
  _active_strike.unit_vital_steps.append(step)
 elif not _active_field_effect.is_empty():
  _active_field_effect.unit_vital_steps.append(step)
 else:
  var event := CombatSequence.unit_vital_event(state, step)
  if _recording_turn: _last_attack_events.append(event)
  else: _last_action_events.append(event)

func _begin_field_effect(source_side: String, source_lane: int, label: String = "unit_vitals") -> Dictionary:
 if not (_recording_turn or _recording_action) or not _active_strike.is_empty() or not _active_field_effect.is_empty():
  return {}
 var source_unit: Dictionary = {}
 if source_side in ["board", "enemy"] and source_lane >= 0 and source_lane < battle_lane_count():
  var source: Variant = state.battle[source_side][source_lane]
  if source is Dictionary: source_unit = source.duplicate(true)
 _active_field_effect = {"kind":"unit_vitals", "effect":label, "source_side":source_side, "source_lane":source_lane, "source_unit":source_unit, "unit_vital_steps":[], "vital_steps":[]}
 return _active_field_effect

func _finish_field_effect(token: Dictionary) -> void:
 if token.is_empty() or not is_same(token, _active_field_effect): return
 var event := _active_field_effect
 _active_field_effect = {}
 if event.unit_vital_steps.is_empty() and event.vital_steps.is_empty(): return
 event.board_after = state.battle.board.duplicate(true)
 event.enemy_after = state.battle.enemy.duplicate(true)
 event.player_damage = 0
 for step in event.vital_steps:
  if step.owner == "board" and step.kind == "damage": event.player_damage += int(step.amount)
 event.damage_dealt = 0
 if _recording_turn: _last_attack_events.append(event.duplicate(true))
 else: _last_action_events.append(event.duplicate(true))

func action_sequence() -> Array:
 return _last_action_events.duplicate(true)

func damage_unit(side: String, lane: int, amount: int, source_side: String = "", source_lane: int = -1, is_attack: bool = false) -> int:
 var b: Dictionary = state.battle
 if side not in ["board", "enemy"] or lane < 0 or lane >= battle_lane_count(): return 0
 var target: Variant = b[side][lane]
 if not target is Dictionary: return 0
 if CombatTraits.has_bloodline_protection(b, side, target): return 0
 var source_ref: Variant = null
 if source_side in ["board", "enemy"] and source_lane >= 0 and source_lane < battle_lane_count():
  source_ref = b[source_side][source_lane]
 var field_token := _begin_field_effect(source_side, source_lane, "unit_vitals")
 if is_attack: amount = ElementalRules.incoming_attack(self, side, lane, amount)
 var before := maxi(0, int(target.get("hp", 0)))
 var dealt := maxi(0, amount - (1 if CardTraits.has_trait(target, "护甲") else 0) - SlimeRules.aura(b, side, target, "slime_guard"))
 if is_attack and ElementalRules.redirect_attack(self, side, lane, dealt, source_side, source_lane):
  _finish_field_effect(field_token)
  return 0
 var after := maxi(0, before - dealt)
 target.hp = before - dealt
 _sync_boss_entity_health(side, target, after, source_side, source_lane)
 if after != before: _record_unit_vital_change(side, lane, "loss", before, after, source_side, source_lane, target)
 if target.hp > 0 and dealt > 0 and is_same(b[side][lane], target):
  CombatTraits.on_unit_damage(self, side, lane, target)
 if target.hp <= 0 and is_same(b[side][lane], target):
  kill_unit(side, lane)
 if CardTraits.has_trait(target, "反伤") and dealt > 0 and source_ref is Dictionary and is_same(b[source_side][source_lane], source_ref):
  damage_unit(source_side, source_lane, 1)
 _finish_field_effect(field_token)
 return dealt

func damage_unit_direct(side: String, lane: int, amount: int, source_side: String = "", source_lane: int = -1) -> int:
 var b: Dictionary = state.battle
 if side not in ["board", "enemy"] or lane < 0 or lane >= battle_lane_count() or amount <= 0: return 0
 var target: Variant = b[side][lane]
 if not target is Dictionary: return 0
 if CombatTraits.has_bloodline_protection(b, side, target): return 0
 var field_token := _begin_field_effect(source_side, source_lane, "unit_vitals")
 var before := maxi(0, int(target.get("hp", 0)))
 var after := maxi(0, before - amount)
 target.hp = before - amount
 _sync_boss_entity_health(side, target, after, source_side, source_lane)
 if after != before: _record_unit_vital_change(side, lane, "loss", before, after, source_side, source_lane, target)
 if target.hp > 0 and is_same(b[side][lane], target):
  CombatTraits.on_unit_damage(self, side, lane, target)
 if target.hp <= 0 and is_same(b[side][lane], target):
  kill_unit(side, lane)
 _finish_field_effect(field_token)
 return before - after

## Death is distinct from exile, capture and recall. Collapse uses this path
## directly so armor and protection cannot prevent its promised Drop.
func kill_unit(side: String, lane: int) -> void:
 var b = state.battle
 if side not in ["board", "enemy"] or lane < 0 or lane >= battle_lane_count(): return
 var target = b[side][lane]
 if target == null: return
 if side == "board": FusionStacks.return_lane(self, lane)
 var field_token := _begin_field_effect(side, lane, "unit_vitals")
 var before := maxi(0, int(target.get("hp", 0)))
 if before > 0: _record_unit_vital_change(side, lane, "loss", before, 0, side, lane, target)
 target.hp = 0
 _sync_boss_entity_health(side, target, 0, side, lane)
 b[side][lane] = null
 if side == "board" and not Catalog.is_token(target.id):
  b.discard.append(target.id)
  b.discard_inherited.append(bool(target.get("inherited",false)))
 if CardTraits.has_trait(target, "回收") and side == "board": draw_card()
 SlimeRules.on_death(self, side, target, lane)
 SceneryRules.on_death(self,target)
 ElementalRules.sync_field(self)
 _finish_field_effect(field_token)

func attack_damage(side: String, card: Dictionary, battle_context: Dictionary = {}) -> int:
 var context: Dictionary = state.battle if battle_context.is_empty() else battle_context
 return int(card.atk) + SlimeRules.aura(context, side, card, "slime_power") + ElementalRules.attack_bonus(context, side, card)

func apply_entry(side: String, lane: int) -> void:
 var b=state.battle
 var card=b[side][lane]
 if card==null:return
 var opposing="enemy" if side=="board" else "board"
 if CardTraits.has_trait(card, "冰息") and b[opposing][lane]!=null:
  b[opposing][lane].atk=maxi(0,b[opposing][lane].atk-1)
 if CardTraits.has_trait(card, "共鸣"):
  for slot in [lane-1,lane+1]:
   if slot>=0 and slot<battle_lane_count() and b[side][slot]!=null:b[side][slot].atk+=1
 SlimeRules.on_entry(self, side, lane)
 ElementalRules.on_entry(self, side, lane)
 ElementalRules.sync_field(self)

func spawn_enemy() -> void:
 EnemyReinforcements.spawn_immediate(state.battle, rng, int(state.stage), Callable(self, "_enemy_unit"), Callable(self, "apply_entry"))
 state.rng = rng.state

func _enemy_unit(id: String, _allied: bool = false) -> Dictionary:
 var created := unit(id, false)
 if created.is_empty(): return {}
 var battle: Dictionary = state.get("battle", {})
 if (
  bool(battle.get("boss", false))
  and int(battle.get("boss_health_mode", 0)) == DifficultyRules.BOSS_HEALTH_MODE
  and id == str(battle.get("boss_id", ""))
  and int(battle.get("boss_entity_uid", 0)) == 0
 ):
  created["boss_entity"] = true
  created["max_hp"] = DifficultyRules.boss_entity_hp(id, Catalog.CARDS)
  created["hp"] = created.max_hp
  battle["boss_entity_uid"] = int(created.unit_uid)
  battle["enemy_hp"] = int(created.hp)
  battle["enemy_max_hp"] = int(created.max_hp)
 return created

func enemy_reinforcements() -> Array:
 var current_battle: Variant = state.get("battle", {})
 if not current_battle is Dictionary: return []
 var queue: Variant = current_battle.get("enemy_queue", [])
 if not queue is Array or queue.size() != Battlefield.count_for_battle(current_battle): return []
 return queue.duplicate(true)

func activate_meter(kind: String) -> bool:
 _last_action_events.clear()
 _recording_action = true
 var success := _resolve_meter(kind)
 _recording_action = false
 return success

func _resolve_meter(kind: String) -> bool:
 if state.phase != "battle" or not kind in ["rage", "adrenaline"]: return false
 var b = state.battle
 var required = 6 if kind == "rage" else 3
 if b[kind] < required: return false
 b[kind] = 0
 if kind == "rage":
  damage_enemy(4)
  for i in range(battle_lane_count()): damage_unit("enemy", i, 2)
  note("怒气爆发：扫场，并造成 4 点直接伤害。")
 else:
  BattleEnergy.gain(b, 3)
  draw_card()
  note("肾上腺素：获得 3 点行动资源并抽一张牌。")
 check_result()
 return true

func end_turn() -> bool:
 if state.phase != "battle": return false
 _recording_turn = true
 var success := _resolve_turn()
 _recording_turn = false
 _active_strike = {}
 return success

func _resolve_turn() -> bool:
 last_player_damage=0
 _last_attack_events.clear()
 var b = state.battle
 b.hurt = false
 FusionStacks.return_all(self)
 # One response window for Calamitas: hold a truce instead of delivering the final blow.
 if b.can_spare:
  b.can_spare = false
 _resolve_side_attacks("board")
 if check_result(): return true
 if b.boss and b.boss_id == "calamitas" and b.enemy_hp <= 10 and not b.get("spare_offered",false):
  b.can_spare = true
  b["spare_offered"] = true
 CombatAfflictions.start_turn(self, "enemy")
 SlimeRules.start_turn(self, "enemy")
 if check_result(): return true
 _resolve_side_attacks("enemy")
 ElementalRules.end_round(self)
 if b.turn >= 10:
  damage_player(b.turn - 9)
  note("黑夜侵蚀：战斗拖得越久，额外伤害越高。")
 if check_result(): return true
 if not b.hurt and b.boss: b.adrenaline = mini(3, b.adrenaline + 1)
 b.turn += 1
 b.moved = false
 b.fused_this_turn = false
 CombatAfflictions.start_turn(self, "board")
 SlimeRules.start_turn(self, "board")
 if check_result(): return true
 # Existing resource engines now ramp the ceiling rather than exceeding it.
 for ally in b.board:
  if ally != null and CardTraits.has_trait(ally, "蓄能"): BattleEnergy.raise_cap(b, 1)
 if state.experiment >= 3: BattleEnergy.raise_cap(b, 1)
 BattleEnergy.next_turn(b)
 draw_card()
 EnemyReinforcements.resolve_then_plan(b, rng, int(state.stage), Callable(self, "_enemy_unit"), Callable(self, "apply_entry"))
 state.rng = rng.state
 return true

func _resolve_side_attacks(side: String) -> void:
 if side not in ["board", "enemy"]: return
 var b: Dictionary = state.battle
 var target_side := "enemy" if side == "board" else "board"
 for lane in range(battle_lane_count()):
  var attacker: Variant = b[side][lane]
  if not attacker is Dictionary: continue
  for strike in attack_plan(side, lane):
   if not is_same(b[side][lane], attacker): break
   var event := CombatSequence.begin(state, strike, last_player_damage)
   event["kind"] = "attack"
   event["vital_steps"] = []
   event["unit_vital_steps"] = []
   _active_strike = event
   _last_attack_events.append(event)
   var target_lane: int = int(strike.target_lane)
   var target_value: Variant = b[target_side][target_lane]
   var hit_unit := target_value is Dictionary and (not CardTraits.has_trait(attacker, "飞行") or SceneryRules.blocks_flying(target_value))
   var target: Dictionary = target_value if hit_unit else {}
   var main_damage := 0
   if not hit_unit:
    if side == "board": damage_enemy(attack_damage(side, attacker))
    else: damage_player(attack_damage(side, attacker))
   else:
    var old_hp := int(target.hp)
    var poison := 1 if CardTraits.has_trait(attacker, "毒") else 0
    main_damage = damage_unit(target_side, target_lane, attack_damage(side, attacker) + poison, side, lane, true)
    if CardTraits.has_trait(attacker, "贯穿"):
     var overflow := maxi(0, main_damage - old_hp)
     if side == "board": damage_enemy(overflow)
     else: damage_player(overflow)
    if CardTraits.has_trait(attacker, "汲魂") and target.get("hp", 0) <= 0 and is_same(b[side][lane], attacker):
     heal_unit(side, lane, 2, side, lane)
   if not is_same(b[side][lane], attacker):
    CombatSequence.finish(event, state, last_player_damage)
    _active_strike = {}
    break
   if CardTraits.has_trait(attacker, "压迫"):
    if side == "board": damage_enemy(1)
    else: damage_player(1)
   CombatTraits.after_attack(self, side, lane, target_lane, target if hit_unit else {}, main_damage)
   CombatSequence.finish(event, state, last_player_damage)
   _active_strike = {}
  if is_same(b[side][lane], attacker):
   if CardTraits.has_trait(attacker, "疗愈"): heal_owner(side, 2, side, lane)
   if side == "board" and CardTraits.has_trait(attacker, "护佑"):
    b["ward"] = b.get("ward", 0) + 1

## Override targets/hit count here when adding future cross-lane or chain effects.
## This query is deterministic and does not resolve damage or consume RNG.
func attack_plan(side: String, lane: int, targets: Array=[], hit_count: int=-1) -> Array:
 if state.phase!="battle" or side not in ["board","enemy"] or lane<0 or lane>=battle_lane_count():return []
 var attacker=state.battle[side][lane]
 if attacker==null:return []
 var hits=hit_count if hit_count>=0 else 2 if CardTraits.has_trait(attacker, "双击") else 1
 return CombatSequence.plan(side,lane,[lane] if targets.is_empty() else targets,hits,battle_lane_count())

func attack_sequence() -> Array:
 return _last_attack_events.duplicate(true)

func check_result() -> bool:
 # Rewards and death are transitions, never repeatable claims.
 if state.phase != "battle": return false
 if state.hp <= 0:
  FusionStacks.return_all(self)
  state.phase = "ending"
  state.ending = "烛火熄灭"
  note("你倒在牌桌前。下一位旅人会读到你的名字吗？")
  return true
 var b = state.battle
 if b.enemy_hp <= 0:
  FusionStacks.return_all(self)
  state.ore += 3 if b.boss else 2
  heal_owner("board", 5 + (2 if state.homes>=3 else 0))
  if b.boss:
   DevilContract.clear(state)
   if not state.defeated.has(b.boss_id): state.defeated.append(b.boss_id)
   state.phase = "boss_reward"
   if b.boss_id=="wall":
    state.flags["hardmode"]=true
    note("地图的封蜡裂开了。回到木屋时，记得看看它的背面。")
   note("击败「%s」！它已进入本次远征的 Boss 卡池。" % Catalog.CARDS[b.boss_id].name)
  else:
   state.phase = "card_reward"
   var pool = []
   for id in Catalog.CARDS:
    if Catalog.is_collectible(id) and not Catalog.CARDS[id].get("boss",false): pool.append(id)
   shuffle(pool)
   state["rewards"] = pool.slice(0,3)
   state["scouted"] = true
   note("远征胜利：矿石 +2，恢复 %d 点生命。" % (7 if state.homes>=3 else 5))
  return true
 return false

func spare_final() -> bool:
 if state.phase != "battle" or not state.battle.can_spare: return false
 state.mercy += 2
 state["spared"] = true
 if not _boss_entity_mode_active(): state.battle.enemy_hp = 0
 finish()
 note("你放下了手中的攻击牌。她也熄灭了火焰。")
 return true

func claim_card(id: String = "") -> bool:
 if state.phase != "card_reward": return false
 if id != "":
  if not Catalog.is_collectible(id) or not state.rewards.has(id): return false
  if Catalog.CARDS[id].get("boss", false) and state.deck.has(id): return false
  state.deck.append(id)
  Records.record_card_event(state,id,"acquired")
  note("发现新卡：「%s」加入牌组。" % Catalog.CARDS[id].name)
 else:
  state.ore += 1
  note("你收起散落的材料：矿石 +1。")
 state.phase = "camp"
 return true

func claim_boss(contract: bool, replacement_index: int = -1) -> bool:
 if state.phase != "boss_reward": return false
 if replacement_index != -1: return false
 var battle: Dictionary = state.get("battle", {}) if state.get("battle", {}) is Dictionary else {}
 var id: String = str(battle.get("boss_id", ""))
 if not Catalog.CARDS.has(id) or not Catalog.CARDS[id].get("boss", false) or not state.get("defeated", []).has(id): return false
 var already_owned: bool = state.deck.has(id)
 if not already_owned:
  state.deck.append(id)
  Records.record_card_event(state,id,"acquired")
 if not state.has("boss_forms"):state["boss_forms"]={}
 state.boss_forms[id]="contract" if contract else "trophy"
 if contract:
  state.mercy += 1
  state.hp = mini(state.max_hp, state.hp + 4)
  note("契约成立：获得 Boss 卡，恢复 4 点生命。")
 else:
  state.power += 1
  state.ore += 3
  note("战利品铸成：获得 Boss 卡，额外矿石 +3。")
 state.stage += 1
 Records.record_stage(state,int(state.stage))
 state.route_step=0
 state.route_version=3
 state.route_destination="map"
 state.route_boss_ready=false
 state.shop_offers=[]
 state.shop_offer_pool=[]
 state.shop_pack_pool=[]
 state.shop_pack_offers=[]
 state.shop_refresh_card_pool=[]
 state.shop_refresh_used=false
 state.active_forge_node=""
 state.forge_node_uses=0
 state.erase("route_graph_snapshot")
 state["scouted"] = false
 if state.stage >= Catalog.BOSSES.size(): finish()
 else:
  state.phase = "camp"
  ensure_campaign_data()
 return true

func boss_count() -> int:
 var count = 0
 for id in state.deck:
  if Catalog.CARDS[id].get("boss", false): count += 1
 return count

func camp_action(action: String) -> bool:
 if state.phase != "camp": return false
 match action:
  "rest":
   if state.ore < 2 or state.hp == state.max_hp: return false
   state.ore -= 2
   state.hp = mini(state.max_hp, state.hp + 12)
   note("篝火旁的片刻安宁：恢复 12 点生命。")
  "home":
   if state.ore < 3 or state.homes>=4: return false
   state.ore -= 3
   state.homes += 1
   state.max_hp += 2
   state.hp += 2
   note("你为一个名字留出了住处。最大生命 +2。")
  "leave":
   if state.evidence < 1: return false
   state.phase = "ending"
   state.ending = "旅人离席"
   note("你从地板的暗门逃走。背包里，仍有人敲击着牌框。")
  _: return false
 return true

func route_action(choice: String) -> bool:
 return Expedition.route_action(state, choice, Callable(self, "note"), Callable(self, "start_battle"))

func route_graph() -> Dictionary:
 return Expedition.route_graph(state)

func available_route_nodes() -> Array:
 return Expedition.available_route_nodes(state)

func choose_route_node(node_id: String) -> bool:
 return Expedition.choose_route_node(state, node_id, Callable(self, "note"), Callable(self, "start_battle"), Callable(self, "camp_action"))

func route_destination() -> String:
 return Expedition.route_destination(state)

func route_boss_ready() -> bool:
 return Expedition.route_boss_ready(state)

func clear_route_destination() -> void:
 if state.get("pending_pack", {}) is Dictionary and not state.get("pending_pack", {}).is_empty(): return
 Expedition.clear_route_destination(state)

func start_route_boss() -> bool:
 return Expedition.start_route_boss(state, Callable(self, "start_battle"))

func forge_price(id: String) -> int:
 return Expedition.forge_price(state, id)

func forge_uses_left() -> int:
 return Expedition.forge_uses_left(state)

func forge_first_free_available() -> bool:
 return Expedition.forge_first_free_available(state)

func forge_card(id: String, kind: String) -> bool:
 var success=Expedition.forge_card(state, id, kind, Callable(self, "note"))
 if success:Records.record_card_event(state,id,"upgraded")
 return success

func craft_gear(id: String) -> bool:
 return Expedition.craft_gear(state, id, Callable(self, "note"))

func experiment_price() -> int:
 return Expedition.experiment_price(state)

func upgrade_experiment() -> bool:
 return Expedition.upgrade_experiment(state, Callable(self, "note"))

func inspect_room(id: String) -> String:
 return Expedition.inspect_room(state, id, Callable(self, "note"))

func unlock_drawer(symbols: Array) -> bool:
 return Expedition.unlock_drawer(state, symbols, Callable(self, "note"))

func set_room_symbols(symbols: Array) -> bool:
 return Expedition.set_room_symbols(state, symbols)

func claim_evidence(key: String, text: String) -> String:
 return Expedition.claim_evidence(state, key, text, Callable(self, "note"))

func remove_card(index: int) -> bool:
 return shop_remove_card(index)

func can_shop_remove_card(index: int) -> bool:
 return Economy.can_remove_deck_card(state,index)

func shop_remove_card(index: int) -> bool:
 if not can_shop_remove_card(index): return false
 var removed_id: String = str(state.deck[index])
 var success := Economy.apply_remove_deck_card(state,index,Callable(self,"note"))
 if not success: return false
 Records.record_card_event(state,removed_id,"discarded")
 Inheritance.on_deck_removed(state,index)
 return true

func can_sacrifice_at_stellar_altar(index: int) -> bool:
 return StellarAltar.can_sacrifice(state, index)

func sacrifice_at_stellar_altar(index: int) -> Dictionary:
 var result: Dictionary = StellarAltar.apply(state, index)
 if result.is_empty(): return {}
 Records.record_card_event(state, str(result.id), "discarded")
 Inheritance.on_deck_removed(state, int(result.deck_index))
 note("星辉祭坛献祭「%s」：今后每场战斗开局能量上限与初始能量 +%d（当前开局 %d）。" % [str(Catalog.CARDS[str(result.id)].name), int(result.gain), BattleEnergy.starting_ceiling(int(result.bonus))])
 return result

func sign_devil_contract(contract_id: String) -> bool:
 var history: Array = state.get("route_history", [])
 if history.is_empty() or not history.back() is Dictionary: return false
 var node_id := str(history.back().get("node_id", ""))
 if not DevilContract.sign(state, contract_id, node_id): return false
 note("恶魔契约「%s」成立：矿石 +%d。" % [DevilContract.CONTRACTS[contract_id].title, int(DevilContract.CONTRACTS[contract_id].reward)])
 return true

func boss_pool() -> Array:
 return state.defeated.duplicate()

func equip_boss(id: String, replacement_index: int = -1) -> bool:
 var previous=state.deck.duplicate()
 var success=Expedition.buy_boss_card(state,id,replacement_index,15,Callable(self,"note"))
 if success:
  if replacement_index >= 0:Inheritance.on_deck_replaced(state,replacement_index)
  _record_deck_change(previous)
 return success

func buy_monument_boss_card(id: String, replacement_index: int = -1) -> bool:
 var previous=state.deck.duplicate()
 var success=Expedition.buy_monument_boss_card(state,id,replacement_index,Callable(self,"note"))
 if success:
  if replacement_index >= 0:Inheritance.on_deck_replaced(state,replacement_index)
  _record_deck_change(previous)
 return success

func open_shop() -> bool:
 return Expedition.open_shop(state,Callable(self,"note"))

func buy_shop_card(offer_index: int) -> bool:
 if state.get("pending_pack", {}) is Dictionary and not state.get("pending_pack", {}).is_empty(): return false
 var previous=state.deck.duplicate()
 var success=Expedition.buy_shop_card(state,offer_index,Callable(self,"note"))
 if success:_record_deck_change(previous)
 return success

func can_refresh_shop() -> bool:
  return Expedition.can_refresh_shop(state)

func refresh_shop() -> bool:
  return Expedition.refresh_shop(state,Callable(self,"note"))

func pack_catalog() -> Array:
 return CardPacks.all_packs()

func buy_card_pack(id: String) -> bool:
 if state.phase != "camp" or state.get("route_destination", "") != "shop": return false
 if state.get("pending_pack", {}) is Dictionary and not state.get("pending_pack", {}).is_empty(): return false
 if not state.get("shop_stages", []).has(int(state.get("stage", -1))): return false
 var definition: Dictionary = CardPacks.catalog(id)
 if definition.is_empty() or int(state.get("ore", 0)) < int(definition.get("ore_price", -1)): return false
 if int(state.get("stage", -1)) < 0 or int(state.stage) >= Catalog.BOSSES.size(): return false
 if not state.get("shop_pack_offers", []).has(id): return false
 var opening_index := int(state.get("pack_openings", 0))
 var pending := PackRewards.make_pending(state, id, opening_index)
 if pending.is_empty(): return false
 # Commit the charge and opening record only after every prerequisite and draw
 # has been checked. The serialized candidates make reloads non-rerollable.
 state.ore -= int(definition.ore_price)
 state.pack_openings = opening_index + 1
 if not Expedition.contains_integer(state.pack_shop_stages, int(state.stage)):
  state.pack_shop_stages.append(int(state.stage))
 state.pending_pack = pending
 note("你买下「%s」，可以从包中挑选一张卡牌。" % definition.name)
 return true

func pending_card_pack() -> Dictionary:
 var pending = state.get("pending_pack", {})
 return pending.duplicate(true) if pending is Dictionary else {}

func claim_pack_card(index: int, replacement_index: int = -1) -> bool:
 if state.phase != "camp" or state.get("route_destination", "") != "shop": return false
 if not PackRewards.can_claim(state, index, replacement_index): return false
 var result := PackRewards.apply_claim(state, index, replacement_index)
 if result.is_empty(): return false
 Records.record_card_event(state, result.id, "acquired")
 var def: Dictionary = Catalog.CARDS[result.id]
 note("「%s」加入牌組。" % def.name)
 return true

func skip_pack() -> bool:
 var pending = state.get("pending_pack", {})
 if not PackRewards.valid_pending(pending, state) or state.phase != "camp" or state.get("route_destination", "") != "shop": return false
 state.erase("pending_pack")
 note("你放弃了这包卡牌的选择，费用不退还。")
 return true

func _record_deck_change(previous: Array) -> void:
 var remaining=state.deck.duplicate()
 for id in previous:
  var index=remaining.find(id)
  if index>=0:remaining.remove_at(index)
  else:Records.record_card_event(state,id,"discarded")
 for id in remaining:Records.record_card_event(state,id,"acquired")

func inherit_card(options: Array, id: String, source: Dictionary = {}) -> bool:
 if state.phase!="camp" or state.get("inheritance",{}).size()>0:return false
 var authoritative: Array = []
 if InheritanceEligibility.eligible_state(source):
  authoritative = Inheritance.snapshot(source)
 elif Records.valid_run_record(source) and InheritanceEligibility.eligible_record(source):
  authoritative = source.get("inheritance", []).duplicate(true)
 else:
  return false
 if options != authoritative or not Inheritance.apply(state,authoritative,id):return false
 state.deck.append(id)
 Records.record_card_event(state,id,"acquired")
 note("「%s」从上一场远征归来；击败血肉墙前攻血减半。" % Catalog.CARDS[id].name)
 return true

func finish() -> void:
 state.phase = "ending"
 if state.experiment>=3:
  state.ending="无瑕的实验"
  note("终端宣布协议完成。你拥有完美的牌组，却发现门外的世界也被标成了可以删除的误差。")
 elif state.evidence >= 3 and state.homes >= 2 and state.mercy >= 5:
  state.ending = "未被写完的世界"
  note("同伴们逐一开口。面具后的叙述终于失去了唯一的权威。门外，是你们共同留下的世界。")
 elif state.get("spared", false) and state.homes >= 1:
  state.ending = "灰烬里的房子"
  note("她把最后一张牌变成了房屋。废墟之上，仍有可以重新开始的生活。")
 elif state.power >= 5:
  state.ending = "金色继承人"
  note("你坐上对面的椅子。面具恰好合适。门打开，下一个旅人走了进来。")
 else:
  state.ending = "残页守望者"
  note("门开了。你带着尚未拼合的证言离开，约定下一次回来时，不再只为赢牌。")

func save_to(path: String) -> bool:
 if int(state.get("stage", Catalog.BOSSES.size())) < Catalog.BOSSES.size(): ensure_campaign_data()
 var stored = state.duplicate(true)
 stored.rng = str(rng.state)
 stored.seed = str(rng.seed)
 if not SaveValidation.valid_state(stored): return false
 var file = FileAccess.open(path + ".tmp", FileAccess.WRITE)
 if file == null: return false
 file.store_string(JSON.stringify(stored))
 file.flush()
 file.close()
 var success = DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"), ProjectSettings.globalize_path(path)) == OK
 if success: state.rng = rng.state
 return success

func load_from(path: String) -> bool:
 if not FileAccess.file_exists(path): return false
 var data = JSON.parse_string(FileAccess.get_file_as_string(path))
 if not SaveValidation.migrate_legacy_definitions(data): return false
 if not SaveValidation.valid_state(data): return false
 var legacy_battle_queue: bool = data.get("battle", {}) is Dictionary and data.get("phase", "") == "battle" and not data.battle.has("enemy_queue")
 SaveValidation.normalize_state(data)
 if not data.has("boss_forms"): data["boss_forms"] = {}
 if not data.has("pack_openings"): data["pack_openings"] = 0
 if not data.has("pack_shop_stages"): data["pack_shop_stages"] = []
 state = data
 ensure_campaign_data()
 Records.normalize_state(state)
 rng.seed = int(state.seed)
 rng.state = int(state.rng)
 if state.get("battle") is Dictionary:
  for side in ["board", "enemy", "enemy_queue"]:
   for field_unit in state.battle.get(side, []):
    if field_unit is Dictionary and not field_unit.has("base_atk"):
     var base_data: Dictionary = card_definition(field_unit.id, "", bool(field_unit.get("inherited", false))) if side == "board" else Catalog.card(field_unit.id)
     field_unit["base_atk"] = int(base_data.atk)
 if legacy_battle_queue and state.battle.has("enemy_draw"):
  EnemyReinforcements.plan_next(state.battle, rng, int(state.stage), Callable(self, "_enemy_unit"))
  state.rng = rng.state
 return true

func valid_cards(values) -> bool:
 return SaveValidation.valid_cards(values)

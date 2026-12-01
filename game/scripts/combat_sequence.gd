extends RefCounted
## Transient combat presentation records. No RNG, prices or damage rules live here.

const DifficultyRules = preload("res://scripts/difficulty_rules.gd")

static func plan(side: String, source_lane: int, target_lanes: Array, hits: int, lane_count: int) -> Array:
 var result: Array=[]
 if side not in ["board","enemy"] or source_lane<0 or source_lane>=lane_count or hits<1:return result
 var ordered: Array=[]
 for lane in target_lanes:
  if not (lane is int or lane is float) or not is_finite(float(lane)) or floor(float(lane))!=float(lane) or lane<0 or lane>=lane_count:return []
  ordered.append(int(lane))
 ordered.sort()
 # Resolve one target's chain before moving right to the next target.
 for lane in ordered:
  for hit in range(hits):
   result.append({"kind":"attack","source_side":side,"source_lane":source_lane,"target_side":"enemy" if side=="board" else "board","target_lane":lane,"hit_index":hit})
 return result

static func vital_event(state: Dictionary, step: Dictionary) -> Dictionary:
 var source_side := str(step.get("source_side", ""))
 var source_lane := int(step.get("source_lane", -1))
 var source_unit: Dictionary = {}
 if source_side in ["board", "enemy"] and source_lane >= 0 and source_lane < state.battle.get(source_side, []).size():
  var source = state.battle[source_side][source_lane]
  if source is Dictionary:
   source_unit=source.duplicate(true)
 return {
  "kind":"vitals",
  "source_side":source_side,
  "source_lane":source_lane,
  "source_unit":source_unit,
  "vital_steps":[step.duplicate(true)],
  "board_after":state.battle.board.duplicate(true),
  "enemy_after":state.battle.enemy.duplicate(true),
  "player_damage":int(step.get("amount", 0)) if step.get("kind", "") == "damage" and step.get("owner", "") == "board" else 0,
  "damage_dealt":0
 }

static func unit_vital_event(state: Dictionary, step: Dictionary) -> Dictionary:
 var source_side := str(step.get("source_side", ""))
 var source_lane := int(step.get("source_lane", -1))
 var source_unit: Dictionary = {}
 if source_side in ["board", "enemy"] and source_lane >= 0 and source_lane < state.battle.get(source_side, []).size():
  var source = state.battle[source_side][source_lane]
  if source is Dictionary:
   source_unit = source.duplicate(true)
 return {
  "kind": "unit_vitals",
  "source_side": source_side,
  "source_lane": source_lane,
  "source_unit": source_unit,
  "unit_vital_steps": [step.duplicate(true)],
  "vital_steps": [],
  "board_after": state.battle.board.duplicate(true),
  "enemy_after": state.battle.enemy.duplicate(true),
  "player_damage": 0,
  "damage_dealt": 0
 }

static func begin(state: Dictionary, strike: Dictionary, player_damage: int) -> Dictionary:
 var event=strike.duplicate(true)
 event.source_unit=state.battle[strike.source_side][strike.source_lane].duplicate(true)
 event.damage_before=player_damage
 var targets: Array = state.battle[strike.target_side].duplicate()
 var target_hp: Array = []
 for target in targets:
  target_hp.append(int(target.hp) if target is Dictionary else 0)
 event._target_refs=targets
 event._target_hp_before=target_hp
 event._opponent_hp_before=int(state.battle.enemy_hp if strike.source_side == "board" else state.hp)
 return event

static func finish(event: Dictionary, state: Dictionary, player_damage: int) -> void:
 event.board_after=state.battle.board.duplicate(true)
 event.enemy_after=state.battle.enemy.duplicate(true)
 event.player_damage=maxi(0,player_damage-int(event.damage_before))
 var damage_dealt := 0
 var target_refs: Array = event.get("_target_refs", [])
 var target_hp_before: Array = event.get("_target_hp_before", [])
 for index in range(mini(target_refs.size(), target_hp_before.size())):
  var target = target_refs[index]
  if target is Dictionary:
   damage_dealt += maxi(0, int(target_hp_before[index]) - int(target.get("hp", target_hp_before[index])))
 var opponent_hp_after: int = int(state.battle.enemy_hp if event.source_side == "board" else state.hp)
 var opponent_hp_before: int = maxi(0, int(event.get("_opponent_hp_before", opponent_hp_after)))
 var boss_health_is_entity: bool = event.source_side == "board" and int(state.battle.get("boss_health_mode", 0)) == DifficultyRules.BOSS_HEALTH_MODE
 if not boss_health_is_entity:
  damage_dealt += maxi(0, opponent_hp_before - maxi(0, opponent_hp_after))
 event.damage_dealt=damage_dealt
 event.erase("damage_before")
 event.erase("_target_refs")
 event.erase("_target_hp_before")
 event.erase("_opponent_hp_before")

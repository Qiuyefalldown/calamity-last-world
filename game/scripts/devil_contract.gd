extends RefCounted
## One regional bargain. Rules mutate supplied state; rendering never grants rewards.

const Catalog = preload("res://scripts/catalog.gd")
# Keep this bound aligned with SaveValidation without creating a dependency cycle.
const MAX_ORE := 1000000000
const CONTRACTS := {
	"thin_hand": {"title": "空缺的席位", "cost": "每场战斗初始手牌少 1 张（仍保留资源卡保底）", "reward": 8},
	"sealed_net": {"title": "禁猎之誓", "cost": "本区域战斗不能收编敌人", "reward": 10},
	"blood_tithe": {"title": "血税", "cost": "每场新战斗开始时损失 3 生命，至少保留 1 点", "reward": 12},
}

static func valid_integer(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float): return false
	var number := float(value)
	return is_finite(number) and floor(number) == number and number >= minimum and number <= maximum

static func active(state: Dictionary) -> bool:
	var id: Variant = state.get("devil_contract_id", "")
	var stage: Variant = state.get("devil_contract_stage", -1)
	var current_stage: Variant = state.get("stage", -2)
	return id is String and CONTRACTS.has(id) and valid_integer(stage, 0, Catalog.BOSSES.size() - 1) and valid_integer(current_stage, 0, Catalog.BOSSES.size() - 1) and int(stage) == int(current_stage)

static func is_capture_blocked(state: Dictionary) -> bool:
	return active(state) and state.devil_contract_id == "sealed_net"

static func restriction_label(state: Dictionary) -> String:
	if not active(state): return ""
	match str(state.devil_contract_id):
		"thin_hand": return "契约：起手 -1 张（资源卡保底）"
		"sealed_net": return "契约：本区域禁止收编"
		"blood_tithe": return "契约：每场新战斗开局 -3 生命（至少留 1）"
	return ""

static func prepare(data: Dictionary) -> bool:
	# Validate optional save fields before normalization. Missing fields are old saves.
	var id: Variant = data.get("devil_contract_id", "")
	var stage: Variant = data.get("devil_contract_stage", -1)
	var used: Variant = data.get("devil_contract_node_used", {})
	var history: Variant = data.get("route_history", [])
	if not id is String or (id != "" and not CONTRACTS.has(id)): return false
	if not valid_integer(stage, -1, Catalog.BOSSES.size() - 1): return false
	if not used is Dictionary or not history is Array: return false
	var signed_stages := {}
	for key in used:
		if not key is String or not used[key] is bool or not used[key]: return false
		var parts: PackedStringArray = key.split(":", true)
		if parts.size() != 2 or not parts[0].is_valid_int(): return false
		var signed_stage := int(parts[0])
		if str(signed_stage) != parts[0] or signed_stage < 0 or signed_stage >= Catalog.BOSSES.size(): return false
		if signed_stages.has(signed_stage) or not _has_event_record(history, signed_stage, parts[1]): return false
		signed_stages[signed_stage] = true
	if id == "": return int(stage) == -1
	return active(data) and signed_stages.has(int(stage))

static func _has_event_record(history: Array, stage: int, node_id: String) -> bool:
	for item in history:
		if not item is Dictionary: continue
		if not valid_integer(item.get("stage"), 0, Catalog.BOSSES.size() - 1): continue
		if not valid_integer(item.get("step"), 0, 4): continue
		if int(item.stage) != stage or item.get("choice") != "devil_contract" or item.get("node_id") != node_id: continue
		for column in range(4):
			if node_id == "l%d-c%d" % [int(item.step), column]: return true
	return false

static func sign(state: Dictionary, contract_id: String, current_node: String) -> bool:
	if not CONTRACTS.has(contract_id) or not prepare(state): return false
	if state.get("phase", "") != "camp" or state.get("route_destination", "") != "devil_contract": return false
	if state.get("route_version", 1) != 3 or not valid_integer(state.get("route_step"), 1, 5): return false
	if not valid_integer(state.get("stage"), 0, Catalog.BOSSES.size() - 1): return false
	var history: Array = state.get("route_history", [])
	if history.is_empty() or not history.back() is Dictionary: return false
	var record: Dictionary = history.back()
	if not _has_event_record([record], int(state.stage), current_node): return false
	if int(record.step) != int(state.route_step) - 1: return false
	var use_key := "%d:%s" % [int(state.stage), current_node]
	var used: Dictionary = state.get("devil_contract_node_used", {})
	if used.has(use_key) or active(state): return false
	# A completed bargain in this region must never be replaced by another one.
	for key in used:
		if key.begins_with("%d:" % int(state.stage)): return false
	var reward := int(CONTRACTS[contract_id].reward)
	if not valid_integer(state.get("ore"), 0, MAX_ORE - reward): return false
	var updated_uses := used.duplicate()
	updated_uses[use_key] = true
	state.devil_contract_node_used = updated_uses
	state.devil_contract_id = contract_id
	state.devil_contract_stage = int(state.stage)
	state.ore = int(state.ore) + reward
	return true

static func clear(state: Dictionary) -> void:
	state.devil_contract_id = ""
	state.devil_contract_stage = -1

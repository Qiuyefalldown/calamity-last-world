extends RefCounted
## Stateless validation and normalization for version-one run saves.

const Catalog = preload("res://scripts/catalog.gd")
const EnemyEncounters = preload("res://scripts/enemy_encounters.gd")
const CardTraits = preload("res://scripts/card_traits.gd")
const CardDefinitionMigration = preload("res://scripts/card_definition_migration.gd")
const CardBalanceMigration = preload("res://scripts/card_balance_migration.gd")
const CombatAfflictions = preload("res://scripts/combat_afflictions.gd")
const Expedition = preload("res://scripts/expedition.gd")
const Records = preload("res://scripts/expedition_records.gd")
const Inheritance = preload("res://scripts/inheritance.gd")
const Battlefield = preload("res://scripts/battlefield.gd")
const PackRewards = preload("res://scripts/pack_rewards.gd")
const CardPacks = preload("res://scripts/card_packs.gd")
const BattleEnergy = preload("res://scripts/battle_energy.gd")
const FusionStacks = preload("res://scripts/fusion_stacks.gd")
const DifficultyRules = preload("res://scripts/difficulty_rules.gd")

const MAX_STAGE = 8
const MAX_HP = 10000
const MAX_ORE = 1000000000
const MAX_COUNTER = 1000000
const MAX_UNIT_STAT = 1000000
const MAX_BATTLE_TURNS = 1000000
const MAX_UNIT_UID = 2147483647
const PHASES = ["camp", "battle", "boss_reward", "card_reward", "ending"]
const ENDINGS = ["烛火熄灭", "旅人离席", "无瑕的实验", "未被写完的世界", "灰烬里的房子", "金色继承人", "残页守望者"]

static func integer_in_range(value: Variant, minimum: int, maximum: int) -> bool:
	if not (value is int or value is float): return false
	var number := float(value)
	if not is_finite(number): return false
	if floor(number) != number or number < minimum or number > maximum: return false
	return true

static func canonical_int64(text: Variant) -> bool:
	if not text is String or not text.is_valid_int(): return false
	return str(int(text)) == text

static func valid_cards(values: Variant, minimum: int = 0, maximum: int = 1000) -> bool:
	if not values is Array or values.size() < minimum or (maximum >= 0 and values.size() > maximum): return false
	for id in values:
		if not id is String or not Catalog.CARDS.has(id): return false
	return true

static func migrate_legacy_definitions(data: Variant) -> bool:
	if not data is Dictionary: return false
	var work: Dictionary = data.duplicate(true)
	if not BattleEnergy.prepare_for_load(work.get("battle", {})): return false
	if not CardBalanceMigration.migrate(work): return false
	if not CardDefinitionMigration.migrate_legacy_definitions(work): return false
	if not DifficultyRules.migrate_save(work): return false
	FusionStacks.migrate_battle(work.get("battle", {}))
	data.clear()
	data.merge(work, true)
	return true

static func valid_unit(value: Variant) -> bool:
	if not value is Dictionary: return false
	for key in ["id", "name", "cost", "atk", "hp", "max_hp", "sigil", "text", "color"]:
		if not value.has(key): return false
	var id = value.id
	if not id is String or not Catalog.CARDS.has(id): return false
	var base: Dictionary = Catalog.CARDS[id]
	var definition: Dictionary = Catalog.card(id)
	if base.get("effect", "") != "": return false
	if not value.name is String or value.name != base.name: return false
	if not value.sigil is String or value.sigil != definition.get("sigil", ""): return false
	if not value.get("traits") is Array or not _valid_traits(value.traits, definition): return false
	if not value.text is String or not value.color is String or value.color != base.color: return false
	if not integer_in_range(value.cost, 0, 10): return false
	if not integer_in_range(value.atk, 0, MAX_UNIT_STAT): return false
	if not integer_in_range(value.hp, 1, MAX_UNIT_STAT): return false
	if not integer_in_range(value.max_hp, 1, MAX_UNIT_STAT) or value.hp > value.max_hp: return false
	if not integer_in_range(value.get("unit_uid", null), 1, MAX_UNIT_UID): return false
	if not value.has("statuses"): return false
	if value.get("boss", false) is bool:
		if bool(value.get("boss", false)) != bool(base.get("boss", false)): return false
	else: return false
	if value.has("effect") and (not value.effect is String or value.effect != base.get("effect", "")): return false
	if value.has("form") and (not value.form is String or not value.form in ["契约", "战利品"]): return false
	if value.has("life_cost") and not integer_in_range(value.life_cost, 0, 100): return false
	for key in ["temporary", "source_id", "scenery", "ore_on_death"]:
		if base.has(key):
			if not value.has(key) or value.get(key) != base[key]: return false
		elif value.has(key):
			return false
	if value.has("temp_rounds_left"):
		if not bool(base.get("temporary", false)) or not integer_in_range(value.temp_rounds_left, 1, 3): return false
	elif bool(base.get("temporary", false)):
		return false
	if value.has("netted") and not value.netted is bool: return false
	if value.has("inherited") and not value.inherited is bool: return false
	if value.has("boss_entity"):
		if not value.boss_entity is bool or not value.boss_entity or not bool(base.get("boss", false)): return false
	if value.has("base_atk") and not integer_in_range(value.base_atk, 0, MAX_UNIT_STAT): return false
	if value.has("bloodline_source_uid"):
		if not id in ["token_cataclysm", "token_catastrophe"] or not integer_in_range(value.bloodline_source_uid, 1, MAX_UNIT_UID): return false
	if not CardDefinitionMigration.valid_unit_auxiliary(value, id): return false
	if value.has("collapse_turn"):
		if not base.get("collapse", false) or not integer_in_range(value.collapse_turn, 1, MAX_BATTLE_TURNS + 1): return false
	for key in ["token", "collapse", "drop", "entry", "aura", "auto_summon", "tags", "canonical_name"]:
		if base.has(key) and value.get(key) != base[key]: return false
		if not base.has(key) and value.has(key): return false
	return true

static func _valid_traits(values: Array, definition: Dictionary) -> bool:
	var seen: Dictionary = {}
	for trait_value in values:
		if not trait_value is String or not CardTraits.KNOWN_TRAITS.has(trait_value) or seen.has(trait_value): return false
		seen[trait_value] = true
	return values == definition.get("traits", [])

static func valid_battle(battle: Variant, state: Dictionary, phase: String) -> bool:
	if not battle is Dictionary: return false
	var lane_count_value: Variant = battle.get("lane_count", Battlefield.DEFAULT_LANE_COUNT)
	if not Battlefield.valid_lane_count(lane_count_value): return false
	var lane_count := int(lane_count_value)
	var required = ["boss", "boss_id", "enemy_hp", "enemy_max_hp", "turn", "energy", "energy_cap", "rage", "adrenaline", "board", "enemy", "hand", "draw", "discard", "captured", "moved", "hurt", "can_spare", "next_unit_uid", "owner_statuses", "fusion_stacks"]
	for key in required:
		if not battle.has(key): return false
	if not battle.boss is bool or not battle.boss_id is String: return false
	if not integer_in_range(battle.next_unit_uid, 1, MAX_UNIT_UID + 1) or not CombatAfflictions.valid_owner_statuses(battle.owner_statuses): return false
	if not integer_in_range(battle.enemy_max_hp, 1, MAX_HP): return false
	if not integer_in_range(battle.enemy_hp, -MAX_HP, MAX_HP): return false
	if not integer_in_range(battle.turn, 1, MAX_BATTLE_TURNS): return false
	if not integer_in_range(battle.energy_cap, 2, BattleEnergy.MAX_CAP) or not integer_in_range(battle.energy, 0, int(battle.energy_cap)): return false
	if int(battle.energy_cap) < mini(BattleEnergy.MAX_CAP, int(battle.turn) + 1): return false
	if not integer_in_range(battle.rage, 0, 6): return false
	if not integer_in_range(battle.adrenaline, 0, 3): return false
	if battle.has("hazard") and not integer_in_range(battle.hazard, 0, lane_count - 1): return false
	if battle.has("boss_entity_uid") and not integer_in_range(battle.boss_entity_uid, 0, MAX_UNIT_UID): return false
	if battle.has("boss_health_mode"):
		if not integer_in_range(battle.boss_health_mode, 0, DifficultyRules.BOSS_HEALTH_MODE): return false
		if int(battle.boss_health_mode) == DifficultyRules.BOSS_HEALTH_MODE:
			if not battle.boss or not integer_in_range(battle.get("boss_entity_uid", null), 0, MAX_UNIT_UID): return false
		elif int(battle.get("boss_entity_uid", 0)) != 0: return false
	elif battle.has("boss_entity_uid") and int(battle.boss_entity_uid) != 0: return false
	if battle.has("ward") and not integer_in_range(battle.ward, 0, MAX_COUNTER): return false
	for key in ["captured", "moved", "hurt", "can_spare"]:
		if not battle[key] is bool: return false
	for key in ["battery_used", "spare_offered"]:
		if battle.has(key) and not battle[key] is bool: return false
	if not valid_cards(battle.hand, 0, 8) or not valid_cards(battle.draw, 0, -1) or not valid_cards(battle.discard, 0, -1): return false
	if battle.has("fused_this_turn") and not battle.fused_this_turn is bool: return false
	if battle.has("exiled") and not valid_cards(battle.exiled, 0, -1): return false
	if battle.has("scenery_template") or battle.has("scenery_units"):
		if not battle.has("scenery_template") or not battle.has("scenery_units"): return false
		if not battle.scenery_template is String or not battle.scenery_template in ["", "forest_edge", "old_growth", "fallen_path", "rocky_glade"]: return false
		if not battle.scenery_units is Array or battle.scenery_units.size() > lane_count: return false
		if bool(battle.get("boss", false)) and (not battle.scenery_template.is_empty() or not battle.scenery_units.is_empty()): return false
		var scenery_lanes: Dictionary = {}
		for scenery in battle.scenery_units:
			if not scenery is Dictionary or scenery.size() != 2 or not scenery.has("lane") or not scenery.has("id"): return false
			if not integer_in_range(scenery.lane, 0, lane_count - 1) or not scenery.id is String or not Catalog.is_scenery(scenery.id): return false
			if scenery_lanes.has(int(scenery.lane)): return false
			scenery_lanes[int(scenery.lane)] = str(scenery.id)
	if battle.has("enemy_draw"):
		if not valid_cards(battle.enemy_draw, 0, 1000): return false
		for id in battle.enemy_draw:
			if not _valid_enemy_card(str(id)): return false
		if int(battle.get("boss_health_mode", 0)) == DifficultyRules.BOSS_HEALTH_MODE:
			var expected_boss_count := 1 if int(battle.get("boss_entity_uid", 0)) == 0 else 0
			if battle.enemy_draw.count(str(battle.boss_id)) != expected_boss_count: return false
	if battle.has("enemy_encounter") and not _valid_enemy_encounter(battle.enemy_encounter, state, battle): return false
	var seen_unit_uids: Dictionary = {}
	var maximum_unit_uid := 0
	for side in ["board", "enemy"]:
		if not battle[side] is Array or battle[side].size() != lane_count: return false
		for unit in battle[side]:
			if unit != null and not valid_unit(unit): return false
			if unit is Dictionary:
				var uid := int(unit.unit_uid)
				if seen_unit_uids.has(uid): return false
				seen_unit_uids[uid] = true
				maximum_unit_uid = maxi(maximum_unit_uid, uid)
			if unit is Dictionary and unit.get("collapse", false):
				if not unit.has("collapse_turn") or int(unit.collapse_turn) > int(battle.turn) + 1: return false
	if battle.has("enemy_queue"):
		if not battle.enemy_queue is Array or battle.enemy_queue.size() != lane_count: return false
		var queued_count := 0
		for pending in battle.enemy_queue:
			if pending == null: continue
			queued_count += 1
			if queued_count > lane_count or not valid_unit(pending) or not _valid_enemy_card(str(pending.get("id", ""))): return false
			var queued_uid := int(pending.unit_uid)
			if seen_unit_uids.has(queued_uid): return false
			seen_unit_uids[queued_uid] = true
			maximum_unit_uid = maxi(maximum_unit_uid, queued_uid)
	if int(battle.get("boss_health_mode", 0)) == DifficultyRules.BOSS_HEALTH_MODE:
		if not battle.has("enemy_draw") or not battle.has("enemy_queue"): return false
		var marked_entities: Array = []
		for side in ["enemy", "enemy_queue"]:
			for lane in range(battle.get(side, []).size()):
				var entity: Variant = battle[side][lane]
				if entity is Dictionary and bool(entity.get("boss_entity", false)):
					marked_entities.append({"side": side, "lane": lane, "unit": entity})
		if int(battle.get("boss_entity_uid", 0)) == 0:
			var expected_hp := DifficultyRules.boss_entity_hp(str(battle.boss_id), Catalog.CARDS)
			if not marked_entities.is_empty() or int(battle.enemy_hp) != expected_hp or int(battle.enemy_max_hp) != expected_hp: return false
		else:
			var entity_alive := int(battle.enemy_hp) > 0 or (bool(state.get("spared", false)) and phase == "ending")
			if marked_entities.size() != (1 if entity_alive else 0): return false
			if marked_entities.is_empty():
				if int(battle.enemy_hp) != 0: return false
			else:
				var boss_entity: Dictionary = marked_entities[0].unit
				if str(boss_entity.id) != str(battle.boss_id) or int(boss_entity.unit_uid) != int(battle.boss_entity_uid): return false
				if int(boss_entity.max_hp) != DifficultyRules.boss_entity_hp(str(battle.boss_id), Catalog.CARDS): return false
				if int(battle.enemy_max_hp) != int(boss_entity.max_hp) or int(battle.enemy_hp) != maxi(0, int(boss_entity.hp)): return false
				if phase == "battle" and marked_entities[0].side == "enemy_queue" and int(battle.enemy_hp) != int(battle.enemy_max_hp): return false
		for unit_value in battle.board:
			if unit_value is Dictionary and unit_value.has("boss_entity"): return false
	else:
		for side in ["board", "enemy", "enemy_queue"]:
			for unit_value in battle.get(side, []):
				if unit_value is Dictionary and unit_value.has("boss_entity"): return false
	if not battle.fusion_stacks is Array or battle.fusion_stacks.size() != lane_count: return false
	var overlay_count := 0
	for lane in range(lane_count):
		var stack: Variant = battle.fusion_stacks[lane]
		if not stack is Array or stack.size() > FusionStacks.max_stack_size(): return false
		overlay_count += stack.size()
		if not stack.is_empty() and not battle.board[lane] is Dictionary: return false
		for entry in stack:
			if not entry is Dictionary or entry.size() != 6: return false
			for key in ["id", "inherited", "paid_energy", "source", "origin_lane", "unit"]:
				if not entry.has(key): return false
			if not entry.id is String or not Catalog.CARDS.has(entry.id) or not entry.inherited is bool: return false
			if not integer_in_range(entry.paid_energy, 0, BattleEnergy.MAX_CAP): return false
			if not integer_in_range(entry.origin_lane, -1, lane_count - 1) or not entry.unit is Dictionary: return false
			if entry.source == "hand":
				if int(entry.origin_lane) != -1 or int(entry.paid_energy) > int(Catalog.CARDS[entry.id].cost) or not entry.unit.is_empty(): return false
			elif entry.source == "board":
				if int(entry.origin_lane) < 0 or int(entry.origin_lane) == lane or int(entry.paid_energy) != 0: return false
				if not valid_unit(entry.unit) or str(entry.unit.id) != str(entry.id) or bool(entry.unit.get("inherited", false)) != bool(entry.inherited): return false
				var uid := int(entry.unit.unit_uid)
				if seen_unit_uids.has(uid): return false
				seen_unit_uids[uid] = true
				maximum_unit_uid = maxi(maximum_unit_uid, uid)
			else: return false
		if not stack.is_empty() and not FusionStacks.is_valid_partial_stack(battle, lane): return false
	if battle.hand.size() + overlay_count > 8: return false
	if int(battle.next_unit_uid) <= maximum_unit_uid: return false
	if battle.boss:
		var known_boss := false
		for boss in Catalog.BOSSES:
			if battle.boss_id == boss.id: known_boss = true
		if not known_boss: return false
		if phase_requires_battle(phase):
			if state.stage >= Catalog.BOSSES.size() or battle.boss_id != Catalog.BOSSES[int(state.stage)].id: return false
		if phase == "boss_reward" and not state.defeated.has(battle.boss_id): return false
	else:
		if battle.boss_id != "": return false
		if phase == "boss_reward": return false
	if battle.can_spare and (not battle.boss or battle.boss_id != "calamitas" or not battle.get("spare_offered", true)): return false
	if phase == "battle" and (state.hp <= 0 or battle.enemy_hp <= 0 or battle.enemy_hp > battle.enemy_max_hp): return false
	var spared_ending: bool = phase == "ending" and bool(state.get("spared", false)) and battle.boss and str(battle.boss_id) == "calamitas"
	if bool(state.get("spared", false)) and not spared_ending: return false
	if phase in ["boss_reward", "card_reward"] and battle.enemy_hp > 0: return false
	return true

static func valid_state(data: Variant) -> bool:
	if not data is Dictionary: return false
	if data.has("starter_id") and (not data.starter_id is String or not Catalog.StarterDecks.has_deck(data.starter_id)): return false
	if not integer_in_range(data.get("version"), 1, 1) or not data.get("phase", "") is String or not data.phase in PHASES: return false
	if not integer_in_range(data.get("difficulty_version", null), DifficultyRules.VERSION, DifficultyRules.VERSION): return false
	if not integer_in_range(data.get("card_rules_version", null), 2, 2): return false
	if not integer_in_range(data.get("balance_version", null), 1, 1): return false
	var ranges = {
		"hp": [0, MAX_HP], "max_hp": [1, MAX_HP], "ore": [0, MAX_ORE],
		"mercy": [0, MAX_COUNTER], "power": [0, MAX_COUNTER], "evidence": [0, 3],
		"homes": [0, 4], "stage": [0, MAX_STAGE],
	}
	for key in ranges:
		if not data.has(key) or not integer_in_range(data[key], ranges[key][0], ranges[key][1]): return false
	if data.hp > data.max_hp: return false
	if data.stage == MAX_STAGE and data.phase != "ending": return false
	if data.phase == "ending":
		if not data.get("ending", "") is String or not data.ending in ENDINGS: return false
	else:
		if data.get("ending", "") != "": return false
	if not data.get("seed") is String or not canonical_int64(data.seed): return false
	if not data.get("rng") is String or not canonical_int64(data.rng): return false
	if not valid_cards(data.get("deck"), 8, -1) or not valid_cards(data.get("defeated"), 0, Catalog.BOSSES.size()): return false
	for id in data.deck:
		if not Catalog.is_collectible(id): return false
	var defeated_seen = {}
	for id in data.defeated:
		if not Catalog.CARDS[id].get("boss", false) or defeated_seen.has(id): return false
		defeated_seen[id] = true
	if not data.get("log") is Array or data.log.size() > 50: return false
	for line in data.log:
		if not line is String: return false
	if data.has("spared") and not data.spared is bool: return false
	if bool(data.get("spared", false)) and (data.phase != "ending" or not data.get("battle") is Dictionary or str(data.battle.get("boss_id", "")) != "calamitas"): return false
	if data.has("scouted") and not data.scouted is bool: return false
	if data.has("pack_openings") and not integer_in_range(data.pack_openings, 0, MAX_COUNTER): return false
	if data.has("pack_shop_stages"):
		if not data.pack_shop_stages is Array or data.pack_shop_stages.size() > Catalog.BOSSES.size(): return false
		if not data.get("shop_stages", []) is Array: return false
		var pack_stages_seen := {}
		for pack_stage in data.pack_shop_stages:
			if not integer_in_range(pack_stage, 0, Catalog.BOSSES.size() - 1) or pack_stages_seen.has(int(pack_stage)): return false
			if not Expedition.contains_integer(data.get("shop_stages", []), int(pack_stage)): return false
			pack_stages_seen[int(pack_stage)] = true
	if data.has("pending_pack"):
		if not PackRewards.valid_pending(data.pending_pack, data): return false
		if data.phase != "camp" or data.get("route_destination", "") != "shop": return false
		if not data.get("pack_shop_stages", []) is Array: return false
		if not Expedition.contains_integer(data.get("pack_shop_stages", []), int(data.pending_pack.stage)): return false
		if int(data.get("pack_openings", 0)) <= int(data.pending_pack.opening_index): return false
		var pack_definition = CardPacks.catalog(str(data.pending_pack.pack_id))
		if pack_definition.is_empty(): return false
		if data.has("shop_pack_offers"):
			if not data.shop_pack_offers.has(str(data.pending_pack.pack_id)): return false
		elif str(pack_definition.region) != str(Catalog.BOSSES[int(data.stage)].get("biome", "")):
			return false
	if data.has("boss_forms"):
		if not data.boss_forms is Dictionary: return false
		for id in data.boss_forms:
			if not id is String or not Catalog.CARDS.has(id) or not Catalog.CARDS[id].get("boss", false): return false
			if not data.boss_forms[id] in ["contract", "trophy"]: return false
	if phase_requires_battle(data.phase):
		if not valid_battle(data.get("battle"), data, data.phase): return false
		if data.phase == "card_reward":
			if not valid_cards(data.get("rewards"), 3, 3): return false
			var reward_seen = {}
			for id in data.rewards:
				if Catalog.requires_boss_defeat(id) or not Catalog.is_collectible(id) or reward_seen.has(id): return false
				reward_seen[id] = true
	elif data.has("battle"):
		# Completed battle data remains in camp/ending saves and is read by profile collection tracking.
		if not valid_battle(data.battle, data, data.phase): return false
	if not Expedition.valid_campaign_data(data) or not valid_campaign_numeric_bounds(data) or not Records.validate_state(data) or not Inheritance.valid_instance_tracking(data): return false
	return true

static func valid_campaign_numeric_bounds(data: Dictionary) -> bool:
	if data.has("materials"):
		for key in ["wood", "crystal", "scrap"]:
			if data.materials[key] > MAX_ORE: return false
	if data.has("upgrades"):
		for id in data.upgrades:
			if data.upgrades[id].attack > Expedition.MAX_CARD_UPGRADE_LEVELS or data.upgrades[id].health > Expedition.MAX_CARD_UPGRADE_LEVELS: return false
			if data.upgrades[id].attack + data.upgrades[id].health > Expedition.MAX_CARD_UPGRADE_LEVELS: return false
	return true

static func phase_requires_battle(phase: String) -> bool:
	return phase in ["battle", "boss_reward", "card_reward"]

static func normalize_state(data: Dictionary) -> void:
	if not data.has("starter_id"): data["starter_id"] = "classic"
	if data.has("card_rules_version"): data.card_rules_version = int(data.card_rules_version)
	if data.has("balance_version"): data.balance_version = int(data.balance_version)
	if data.has("shop_offer_version"): data.shop_offer_version = int(data.shop_offer_version)
	for key in ["version", "difficulty_version", "hp", "max_hp", "ore", "mercy", "power", "evidence", "homes", "stage"]:
		data[key] = int(data[key])
	if data.has("pack_openings"): data.pack_openings = int(data.pack_openings)
	if data.has("pack_shop_stages") and data.pack_shop_stages is Array:
		for index in range(data.pack_shop_stages.size()): data.pack_shop_stages[index] = int(data.pack_shop_stages[index])
	if data.has("pending_pack") and data.pending_pack is Dictionary:
		for key in ["opening_index", "stage", "draw_version"]:
			if data.pending_pack.has(key): data.pending_pack[key] = int(data.pending_pack[key])
	if data.has("battle") and data.battle is Dictionary:
		var battle = data.battle
		BattleEnergy.normalize(battle)
		if not battle.has("fused_this_turn"): battle["fused_this_turn"] = false
		if not battle.has("exiled"): battle["exiled"] = []
		if not battle.has("lane_count"): battle["lane_count"] = Battlefield.DEFAULT_LANE_COUNT
		if not battle.has("enemy_queue"):
			battle["enemy_queue"] = Battlefield.empty_slots(int(battle.get("lane_count", Battlefield.DEFAULT_LANE_COUNT)))
		for key in ["lane_count", "enemy_hp", "enemy_max_hp", "turn", "energy", "rage", "adrenaline", "hazard", "boss_health_mode", "boss_entity_uid", "ward"]:
			if battle.has(key): battle[key] = int(battle[key])
		if battle.has("scenery_units") and battle.scenery_units is Array:
			for scenery in battle.scenery_units:
				if scenery is Dictionary and scenery.has("lane"): scenery.lane = int(scenery.lane)
		if battle.has("next_unit_uid"): battle.next_unit_uid = int(battle.next_unit_uid)
		if battle.has("enemy_encounter") and battle.enemy_encounter is Dictionary:
			for key in ["version", "stage", "pattern", "planned_turn"]:
				if battle.enemy_encounter.has(key): battle.enemy_encounter[key] = int(battle.enemy_encounter[key])
		if battle.has("owner_statuses"): battle.owner_statuses = CombatAfflictions.normalize_owner_statuses(battle.owner_statuses)
		for side in ["board", "enemy", "enemy_queue"]:
			if battle.has(side) and battle[side] is Array:
				for unit in battle[side]:
					_normalize_unit(unit)
		if battle.has("fusion_stacks") and battle.fusion_stacks is Array:
			for stack in battle.fusion_stacks:
				if not stack is Array: continue
				for entry in stack:
					if entry is Dictionary and entry.get("source", "") == "board": _normalize_unit(entry.get("unit"))
	if data.has("battle") and data.battle is Dictionary:
		var battle_optional = data.battle
		if not battle_optional.has("ward"): battle_optional["ward"] = 0
		if not battle_optional.has("battery_used"): battle_optional["battery_used"] = false
		if not battle_optional.has("spare_offered"): battle_optional["spare_offered"] = bool(battle_optional.get("can_spare", false))
	Expedition.normalize_campaign_data(data)
	Records.normalize_state(data)
	Inheritance.normalize_state(data)

static func _normalize_unit(unit: Variant) -> void:
	if not unit is Dictionary: return
	for key in ["cost", "atk", "hp", "max_hp", "life_cost", "collapse_turn", "base_atk", "temp_rounds_left", "ore_on_death", "bloodline_source_uid"]:
		if unit.has(key): unit[key] = int(unit[key])
	if unit.has("unit_uid"): unit.unit_uid = int(unit.unit_uid)
	if unit.has("statuses"): unit.statuses = CombatAfflictions.normalize_statuses(unit.statuses)

static func _valid_enemy_encounter(value: Variant, state: Dictionary, battle: Dictionary) -> bool:
	if not value is Dictionary or value.size() != 4: return false
	for key in ["version", "stage", "pattern", "planned_turn"]:
		if not value.has(key) or not _json_integer(value[key]): return false
	var encounter_stage := int(value.stage)
	var run_stage := int(state.get("stage", -1))
	var stage_matches := encounter_stage == run_stage
	if not stage_matches and phase_is_post_boss(state) and bool(battle.get("boss", false)) and float(battle.get("enemy_hp", 1)) <= 0.0 and run_stage == encounter_stage + 1 and encounter_stage >= 0 and encounter_stage < Catalog.BOSSES.size():
		stage_matches = str(battle.get("boss_id", "")) == str(Catalog.BOSSES[encounter_stage].id)
	return int(value.version) == 1 and stage_matches and EnemyEncounters.pattern_count(encounter_stage) == 2 and int(value.pattern) in [0, 1] and int(value.planned_turn) >= 0 and int(value.planned_turn) <= int(battle.turn)

static func phase_is_post_boss(state: Dictionary) -> bool:
	return str(state.get("phase", "")) != "battle"

static func _json_integer(value: Variant) -> bool:
	if not value is int and not value is float: return false
	var number := float(value)
	return is_finite(number) and number == floor(number) and number >= 0 and number <= 2147483647

static func _valid_enemy_card(id: String) -> bool:
	if not Catalog.CARDS.has(id): return false
	var card: Dictionary = Catalog.CARDS[id]
	return card.get("effect", "") == ""

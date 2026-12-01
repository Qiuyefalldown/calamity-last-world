extends RefCounted
## Run-scoped expedition rules. All methods operate on Run.state and retain no Run reference.

const Catalog = preload("res://scripts/catalog.gd")
const RouteGraph = preload("res://scripts/route_graph.gd")
const RouteSnapshot = preload("res://scripts/route_snapshot.gd")
const Economy = preload("res://scripts/expedition_economy.gd")
const ShopRefresh = preload("res://scripts/shop_refresh.gd")
const DevilContract = preload("res://scripts/devil_contract.gd")

const DEFAULTS = {
	"route_step": 0,
	"route_version": 1,
	"route_destination": "map",
	"route_history": [],
	"route_boss_ready": false,
	"free_event_uses": {"rest": false, "home": false, "forge": false},
	"node_free_uses": {},
	"active_forge_node": "",
	"forge_node_uses": 0,
	"shop_stages": [],
	"shop_offers": [],
	"shop_offer_pool": [],
	"shop_pack_pool": [],
	"shop_pack_offers": [],
	"shop_refresh_card_pool": [],
	"shop_refresh_used": false,
	"monument_event_used": false,
	"stellar_energy_bonus": 0,
	"stellar_altar_used": false,
	"devil_contract_id": "",
	"devil_contract_stage": -1,
	"devil_contract_node_used": {},
	"materials": {"wood": 2, "crystal": 0, "scrap": 0},
	"upgrades": {},
	"gear": "",
	"experiment": 0,
	"flags": {},
	"room": {"clues": [], "opened": false, "claimed": [], "symbols": ["moon", "moon", "moon"]},
}
const ROOM_CLUES = ["window", "cards", "candle"]
const EVIDENCE_KEYS = ["drawer", "map", "terminal"]
const ROOM_SYMBOLS = ["moon", "wave", "flame"]
const ROUTE_CHOICES = ["mine", "ruins", "hunt"]
const MAX_CARD_UPGRADE_LEVELS := 10000

static func ensure_campaign_data(state: Dictionary) -> void:
	var migrate_node_free_uses := not state.has("node_free_uses")
	var migrate_shop_pack_pool := not state.has("shop_pack_pool")
	var migrate_shop_pack_offers := not state.has("shop_pack_offers")
	var migrate_shop_refresh_pool := not state.has("shop_refresh_card_pool")
	for key in DEFAULTS:
		if not state.has(key):
			state[key] = DEFAULTS[key].duplicate(true) if DEFAULTS[key] is Dictionary or DEFAULTS[key] is Array else DEFAULTS[key]
	if int(state.get("route_version", 1)) == 2 and state.get("route_destination", "") == "forge" and str(state.get("active_forge_node", "")) == "":
		for record in state.get("route_history", []):
			if record is Dictionary and int(record.get("stage", -1)) == int(state.get("stage", -2)) and record.get("choice", "") == "forge" and record.get("node_id", "") is String:
				state.active_forge_node = record.node_id
				state.forge_node_uses = 0
				break
	if not state.has("route_graph_snapshot") and state.has("seed") and state.has("stage") and int(state.stage) < Catalog.BOSSES.size():
		var old_version := int(state.get("route_version", 1))
		var current_stage := int(state.stage)
		var current_step := int(state.get("route_step", 0))
		var history: Array = state.get("route_history", [])
		var graph := RouteGraph.generate(state.seed, current_stage)
		if current_step > 0: graph = RouteSnapshot.migrate_visited_history(graph, history, current_stage, current_step)
		state.route_graph_snapshot = graph
		state.route_version = 3
		state.route_boss_ready = old_version == 1 and current_step >= 3
	if not state.room.has("symbols"):
		state.room["symbols"] = ["moon", "moon", "moon"]
	if migrate_node_free_uses:
		state.node_free_uses = _migrate_legacy_free_uses(state)
	if migrate_shop_pack_pool:
		state.shop_pack_pool = ShopRefresh.package_pool() if state.get("route_destination", "") == "shop" else []
	if migrate_shop_pack_offers:
		state.shop_pack_offers = ShopRefresh.packages_for_region(int(state.get("stage", 0)), state.shop_pack_pool) if state.get("route_destination", "") == "shop" else []
	if migrate_shop_refresh_pool:
		state.shop_refresh_card_pool = Economy.current_shop_pool() if state.get("route_destination", "") == "shop" else []

static func is_nonnegative_int(value: Variant) -> bool:
	if not (value is int or value is float): return false
	if not is_finite(float(value)): return false
	return value >= 0 and floor(float(value)) == float(value)

static func contains_integer(values: Variant, expected: int) -> bool:
	if not values is Array: return false
	for value in values:
		if is_nonnegative_int(value) and int(value) == expected: return true
	return false

static func normalize_campaign_data(data: Dictionary) -> void:
	for key in ["route_step", "route_version", "experiment", "devil_contract_stage"]:
		if data.has(key): data[key] = int(data[key])
	if data.has("materials") and data.materials is Dictionary:
		for key in ["wood", "crystal", "scrap"]:
			if data.materials.has(key): data.materials[key] = int(data.materials[key])
	if data.has("upgrades") and data.upgrades is Dictionary:
		for id in data.upgrades:
			if data.upgrades[id] is Dictionary:
				for key in ["attack", "health"]:
					if data.upgrades[id].has(key): data.upgrades[id][key] = int(data.upgrades[id][key])
	if data.has("route_history") and data.route_history is Array:
		for record in data.route_history:
			if record is Dictionary:
				for key in ["stage", "step", "route_version"]:
					if record.has(key): record[key] = int(record[key])
	if data.has("forge_node_uses"): data.forge_node_uses = int(data.forge_node_uses)
	if data.has("stellar_energy_bonus"): data.stellar_energy_bonus = int(data.stellar_energy_bonus)
	if data.has("shop_stages") and data.shop_stages is Array:
		for index in range(data.shop_stages.size()): data.shop_stages[index] = int(data.shop_stages[index])
	if data.has("route_graph_snapshot") and data.route_graph_snapshot is Dictionary:
		RouteSnapshot.normalize_snapshot(data.route_graph_snapshot)

static func valid_campaign_data(data: Dictionary) -> bool:
	if data.has("route_version") and not is_nonnegative_int(data.route_version): return false
	var route_version := int(data.get("route_version", 1))
	if route_version < 1 or route_version > 3: return false
	if data.has("route_step") and (not is_nonnegative_int(data.route_step) or data.route_step > (5 if route_version >= 2 else 3)): return false
	if data.has("route_destination") and (not data.route_destination is String or not data.route_destination in ["map", "game", "forge", "lab", "monument", "stellar_altar", "devil_contract", "shop", "boss"]): return false
	if not DevilContract.prepare(data): return false
	if data.has("route_boss_ready") and not data.route_boss_ready is bool: return false
	if data.has("experiment") and (not is_nonnegative_int(data.experiment) or data.experiment > 3): return false
	if data.has("active_forge_node") and (not data.active_forge_node is String or (data.active_forge_node != "" and not data.active_forge_node.begins_with("l"))): return false
	if data.has("forge_node_uses") and (not is_nonnegative_int(data.forge_node_uses) or data.forge_node_uses > 2): return false
	if data.get("route_destination", "map") == "forge":
		if data.has("active_forge_node"):
			if str(data.active_forge_node) == "" or not is_nonnegative_int(data.get("forge_node_uses", 0)): return false
		elif route_version != 2: return false
	if str(data.get("active_forge_node", "")) != "" and data.get("route_destination", "map") != "forge": return false
	if data.has("free_event_uses"):
		if not data.free_event_uses is Dictionary or data.free_event_uses.size() != 3: return false
		for key in ["rest", "home", "forge"]:
			if not data.free_event_uses.has(key) or not data.free_event_uses[key] is bool: return false
	if data.has("node_free_uses"):
		if not data.node_free_uses is Dictionary: return false
		for location_key in data.node_free_uses:
			if not location_key is String or not data.node_free_uses[location_key] is bool or not data.node_free_uses[location_key]: return false
			var separator: int = location_key.find(":")
			if separator <= 0: return false
			var stage_text: String = location_key.substr(0, separator)
			var node_id: String = location_key.substr(separator + 1)
			if not stage_text.is_valid_int() or not node_id.begins_with("l"): return false
			var use_stage := int(stage_text)
			if use_stage < 0 or use_stage >= Catalog.BOSSES.size(): return false
			var found_event := false
			for record in data.get("route_history", []):
				if record is Dictionary and int(record.get("stage", -1)) == use_stage and str(record.get("node_id", "")) == node_id and record.get("choice", "") in ["rest", "home", "forge"]:
					found_event = true
			if not found_event: return false
	if data.has("shop_stages"):
		if not data.shop_stages is Array or data.shop_stages.size() > Catalog.BOSSES.size(): return false
		var visited_stages := {}
		for visited_stage in data.shop_stages:
			if not is_nonnegative_int(visited_stage) or visited_stage >= Catalog.BOSSES.size() or visited_stages.has(int(visited_stage)): return false
			visited_stages[int(visited_stage)] = true
	if data.has("shop_offer_version") and (not is_nonnegative_int(data.shop_offer_version) or not int(data.shop_offer_version) in [1, 2, 3]): return false
	if data.has("shop_offers"):
		if not data.shop_offers is Array or data.shop_offers.size() > 3: return false
		if data.get("route_destination", "map") == "shop":
			if data.shop_offers.size() != 3 or int(data.get("homes", 0)) < 2 or not contains_integer(data.get("shop_stages", []), int(data.get("stage", -1))): return false
			var offer_version := int(data.get("shop_offer_version", 1))
			if offer_version == 3:
				if not data.has("shop_offer_pool") or not Economy.shop_offer_pool_is_valid(data.shop_offer_pool): return false
				if not data.get("shop_refresh_used", false) and data.shop_offers != Economy.offers_for(data.get("seed", "0"), int(data.get("stage", 0)), 3, data.shop_offer_pool): return false
			elif not data.get("shop_refresh_used", false) and data.shop_offers != Economy.offers_for(data.get("seed", "0"), int(data.get("stage", 0)), offer_version): return false
		elif not data.shop_offers.is_empty(): return false
		var seen_offers := {}
		for offer in data.shop_offers:
			if not offer is String or not Economy.shop_snapshot_card_is_valid(offer): return false
			if Catalog.CARDS[offer].get("boss", false) and offer != "brimstone_elemental": return false
			if seen_offers.has(offer): return false
			seen_offers[offer] = true
	if data.has("shop_offer_pool"):
		if not data.shop_offer_pool is Array: return false
		if data.get("route_destination", "map") == "shop" and int(data.get("shop_offer_version", 1)) == 3:
			if not Economy.shop_offer_pool_is_valid(data.shop_offer_pool): return false
		elif not data.shop_offer_pool.is_empty():
			return false
	if data.has("shop_pack_pool"):
		if not data.shop_pack_pool is Array: return false
		if data.get("route_destination", "map") == "shop" and not ShopRefresh.valid_package_pool(data.shop_pack_pool): return false
		if data.get("route_destination", "map") != "shop" and not data.shop_pack_pool.is_empty(): return false
	if data.has("shop_pack_offers"):
		if not data.shop_pack_offers is Array or data.shop_pack_offers.size() > 1000: return false
		var seen_packages: Dictionary = {}
		for package_id in data.shop_pack_offers:
			if not package_id is String or not data.get("shop_pack_pool", []).has(package_id) or seen_packages.has(package_id): return false
			seen_packages[package_id] = true
	if data.has("shop_refresh_card_pool"):
		if not data.shop_refresh_card_pool is Array: return false
		if data.get("route_destination", "map") == "shop" and not Economy.shop_offer_pool_is_valid(data.shop_refresh_card_pool): return false
		if data.get("route_destination", "map") != "shop" and not data.shop_refresh_card_pool.is_empty(): return false
	if data.has("shop_refresh_used") and not data.shop_refresh_used is bool: return false
	if data.get("route_destination", "map") == "shop" and data.has("shop_pack_offers"):
		if not data.has("shop_pack_pool") or not data.has("shop_refresh_card_pool") or not data.has("shop_refresh_used"): return false
		var original_pack_offers := ShopRefresh.packages_for_region(int(data.stage), data.shop_pack_pool)
		if data.shop_refresh_used:
			var refreshed_cards := ShopRefresh.refresh_cards(data.seed, int(data.stage), data.shop_refresh_card_pool,
				Economy.offers_for(data.seed, int(data.stage), int(data.get("shop_offer_version", 1)), data.shop_offer_pool))
			var refreshed_packages := ShopRefresh.refresh_packages(data.seed, int(data.stage), data.shop_pack_pool, original_pack_offers)
			if data.shop_offers != refreshed_cards or data.shop_pack_offers != refreshed_packages: return false
		elif data.shop_pack_offers != original_pack_offers:
			return false
	elif data.has("shop_pack_offers") and not data.shop_pack_offers.is_empty(): return false
	if data.get("route_destination", "map") != "shop" and data.get("shop_refresh_used", false): return false
	if data.get("route_destination", "map") == "shop" and (not data.has("shop_offers") or not data.has("shop_stages")): return false
	if data.has("monument_event_used") and not data.monument_event_used is bool: return false
	if data.has("stellar_energy_bonus") and (not is_nonnegative_int(data.stellar_energy_bonus) or data.stellar_energy_bonus > 4): return false
	if data.has("stellar_altar_used") and not data.stellar_altar_used is bool: return false
	if data.has("gear") and (not data.gear is String or not data.gear in ["", "iron", "amulet", "lens"]): return false
	if data.has("materials"):
		var materials = data.materials
		if not materials is Dictionary: return false
		for key in ["wood", "crystal", "scrap"]:
			if not materials.has(key) or not is_nonnegative_int(materials[key]): return false
		if materials.size() != 3: return false
	if data.has("upgrades"):
		var upgrades = data.upgrades
		if not upgrades is Dictionary: return false
		for id in upgrades:
			if not id is String or not Catalog.CARDS.has(id): return false
			if Catalog.CARDS[id].hp <= 0: return false
			var level = upgrades[id]
			if not level is Dictionary: return false
			if not level.has("attack") or not level.has("health"): return false
			if not is_nonnegative_int(level.attack) or not is_nonnegative_int(level.health): return false
			if level.attack + level.health > MAX_CARD_UPGRADE_LEVELS or level.size() != 2: return false
	if data.has("flags"):
		if not data.flags is Dictionary: return false
		for key in data.flags:
			if not key in ["hardmode", "lab_discovered"] or not data.flags[key] is bool: return false
	var history: Array = []
	if data.has("route_history"):
		if not data.route_history is Array: return false
		history = data.route_history
	var records_by_location := {}
	var current_stage := -1
	if data.has("stage") and is_nonnegative_int(data.stage): current_stage = int(data.stage)
	var current_route_step: int = int(data.get("route_step", 0))
	for record in history:
		if not record is Dictionary or record.size() not in [3, 4, 5]: return false
		if not record.has("stage") or not record.has("step") or not record.has("choice"): return false
		if not is_nonnegative_int(record.stage) or record.stage >= Catalog.BOSSES.size(): return false
		var has_node: bool = record.has("node_id")
		var has_record_version: bool = record.has("route_version")
		if record.size() != (5 if has_record_version and has_node else 4 if has_node else 3): return false
		if not is_nonnegative_int(record.step) or record.step > (4 if has_node else 2): return false
		var accepted_nodes := RouteGraph.NODE_TYPES + ["ruins"]
		if not record.choice is String or not record.choice in (accepted_nodes if has_node else ROUTE_CHOICES): return false
		if has_node:
			if route_version < 2 or not record.node_id is String: return false
			if has_record_version and (not is_nonnegative_int(record.route_version) or int(record.route_version) not in [2, 3]): return false
		var location_key := "%d:%d" % [int(record.stage), int(record.step)]
		if records_by_location.has(location_key): return false
		records_by_location[location_key] = record
	if route_version >= 2:
		for record in history:
			if int(record.stage) == current_stage:
				if int(record.step) < current_route_step and route_version != 1 and not record.has("node_id"): return false
				if int(record.step) >= current_route_step: return false
		for expected_step in range(current_route_step):
			if not records_by_location.has("%d:%d" % [current_stage, expected_step]): return false
	for record in history:
		if record.has("node_id"):
			var node_id := str(record.node_id)
			var expected_prefix := "l%d-c" % int(record.step)
			if not node_id.begins_with(expected_prefix) or not node_id.get_slice("c", 1).is_valid_int(): return false
			var column := int(node_id.get_slice("c", 1))
			if column < 0 or column >= RouteGraph.COLUMN_COUNT or node_id != "l%d-c%d" % [int(record.step), column]: return false
	if data.has("route_graph_snapshot"):
		if not data.route_graph_snapshot is Dictionary: return false
		var snapshot_stage := current_stage
		var snapshot_step := current_route_step
		var snapshot_route_version := route_version
		if current_stage == Catalog.BOSSES.size() and data.get("phase", "") == "ending":
			snapshot_stage = current_stage - 1
			snapshot_step = RouteGraph.LAYER_COUNT
			snapshot_route_version = int(data.route_graph_snapshot.get("version", -1))
		if snapshot_stage < 0 or not RouteSnapshot.validate_snapshot(data.route_graph_snapshot, snapshot_stage, snapshot_step, history, snapshot_route_version): return false
		if snapshot_route_version != int(data.route_graph_snapshot.get("version", -1)): return false
		if route_version >= 2:
			for record in history:
				if int(record.stage) != current_stage: continue
				if int(record.step) > 0:
					var previous_key := "%d:%d" % [current_stage, int(record.step) - 1]
					if not records_by_location.has(previous_key): return false
					var prior: Dictionary = records_by_location[previous_key]
					if not prior.has("node_id"): return false
	if data.get("route_boss_ready", false):
		if route_version != 3 or current_route_step != 3 or not data.has("route_graph_snapshot"): return false
	if str(data.get("active_forge_node", "")) != "":
		var found_forge := false
		for record in history:
			if int(record.stage) == current_stage and record.get("choice", "") == "forge" and record.get("node_id", "") == data.active_forge_node:
				found_forge = true
		if not found_forge: return false
	elif data.get("route_destination", "map") == "forge" and route_version == 2:
		var legacy_forge := false
		for record in history:
			if int(record.get("stage", -1)) == current_stage and record.get("choice", "") == "forge" and record.has("node_id"):
				legacy_forge = true
		if not legacy_forge: return false
	if data.has("room"):
		var room = data.room
		if not room is Dictionary: return false
		for key in room:
			if not key in ["clues", "opened", "claimed", "symbols"]: return false
		for key in ["clues", "opened", "claimed"]:
			if not room.has(key): return false
		if not room.clues is Array or not room.opened is bool or not room.claimed is Array: return false
		if room.clues.size() > ROOM_CLUES.size(): return false
		var seen_clues := {}
		for clue in room.clues:
			if not clue is String or not clue in ROOM_CLUES: return false
			if seen_clues.has(clue): return false
			seen_clues[clue] = true
		if room.claimed.size() > EVIDENCE_KEYS.size(): return false
		var seen_evidence := {}
		for key in room.claimed:
			if not key is String or not key in EVIDENCE_KEYS: return false
			if seen_evidence.has(key): return false
			seen_evidence[key] = true
		if room.opened and (room.clues.size() != ROOM_CLUES.size() or not room.claimed.has("drawer")): return false
		if room.has("symbols"):
			if not room.symbols is Array or room.symbols.size() != 3: return false
			for symbol in room.symbols:
				if not symbol is String or not symbol in ROOM_SYMBOLS: return false
	return true

static func route_action(state: Dictionary, choice: String, notify: Callable, start_battle: Callable) -> bool:
	if state.phase != "camp" or int(state.get("route_version", 1)) != 1 or state.route_step >= 3 or not choice in ROUTE_CHOICES: return false
	if choice == "hunt" and not start_battle.call(false): return false
	state.route_history.append({"stage": state.stage, "step": state.route_step, "choice": choice})
	state.route_step += 1
	state.route_destination = "boss" if state.route_step >= 3 else "game" if choice == "hunt" else "map"
	_apply_route_effect(state, choice, notify)
	return true

static func route_graph(state: Dictionary) -> Dictionary:
	if not state.has("route_graph_snapshot"): ensure_campaign_data(state)
	return state.get("route_graph_snapshot", {}).duplicate(true)

static func available_route_nodes(state: Dictionary) -> Array:
	if state.get("route_boss_ready", false): return []
	var graph := route_graph(state)
	var step := int(state.get("route_step", 0))
	if state.phase != "camp" or step < 0 or step >= graph.layers.size(): return []
	if int(state.get("route_version", 1)) == 1: return graph.layers[step].duplicate(true)
	if step == 0: return graph.layers[0].duplicate(true)
	var previous := ""
	for record in state.route_history:
		if record is Dictionary and int(record.get("stage", -1)) == int(state.stage) and int(record.get("step", -1)) == step - 1 and record.has("node_id"):
			previous = str(record.node_id)
	if previous == "": return []
	var result: Array = []
	for id in graph.edges.get(previous, []):
		if graph.nodes.has(id): result.append(graph.nodes[id].duplicate(true))
	return result

static func choose_route_node(state: Dictionary, node_id: String, notify: Callable, start_battle: Callable, camp_action: Callable) -> bool:
	var version := int(state.get("route_version", 1))
	if state.phase != "camp" or version not in [2, 3]: return false
	var step := int(state.get("route_step", 0))
	if step < 0 or step >= RouteGraph.LAYER_COUNT: return false
	var node: Dictionary = {}
	for candidate in available_route_nodes(state):
		if candidate.id == node_id: node = candidate; break
	if node.is_empty() or int(node.layer) != step: return false
	for record in state.route_history:
		if record is Dictionary and int(record.get("stage", -1)) == int(state.stage) and int(record.get("step", -1)) == step: return false
	var choice: String = node.type
	if choice == "hunt" and not start_battle.call(false): return false
	if choice == "rest" and not _use_map_rest(state, node_id, notify):
		notify.call("篝火已走过：当前无法休息（需要 2 矿且未满生命），路线继续前进。")
	if choice == "home" and not _use_map_home(state, node_id, notify):
		notify.call("住处未能建成（需要 3 矿且最多 4 处），路线继续前进。")
	if choice == "mine" or choice == "ruins": _apply_route_effect(state, choice, notify)
	if choice == "forge":
		state.active_forge_node = node_id
		state.forge_node_uses = 0
		notify.call("工作台就在这条岔路上，可以前往锻造。")
	if choice == "lab":
		if version == 3:
			state.flags.lab_discovered = true
			state.materials.scrap += 1
			notify.call("实验终端已接通：发现嘉登的记录，零件 +1。")
		else:
			notify.call("已抵达实验终端入口。" if state.flags.get("lab_discovered", false) else "终端尚未接通；前往遗迹发现嘉登的终端记录。")
	if choice == "monument":
		state.monument_event_used = false
		notify.call("路旁的纪念碑上，浮现出可以带走的一张 Boss 卡。")
	if choice == "stellar_altar":
		state.stellar_altar_used = false
		notify.call("星辉祭坛等待献祭一张卡牌，以提升本局之后战斗的开局能量。")
	if choice == "devil_contract": notify.call("恶魔契约：每个事件只能签一次；本区域最多维持一份有效契约。")
	var record := {"stage": state.stage, "step": step, "choice": choice, "node_id": node_id}
	if version == 3: record.route_version = 3
	state.route_history.append(record)
	state.route_step += 1
	if choice == "hunt": state.route_destination = "game"
	elif choice == "forge": state.route_destination = "forge"
	elif choice == "lab": state.route_destination = "lab"
	elif choice == "monument": state.route_destination = "monument"
	elif choice == "stellar_altar": state.route_destination = "stellar_altar"
	elif choice == "devil_contract": state.route_destination = "devil_contract"
	else: state.route_destination = "boss" if state.route_step >= RouteGraph.LAYER_COUNT else "map"
	return true

static func start_route_boss(state: Dictionary, start_battle: Callable) -> bool:
	var legacy_boss_ready: bool = bool(state.get("route_boss_ready", false))
	if state.phase != "camp" or int(state.get("route_version", 1)) not in [2, 3] or (int(state.get("route_step", 0)) < RouteGraph.LAYER_COUNT and not legacy_boss_ready) or state.get("route_destination", "boss") != "boss": return false
	if not start_battle.call(true): return false
	state.route_destination = "game"
	return true

static func route_boss_ready(state: Dictionary) -> bool:
	return bool(state.get("route_boss_ready", false)) or (int(state.get("route_version", 1)) in [2, 3] and int(state.get("route_step", 0)) >= RouteGraph.LAYER_COUNT)

static func route_destination(state: Dictionary) -> String:
	if state.get("route_boss_ready", false) and state.phase == "camp":
		return str(state.get("route_destination", "boss")) if state.get("route_destination", "boss") in ["forge", "lab", "monument", "shop", "stellar_altar", "devil_contract"] else "boss"
	if int(state.get("route_version", 1)) in [2, 3] and state.phase == "camp" and int(state.get("route_step", 0)) >= RouteGraph.LAYER_COUNT:
		return str(state.get("route_destination", "boss")) if state.get("route_destination", "boss") in ["forge", "lab", "monument", "shop", "stellar_altar", "devil_contract"] else "boss"
	if int(state.get("route_version", 1)) == 1 and state.phase == "camp" and int(state.get("route_step", 0)) >= 3: return "boss"
	return str(state.get("route_destination", "map"))

static func clear_route_destination(state: Dictionary) -> void:
	if state.route_destination == "forge": state.active_forge_node = ""
	if state.route_destination == "shop":
		state.shop_offers = []
		state.shop_offer_pool = []
		state.shop_pack_pool = []
		state.shop_pack_offers = []
		state.shop_refresh_card_pool = []
		state.shop_refresh_used = false
	state.route_destination = "boss" if state.get("route_boss_ready", false) or (int(state.get("route_version", 1)) in [2, 3] and int(state.get("route_step", 0)) >= RouteGraph.LAYER_COUNT) else "map"

static func open_shop(state: Dictionary, notify: Callable) -> bool:
	if not Economy.open_shop(state, notify): return false
	state.route_destination = "shop"
	return true

static func buy_shop_card(state: Dictionary, offer_index: int, notify: Callable) -> bool:
	return Economy.buy_shop_card(state, offer_index, notify)

static func can_refresh_shop(state: Dictionary) -> bool:
	return Economy.can_refresh_shop(state)

static func refresh_shop(state: Dictionary, notify: Callable) -> bool:
	return Economy.refresh_shop(state, notify)

static func buy_boss_card(state: Dictionary, id: String, replacement_index: int, price: int, notify: Callable) -> bool:
	return Economy.buy_boss_card(state, id, replacement_index, price, notify)

static func buy_monument_boss_card(state: Dictionary, id: String, replacement_index: int, notify: Callable) -> bool:
	return Economy.buy_map_monument_card(state, id, replacement_index, notify)

static func _apply_route_effect(state: Dictionary, choice: String, notify: Callable) -> void:
	match choice:
		"mine":
			state.ore += 3
			state.materials.wood += 1
			state.materials.crystal += 1
			state.hp = maxi(1, state.hp - 2)
			notify.call("矿洞：矿石 +3、木材 +1、水晶 +1；攀爬消耗 2 生命，至少保留 1。")
		"ruins":
			state.materials.scrap += 1
			state.ore += 1
			state.flags["lab_discovered"] = true
			notify.call("遗迹：矿石 +1、零件 +1。你发现了嘉登留下的终端，木屋里也响起了电流声。")
		"hunt":
			notify.call("你选择了猎场。削弱敌人后，可以把它带进牌组。")

static func _node_use_key(state: Dictionary, node_id: String) -> String:
	return "%d:%s" % [int(state.get("stage", -1)), node_id]

static func _node_free_used(state: Dictionary, node_id: String) -> bool:
	return bool(state.get("node_free_uses", {}).get(_node_use_key(state, node_id), false))

static func _consume_node_free(state: Dictionary, node_id: String) -> void:
	state.node_free_uses[_node_use_key(state, node_id)] = true

static func _migrate_legacy_free_uses(state: Dictionary) -> Dictionary:
	var migrated: Dictionary = {}
	var legacy: Dictionary = state.get("free_event_uses", {}) if state.get("free_event_uses", {}) is Dictionary else {}
	var events_by_type := {"rest": [], "home": [], "forge": []}
	for record in state.get("route_history", []):
		if not record is Dictionary: continue
		var kind := str(record.get("choice", ""))
		if not events_by_type.has(kind): continue
		var node_id := str(record.get("node_id", ""))
		if node_id == "":
			var graph: Dictionary = state.get("route_graph_snapshot", {})
			for node in graph.get("layers", [])[int(record.get("step", -1))] if int(record.get("step", -1)) >= 0 and int(record.get("step", -1)) < graph.get("layers", []).size() else []:
				if str(node.get("type", "")) == kind:
					node_id = str(node.get("id", ""))
					break
		if node_id != "": events_by_type[kind].append({"stage": int(record.get("stage", -1)), "id": node_id})
	for kind in ["rest", "home"]:
		if bool(legacy.get(kind, false)) and not events_by_type[kind].is_empty():
			var prior: Dictionary = events_by_type[kind][0]
			migrated["%d:%s" % [prior.stage, prior.id]] = true
	if bool(legacy.get("forge", false)):
		var active := str(state.get("active_forge_node", ""))
		if active != "" and int(state.get("forge_node_uses", 0)) > 0:
			migrated[_node_use_key(state, active)] = true
		elif not events_by_type.forge.is_empty():
			var prior: Dictionary = events_by_type.forge[0]
			migrated["%d:%s" % [prior.stage, prior.id]] = true
	return migrated

static func _use_map_rest(state: Dictionary, node_id: String, notify: Callable) -> bool:
	if state.hp >= state.max_hp: return false
	var free_use := not _node_free_used(state, node_id)
	if not free_use and state.ore < 2: return false
	if free_use: _consume_node_free(state, node_id)
	else: state.ore -= 2
	var restored := mini(state.max_hp - state.hp, 12)
	state.hp += restored
	notify.call("首次篝火免费：恢复 %d 点生命。" % restored if free_use else "篝火旁的片刻安宁：恢复 %d 点生命。" % restored)
	return true

static func _use_map_home(state: Dictionary, node_id: String, notify: Callable) -> bool:
	if state.homes >= 4: return false
	var free_use := not _node_free_used(state, node_id)
	if not free_use and state.ore < 3: return false
	if free_use: _consume_node_free(state, node_id)
	else: state.ore -= 3
	state.homes += 1
	state.max_hp += 2
	state.hp += 2
	notify.call("首次建屋免费：你为一个名字留出了住处。最大生命 +2。" if free_use else "你为一个名字留出了住处。最大生命 +2。")
	return true

static func forge_price(state: Dictionary, id: String) -> int:
	var upgrade = state.upgrades.get(id, {"attack": 0, "health": 0})
	var levels = int(upgrade.get("attack", 0)) + int(upgrade.get("health", 0))
	return maxi(2, 3 + levels * 2 + maxi(0, state.deck.count(id) - 1) - (1 if state.homes >= 1 else 0))

static func forge_uses_left(state: Dictionary) -> int:
	if state.get("route_destination", "") != "forge" or str(state.get("active_forge_node", "")) == "": return 0
	return maxi(0, 2 - int(state.get("forge_node_uses", 0)))

static func forge_first_free_available(state: Dictionary) -> bool:
	return not _node_free_used(state, str(state.get("active_forge_node", "")))

static func forge_card(state: Dictionary, id: String, kind: String, notify: Callable) -> bool:
	if state.phase != "camp" or state.get("route_destination", "") != "forge" or str(state.get("active_forge_node", "")) == "": return false
	if forge_uses_left(state) <= 0 or not Catalog.CARDS.has(id) or not state.deck.has(id) or not kind in ["attack", "health"]: return false
	if Catalog.CARDS[id].hp <= 0: return false
	var upgrade = state.upgrades.get(id, {"attack": 0, "health": 0})
	if upgrade.attack + upgrade.health >= MAX_CARD_UPGRADE_LEVELS: return false
	var price = forge_price(state, id)
	var free_use: bool = forge_first_free_available(state)
	if not free_use and (state.ore < price or state.materials.crystal < 1): return false
	if free_use:
		_consume_node_free(state, str(state.active_forge_node))
	else:
		state.ore -= price
		state.materials.crystal -= 1
	upgrade[kind] += 1
	state.upgrades[id] = upgrade
	state.forge_node_uses += 1
	notify.call("%s锻造「%s」：%s，本次远征的同名卡全部生效。" % ["首次强化免费：" if free_use else "", Catalog.CARDS[id].name, "攻击 +1" if kind == "attack" else "生命 +2"])
	return true

static func craft_gear(state: Dictionary, id: String, notify: Callable) -> bool:
	if state.phase != "camp" or state.get("route_destination", "") != "forge" or str(state.get("active_forge_node", "")) == "" or not id in ["iron", "amulet", "lens"] or state.gear == id: return false
	var free_use := not _node_free_used(state, str(state.active_forge_node))
	if not free_use and (state.ore < 5 or state.materials.wood < 1 or state.materials.scrap < 1): return false
	if free_use:
		_consume_node_free(state, str(state.active_forge_node))
	else:
		state.ore -= 5
		state.materials.wood -= 1
		state.materials.scrap -= 1
	if state.gear == "iron":
		state.max_hp -= 4
		state.hp = mini(state.hp, state.max_hp)
	state.gear = id
	if id == "iron":
		state.max_hp += 4
		state.hp += 4
	notify.call(("首次制作免费：" if free_use else "") + "已制造并装备：" + {"iron": "铁甲护具（最大生命 +4）", "amulet": "守护护符（每场初始守护 +3）", "lens": "观测透镜（每场起手多抽 1 张）"}[id])
	return true

static func experiment_price(state: Dictionary) -> int:
	return maxi(3, 5 + int(state.experiment) * 2 - (1 if state.homes >= 4 else 0))

static func upgrade_experiment(state: Dictionary, notify: Callable) -> bool:
	if state.phase != "camp" or state.get("route_destination", "") != "lab" or state.stage < 3 or not state.flags.get("lab_discovered", false) or state.experiment >= 3: return false
	var price = experiment_price(state)
	if state.ore < price or state.materials.scrap < 1: return false
	state.ore -= price
	state.materials.scrap -= 1
	state.experiment += 1
	notify.call("嘉登的协议推进到 %d / 3 级。你获得了更稳定的力量，也更接近他预设的终点。" % state.experiment)
	return true

static func inspect_room(state: Dictionary, id: String, notify: Callable) -> String:
	if state.phase != "camp": return "现在还不能离开牌桌。"
	var clues = {"window": "窗沿是一弯月亮，旁边有两道刻痕。", "cards": "最旧的卡背刻着波纹，下面只有一道线。", "candle": "烛台底座有三道烧痕，看起来像同一个符号被重复写下。"}
	if clues.has(id):
		if not state.room.clues.has(id): state.room.clues.append(id)
		return clues[id]
	if id == "cabinet": return "抽屉已经打开，里面的证言已被收好。" if state.room.opened else "抽屉有三个符号槽。屋里的图案似乎与它们有关。"
	if id == "map":
		if not state.flags.get("hardmode", false): return "地图背面的封蜡很牢。封蜡中央画着一堵长满眼睛的墙。"
		return claim_evidence(state, "map", "地图背面记着被抹掉的村庄。主持人描述的胜利，曾发生在别人的家门口。", notify)
	if id == "terminal":
		if not state.flags.get("lab_discovered", false): return "终端没有接通。远征中的遗迹，也许藏着它需要的零件。"
		if state.experiment < 1 and not state.defeated.has("exo"): return "终端仍在等待验证。接受一级实验协议，或带回星流巨械的记录，可以解锁这份日志。"
		return claim_evidence(state, "terminal", "终端的记录与金色面具的叙述不符：有人在观察你，并把每一次服从记作实验结果。", notify)
	return "这里没有新的线索。"

static func unlock_drawer(state: Dictionary, symbols: Array, notify: Callable) -> bool:
	if state.phase != "camp" or state.room.opened or state.room.clues.size() < 3: return false
	if symbols != ["wave", "moon", "flame"]: return false
	state.room.opened = true
	state.room.symbols = symbols.duplicate()
	claim_evidence(state, "drawer", "抽屉中的旧牌还留着名字。你得到的不是一张战利品清单，而是一份未能离开的旅客名册。", notify)
	return true

static func set_room_symbols(state: Dictionary, symbols: Array) -> bool:
	if state.phase != "camp" or symbols.size() != 3: return false
	for symbol in symbols:
		if not symbol is String or not symbol in ROOM_SYMBOLS: return false
	state.room.symbols = symbols.duplicate()
	return true

static func claim_evidence(state: Dictionary, key: String, text: String, notify: Callable) -> String:
	if not key in EVIDENCE_KEYS: return "这里没有可收集的证据。"
	if state.room.claimed.has(key): return "这份证据已经收好，不会重复计算。"
	state.room.claimed.append(key)
	state.evidence = mini(3, state.evidence + 1)
	notify.call("找到证据 %d / 3：%s" % [state.evidence, text])
	return text

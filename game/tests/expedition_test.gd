extends SceneTree

const Run = preload("res://scripts/run.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Expedition = preload("res://scripts/expedition.gd")

var checks := 0
var failures := 0

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(description)

func _initialize() -> void:
	check_routes()
	check_forge_and_gear()
	check_experiment()
	check_room()
	check_save_validation()
	print("EXPEDITION TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check_routes() -> void:
	var run = Run.new()
	run.new_run(10)
	run.state.route_version = 1 # Exercise the preserved three-step legacy route.
	run.state.hp = 1
	var ore = run.state.ore
	check(run.route_action("mine"), "Mine route is available at camp")
	check(run.state.hp == 1 and run.state.ore == ore + 3, "Mine preserves at least one HP and grants ore")
	check(run.state.materials.wood == 3 and run.state.materials.crystal == 1, "Mine grants wood and crystal")
	check(run.route_action("ruins"), "Ruins route is available")
	check(run.state.materials.scrap == 1 and run.state.flags.lab_discovered, "Ruins grants scrap and discovers the lab")
	check(run.route_action("hunt"), "Hunt route starts an ordinary battle")
	check(run.state.phase == "battle" and run.state.route_step == 3, "Hunt advances one step and enters battle")
	check(run.state.route_history.size() == 3 and run.state.route_history[2].choice == "hunt", "Each route choice is recorded once")
	var phase = run.state.phase
	check(not run.route_action("mine") and run.state.route_step == 3 and run.state.phase == phase, "Route cannot be selected during battle or past the limit")
	var old_ore = run.state.ore
	check(not run.route_action("invalid") and run.state.ore == old_ore, "Invalid route has no side effects")
	run.state.battle.enemy_hp = 0
	check(run.check_result() and run.state.phase == "card_reward", "Hunt victory enters the normal card reward flow")
	check(run.claim_card() and run.state.phase == "camp" and run.state.route_step == 3, "Claiming hunt reward returns to camp without resetting route progress")
	var after_reward = Run.new()
	after_reward.new_run(11)
	after_reward.state.route_version = 1
	for _i in range(3): after_reward.route_action("mine")
	check(not after_reward.route_action("ruins"), "Fourth route action is refused")

func check_forge_and_gear() -> void:
	var run = Run.new()
	run.new_run(12)
	run.state.route_destination = "forge"
	run.state.active_forge_node = "l0-c0"
	run.state.forge_node_uses = 0
	run.state.node_free_uses["0:l0-c0"] = true # Test the paid transaction after this node's free use.
	run.state.deck = ["slime", "slime", "slime"]
	run.state.ore = 20
	run.state.materials.crystal = 3
	check(run.forge_price("slime") == 5, "Forge price includes duplicate card copies")
	check(run.forge_card("slime", "attack"), "Attack forge is affordable")
	check(run.state.ore == 15 and run.state.materials.crystal == 2, "Forge consumes the exact ore and crystal cost")
	check(run.card_definition("slime").atk == Catalog.CARDS.slime.atk + 1, "Forge upgrade applies to the card definition")
	check(run.unit("slime").atk == Catalog.CARDS.slime.atk + 1, "Every same-name copy receives the upgrade")
	check(run.forge_price("slime") == 7 and run.forge_card("slime", "health"), "Second forge level has the increased price")
	check(run.unit("slime").max_hp == Catalog.CARDS.slime.hp + 2, "Health forge adds two health")
	var ore = run.state.ore
	check(not run.forge_card("slime", "attack") and run.state.ore == ore, "A forge node rejects a third upgrade without charging")
	check(not run.forge_card("missing", "attack"), "Unknown card ID is safely rejected")

	run.state.ore = 30
	run.state.materials.wood = 4
	run.state.materials.scrap = 4
	run.state.active_forge_node = "l1-c0"
	run.state.forge_node_uses = 0
	run.state.node_free_uses["0:l1-c0"] = true # This fixture tests the paid crafting path.
	var ore_before_gear = run.state.ore
	check(run.craft_gear("iron") and run.state.max_hp == 24 and run.state.hp == 24, "Iron gear grants four max and current HP")
	check(run.state.ore == ore_before_gear - 5 and run.state.materials.wood == 3 and run.state.materials.scrap == 3, "Gear crafting consumes the listed materials")
	run.state.hp = 22
	check(run.craft_gear("amulet") and run.state.max_hp == 20 and run.state.hp == 20, "Replacing iron gear removes its max HP bonus and clamps current HP")
	check(run.craft_gear("lens") and run.state.gear == "lens", "Gear can be replaced by another crafted item")
	var materials = run.state.materials.duplicate(true)
	check(not run.craft_gear("lens") and run.state.materials == materials, "Already-equipped gear is rejected without cost")

func check_experiment() -> void:
	var run = Run.new()
	run.new_run(13)
	run.state.stage = 2
	run.state.flags.lab_discovered = true
	run.state.ore = 100
	run.state.materials.scrap = 5
	run.state.route_destination = "lab"
	check(not run.upgrade_experiment(), "Experiment is unavailable before the Wall stage is cleared")
	run.state.stage = 3
	check(run.upgrade_experiment() and run.state.experiment == 1, "Discovered experiment can be installed after stage three")
	check(run.upgrade_experiment() and run.state.experiment == 2, "Second experiment tier can be installed")
	check(run.upgrade_experiment() and run.state.experiment == 3, "Final experiment tier can be installed")
	check(run.state.ore == 79 and run.state.materials.scrap == 2, "Experiment tiers consume their increasing ore prices and scrap")
	var ore = run.state.ore
	check(not run.upgrade_experiment() and run.state.ore == ore, "Fourth experiment tier is rejected without charging")
	run.finish()
	check(run.state.ending == "无瑕的实验", "Tier three selects the independent experiment ending")
	var undiscovered = Run.new()
	undiscovered.new_run(14)
	undiscovered.state.stage = 3
	undiscovered.state.ore = 100
	undiscovered.state.materials.scrap = 2
	undiscovered.state.route_destination = "lab"
	check(not undiscovered.upgrade_experiment(), "Experiment requires a discovered lab")

func check_room() -> void:
	var run = Run.new()
	run.new_run(15)
	var first_clue = run.inspect_room("window")
	run.inspect_room("window")
	check(not first_clue.is_empty() and run.state.room.clues == ["window"], "Repeated inspection does not duplicate room clues")
	run.inspect_room("cards")
	check(not run.unlock_drawer(["wave", "moon", "moon"]) and not run.state.room.opened, "Wrong drawer password has no effects")
	check(not run.set_room_symbols(["moon", "bogus", "flame"]), "Invalid room symbols are refused")
	check(run.set_room_symbols(["wave", "moon", "flame"]) and run.state.room.symbols == ["wave", "moon", "flame"], "Room symbol input can be saved through the Run API")
	run.inspect_room("candle")
	check(run.state.room.clues.size() == 3, "All three distinct clues can be collected")
	check(run.unlock_drawer(["wave", "moon", "flame"]), "Correct password opens the drawer")
	check(run.state.room.opened and run.state.evidence == 1 and run.state.room.claimed.has("drawer"), "Drawer grants one evidence item")
	check(not run.unlock_drawer(["wave", "moon", "flame"]) and run.state.evidence == 1, "Opened drawer cannot grant duplicate evidence")
	check(run.state.room.symbols == ["wave", "moon", "flame"], "Correct password is retained in room state")
	run.state.flags.lab_discovered = true
	check(run.inspect_room("terminal").contains("仍在等待验证") and run.state.evidence == 1, "Terminal evidence is gated until experiment or Exo record")
	run.state.experiment = 1
	check(run.inspect_room("terminal").contains("终端的记录") and run.state.evidence == 2, "Unlocked terminal grants evidence")
	run.inspect_room("terminal")
	check(run.state.evidence == 2, "Terminal evidence is only claimed once")

func check_save_validation() -> void:
	var run = Run.new()
	run.new_run(16)
	check(Expedition.is_nonnegative_int(1.0), "Whole-valued floats are valid JSON integers")
	check(not Expedition.is_nonnegative_int(1.5), "Fractional values are not valid JSON integers")
	check(not Expedition.is_nonnegative_int(-1) and not Expedition.is_nonnegative_int(true), "Negative values and booleans are not valid JSON integers")
	check(not Expedition.is_nonnegative_int(INF), "Infinite values are not valid JSON integers")
	var path = "user://expedition_schema_fixture.json"
	check(run.save_to(path), "Can create expedition save fixture")
	var raw = JSON.parse_string(FileAccess.get_file_as_string(path))
	for key in ["route_step", "route_version", "route_destination", "route_history", "route_graph_snapshot", "node_free_uses", "materials", "upgrades", "gear", "experiment", "flags", "room"]:
		raw.erase(key)
	var file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	var migrated = Run.new()
	check(migrated.load_from(path), "Legacy v1 save without expedition keys migrates")
	check(migrated.state.materials.wood == 2 and migrated.state.room.symbols == ["moon", "moon", "moon"], "Migration supplies material and room-symbol defaults")
	var legacy_room = raw.duplicate(true)
	legacy_room.room = {"clues": ["window"], "opened": false, "claimed": []}
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy_room))
	file.close()
	check(migrated.load_from(path) and migrated.state.room.symbols == ["moon", "moon", "moon"], "Legacy room saves gain the default input symbols")
	var full = Run.new()
	full.new_run(17)
	full.state.route_version = 1 # Legacy route-history fixture.
	full.state.stage = 3
	full.state.route_step = 2
	full.state.route_history = [
		{"stage": 0, "step": 0, "choice": "mine"},
		{"stage": 3, "step": 0, "choice": "ruins"},
		{"stage": 3, "step": 1, "choice": "mine"},
	]
	full.state.materials = {"wood": 4, "crystal": 2, "scrap": 5}
	full.state.upgrades = {"slime": {"attack": 1, "health": 1}}
	full.state.gear = "iron"
	full.state.experiment = 2
	full.state.flags = {"hardmode": true, "lab_discovered": true}
	full.state.room = {"clues": ["window", "cards"], "opened": false, "claimed": ["map"], "symbols": ["wave", "moon", "flame"]}
	full.state.erase("route_graph_snapshot")
	Expedition.ensure_campaign_data(full.state)
	var full_path = "user://expedition_full_roundtrip.json"
	check(full.save_to(full_path), "Complete expedition state can be saved")
	var full_loaded = Run.new()
	check(full_loaded.load_from(full_path), "Complete expedition JSON save loads successfully")
	check(full_loaded.state.route_step == 2 and full_loaded.state.route_step is int, "Route step is restored as an integer")
	check(full_loaded.state.materials == {"wood": 4, "crystal": 2, "scrap": 5} and full_loaded.state.materials.wood is int, "Materials survive JSON conversion and are normalized")
	check(full_loaded.state.upgrades.slime == {"attack": 1, "health": 1} and full_loaded.state.upgrades.slime.attack is int, "Upgrade levels survive JSON conversion and are normalized")
	check(full_loaded.state.route_history == full.state.route_history and full_loaded.state.route_history[2].step is int, "Route history survives JSON conversion and is normalized")
	check(full_loaded.state.room.clues == ["window", "cards"] and full_loaded.state.room.symbols == ["wave", "moon", "flame"], "Room clues and chosen symbols survive a complete save roundtrip")
	check(full_loaded.state.gear == "iron" and full_loaded.state.experiment == 2 and full_loaded.state.experiment is int, "Gear and experiment level survive JSON conversion")
	var bad_saves = []
	var bad_materials = raw.duplicate(true)
	bad_materials.materials = "wood"
	bad_saves.append([bad_materials, "Wrong materials type is rejected"])
	var bad_upgrade = raw.duplicate(true)
	bad_upgrade.upgrades = {"slime": {"attack": 10001, "health": 0}}
	bad_saves.append([bad_upgrade, "Out-of-range upgrade levels are rejected"])
	var unknown_upgrade = raw.duplicate(true)
	unknown_upgrade.upgrades = {"not_a_card": {"attack": 0, "health": 0}}
	bad_saves.append([unknown_upgrade, "Unknown upgrade card IDs are rejected"])
	var negative_upgrade = raw.duplicate(true)
	negative_upgrade.upgrades = {"slime": {"attack": -1, "health": 0}}
	bad_saves.append([negative_upgrade, "Negative upgrade levels are rejected"])
	var float_upgrade = raw.duplicate(true)
	float_upgrade.upgrades = {"slime": {"attack": 0.5, "health": 0}}
	bad_saves.append([float_upgrade, "Fractional upgrade levels are rejected"])
	var integral_float_upgrade = raw.duplicate(true)
	integral_float_upgrade.upgrades = {"slime": {"attack": 1.0, "health": 0}}
	check(Expedition.valid_campaign_data(integral_float_upgrade), "Whole-valued float upgrade level is accepted as valid JSON")
	var bad_room = raw.duplicate(true)
	bad_room.room = {"clues": ["window", "window"], "opened": false, "claimed": [], "symbols": ["moon", "moon", "moon"]}
	bad_saves.append([bad_room, "Duplicate room clues are rejected"])
	var duplicate_claim = raw.duplicate(true)
	duplicate_claim.room = {"clues": [], "opened": false, "claimed": ["map", "map"], "symbols": ["moon", "moon", "moon"]}
	bad_saves.append([duplicate_claim, "Duplicate evidence claims are rejected"])
	var bad_symbols = raw.duplicate(true)
	bad_symbols.room = {"clues": [], "opened": false, "claimed": [], "symbols": ["moon", "invalid", "flame"]}
	bad_saves.append([bad_symbols, "Invalid persisted room symbols are rejected"])
	var unknown_room_field = raw.duplicate(true)
	unknown_room_field.room = {"clues": [], "opened": false, "claimed": [], "symbols": ["moon", "moon", "moon"], "unexpected": true}
	bad_saves.append([unknown_room_field, "Unknown nested room fields are rejected"])
	var bad_history = raw.duplicate(true)
	bad_history.route_history = [{"stage": 0, "step": 4, "choice": "mine"}]
	bad_saves.append([bad_history, "Invalid route-history records are rejected"])
	var bad_flags = raw.duplicate(true)
	bad_flags.flags = {"lab_discovered": "yes"}
	bad_saves.append([bad_flags, "Wrong flag values are rejected"])
	for item in bad_saves:
		file = FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(item[0]))
		file.close()
		check(not Run.new().load_from(path), item[1])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(full_path))

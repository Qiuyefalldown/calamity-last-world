extends SceneTree

const Run = preload("res://scripts/run.gd")
const Catalog = preload("res://scripts/catalog.gd")
const Starters = preload("res://scripts/starter_decks.gd")
const Validation = preload("res://scripts/save_validation.gd")
var checks := 0
var failures := 0

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func _initialize() -> void:
	check(Starters.list_decks().size() == 2, "Exactly two starting decks are available")
	check(Starters.definition("classic").name == "经典" and Starters.definition("slime").name == "大堆粘液（史莱姆）", "Starter names match requested choices")
	check(Catalog.starter() == ["slime", "slime", "slime", "zombie", "zombie", "eye", "turtle", "wulfrum", "wulfrum", "mushroom", "heal", "bolt"], "Classic starter remains unchanged")
	var copy := Starters.definition("slime")
	copy.cards.clear()
	check(Starters.cards("slime").size() == 12, "Preview cannot mutate starting loadout")
	var all := Starters.list_decks()
	all[0].name = "changed"
	check(Starters.definition("classic").name == "经典", "Starter list returns independent definitions")
	check(Starters.cards("missing").is_empty() and Starters.definition("missing").is_empty(), "Unknown starter has no fallback that conceals error")
	var path := "user://starter-deck-isolated.json"
	for starter in Starters.list_decks():
		var run = Run.new()
		check(run.new_run(72067, starter.id), "Can create " + starter.id)
		check(run.state.starter_id == starter.id and run.state.deck == starter.cards and run.state.deck.size() == 12, "Run uses the selected twelve-card loadout")
		for id in run.state.deck: check(Catalog.is_collectible(id), "No temporary or unknown card can start in deck")
		check(run.save_to(path), "Selected loadout saves")
		var restored = Run.new()
		check(restored.load_from(path) and restored.state.starter_id == starter.id and restored.state.deck == starter.cards, "Choice and initial cards survive JSON round trip")
		check(restored.start_battle() and restored.state.battle.energy_cap == 2 and restored.state.battle.energy == 2, "Every preset starts combat at two energy")
		check(restored.state.battle.hand.size() == 4, "Slime starter also draws a normal opening hand without inserting a resource card")
		var before: Dictionary = restored.state.duplicate(true)
		var random_before: int = restored.rng.state
		check(not restored.new_run(41, "missing") and restored.state == before and restored.rng.state == random_before, "Invalid starter cannot destroy current run or RNG")
		var stored := before.duplicate(true)
		stored.seed = str(restored.rng.seed)
		stored.rng = str(restored.rng.state)
		stored.starter_id = "missing"
		check(not Validation.valid_state(stored), "Unknown saved starter rejected")
	var legacy = Run.new()
	legacy.new_run(72068)
	var old: Dictionary = legacy.state.duplicate(true)
	old.seed = str(legacy.rng.seed)
	old.rng = str(legacy.rng.state)
	old.erase("starter_id")
	check(Validation.valid_state(old), "Existing run without starter field remains valid")
	Validation.normalize_state(old)
	check(old.starter_id == "classic" and old.deck == Catalog.starter(), "Legacy starter metadata is migrated without replacing cards")
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("STARTER DECKS: %d checks / %d failures" % [checks, failures])
	quit(1 if failures else 0)

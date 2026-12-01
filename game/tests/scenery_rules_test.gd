extends SceneTree

const Scenery = preload("res://scripts/scenery_rules.gd")
const Catalog = preload("res://scripts/catalog.gd")
const CardTraits = preload("res://scripts/card_traits.gd")

class FixedRng:
	extends RefCounted
	var value := 0
	var calls := 0
	var state := 1
	func randi_range(from: int, to: int) -> int:
		calls += 1
		return clampi(value, from, to)

class FakeOwner:
	extends RefCounted
	var state: Dictionary = {"ore": 0}
	var rng := FixedRng.new()
	var uid := 1
	var notes: Array[String] = []
	func unit(id: String, _allied: bool = false) -> Dictionary:
		var card: Dictionary = Catalog.card(id)
		card["max_hp"] = int(card.get("hp", 0))
		card["unit_uid"] = uid
		uid += 1
		return card
	func note(message: String) -> void:
		notes.append(message)

var checks := 0
var failures := 0

func _initialize() -> void:
	_test_empty_result_and_boss_do_not_draw()
	_test_templates_fit_both_lane_counts()
	_test_rewards_and_static_traits()
	print("SCENERY RULES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

func make_owner(lanes: int, roll: int) -> FakeOwner:
	var owner := FakeOwner.new()
	owner.rng.value = roll
	var slots: Array = []
	slots.resize(lanes)
	slots.fill(null)
	owner.state["battle"] = {"boss": false, "lane_count": lanes, "enemy": slots, "board": slots.duplicate()}
	return owner

func _test_empty_result_and_boss_do_not_draw() -> void:
	var empty_owner := make_owner(4, 99)
	check(Scenery.populate(empty_owner, "grassland").is_empty(), "A 99 roll leaves the battle template blank.")
	check(empty_owner.rng.calls == 1 and empty_owner.state.battle.scenery_template == "", "An empty result consumes one roll and saves the blank outcome.")
	var boss_owner := make_owner(5, 0)
	check(Scenery.populate(boss_owner, "grassland", true).is_empty(), "Boss battles do not receive forest scenery.")
	check(boss_owner.rng.calls == 0 and boss_owner.state.battle.scenery_units.is_empty(), "Boss scenery does not consume RNG and saves an empty list.")

func _test_templates_fit_both_lane_counts() -> void:
	for lanes in [4, 5]:
		for roll in range(0, 25):
			var owner := make_owner(lanes, roll)
			var placed: Array = Scenery.populate(owner, "jungle")
			check(not placed.is_empty(), "Every successful 0–24 roll selects a forest template.")
			check(owner.rng.calls == 1, "Selecting a template never draws a second random number.")
			check(placed.size() == owner.state.battle.scenery_units.size(), "Saved scenery matches the opening placements.")
			for item in placed:
				check(int(item.lane) >= 0 and int(item.lane) < lanes, "Every forest layout fits its 4/5-lane battlefield.")
				check(owner.state.battle.enemy[int(item.lane)].id == item.id, "Opening scenery is placed as an ordinary enemy-side target.")

func _test_rewards_and_static_traits() -> void:
	var owner := make_owner(4, 0)
	var tree: Dictionary = Catalog.card("scenery_tree")
	var stone: Dictionary = Catalog.card("scenery_stone")
	check(not Catalog.is_collectible("scenery_tree") and not Catalog.is_collectible("scenery_stone"), "Scenery cards are never collectible.")
	check(Scenery.blocks_flying(tree) and CardTraits.has_trait(stone, "阻挡飞行"), "Both scenery types expose the static flight-blocking trait.")
	check(Scenery.on_death(owner, tree) == 1 and int(owner.state.ore) == 1, "Tree death grants one ore to the player.")
	check(Scenery.on_death(owner, stone) == 3 and int(owner.state.ore) == 4, "Stone death grants three additional ore to the player.")
	check(Scenery.on_death(owner, Catalog.card("earth_elemental")) == 0, "Non-scenery deaths do not grant ore.")

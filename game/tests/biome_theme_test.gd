extends SceneTree

const BiomeThemes = preload("res://scripts/biome_themes.gd")
const RouteGraph = preload("res://scripts/route_graph.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	exercise()
	print("Biome theme checks: %d, failures: %d" % [checks, failures])
	quit(1 if failures > 0 else 0)

func check(condition: bool, detail: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(detail)

func exercise() -> void:
	check(BiomeThemes.reset(), "built-in biome theme data should load")
	var required := ["grassland", "desert", "snow", "corruption", "jungle", "underworld", "dungeon", "cosmos", "lab", "sulfur"]
	for id in required:
		var definition := BiomeThemes.get_theme(id)
		check(not definition.is_empty(), "missing built-in theme: " + id)
		check(definition.has("palette") and definition.has("terrain") and definition.has("decor"), "theme fields are incomplete: " + id)
	check(BiomeThemes.for_stage(0).get("id", "") == "desert", "stage 0 should use desert")
	check(BiomeThemes.for_stage(1).get("id", "") == "corruption", "stage 1 should use corruption")
	check(BiomeThemes.for_stage(2).get("id", "") == "underworld", "stage 2 should use underworld")
	check(BiomeThemes.for_stage(3).get("id", "") == "jungle", "stage 3 should use jungle")
	check(BiomeThemes.for_stage(4).get("id", "") == "dungeon", "stage 4 should keep its dungeon theme identity")
	check(BiomeThemes.for_stage(4).get("terrain", "") == "snow", "stage 4 should visibly use snow terrain")
	check(BiomeThemes.for_stage(5).get("id", "") == "cosmos", "stage 5 should use cosmos")
	check(BiomeThemes.for_stage(6).get("id", "") == "lab", "stage 6 should use the lab theme")
	check(BiomeThemes.for_stage(7).get("id", "") == "sulfur", "stage 7 should use sulfur")
	check(BiomeThemes.for_stage(99).get("id", "") == "grassland", "unknown stage should fall back safely")
	check(BiomeThemes.for_location({"stage": 0, "phase": "battle"}, "game").get("region_mode", "") == "battle", "battle should receive a biome backdrop")
	check(BiomeThemes.for_location({"stage": 2, "phase": "camp"}, "game").get("id", "") == "grassland", "camp should use the cabin grassland")
	check(BiomeThemes.for_location({"stage": 1}, "map").get("region_mode", "") == "route", "map should use route backdrop mode")
	check(BiomeThemes.for_location({"stage": 1}, "forge").get("region_mode", "") == "forge", "forge should use a timber and ember room mode")
	check(BiomeThemes.for_location({"stage": 1}, "lab").get("id", "") == "lab", "lab should use a metallic room palette")
	check(BiomeThemes.for_location({"stage": 1}, "shop").get("region_mode", "") == "camp", "shop should use the camp side of the backdrop")
	var stages := BiomeThemes.stage_theme_ids()
	check(stages.size() == 8, "built-in stage mapping should keep all eight positions")
	for stage_id in stages:
		check(stage_id is String and BiomeThemes.ids().has(stage_id), "stage mapping entries must reference registered theme IDs")
	var copy := BiomeThemes.get_theme("snow")
	copy["palette"]["ground"] = "000000"
	check(BiomeThemes.get_theme("snow")["palette"]["ground"] != "000000", "theme results must be defensive copies")
	var extension := {"id":"mod_test", "name":"Mod test", "terrain":"modded-terrain", "palette":{"bg":"101010", "ground":"202020", "table":"303030", "trim":"404040", "detail":"505050", "accent":"606060", "mod_color":"#aabbcc"}, "decor":["modded_decor"], "metadata":{"tags":["winter"]}}
	check(BiomeThemes.register_theme(extension), "valid mod theme should register")
	check(BiomeThemes.ids().has("mod_test"), "registered mod theme should appear in ids")
	check(BiomeThemes.set_stage_theme(8, "mod_test"), "mods should be able to map a new stage to a registered theme")
	check(BiomeThemes.for_stage(8).get("id", "") == "mod_test", "custom stage mapping should resolve through for_stage")
	check(not BiomeThemes.set_stage_theme(-1, "mod_test"), "negative stage mapping should be rejected")
	check(not BiomeThemes.set_stage_theme(128, "mod_test"), "excessively large stage mapping should be rejected")
	extension["metadata"]["tags"].append("mutated")
	check(BiomeThemes.get_theme("mod_test")["metadata"]["tags"] == ["winter"], "registered definitions must deep-copy nested mod data")
	var registered_copy := BiomeThemes.get_theme("mod_test")
	registered_copy["metadata"]["tags"].append("caller")
	check(BiomeThemes.get_theme("mod_test")["metadata"]["tags"] == ["winter"], "returned nested data must be isolated from the registry")
	check(not BiomeThemes.register_theme([]), "non-object theme definition should be rejected")
	check(not BiomeThemes.register_theme({"id":"broken"}), "incomplete mod theme should be rejected")
	var invalid_palette := {"bg":"101010", "ground":"202020", "table":"303030", "trim":"404040", "detail":"505050", "accent":"606060"}
	var malformed := {"id":"bad_type", "terrain":"stone", "palette":[], "decor":[]}
	check(not BiomeThemes.register_theme(malformed), "non-object palette should be rejected")
	malformed["id"] = "bad_nested_palette"
	malformed["palette"] = invalid_palette.duplicate(true)
	malformed["palette"]["mod_color"] = {"nested":"101010"}
	check(not BiomeThemes.register_theme(malformed), "nested palette color should be rejected")
	malformed["id"] = "bad_hex"
	malformed["palette"] = invalid_palette.duplicate(true)
	malformed["palette"]["accent"] = "not-a-color"
	check(not BiomeThemes.register_theme(malformed), "unsupported color string should be rejected")
	malformed["id"] = "bad_decor"
	malformed["palette"] = invalid_palette.duplicate(true)
	malformed["decor"] = ["stone", {"nested":"item"}]
	check(not BiomeThemes.register_theme(malformed), "non-string decoration entry should be rejected")
	malformed["id"] = "bad_color_type"
	malformed["palette"] = invalid_palette.duplicate(true)
	malformed["palette"]["detail"] = 123
	check(not BiomeThemes.register_theme(malformed), "non-string palette color should be rejected")
	var graph_before := RouteGraph.generate(127, 4)
	BiomeThemes.for_stage(4)
	var graph_after := RouteGraph.generate(127, 4)
	check(graph_before == graph_after, "theme lookups must not alter deterministic route topology")
	BiomeThemes.reset()

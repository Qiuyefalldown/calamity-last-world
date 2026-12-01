extends SceneTree

const Catalog = preload("res://scripts/catalog.gd")
const SlimeCards = preload("res://scripts/slime_cards.gd")
const CardPacks = preload("res://scripts/card_packs.gd")
const CardArt = preload("res://scripts/card_art.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	check(SlimeCards.CARDS.size() == 25, "Twenty-four source cards plus the blue slime token are defined")
	check(Catalog.CARDS.has_all([
		"token_gel", "token_slimelet", "token_king_slime", "token_ebonian_paladin",
		"token_crimulan_paladin", "token_slime_god", "blue_slime", "token_blue_slime",
		"red_slime", "yellow_slime", "green_slime", "purple_slime", "ebonian_blight_slime",
		"crimulan_blight_slime", "gelpick", "purified_gel", "blighted_gel", "slime_puppet_staff",
		"overloaded_sludge", "gel_dart", "gelitic_blade", "statigel_armor", "electrolyte_gel_pack",
		"jelly_charged_battery", "life_jelly"
	]), "Every documented card ID is registered")
	var tokens := ["token_gel", "token_slimelet", "token_king_slime", "token_ebonian_paladin",
		"token_crimulan_paladin", "token_slime_god", "token_blue_slime"]
	for id in tokens:
		check(Catalog.is_token(id) and not Catalog.is_collectible(id), "%s is a non-collectible token" % id)
	for id in ["blue_slime", "red_slime", "ebonian_blight_slime", "crimulan_blight_slime"]:
		check(Catalog.has_tag(id, "slime"), "%s carries the slime tag" % id)
	check(not Catalog.has_tag("token_gel", "slime"), "Gel has no slime tag")
	check(Catalog.canonical_name("token_blue_slime") == Catalog.canonical_name("blue_slime"), "Blue token resolves to canonical card name")
	check(Catalog.canonical_name("slime") == Catalog.canonical_name("blue_slime") and Catalog.canonical_name("baby") == Catalog.canonical_name("token_slimelet"), "Legacy slime IDs share canonical names with new series equivalents")
	check(Catalog.rarity("ebonian_blight_slime") == "rare" and Catalog.rarity("crimulan_blight_slime") == "rare",
		"Both blight slime cards are rare")
	for id in ["gelpick", "purified_gel", "blighted_gel", "slime_puppet_staff", "overloaded_sludge",
		"gel_dart", "gelitic_blade", "statigel_armor", "electrolyte_gel_pack", "jelly_charged_battery", "life_jelly"]:
		check(Catalog.rarity(id) == "spell" and Catalog.CARDS[id].effect == id, "%s is registered as its own spell effect" % id)
	check(Catalog.target_side("gel_dart") == "enemy" and Catalog.target_side("gelitic_blade") == "enemy",
		"Gel Dart and Gelitic Blade target enemies")
	check(Catalog.target_side("statigel_armor") == "ally" and Catalog.target_side("life_jelly") == "self",
		"Armor targets allies and Life Jelly targets self")
	check(SlimeCards.RECIPES[5].distinct_names, "King Slime recipe requires three distinct slime names")
	check(SlimeCards.RECIPES[6].slots.size() == 3, "Slime God recipe combines both paladins and King Slime")
	var series := CardPacks.catalog("slime_series")
	check(not series.is_empty() and series.biome == "corruption" and series.ore_price == 12,
		"Slime Series pack uses corruption biome and costs 12 ore")
	check(series.allowed_rarities == ["common", "spell", "rare"] and series.draw_count == 3 and series.choose_count == 1,
		"Slime Series pack allows three eligible rarities with draw three choose one")
	check(not series.defeated_boss_pool and not series.fallback_non_boss, "Slime Series pack disables boss sharing and fallback")
	check(series.card_ids.size() == 18, "Slime Series pack includes seven collectible units and eleven spells")
	check(CardPacks.list_packs().size() == 8, "The original eight-region pack API remains unchanged")
	var pool := CardPacks.pool({}, "slime_series")
	check(pool.size() == 18 and not pool.has("token_blue_slime") and not pool.has("token_slimelet"),
		"Series pack pool contains only collectible cards")
	var blue_token_texture := CardArt.texture("token_blue_slime")
	var blue_texture := CardArt.texture("blue_slime")
	check(blue_token_texture != null and blue_texture != null and
		blue_token_texture.get_image().get_data() == blue_texture.get_image().get_data(),
		"Blue token and blue slime use identical source pixels")
	var artwork_ids := [
		"token_gel", "token_slimelet", "token_king_slime", "token_ebonian_paladin",
		"token_crimulan_paladin", "token_slime_god", "blue_slime", "token_blue_slime",
		"red_slime", "yellow_slime", "green_slime", "purple_slime", "ebonian_blight_slime",
		"crimulan_blight_slime", "gelpick", "purified_gel", "blighted_gel", "slime_puppet_staff",
		"overloaded_sludge", "gel_dart", "gelitic_blade", "statigel_armor", "electrolyte_gel_pack",
		"jelly_charged_battery", "life_jelly"
	]
	for id in artwork_ids:
		var texture := CardArt.texture(id)
		check(texture != null and texture.get_width() > 0 and texture.get_height() > 0,
			"%s resolves to an imported original or same-entity sprite" % id)
	check(CardArt.texture("red_slime").get_image().get_data() != blue_texture.get_image().get_data() and
		CardArt.texture("token_king_slime").get_image().get_data() != CardArt.texture("token_slime_god").get_image().get_data() and
		CardArt.texture("token_gel").get_image().get_data() != blue_texture.get_image().get_data(),
		"Distinct slime colors, King Slime, Gel, and Slime God keep distinct source art")
	print("SLIME CATALOG TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)






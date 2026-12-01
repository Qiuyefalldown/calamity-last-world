extends SceneTree

const Catalog = preload("res://scripts/catalog.gd")
const CardTraits = preload("res://scripts/card_traits.gd")
const CardPacks = preload("res://scripts/card_packs.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	check_catalog()
	check_trait_queries()
	check_pack_pool()
	print("CARD TRAITS TESTS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(message)

func check_catalog() -> void:
	var elemental_ids := ["earth_elemental", "cloud_elemental", "anahita", "brimstone_elemental", "oasis_elemental", "sand_elemental"]
	for id in elemental_ids:
		var card := Catalog.card(id)
		check(not card.is_empty() and card.get("family", "") == "元素之灵" and "elemental" in card.get("tags", []),
			"%s is an elemental-spirit collectible" % id)
		check(Catalog.is_collectible(id) and Catalog.rarity(id) == ("boss" if id == "brimstone_elemental" else "rare"),
			"%s has its confirmed collectible rarity" % id)
	check(Catalog.family("anahita") == "元素之灵", "Catalog family lookup recognizes elemental spirits")
	check(not Catalog.CARDS.has("leviathan"), "Leviathan remains undefined")
	var legacy_god := Catalog.card("slimegod")
	var fusion_god := Catalog.card("token_slime_god")
	check(legacy_god.get("boss", false) and Catalog.is_collectible("slimegod"),
		"The original Slime God keeps its Boss and collectible identity")
	check(legacy_god.cost == 6 and legacy_god.atk == 6 and legacy_god.hp == 6
		and legacy_god.get("entry", "") == "paladins" and legacy_god.traits == ["护甲"],
		"The original Slime God now has the fusion token's 6/6/6 armor and Paladin entry")
	check(fusion_god.cost == legacy_god.cost and fusion_god.atk == legacy_god.atk and fusion_god.hp == legacy_god.hp
		and fusion_god.get("entry", "") == legacy_god.get("entry", "") and fusion_god.traits == legacy_god.traits,
		"The collectible and temporary Slime God share their base effects")
	check(Catalog.card("calamitas").traits == ["孱弱巫咒", "血脉相连"], "Calamitas exposes both traits in order")
	check(str(Catalog.card("anahita").text).contains("阿娜希塔攻击 +2、生命 +3"),
		"Tidal Song increases Anahita's own attack and max health while Leviathan is present")
	check(Catalog.card("imp").sigil == "狱火", "Imp displays its revised Hellfire trait")
	check(Catalog.is_token("token_cataclysm") and Catalog.is_token("token_catastrophe")
		and not Catalog.is_collectible("token_cataclysm") and not Catalog.is_collectible("token_catastrophe"),
		"Cataclysm and Catastrophe are temporary tokens")

func check_trait_queries() -> void:
	check(CardTraits.KNOWN_TRAITS.size() >= 20, "The trait module exports its known-trait catalog")
	for id in Catalog.CARDS:
		for trait_name in CardTraits.all_traits(Catalog.CARDS[id]):
			check(CardTraits.KNOWN_TRAITS.has(trait_name), "%s uses a trait registered by the query module" % id)
	var old_card := {"sigil":"毒"}
	check(CardTraits.has_trait(old_card, "毒") and CardTraits.all_traits(old_card) == ["毒"],
		"Legacy single-sigil cards remain queryable")
	var multi := {"sigil":"旧特性", "traits":["孱弱巫咒", "血脉相连"]}
	check(CardTraits.all_traits(multi) == ["孱弱巫咒", "血脉相连"]
		and CardTraits.display(multi) == "孱弱巫咒·血脉相连",
		"Explicit multi-trait arrays override legacy sigils and display with separators")
	var copy := CardTraits.all_traits(multi)
	copy.append("mutated")
	check(CardTraits.all_traits(multi) == ["孱弱巫咒", "血脉相连"], "Trait query results are defensive copies")
	var card_copy := Catalog.card("calamitas")
	card_copy.traits.clear()
	check(Catalog.card("calamitas").traits == ["孱弱巫咒", "血脉相连"], "Catalog.card returns a deep trait copy")

func check_pack_pool() -> void:
	var pack := CardPacks.catalog("elemental_spirits")
	var expected := ["earth_elemental", "cloud_elemental", "anahita", "brimstone_elemental", "oasis_elemental", "sand_elemental", "elemental_heart"]
	check(not pack.is_empty() and pack.card_ids == expected and pack.region == "腐化边界"
		and pack.draw_count == 3 and pack.choose_count == 1 and pack.ore_price == 12,
		"The elemental-spirit pack contains six spirits and the Heart spell, and uses the current region shop terms")
	var pool := CardPacks.pool({}, "elemental_spirits")
	check(pool == expected, "The elemental-spirit pack pool contains exactly its seven collectible cards")
	for pack_definition in CardPacks.all_packs():
		for id in pack_definition.get("card_ids", []):
			check(not id in ["token_cataclysm", "token_catastrophe"],
				"Temporary calamity tokens never enter permanent card-pack pools")
	check(CardPacks.catalog("slime_series").card_ids.size() == 18,
		"Adding the new pack leaves the existing 18-card Slime Series pack unchanged")

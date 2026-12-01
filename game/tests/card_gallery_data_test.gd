extends SceneTree

const GalleryData = preload("res://scripts/card_gallery_data.gd")
const Catalog = preload("res://scripts/catalog.gd")
const CardLore = preload("res://scripts/card_lore.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	var filters: Array = GalleryData.package_filters()
	var package_ids: Array = []
	for item in filters:
		package_ids.append(str(item.id))
		var cards: Array = item.card_ids
		for id in cards:
			check(Catalog.is_collectible(str(id)), "Package gallery excludes non-collectible token IDs.")
	check(package_ids.has("elemental_spirits"), "The gallery exposes the elemental spirits package.")
	var elemental_cards: Array = GalleryData.cards_for_package("elemental_spirits")
	check(elemental_cards.size() == 7 and elemental_cards.has("elemental_heart"), "The elemental package preview includes six spirits and the Heart spell.")
	check(not elemental_cards.has("token_temp_earth_elemental") and not elemental_cards.has("scenery_tree"), "Temporary and scenery cards are not shown as package contents.")
	for id in ["elemental_heart", "scenery_tree", "scenery_stone"]:
		var entry: Dictionary = CardLore.get_entry(id)
		check(not str(entry.body).is_empty() and not str(entry.title).is_empty(), id + " has a complete user-provided vignette.")
	check(CardLore.ENTRIES.has("token_temp_anahita") and CardLore.get_entry("token_temp_anahita").body != CardLore.get_entry("anahita").body, "Temporary elemental tokens have their own imported vignette.")
	var boss_preview: Array = GalleryData.cards_for_package("desert")
	for boss in Catalog.BOSSES:
		check(boss_preview.has(str(boss.id)), "Boss-eligible pack gallery lists locked candidate " + str(boss.id) + ".")
	check(GalleryData.cards_for_package("unknown").is_empty(), "Unknown package filters return no cards.")
	print("CARD GALLERY DATA: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)

func check(value: bool, detail: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error(detail)

extends RefCounted
## Static parent-to-derived-card relationships used by the gallery.

const RELATED := {
	"calamitas": ["token_cataclysm", "token_catastrophe"],
	"elemental_heart": [
		"token_temp_earth_elemental", "token_temp_cloud_elemental", "token_temp_anahita",
		"token_temp_brimstone_elemental", "token_temp_oasis_elemental", "token_temp_sand_elemental"
	],
	"sand_elemental": ["token_sandstorm"],
	"token_temp_sand_elemental": ["token_sandstorm"],
	"slimegod": [
		"baby", "token_gel", "token_slimelet", "token_blue_slime", "token_king_slime",
		"token_ebonian_paladin", "token_crimulan_paladin", "token_slime_god"
	],
	"blue_slime": [
		"baby", "token_gel", "token_slimelet", "token_blue_slime", "token_king_slime",
		"token_ebonian_paladin", "token_crimulan_paladin", "token_slime_god"
	],
	"red_slime": ["token_gel"],
	"yellow_slime": ["token_gel"],
	"green_slime": ["token_gel"],
	"purple_slime": ["token_gel"],
	"slime_puppet_staff": ["token_slimelet"],
	"gelpick": ["token_gel"],
	"purified_gel": ["token_gel"],
	"blighted_gel": ["token_gel"],
	"overloaded_sludge": ["token_gel"],
	"gelitic_blade": ["token_gel"]
}

static func derived_cards(parent_id: String) -> Array:
	return RELATED.get(parent_id, []).duplicate()

static func is_grouped_derivative(id: String) -> bool:
	for children in RELATED.values():
		if children.has(id): return true
	return false

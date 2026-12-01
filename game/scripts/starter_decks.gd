extends RefCounted
## Curated starting loadouts. IDs, names and descriptions have one data source;
## the selection screen previews these definitions before Run commits a choice.

const DECKS := {
	"classic": {
		"id": "classic", "name": "经典", "cover_id": "classic",
		"description": "带上熟悉的蓝史莱姆、僵尸与钨钢机器人，从木屋开始远征。单位、治疗与水矢互相配合；钨钢机器人能让下回合的能量上限更快增长。",
		"cards": ["blue_slime", "blue_slime", "blue_slime", "zombie", "zombie", "eye", "turtle", "wulfrum", "wulfrum", "mushroom", "heal", "bolt"]
	},
	"slime": {
		"id": "slime", "name": "大堆粘液（史莱姆）", "cover_id": "slime_series",
		"description": "五色史莱姆在崩溃或战死后留下凝胶。利用法术补充材料，再将手中的凝胶与史莱姆融合，逐步唤出圣卫、史莱姆之王与史莱姆之神。其余史莱姆系列牌可在远征中收集。",
		"cards": ["blue_slime", "red_slime", "yellow_slime", "green_slime", "purple_slime", "ebonian_blight_slime", "crimulan_blight_slime", "gelpick", "purified_gel", "slime_puppet_staff", "electrolyte_gel_pack", "jelly_charged_battery"]
	}
}

static func has_deck(id: String) -> bool:
	return DECKS.has(id)

static func definition(id: String) -> Dictionary:
	return DECKS[id].duplicate(true) if DECKS.has(id) else {}

static func list_decks() -> Array:
	var result: Array = []
	for id in DECKS: result.append(definition(id))
	return result

static func cards(id: String = "classic") -> Array:
	return DECKS[id].cards.duplicate() if DECKS.has(id) else []

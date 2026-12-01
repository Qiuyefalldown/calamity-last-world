extends RefCounted
## Pure card-trait queries. This module intentionally does not preload Catalog.

const KNOWN_TRAITS := [
	"分裂", "飞行", "护甲", "蓄能", "疗愈", "毒", "贯穿", "双生", "压迫", "汲魂", "双击",
	"反伤", "回收", "狱火", "冰息", "护佑", "共鸣", "大地护身", "来去无踪", "涌潮悲歌", "硫火",
	"孱弱巫咒", "血脉相连", "沙尘暴", "尘声渐稀", "法术", "衍生物", "融合", "守护", "增幅", "崩溃", "阻挡飞行", "场景"
]

static func has_trait(card: Dictionary, name: String) -> bool:
	return all_traits(card).has(name)

static func all_traits(card: Dictionary) -> Array:
	var result: Array = []
	var source: Variant = card.get("traits")
	if source is Array:
		for trait_value in source:
			if trait_value is String and not trait_value.is_empty() and not result.has(trait_value):
				result.append(trait_value)
		return result
	var legacy: Variant = card.get("sigil", "")
	if legacy is String and not legacy.is_empty():
		result.append(legacy)
	return result

static func display(card: Dictionary) -> String:
	var traits := all_traits(card)
	var names := PackedStringArray()
	for trait_value in traits:
		names.append(str(trait_value))
	return "·".join(names)

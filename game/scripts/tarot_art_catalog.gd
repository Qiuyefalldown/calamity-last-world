extends RefCounted
## Gallery-only metadata and artwork paths for the Major Arcana preview.

const CARDS := [
	{"id":"tarot_fool", "name":"愚者", "roman":"0"},
	{"id":"tarot_magician", "name":"魔术师", "roman":"I"},
	{"id":"tarot_high_priestess", "name":"女祭司", "roman":"II"},
	{"id":"tarot_empress", "name":"女皇", "roman":"III"},
	{"id":"tarot_emperor", "name":"皇帝", "roman":"IV"},
	{"id":"tarot_hierophant", "name":"教皇", "roman":"V"},
	{"id":"tarot_lovers", "name":"恋人", "roman":"VI"},
	{"id":"tarot_chariot", "name":"战车", "roman":"VII"},
	{"id":"tarot_strength", "name":"力量", "roman":"VIII"},
	{"id":"tarot_hermit", "name":"隐者", "roman":"IX"},
	{"id":"tarot_wheel", "name":"命运之轮", "roman":"X"},
	{"id":"tarot_justice", "name":"正义", "roman":"XI"},
	{"id":"tarot_hanged_man", "name":"倒吊人", "roman":"XII"},
	{"id":"tarot_death", "name":"死神", "roman":"XIII"},
	{"id":"tarot_temperance", "name":"节制", "roman":"XIV"},
	{"id":"tarot_devil", "name":"恶魔", "roman":"XV"},
	{"id":"tarot_tower", "name":"高塔", "roman":"XVI"},
	{"id":"tarot_star", "name":"星星", "roman":"XVII"},
	{"id":"tarot_moon", "name":"月亮", "roman":"XVIII"},
	{"id":"tarot_sun", "name":"太阳", "roman":"XIX"},
	{"id":"tarot_judgement", "name":"审判", "roman":"XX"},
	{"id":"tarot_world", "name":"世界", "roman":"XXI"}
]

const TAROT_PACKAGE_ID := "tarot_preview"
const TAROT_PACKAGE := {
	"id": TAROT_PACKAGE_ID,
	"name": "塔罗卡牌包",
	"region": "图鉴预览",
	"theme": "大阿卡纳 · 技能构思中",
	"ore_price": 12,
	"preview_only": true,
	"status_text": "技能构思中 · 外观预览"
}
const CARD_BACKS := [
	{"id":"tarot_back", "name":"塔罗卡背", "path":"res://assets/art/tarot/tarot_back.png"},
	{"id":"ordinary_back", "name":"普通卡背", "path":"res://assets/art/card_backs/ordinary_back.png"}
]
static var _texture_cache: Dictionary = {}

static func cards() -> Array:
	return CARDS.duplicate(true)

static func package_definition() -> Dictionary:
	return TAROT_PACKAGE.duplicate(true)

static func backs() -> Array:
	return CARD_BACKS.duplicate(true)

static func card(id: String) -> Dictionary:
	for definition in CARDS:
		if str(definition.id) == id:
			return definition.duplicate(true)
	return {}

static func texture(id: String) -> Texture2D:
	if _texture_cache.has(id): return _texture_cache[id]
	var path := ""
	if id == "ordinary_back":
		path = str(CARD_BACKS[1].path)
	elif id == "tarot_back":
		path = str(CARD_BACKS[0].path)
	else:
		var definition := card(id)
		if not definition.is_empty(): path = "res://assets/art/tarot/%s.png" % id
	if path.is_empty() or not ResourceLoader.exists(path): return null
	var loaded := load(path) as Texture2D
	if loaded != null: _texture_cache[id] = loaded
	return loaded

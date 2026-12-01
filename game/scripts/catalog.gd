extends RefCounted

const SlimeCards = preload("res://scripts/slime_cards.gd")
const StarterDecks = preload("res://scripts/starter_decks.gd")
const CardTraits = preload("res://scripts/card_traits.gd")
const BASE_CARDS = {
 "baby": {"name":"小史莱姆", "cost":0, "atk":1, "hp":1, "sigil":"", "text":"最小的守护者。", "color":"6eabb5"},
 "zombie": {"name":"僵尸", "cost":1, "atk":2, "hp":3, "sigil":"", "text":"便宜可靠的前线单位。", "color":"819266"},
 "eye": {"name":"恶魔眼", "cost":2, "atk":3, "hp":2, "sigil":"飞行", "text":"无视对面的单位，直接攻击敌方生命。", "color":"b4666b"},
 "turtle": {"name":"装甲陆龟", "cost":2, "atk":2, "hp":3, "sigil":"护甲", "text":"每次受到的攻击伤害减少 1，最低 0。", "color":"71977d"},
 "wulfrum": {"name":"钨钢机器人", "cost":1, "atk":1, "hp":3, "sigil":"蓄能", "text":"在场时，下回合能量上限额外 +1。", "color":"9cae71"},
 "mushroom": {"name":"发光蘑菇", "cost":1, "atk":0, "hp":4, "sigil":"疗愈", "text":"回合结束时恢复玩家 2 点生命。", "color":"7f9fca"},
 "skeleton": {"name":"骷髅", "cost":1, "atk":3, "hp":2, "sigil":"", "text":"脆弱却锋利的地下访客。", "color":"c2b59a"},
 "hornet": {"name":"丛林黄蜂", "cost":2, "atk":3, "hp":4, "sigil":"毒", "text":"击中单位后追加 1 点毒素伤害。", "color":"b3a154"},
 "heal": {"name":"治疗药水", "cost":1, "atk":0, "hp":0, "sigil":"法术", "effect":"heal", "text":"立即恢复 7 点玩家生命。", "color":"c07676"},
 "bolt": {"name":"水矢", "cost":1, "atk":0, "hp":0, "sigil":"法术", "effect":"bolt", "text":"选择一个敌方单位，造成 2 点伤害。", "color":"6199c5"},
 "desert": {"name":"荒漠灾虫", "cost":4, "atk":4, "hp":8, "sigil":"贯穿", "boss":true, "text":"对位攻击溢出的伤害继续打击敌方生命。", "color":"b99769"},
 "slimegod": {"name":"史莱姆之神", "cost":6, "atk":6, "hp":6, "sigil":"护甲", "traits":["护甲"], "entry":"paladins", "boss":true, "text":"护甲。入场：召唤黑檀圣卫、血化圣卫各 1；将黑檀圣卫 ×5 + 血化圣卫 ×5 加入牌库。", "color":"b5739e"},
 "wall": {"name":"血肉墙", "cost":4, "atk":4, "hp":8, "sigil":"压迫", "boss":true, "text":"攻击时，额外对敌方生命造成 1 点伤害。", "color":"b66d65"},
 "ravager": {"name":"毁灭魔像", "cost":4, "atk":3, "hp":9, "sigil":"护甲", "boss":true, "text":"每次受到的攻击伤害减少 1。", "color":"8caaa5"},
 "polter": {"name":"噬魂幽花", "cost":4, "atk":4, "hp":8, "sigil":"汲魂", "boss":true, "text":"每次击杀单位后恢复自身 2 点生命。", "color":"79b6a9"},
 "dog": {"name":"神明吞噬者", "cost":5, "atk":6, "hp":8, "sigil":"贯穿", "boss":true, "text":"击杀对位单位后，剩余伤害穿透至敌方生命。", "color":"8a82bc"},
 "exo": {"name":"星流巨械", "cost":5, "atk":4, "hp":10, "sigil":"双击", "boss":true, "text":"每个回合攻击两次。", "color":"87b7c0"},
 "calamitas": {"name":"至尊灾厄", "cost":6, "atk":6, "hp":15, "sigil":"孱弱巫咒", "traits":["孱弱巫咒","血脉相连"], "boss":true, "text":"孱弱巫咒：攻击时对敌方全部单位各额外造成 1 点伤害，被额外伤害命中的单位自下回合起每回合失去 2 点生命。血脉相连：生命首次降至一半或以下时，强制召唤灾难与灾祸；本次召出的任一兄弟仍在同侧场上时，免疫伤害与持续失血。", "color":"cc7772"},
 "granite": {"name":"花岗岩精", "cost":2, "atk":1, "hp":6, "sigil":"反伤", "text":"受到单位攻击后，对攻击者反击 1 点伤害。", "color":"7697c5"},
 "spider": {"name":"洞穴蜘蛛", "cost":2, "atk":2, "hp":4, "sigil":"毒", "text":"击中单位后追加 1 点毒素伤害。", "color":"af84bd"},
 "drone": {"name":"钨钢无人机", "cost":2, "atk":1, "hp":4, "sigil":"回收", "text":"在我方场上倒下时，抽一张牌。", "color":"8abfc0"},
 "imp": {"name":"火焰小鬼", "cost":3, "atk":4, "hp":2, "sigil":"狱火", "traits":["狱火"], "text":"攻击后，对其他敌方单位各造成 1 点伤害。", "color":"d38c62"},
 "flinx": {"name":"小雪怪", "cost":1, "atk":1, "hp":3, "sigil":"冰息", "text":"入场时，使对位敌方单位的攻击降低 1，最低 0。", "color":"a5d6db"},
 "crab": {"name":"装甲螃蟹", "cost":3, "atk":2, "hp":5, "sigil":"护甲", "text":"每次受到的攻击伤害减少 1，最低 0。", "color":"c59583"},
 "pixie": {"name":"神圣妖精", "cost":2, "atk":2, "hp":4, "sigil":"护佑", "text":"回合结束时，获得 1 点守护，抵挡之后的玩家伤害。", "color":"d3c27a"},
 "crystal": {"name":"水晶构装体", "cost":3, "atk":2, "hp":5, "sigil":"共鸣", "text":"入场时，相邻我方单位攻击 +1，持续到本场结束。", "color":"ac8bcc"},
 "shield": {"name":"钴蓝护盾", "cost":1, "atk":0, "hp":0, "sigil":"法术", "effect":"ward", "text":"立即获得 5 点守护，抵挡之后的玩家伤害。", "color":"8dadd4"},
 "flare": {"name":"火花齐射", "cost":2, "atk":0, "hp":0, "sigil":"法术", "effect":"flare", "text":"对全部敌方单位各造成 2 点伤害。", "color":"d5a06c"},
 "spore": {"name":"丛林孢子", "cost":1, "atk":0, "hp":0, "sigil":"法术", "effect":"spore", "text":"选择一个敌方单位：攻击降低 2，最低 0。", "color":"9fb66e"},
 "battery": {"name":"钨钢电池", "cost":0, "atk":0, "hp":0, "sigil":"法术", "effect":"battery", "text":"本回合行动 +2，不超过能量上限；每场一次。", "color":"a2b979"},
 "net": {"name":"捕获网", "cost":1, "atk":0, "hp":0, "sigil":"法术", "effect":"net", "text":"选择一个敌方单位，攻击降低 1，并允许其剩余生命不超过 75% 时被收编。", "color":"c1b47e"},
 "recall": {"name":"回忆魔镜", "cost":1, "atk":0, "hp":0, "sigil":"法术", "effect":"recall", "text":"选择一个我方单位返回手牌；下次召唤时恢复原始状态。", "color":"b69bd2"},
 "earth_elemental": {"name":"大地元素", "cost":2, "atk":2, "hp":5, "sigil":"大地护身", "traits":["大地护身"], "family":"元素之灵", "tags":["elemental"], "text":"首次受到攻击时，该次攻击伤害归零。", "color":"a69a73"},
 "cloud_elemental": {"name":"雨云元素", "cost":2, "atk":2, "hp":3, "sigil":"来去无踪", "traits":["来去无踪"], "family":"元素之灵", "tags":["elemental"], "text":"回合结束时随机换位；受到攻击时有 1/3 几率闪避。", "color":"8ea7c0"},
 "anahita": {"name":"阿娜希塔", "cost":3, "atk":2, "hp":4, "sigil":"涌潮悲歌", "traits":["涌潮悲歌"], "family":"元素之灵", "tags":["elemental"], "text":"己方利维坦在场时，阿娜希塔攻击 +2、生命 +3；她每次攻击后，阿娜希塔与利维坦各恢复 1 点生命。", "color":"5e9da5"},
 "brimstone_elemental": {"name":"硫磺火元素", "cost":6, "atk":5, "hp":7, "sigil":"硫火", "traits":["硫火"], "family":"元素之灵", "tags":["elemental"], "boss":true, "unlock_required":false, "text":"攻击后，对其他敌方单位各造成 1 点伤害；主攻击实际造成伤害的单位，自下回合起每回合失去 1 点生命。", "color":"bd665e"},
 "oasis_elemental": {"name":"绿洲元素", "cost":2, "atk":1, "hp":5, "sigil":"疗愈", "traits":["疗愈"], "family":"元素之灵", "tags":["elemental"], "text":"回合结束时恢复玩家 2 点生命。", "color":"80ab7d"},
 "sand_elemental": {"name":"沙尘精", "cost":2, "atk":3, "hp":2, "sigil":"沙尘暴", "traits":["沙尘暴"], "family":"元素之灵", "tags":["elemental"], "text":"沙尘暴：入场时，在正对面的空位召唤一场 0/4 远古风暴。", "color":"c8a36f"},
 "elemental_heart": {"name":"元灵之心", "cost":3, "atk":0, "hp":0, "sigil":"法术", "traits":["法术"], "effect":"elemental_heart", "family":"元素之灵", "tags":["elemental"], "text":"获得六种元素之灵的临时 0 费牌；临时单位上场后持续 3 回合。", "color":"d59a74"},
 "scenery_tree": {"name":"树木", "cost":0, "atk":0, "hp":3, "sigil":"阻挡飞行", "traits":["阻挡飞行","场景"], "token":true, "scenery":true, "ore_on_death":1, "text":"阻挡飞行。倒下后，玩家获得 1 矿。不可收集。", "color":"668d5c"},
 "scenery_stone": {"name":"石块", "cost":0, "atk":0, "hp":5, "sigil":"阻挡飞行", "traits":["阻挡飞行","场景"], "token":true, "scenery":true, "ore_on_death":3, "text":"阻挡飞行。倒下后，玩家获得 3 矿。不可收集。", "color":"8492a0"},
 "token_sandstorm": {"name":"远古风暴", "cost":0, "atk":0, "hp":4, "sigil":"尘声渐稀", "traits":["尘声渐稀"], "token":true, "text":"尘声渐稀：每轮结束失去 1 点生命；被沙尘精攻击时，该次伤害转给远古风暴的主人。", "color":"b8a073"},
 "token_cataclysm": {"name":"灾难", "cost":0, "atk":3, "hp":5, "sigil":"贯穿", "traits":["贯穿"], "token":true, "text":"贯穿。", "color":"c57962"},
 "token_catastrophe": {"name":"灾祸", "cost":0, "atk":3, "hp":5, "sigil":"护甲", "traits":["护甲"], "token":true, "text":"护甲。", "color":"88756c"}
}

static var CARDS: Dictionary = _build_cards()

static func _build_cards() -> Dictionary:
 # Retired ID is a read-only compatibility alias for saved shop/pack snapshots.
 # Keep its historical first position for deterministic legacy candidate order.
 var alias: Dictionary = SlimeCards.CARDS["blue_slime"].duplicate(true)
 alias["legacy_alias"] = true
 var result: Dictionary = {"slime": alias}
 result.merge(BASE_CARDS.duplicate(true))
 for source_id in ["earth_elemental", "cloud_elemental", "anahita", "brimstone_elemental", "oasis_elemental", "sand_elemental"]:
  var temp_id: String = "token_temp_" + str(source_id)
  var temporary: Dictionary = BASE_CARDS[source_id].duplicate(true)
  temporary["name"] = str(temporary.get("name", "元素之灵")) + "·暂时"
  temporary["cost"] = 0
  temporary["token"] = true
  temporary["temporary"] = true
  temporary.erase("boss")
  temporary.erase("unlock_required")
  temporary["source_id"] = source_id
  temporary["family"] = "衍生物"
  temporary["tags"] = []
  temporary["text"] = "元灵之心召来的临时元素之灵。上场后持续 3 回合，不能永久收集。\n" + str(temporary.get("text", ""))
  result[temp_id] = temporary
 for id in SlimeCards.CARDS:
  result[id] = SlimeCards.CARDS[id].duplicate(true)
 return result

const BOSSES = [
 {"id":"desert", "name":"荒漠灾虫", "biome":"荒漠", "quote":"你听见沙下的饥饿了吗？"},
 {"id":"slimegod", "name":"史莱姆之神", "biome":"腐化边界", "quote":"它们曾是世界维持平衡的方式。"},
 {"id":"wall", "name":"血肉墙", "biome":"地狱", "quote":"赢下这一局，世界便不会再回到从前。"},
 {"id":"ravager", "name":"毁灭魔像", "biome":"瘟疫丛林", "quote":"你拿到的图纸上，有谁的签名？"},
 {"id":"polter", "name":"噬魂幽花", "biome":"幽魂地牢", "quote":"那些名字，仍在你牌组的背面。"},
 {"id":"dog", "name":"神明吞噬者", "biome":"宇宙裂隙", "quote":"这张桌子，也不过是它的食物。"},
 {"id":"exo", "name":"星流巨械", "biome":"兵工厂", "quote":"机械的声音：请展示你的最优解。"},
 {"id":"calamitas", "name":"至尊灾厄", "biome":"硫磺火祭坛", "quote":"她看着你的牌：你把他们都带来了吗？"}
]

const BASE_SPELL_CARDS := ["heal", "bolt", "shield", "flare", "spore", "battery", "net", "recall", "elemental_heart"]
static var SPELL_CARDS: Array = BASE_SPELL_CARDS + ["gelpick", "purified_gel", "blighted_gel", "slime_puppet_staff", "overloaded_sludge", "gel_dart", "gelitic_blade", "statigel_armor", "electrolyte_gel_pack", "jelly_charged_battery", "life_jelly"]
const RARE_CARDS := ["hornet", "granite", "spider", "drone", "imp", "pixie", "crystal", "ebonian_blight_slime", "crimulan_blight_slime", "earth_elemental", "cloud_elemental", "anahita", "oasis_elemental", "sand_elemental"]

static func card(id: String) -> Dictionary:
 if not CARDS.has(id): return {}
 var value = CARDS[id].duplicate(true)
 value["id"] = id
 value["traits"] = CardTraits.all_traits(CARDS[id])
 value["sigil"] = CardTraits.display(CARDS[id])
 return value

static func starter(starter_id: String = "classic") -> Array:
 return StarterDecks.cards(starter_id)

static func target_side(id: String) -> String:
 if not CARDS.has(id): return "empty"
 var effect = CARDS[id].get("effect", "")
 if effect in ["bolt","spore","net","gel_dart","gelitic_blade"]: return "enemy"
 if effect in ["recall","statigel_armor"]: return "ally"
 if effect != "": return "self"
 return "empty"

static func family(id: String) -> String:
 if is_token(id): return "衍生物"
 if not CARDS.has(id): return ""
 if CARDS[id].get("effect", "") != "" or CardTraits.has_trait(CARDS[id], "法术"): return "法术"
 var explicit_family: String = str(CARDS[id].get("family", ""))
 if not explicit_family.is_empty(): return explicit_family
 if CARDS[id].get("boss",false): return "Boss"
 if id in ["wulfrum","drone","crystal","granite"]: return "构装"
 return "生物"

static func rarity(id: String) -> String:
 if not CARDS.has(id): return ""
 if CARDS[id].get("boss", false): return "boss"
 if id in SPELL_CARDS: return "spell"
 if id in RARE_CARDS: return "rare"
 return "common"

static func requires_boss_defeat(id: String) -> bool:
 if not CARDS.has(id): return false
 return bool(CARDS[id].get("boss", false)) and bool(CARDS[id].get("unlock_required", true))

static func card_value(id: String) -> int:
 if is_token(id): return 0
 match rarity(id):
  "spell": return 4
  "common": return 3
  "rare": return 6
  "boss": return 15
 return 0

static func is_collectible(id: String) -> bool:
 return CARDS.has(id) and not is_token(id) and not is_legacy_alias(id) and id != "baby"

static func is_token(id: String) -> bool:
 return CARDS.has(id) and (bool(CARDS[id].get("token", false)) or bool(CARDS[id].get("scenery", false)))

static func is_scenery(id: String) -> bool:
 return CARDS.has(id) and bool(CARDS[id].get("scenery", false))

static func has_tag(id: String, tag: String) -> bool:
 if not CARDS.has(id): return false
 if tag == "slime" and id in ["baby", "slimegod"]: return true
 return tag in CARDS[id].get("tags", [])

static func canonical_name(id: String) -> String:
 if not CARDS.has(id): return ""
 var canonical_id: String = str(CARDS[id].get("canonical_name", id))
 if id == "baby": canonical_id = "token_slimelet"
 if not CARDS.has(canonical_id): return str(CARDS[id].get("name", ""))
 return str(CARDS[canonical_id].get("name", ""))

static func fusion_recipes() -> Array:
 return SlimeCards.RECIPES.duplicate(true)







## Old IDs are accepted only while settling saved offers; new content uses canonical IDs.
static func canonical_id(id: String) -> String:
 return "blue_slime" if id == "slime" else id

static func is_legacy_alias(id: String) -> bool:
 return bool(CARDS.get(id, {}).get("legacy_alias", false))

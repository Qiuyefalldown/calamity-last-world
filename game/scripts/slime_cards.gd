extends RefCounted
## Static Slime Series definitions. Rules are data for the fusion/combat layer.

const CARDS := {
	"token_gel": {"name":"凝胶", "cost":0, "atk":0, "hp":1, "sigil":"衍生物", "token":true, "tags":[], "text":"可打出，也可作为融合材料。", "color":"70c5d1"},
	"token_slimelet": {"name":"小史莱姆", "cost":0, "atk":1, "hp":1, "sigil":"衍生物", "token":true, "tags":["slime"], "text":"融合：凝胶 ×2 → 本牌。", "color":"6eabb5", "recipe_id":"token_slimelet"},
	"token_king_slime": {"name":"史莱姆之王", "cost":5, "atk":4, "hp":5, "sigil":"融合", "token":true, "tags":["slime"], "text":"登场：生成蓝史莱姆衍生物直至填满场地。掉落：将 2 张小史莱姆加入手牌。", "color":"b5739e", "entry":"fill_slimes", "drop":"slimelet", "recipe_id":"token_king_slime"},
	"token_ebonian_paladin": {"name":"黑檀圣卫", "cost":4, "atk":4, "hp":2, "sigil":"融合", "token":true, "tags":["slime"], "text":"召唤（仅玩家）：回合开始时，若有空列且场上无同名单位，从抽牌堆免费登场。掉落：恢复己方 3 点生命。", "color":"635477", "auto_summon":true, "drop":"heal", "recipe_id":"token_ebonian_paladin"},
	"token_crimulan_paladin": {"name":"血化圣卫", "cost":4, "atk":4, "hp":2, "sigil":"融合", "token":true, "tags":["slime"], "text":"召唤（仅玩家）：回合开始时，若有空列且场上无同名单位，从抽牌堆免费登场。掉落：对对方造成 3 点生命伤害。", "color":"a34f61", "auto_summon":true, "drop":"damage", "recipe_id":"token_crimulan_paladin"},
	"token_slime_god": {"name":"史莱姆之神", "cost":6, "atk":6, "hp":6, "sigil":"护甲", "traits":["护甲"], "token":true, "tags":["slime"], "text":"护甲。入场：召唤黑檀圣卫、血化圣卫各 1；将黑檀圣卫 ×5 + 血化圣卫 ×5 加入牌库。", "color":"b5739e", "entry":"paladins", "recipe_id":"token_slime_god"},
	"blue_slime": {"name":"蓝史莱姆", "cost":1, "atk":1, "hp":2, "sigil":"崩溃", "tags":["slime"], "text":"掉落：将 1 张凝胶加入手牌。崩溃。", "color":"5d9bbb", "drop":"gel", "collapse":true},
	"token_blue_slime": {"name":"蓝史莱姆", "cost":1, "atk":1, "hp":2, "sigil":"崩溃", "token":true, "canonical_name":"blue_slime", "tags":["slime"], "text":"掉落：将 1 张凝胶加入手牌。崩溃。回手后消失。", "color":"5d9bbb", "drop":"gel", "collapse":true, "return_policy":"vanish"},
	"red_slime": {"name":"红史莱姆", "cost":1, "atk":1, "hp":2, "sigil":"崩溃", "tags":["slime"], "text":"掉落：将 1 张凝胶加入手牌。崩溃。", "color":"c15f67", "drop":"gel", "collapse":true},
	"yellow_slime": {"name":"黄史莱姆", "cost":1, "atk":1, "hp":2, "sigil":"崩溃", "tags":["slime"], "text":"掉落：将 1 张凝胶加入手牌。崩溃。", "color":"cfb451", "drop":"gel", "collapse":true},
	"green_slime": {"name":"绿史莱姆", "cost":1, "atk":1, "hp":2, "sigil":"崩溃", "tags":["slime"], "text":"掉落：将 1 张凝胶加入手牌。崩溃。", "color":"69a96d", "drop":"gel", "collapse":true},
	"purple_slime": {"name":"紫史莱姆", "cost":1, "atk":1, "hp":2, "sigil":"崩溃", "tags":["slime"], "text":"掉落：将 1 张凝胶加入手牌。崩溃。", "color":"9673bf", "drop":"gel", "collapse":true},
	"ebonian_blight_slime": {"name":"黑檀史莱姆", "cost":2, "atk":2, "hp":2, "sigil":"守护", "tags":["slime"], "text":"在场时友军史莱姆受到伤害 -1。", "color":"625176", "aura":"slime_guard"},
	"crimulan_blight_slime": {"name":"猩红史莱姆", "cost":2, "atk":2, "hp":3, "sigil":"增幅", "tags":["slime"], "text":"在场时友军史莱姆造成伤害 +1。", "color":"ae5262", "aura":"slime_power"},
	"gelpick": {"name":"凝胶镐", "cost":1, "atk":0, "hp":0, "sigil":"法术", "effect":"gelpick", "text":"将 2 张凝胶加入手牌。", "color":"70b8c7"},
	"purified_gel": {"name":"纯净凝胶", "cost":0, "atk":0, "hp":0, "sigil":"法术", "effect":"purified_gel", "text":"将 1 张凝胶加入手牌；若本回合融合过，改为 2 张。这张卡使用后返回牌库。", "color":"a5dce0", "recycle":"deck"},
	"blighted_gel": {"name":"腐化凝胶", "cost":1, "atk":0, "hp":0, "sigil":"法术", "effect":"blighted_gel", "text":"将 1 张凝胶加入手牌；若本回合融合过，对敌方玩家造成 1 点伤害。", "color":"9e6fa9"},
	"slime_puppet_staff": {"name":"史莱姆法杖", "cost":2, "atk":0, "hp":0, "sigil":"法术", "effect":"slime_puppet_staff", "text":"将 1 张小史莱姆加入手牌；抽 1。", "color":"9d79ad"},
	"overloaded_sludge": {"name":"过载黏液", "cost":3, "atk":0, "hp":0, "sigil":"法术", "effect":"overloaded_sludge", "text":"将 3 张凝胶加入手牌；抽 1。", "color":"806787"},
	"gel_dart": {"name":"凝胶飞刀", "cost":0, "atk":0, "hp":0, "sigil":"法术", "effect":"gel_dart", "target_side":"enemy", "text":"对一个敌方单位造成 1 点伤害；若你手牌中有凝胶，可消耗 1 凝胶改为 3 点。", "color":"6ba7bb"},
	"gelitic_blade": {"name":"凝胶之刃", "cost":2, "atk":0, "hp":0, "sigil":"法术", "effect":"gelitic_blade", "target_side":"enemy", "text":"对一个敌方单位造成 4 点伤害；若它死亡，将 1 张凝胶加入手牌。", "color":"8d73a5"},
	"statigel_armor": {"name":"静滞凝胶护甲", "cost":2, "atk":0, "hp":0, "sigil":"法术", "effect":"statigel_armor", "target_side":"ally", "text":"使一个友方单位获得 +1/+1；可消耗 1 凝胶改为 +2/+2。", "color":"7babc2"},
	"electrolyte_gel_pack": {"name":"电解凝胶包", "cost":1, "atk":0, "hp":0, "sigil":"法术", "effect":"electrolyte_gel_pack", "text":"本回合恢复 2 点行动，不超过上限；抽 1；消耗 1 凝胶：这张卡使用后返回牌库。", "color":"72b3c2", "recycle":"if_gel_spent"},
	"jelly_charged_battery": {"name":"凝胶充能电池", "cost":2, "atk":0, "hp":0, "sigil":"法术", "effect":"jelly_charged_battery", "text":"抽 2；若本回合融合过，额外抽 1；消耗 1 凝胶：这张卡使用后返回牌库。", "color":"90a96c", "recycle":"if_gel_spent"},
	"life_jelly": {"name":"生命凝胶", "cost":1, "atk":0, "hp":0, "sigil":"法术", "effect":"life_jelly", "target_side":"self", "text":"消耗 1 凝胶：恢复 3 点生命。", "color":"65b9a4"}
}

## Fusion recipe slots accept exact IDs or tags. Resolver consumes these later.
const RECIPES := [
	{"id":"token_slimelet", "description":"凝胶 ×2", "slots":[{"id":"token_gel"},{"id":"token_gel"}]},
	{"id":"ebonian_blight_slime", "description":"小史莱姆 + 任意其他史莱姆", "slots":[{"id":"token_slimelet"},{"tag":"slime","exclude_output":true}]},
	{"id":"crimulan_blight_slime", "description":"凝胶 ×2 + 任意史莱姆", "slots":[{"id":"token_gel"},{"id":"token_gel"},{"tag":"slime","exclude_output":true}]},
	{"id":"token_ebonian_paladin", "description":"黑檀史莱姆 + 任意其他史莱姆", "slots":[{"id":"ebonian_blight_slime"},{"tag":"slime","exclude_output":true}]},
	{"id":"token_crimulan_paladin", "description":"猩红史莱姆 + 任意其他史莱姆", "slots":[{"id":"crimulan_blight_slime"},{"tag":"slime","exclude_output":true}]},
	{"id":"token_king_slime", "description":"三张不同名字的史莱姆", "slots":[{"tag":"slime"},{"tag":"slime"},{"tag":"slime"}], "distinct_names":true},
	{"id":"token_slime_god", "description":"黑檀圣卫 + 血化圣卫 + 史莱姆之王", "slots":[{"id":"token_ebonian_paladin"},{"id":"token_crimulan_paladin"},{"id":"token_king_slime"}]}
]



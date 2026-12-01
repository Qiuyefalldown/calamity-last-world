# 内容Mod接口（0.35）

0.35提供数据型Mod入口。它加载并验证JSON，再将主题、卡包和展示动效设置交给现有注册表；不会加载或执行Mod脚本。

## 安装位置与加载规则

每个Mod放在独立子目录中，文件名固定为`mod.json`。游戏扫描`res://mods/`和`user://mods/`下最多32个按目录名排序的子目录；单个清单上限为64 KiB。目录可以包含：

```text
mods/
└── winter_cache/
    └── mod.json
```

清单根节点必须是JSON对象，`id`为非空字符串（最多64字符）。`enabled`可选，布尔值`false`会停用此Mod。格式错误的Mod会跳过并报告错误；其他有效Mod仍可加载。同一注册表ID若被多个Mod覆盖，后加载的定义生效，因此建议为主题和卡包使用独有ID。

## 完整示例

以下示例可作为`mods/winter_cache/mod.json`使用。它为第0幕应用霜雪配色，并在该幕的荒漠商店提供一款使用既有卡牌的补给包：

```json
{
  "id": "winter_cache_mod",
  "enabled": true,
  "themes": [
    {
      "id": "winter_dunes",
      "name": "霜雪荒地",
      "terrain": "snow",
      "palette": {
        "bg": "111a22",
        "ground": "354750",
        "ground_alt": "3a4d57",
        "table": "1e303b",
        "trim": "718a91",
        "detail": "a4c1c4",
        "accent": "d6e8e5",
        "text": "edf5ee"
      },
      "decor": ["ice", "snow_pine", "stone", "crystal"]
    }
  ],
  "packs": [
    {
      "id": "winter_cache",
      "name": "霜雪补给包",
      "region": "荒漠",
      "biome": "winter_dunes",
      "theme": "冰息与护甲",
      "allowed_rarities": ["common", "spell", "rare"],
      "card_ids": ["flinx", "crab", "turtle", "shield", "heal", "granite"],
      "draw_count": 3,
      "choose_count": 1,
      "ore_price": 12
    }
  ],
  "stage_themes": {
    "0": "winter_dunes"
  },
  "ui_motion": {
    "press_scale": 0.97,
    "release_seconds": 0.14,
    "page_seconds": 0.18
  }
}
```

## 可配置内容

### 地域主题

每个`themes`项目必须包含唯一`id`、非空`terrain`、`palette`和`decor`。调色板必须提供`bg`、`ground`、`table`、`trim`、`detail`和`accent`颜色；颜色使用6位或8位十六进制字符串，可带`#`。`terrain`和`decor`是外观标签；地形和装饰图形由游戏内置绘制器解释，未知标签会落到默认绘制样式，不会新增绘图代码。

### 阶段主题映射

`stage_themes`是对象，键为从`"0"`开始的阶段序号字符串，范围0至127，值必须引用本Mod或游戏已有主题ID。没有配置的阶段继续使用默认主题。

### 卡包

每个`packs`项目需要`id`、`name`、`region`、`theme`、`allowed_rarities`、`draw_count`、`choose_count`和`ore_price`。`draw_count`支持3或5，`choose_count`目前固定为1，矿价为0至1,000,000的整数。还可提供`card_ids`或`tags`至少一项：

- `card_ids`只能列出游戏目录中已经存在的卡牌ID；不允许`baby`、未知ID或重复ID。
- `tags`按现有卡牌的稀有度、家族、效果名或徽记名筛选。
- `allowed_rarities`只能使用`common`、`spell`、`rare`、`boss`，不能重复。
- Boss卡只有在本局已击败对应Boss后才进入候选池，已拥有的Boss不再抽取。内置`defeated_boss_pool=true`使允许Boss的地区包共享已击败池；单包可用同名布尔字段覆盖。草地/雪原包不允许Boss，因此不会加入此池。卡池为空时，不会凭Mod创建新卡牌。

目前内置的可撕卡包使用既有卡池抽取3张候选，玩家选择1张加入本局；卡牌稀有度显示为金光Boss、紫光法术、白光普通、蓝光稀有。商店可在离开前多次购买单张卡牌或补给包，每包须先完成或放弃选牌。卡包价格、卡牌池与候选生成由游戏规则代码校验，JSON不能改写购买或结算流程。

默认按稀有度类别加权：`boss=0.09`、`spell=0.5`、`rare=0.75`、`common=1`。先从仍有候选的类别按权重抽取，再在该类别内等概率取一张；无放回，抽空的类别不再参与。某类卡多不会额外抬高该类别出率。四类俱全时首抽约为3.85%/21.37%/32.05%/42.74%，后续概率随剩余候选变化。未击败的Boss不会加入任何抽取。

内置全局值在`content/packs.json`根字段`rarity_weights`；单包可用同名字段覆盖，格式为`{"common":1,"rare":0.75,"spell":0.5,"boss":0.09}`。覆盖必须完整提供四类，每个值为有限正数且不超过1000；要排除某类，应从`allowed_rarities`移除。旧版已保存的四字段挂起包沿用均匀算法验证；新包保存`draw_version:2`，采用加权算法。

开包交易开始时会保存卡包ID、候选、开包序号和所在幕，读档会按当前定义校验候选。**调整或卸载Mod前，请先完成或放弃挂起的选牌。** 当前没有保存整份旧卡包定义；挂起期间改变卡池或候选数可能导致旧档校验失败。运行中没有热重载入口，修改JSON后需重启。

### UI动效

`ui_motion`仅接受`press_scale`（0.9至1.0）、`release_seconds`和`page_seconds`（各0.05至0.6秒）。这些值只调整按钮按下缩放、回弹与页面淡入。游戏减少动态设置仍可关闭相应动效；Mod不能添加新的动画代码或影响规则状态。

## 范围与限制

- Mod是JSON数据，不支持GDScript、DLL、外部插件、资源替换或可执行内容。
- 只能引用既有卡牌。不能定义新卡、改写卡牌属性/效果/费用、Boss规则、战斗平衡、掉落规则、存档协议或购买结算。
- 主题只配置调色板、地形标签和装饰标签；不能添加新的绘制器、界面、动画或交互。
- 卡包只能从既有卡牌和稀有度中组池；可以调整候选张数（3或5）、矿价和主题文案，选牌数固定为1。
- 无效清单整份跳过，注册前会检查嵌套数据，避免部分应用。Mod读取不会绕过游戏内的存档、商店和卡组限制。

专项验证记录见[0.35验收记录](0.35验收记录.md)。

## 后续攻击效果的代码扩展点

数据Mod目前不加载脚本，新跨列技能需在源码扩展。`Run.attack_plan(side, source_lane, targets, hit_count)`是无副作用查询，使用`CombatSequence.plan`将目标列从左到右排序，每个目标的连续攻击顺次执行。当前牌组行为保持原规则：我方双击两次，其他默认一次；双方攻击者按列从左到右执行。

每次真正执行的攻击记录独立的`source_side/source_lane/target_side/target_lane/hit_index`，包含来源单位与命中后的两侧场面、实际玩家受伤量。`Run.attack_sequence()`返回副本，动画只消费这些记录，不能计算伤害或重放游戏命令。新增跨列/多连击时可扩展攻击计划，不需重写位移动画；攻击者被反伤击杀后不会留下虚构的后续攻击记录。

`combat_playback.gd`只管理抬起、撞框、命中反馈、返回和取消；`combat_sequence.gd`只定义顺序与瞬时展示记录。记录不写入存档，结算后的状态先保存，因此关闭游戏不会再次执行动画中的伤害。

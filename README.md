# 灾厄：最后一张世界

一款使用 Godot 4.7.2 与 GDScript 开发的竖屏卡牌游戏，支持 Android 竖屏游玩和桌面调试。项目将卡牌战斗、随机地图探索与灾厄世界观结合，目前公开的是源码展示版。

<img src="docs/showcase/battle-source-preview.png" width="360" alt="公开源码版战斗界面，手牌使用程序绘制占位图，场上显示单位名称与数值">

## 项目内容

- 模块化战斗与结算，包含融合、卡牌特性、元素联动、持续状态和敌方增援。
- 随机生成无交叉连线地图，并保存已生成地图快照。
- 多地区敌方波次、星辉祭坛、恶魔契约及多结局远征。
- 存档校验与旧档迁移，保留历史数据并衔接当前规则。
- 22 张塔罗正面图与 2 张卡背的图鉴预览。塔罗目前仅用于图鉴和卡包预览，尚未开放玩法。

![塔罗图鉴预览](docs/showcase/tarot-contact-sheet.png)

## 运行

安装 Godot 4.7.2，导入 `game/project.godot` 后运行项目。Android 目标为竖屏；桌面运行适合调试。

公开仓库不包含 Wiki 精灵和用户提供的音乐。游戏素材有程序绘制的占位演示，缺少音频时会安全静音回退。完整素材来源和保留范围见 [第三方声明](game/THIRD_PARTY.md)。

## 当前版本与验证

当前源码为 **0.38**。公开仓库不提供 APK 下载；本机现有 APK 是 **2026 年 11 月 1 日的旧包**，不代表当前源码构建。当前源码没有最新 Android 实机测试结果。

最近一次开发环境历史验收包含 **22 组、81,536 项**检查，其中 **193 项**为难度与 Boss 实体专项检查。记录来自本地开发环境，验证范围包括规则、存档和桌面界面。详细记录见 [难度与 Boss 验收](docs/difficulty-validation.json) 和 [塔罗美术验收](docs/tarot-art-validation.json)。

2026 年 12 月 1 日，在仅含待公开文件的干净副本中，重新完成 Godot 导入与主脚本解析，以及难度、卡包、塔罗图鉴和触控流程共 **421 项**检查。

## 代码组织

| 模块 | 职责 |
| --- | --- |
| `game/scripts/run.gd` | 远征状态、公开操作入口与战斗流程协调 |
| `game/scripts/combat_*.gd` | 特性、持续状态、真实结算记录与动画播放 |
| `game/scripts/fusion_stacks.gd` | 拖牌叠放、材料暂存、扣费与融合 |
| `game/scripts/enemy_reinforcements.gd` | 敌方牌堆、增援预告与按列入场 |
| `game/scripts/route_graph.gd` / `route_snapshot.gd` | 地图生成、快照保存与旧数据接续 |
| `game/scripts/screens/` | 界面呈现与交互 |
| `game/tests/` | 规则、存档迁移及界面输入验证 |

安装 Godot 并将其加入命令搜索路径后，可在项目根目录运行一组规则检查。

```sh
godot --headless --path game --editor --quit
godot --headless --path game --script res://tests/difficulty_rules_test.gd
```

## 开发方式

玩法构思、需求定义、数值定案和试玩反馈由项目作者主导；AI 辅助代码实现、重构、测试与部分美术制作，项目札记也有 AI 辅助。素材来源与生成提示记录在对应清单中。

## 课程展示

可用于展示我主导玩法设计、需求拆解、规则与数值定案及试玩反馈，并使用 Godot/GDScript 持续完善模块化卡牌游戏的过程。开发中结合 AI 辅助实现、重构、测试和部分美术制作。

## 素材与许可

本仓库用于源码展示。原创项目代码未附加开源许可证。Godot、Deckbuilder Framework 与 Noto Sans SC 的第三方声明及许可信息见 [第三方声明](game/THIRD_PARTY.md)。Wiki 精灵和用户音乐留在本机，不随源码公开；来源清单仍保留以便追溯。塔罗图由 AI 生成，参考 1909 年经典 Rider–Waite–Smith 大阿卡纳图式，生成提示词见 `art-source/tarot-2026-11-05/manifest.json`。

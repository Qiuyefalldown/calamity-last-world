# 第三方素材与组件

本项目以源码展示版公开。原创项目代码未附加开源许可证；以下第三方许可仅适用于各自组件，不扩展到项目其他代码或素材。

## Deckbuilder Framework

Copyright (c) 2024 insideout-andrew. MIT License.

Source: https://github.com/insideout-andrew/deckbuilder-framework

Pinned commit: `41199fc02c3c9abaae1505737bd9c9080254fe15`.

项目使用的 `card.gd`、`card_data.gd` 与 `deck.gd` 位于 `addons/deckbuilder-framework/`，上游 MIT 许可文件随组件保留。上游扑克牌美术未包含。

## Noto Sans SC

Source: https://github.com/google/fonts/tree/main/ofl/notosanssc

Licensed under the SIL Open Font License, Version 1.1. 完整版权与许可文本保留于 `assets/fonts/OFL.txt`，字体文件为未修改的可变字体 `assets/fonts/NotoSansSC.ttf`。

## Godot Engine

Godot Engine 依 MIT License 发布。引擎署名及第三方声明见 https://godotengine.org/license/ 和上游发行包。

## Wiki 精灵与来源清单

本机开发版本使用了从 Terraria 与 Calamity 官方 Wiki 获取的未修改精灵。各文件来源页面、原始尺寸记录在 `assets/sprites/sources.json`。源码展示版公开仓库不包含这些 Wiki 原图，也不表示它们可自动再发行。

Terraria 美术归 Re-Logic 所有，Calamity 美术归各自权利人所有。来源清单仅用于追溯，不改变素材权利状态。缺少原图时，公开演示使用项目程序绘制的占位图；展示图不包含 Wiki 原图。

## 音乐

本机版本使用用户从网易云音乐下载提供的八首 MP3，原始文件名、大小与 SHA-256 记录在 `assets/music/sources.json`。音乐文件不包含在公开源码中；播放器在缺少音频时使用无音频安全回退。作曲者为 DM DOKURO，《Return to Slime》亦署名 SixteenInMono。音乐归其权利人所有，来源记录不构成再发行许可。

## 塔罗预览图

22 张塔罗正面图与 2 张卡背由 AI 生成，目前仅用于图鉴及卡包预览，尚未开放相关玩法。生成日期、提示词与来源信息记录在仓库的 `art-source/tarot-2026-11-05/manifest.json`。创作提示参考 1909 年经典 Rider–Waite–Smith 大阿卡纳图式，并以原创像素风重新表现。

## 原创开发内容

当前界面框、低细节小屋、卡牌背景块、粒子效果，以及缺少 Wiki 精灵时使用的演示占位绘制均由项目代码程序生成。开发过程由项目作者主导玩法构思、需求、数值定案和试玩反馈，AI 辅助代码实现、重构、测试、美术与札记创作。

本项目为非官方同人作品，不代表 Terraria、Calamity 或相关权利人。

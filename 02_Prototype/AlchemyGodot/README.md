# 冒牌炼金术士 · 霜辙花火 V0.2.24

新游戏默认播放完整绘本，可跳过。第二次出门去取样架选冷滴或热滴，第一株白根决定粮仓阵地方向。旧商路找车辙，贵族庄园找夜灯花。独立存档 AlchemyTrial_V0224，不继承上一版进度。

[本版体验路线、规则与验证](../../00_Doc/大纲/v0.2/霜辙花火.md) · [上一版记录](../../00_Doc/大纲/v0.2/白根生境.md)

用 Godot 4.7.2 Standard 导入本目录的 [project.godot](project.godot)。按 F5 从[主菜单](scenes/menu.tscn)开始，按 F6 仅运行当前场景。首次命令行启动或拉取资源后，在本目录执行以下命令。

```sh
godot --headless --path . --import
godot --path .
```

游戏统一使用 HD-2D 体素画面。若序章结束后未进村，先保留日志，重启选「继续游戏」，排查见[加载与进村流程](Docs/加载与进村流程.md)。

## 文档入口

- **性能与战斗数据**　[战斗性能优化规则](Docs/战斗性能优化规则.md) · [符文词条维护](Docs/符文词条维护.md)
- **游玩**　[当前玩法与流程概述](../../00_Doc/大纲/当前玩法与流程.md) · [操作与按键](Docs/操作与按键.md) · [游戏设置](Docs/游戏设置.md)
- **制作**　[HD-2D 美术](Docs/HD2D美术制作.md) · [资源工作流](Docs/资源工作流.md) · [剧情编辑](addons/story_editor/README.md) · [序章绘本](picture_books/prologue/README.md)
- **验证**　[测试与验证](Docs/测试与验证.md) · [导出与打包](Docs/导出与打包.md) · [更新记录](../../04_工具与协作/CHANGELOG.md)

## 村庄炼金工房

只想试配方时选主菜单「炼金工房试玩」，独立档会保留上次库存。验证剧情材料、首炉教学或返村结算时，从正式村庄按 Q 或在药台按 F。工房内查看[技能图鉴](scripts/alchemy/quality_workshop_panel.gd)，雾门选关后进入[出战药架](scripts/alchemy/entry_rack.gd)，炉台见[工房场景](scenes/workbench_ui.tscn)。

### 旧版双槽工房试玩包（2026-12-01）

该包与当前工程的配方、出战方式不同，版本沿革见[更新记录](../../04_工具与协作/CHANGELOG.md)。

## 关卡总表与出战准备

从编辑器底栏「关卡总表」检查可选目的地、关联首领及场景路径。验证库存扣除和续局时，从村庄高台雾门进场。[图解与常见提示](Docs/关卡总表与出战准备.md)

## 战斗界面与炼金共鸣

底栏点技能改配符文，点共鸣瓶查配方与催化液。若瓶子为空，先确认是否实际带满五招。[共鸣效果与适配](../../00_Doc/战斗/炼金共鸣.md) · [战斗反馈](Docs/战斗手感-命中与预警.md)

## 技能测试场

从主菜单进入，或打开[测试场](scenes/skill_test_stage.tscn)按 F6。点「布置条件」再「单独试放」，用「返回编组」恢复。看连心可用魂针和多根木桩，看治疗先设半血。早期固定组合在「旧版演示」。

在「炼金共鸣」中选择配方，点「载入预设」，选自动、普通或强效，再点「充满共鸣」。四系混搭时还可指定副剂，比较同一套技能的三种变化。

## 关卡编辑器

「Alchemy 关卡」可按种子预览布局，左键涂格锁定、右键解锁。确认范围和通道后点「保存配置」。预览锁定只影响编辑器。

## 第一关怪物配置

在「怪物波次」中预览相同等级的活跃期和整备期。保存后重开一局检查。[怪物表](levels/first_level_enemies.tres) · [压力计算](levels/ordinary_pressure.gd)

## 渲染与测试范围

场景光影、遮挡和点击位置需要有画面的实机复核。逻辑回归及隔离存档见[测试与验证](Docs/测试与验证.md)。

## HD-2D 技能特效

[技能图集与预警接入](scripts/hd2d/combat/README.md) · [PixelFX 来源及许可](art/vfx/family/NOTICE.md) · [采集命令](Docs/测试与验证.md#hd-2d-重点回归)

## 格雷弗德 HD-2D 村庄

[两桥之间的路线、坐标与重建方法](../../05_Art/ArtSource/HD2D/Greyford/README.md) · [实机步行回归](tests/greyford_riverside_smoke.gd) · [固定机位审阅](tests/greyford_riverside_review.gd)

从西桥过河向西可到听瀑台。沿东路经过铁匠铺，进蓝旗间的练习院，走到白线按 F 或点提示练习魔法弹。左右切换草靶，再按 F 或走出射程即停。沿途摊位和北岸垂钓棚仅作景观。

正式入口是[格雷弗德村庄](scenes/levels/village_greyford.tscn)，实机走主菜单。校位用[独立白盒](scenes/village_v2_whitebox.tscn)对照[布局原图](../../00_Doc/关卡/附件/灰驿堡V2坐标/README.md)。[投影景物](Docs/projected_scenery.md)

## 在 Godot 编辑格雷弗德文字底板

在[村庄基场景](scenes/village.tscn)的 `Interface` 下选择对应控件的 `Background`，在 2D 视口调底板，需连文字移动时选父节点。NPC 名牌在 [VillageNameplate](ui/VillageNameplate.tscn) 的 3D 视口调。共用贴图先检查裁剪区域和九宫格边距。

## 五关无限地图（2026-11-24 工程版）

[五关地块与物件配置](Docs/关卡总表与出战准备.md#五关无限地图的配置入口) · [程序化战场](scripts/hd2d/regions/README.md) · [无垠边野通行图](Docs/无垠边野-像素通行图.md)

---
name: mpljss-voxel-region-kit
description: 为 MPLJSS 0.2 的无垠式战斗地块制作与验收区域体素资产。从已确认的区域二维设定、事件接取点和空间角色开始，产出可复烘焙的 Godot ArrayMesh、原画与同模型图标。
---

## 先锁区域，再定道具
查 `02_Prototype/AlchemyGodot/levels/catalog.tres`、`00_Doc/关卡/<中文名>.md` 和 `05_Art/概念图/场景/`。只匹配明确的 `level_id`，不要误用村庄、救援支线或自由无垠模板。地图的碰撞、道路、接口和事件进度由程序决定；美术给它们外观，不能反过来新增一堵墙、一个奖励或第二个交互点。详见 [区域与外包卡](references/regions.md)。

## 制作顺序
1. **先二维。** 画能一眼分辨的剪影、主要材质和价值对比，另标侧深、轴向、摆放地脚。把图作为输入保存，不用成模后的渲染倒充原画。装饰图、玩法读图和过去的世界观设定分开。
2. **再体素。** 在 Y 向上、米单位、脚底中心坐标系里分层构形，保留前后错台和负形。不把一张平面贴图当作有厚度的资产。不搬运参考游戏素材。先读项目已有的 `tools/hd2d/voxel.py` 和 `bake.gd`；项目材质的顶点 Alpha 是类别码，不是透明度。合并相邻同材质外表面，保留法线、局部 AO/边缘数据；用离线烘焙而不是每次加载重建。
3. **运行时合同。** `res://art/hd2d/models/campaign_v5/<level_id>/{landmark,boundary,verge,event}.res` 是单 surface 原生 ArrayMesh，通过 `VOX.create()` / 共享材质使用。前三项分别为区块地标、已有障碍面的装饰、低矮路缘；第四项是已有事件的同一接取点。高道具使用现有整组遮挡，地板/道路/接口不增碰撞。悬崖只装饰现存悬崖边，不用贴图补出隐形栏杆。镜头低画质不应改变地形/时间判定。
4. **按最终投影验收。** 每区同种子白天图 + 混战时截图，读角色/动线/预警/交互各不抢焦；机构、时序、碰撞、通关由独立 QA 在真实入口运行。资源级通过不能当成 60 FPS 或实机阶段通过。检查过的入口、引擎、未验证设备分别写清。

## 实例：五个事件接取点
项目根执行（Godot 4.8、Python 3、Pillow、NumPy，均使用独立目录）：

```sh
TOOL=01_Skill/installed/mpljss-voxel-region-kit/scripts/build_event_sites.py
python "$TOOL" concept
# 看 05_Art/ArtSource/world_event_sites/ 的五张 SVG，再进行立体化。
python "$TOOL" bake
python "$TOOL" check
godot --headless --path 02_Prototype/AlchemyGodot --script "$(pwd)/01_Skill/installed/mpljss-voxel-region-kit/scripts/check_event_meshes.gd"
```

源：`05_Art/ArtSource/world_event_sites/site-plates.json`；图层身份、正面形、前后深度、倒角分开。新版本先改这一份，再审二维板。端内同时有 `.res` 与 `res://art/world_event_sites/<level_id>.png`：96×96、透明背景、脚底锚点 (48,92)，绝不同时叠画两个。每个模型另有 MagicaVoxel 150 版 .vox，可供艺术家打开另存；项目强度、金属和发光标签由项目配方持有，而非丢给 VOX 通用色表保存。[实证、推荐工具与许可边界](references/research.md)。

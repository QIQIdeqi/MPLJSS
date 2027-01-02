# 四系技能图标

![已封存的四系技能图谱](../../../../Legacy/UI/art/hd2d/spells/spells.png)

四张原稿由内置 ImageGen 参考[工房器具](../Alchemy/instruments.png)生成，[生成记录](prompts.json)保留每张的输入和指令。配色遵循[美术手册](../../../../00_Doc/关卡/场景与美术.md)，左上角用浅象牙色高光，金属连接件使用黄铜。每个系列按四列三行排布，逐行自左向右对应图鉴配方 1 至 12。

| 原稿与主色 | 1–4 | 5–8 | 9–12 |
|---|---|---|---|
| [星火](star.png) · 铜橙 | 雷盐、火油、镁带、脆化刻印 | 扑灯火蛾、炭纹折纸、硫芯灯、流火摆锤 | 赤铜烙印、炉芯透镜、焙金筛、爆裂药瓶 |
| [潮汐](tide.png) · 海绿 | 迷雾瓶、冷凝管、折流板、风压瓶 | 回风粉、弯嘴洗瓶、滴流堰、引力石 | 蚀骨药剂、秘银液滴、虹吸管、水银环 |
| [晶核](crystal.png) · 冰蓝 | 晶簧片、霜粉、风纹靴、裂岩楔 | 砂晶滚骰、合牙石、石英哨片、黑曜飞刃 | 云母叠甲、冰洲棱镜、方解石砧、晶簇 |
| [以太](aether.png) · 雾紫 | 魂针、灵胶、回春瓶、缝影梭 | 甘露剂、沸腾馏液、脉纹绷带、传音叉 | 代形蜡、轻羽药、双腔药针、秤命天平 |

## 运行与复核

[技能目录](../../../../02_Prototype/AlchemyGodot/scripts/skills/quality_skill_catalog.gd)提供技能 ID 和系列。[图标入口](../../../../02_Prototype/AlchemyGodot/scripts/hd2d/spell_icons.gd)将原印记与战斗栏的[药瓶材质及光影](../../../../02_Prototype/AlchemyGodot/ui/combat/apothecary_vial.gd)合成。界面沿用未发现时的封印和独立普攻图。

上表记录初始美术方案。192 × 576 原图谱和导入记录已经封存。可从归档清单所列基线查找原有烘焙工具。

在仓库根目录使用 Godot 4.8 验证。

```sh
godot --headless --path 02_Prototype/AlchemyGodot --import
godot --headless --path 02_Prototype/AlchemyGodot --script res://tests/hd2d_spells_smoke.gd -- --migration-test
godot --headless --path 02_Prototype/AlchemyGodot --script res://tests/hd2d_alchemy_smoke.gd -- --migration-test
```

[专测](../../../../02_Prototype/AlchemyGodot/tests/hd2d_spells_smoke.gd)使用内存档逐组投料，检查 48 项发现前后的图文、图集透明边界、切片去重、缓存与经典版回退。在第三条命令末尾加 `--spell-proof=<已有目录下的图片路径.png>`，可生成四行对照图。每行从左到右为配方 1 至 12，自上而下为 96、48 和 28 像素。

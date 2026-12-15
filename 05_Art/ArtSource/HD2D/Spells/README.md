# 四系技能图标

![星火、潮汐、晶核、以太四组 48 枚图标](../../../../02_Prototype/AlchemyGodot/art/hd2d/spells/spells.png)

四张原稿由内置 ImageGen 参考[工房器具](../Alchemy/instruments.png)生成，[生成记录](prompts.json)保留每张的输入和指令。配色遵循[美术手册](../../../../00_Doc/关卡/场景与美术.md)，左上角用浅象牙色高光，金属连接件使用黄铜。每个系列按四列三行排布，逐行自左向右对应图鉴配方 1 至 12。

| 原稿与主色 | 1–4 | 5–8 | 9–12 |
|---|---|---|---|
| [星火](star.png) · 铜橙 | 雷盐、火油、镁带、脆化刻印 | 扑灯火蛾、炭纹折纸、硫芯灯、流火摆锤 | 赤铜烙印、炉芯透镜、焙金筛、爆裂药瓶 |
| [潮汐](tide.png) · 海绿 | 迷雾瓶、冷凝管、折流板、风压瓶 | 回风粉、弯嘴洗瓶、滴流堰、引力石 | 蚀骨药剂、秘银液滴、虹吸管、水银环 |
| [晶核](crystal.png) · 冰蓝 | 晶簧片、霜粉、风纹靴、裂岩楔 | 砂晶滚骰、合牙石、石英哨片、黑曜飞刃 | 云母叠甲、冰洲棱镜、方解石砧、晶簇 |
| [以太](aether.png) · 雾紫 | 魂针、灵胶、回春瓶、缝影梭 | 甘露剂、沸腾馏液、脉纹绷带、传音叉 | 代形蜡、轻羽药、双腔药针、秤命天平 |

## 运行与复核

[技能目录](../../../../02_Prototype/AlchemyGodot/scripts/skills/quality_skill_catalog.gd)的系列和配方编号决定图集位置。[基础技能表](../../../../02_Prototype/AlchemyGodot/data/skills/skill_data.gd)的 40 项和目录的 8 项扩展均由这套索引覆盖。旧 ID `sk_wraith_whale` 使用现行技能“沸腾馏液”的汽泡和液浪。名称、说明和配方仍由原数据提供。

[烘焙工具](../../../../02_Prototype/AlchemyGodot/tools/hd2d/spells/bake_spells.gd)复用工房的透明边界、像素网格和每通道 5 位色阶。星火第一列给火蛾留足翅展。炭纹折纸和黑曜飞刃分别抬高暖色与冷色中间调，使折面缩至 28 像素后也能从深色背景分离。成品为一张 192 × 576 透明图集，每格 48 × 48，保留至少一像素透明边距。

[图标入口](../../../../02_Prototype/AlchemyGodot/scripts/hd2d/spell_icons.gd)按 ID 缓存切片。经典版、组合技、未注册 ID 及图集缺失时返回调用方提供的原图。涉及未解锁内容的界面须先检查发现状态，再调用 `texture(id, fallback)`。工房预报与图鉴使用 `profile.has_crafted_skill(id)`，包括赠送且尚未亲自炼成的魂针。工房预报未知时沿用密封瓶，成功和失败动画沿用系列产物瓶与破碎瓶。

在仓库根目录用 Godot 4.7.2 执行以下命令。首行从原稿重建图集，日常检查可从导入开始。

```powershell
godot --headless --path 02_Prototype/AlchemyGodot --script res://tools/hd2d/spells/bake_spells.gd -- --migration-test
godot --headless --path 02_Prototype/AlchemyGodot --import
godot --headless --path 02_Prototype/AlchemyGodot --script res://tests/hd2d_spells_smoke.gd -- --migration-test
godot --headless --path 02_Prototype/AlchemyGodot --script res://tests/hd2d_alchemy_smoke.gd -- --migration-test
```

[专测](../../../../02_Prototype/AlchemyGodot/tests/hd2d_spells_smoke.gd)使用内存档逐组投料，检查 48 项发现前后的图文、图集透明边界、切片去重、缓存与经典版回退。在第三条命令末尾加 `--spell-proof=<已有目录下的图片路径.png>`，可生成四行对照图。每行从左到右为配方 1 至 12，自上而下为 96、48 和 28 像素。

# 炼金工房与材料

本目录的三张原稿由内置 ImageGen 参考[黄铜炼金炉](../../../../02_Prototype/AlchemyGodot/art/hd2d/ui/cauldron.png)生成。[提示词清单](prompts.json)记录输入图片和生成指令。[美术手册](../../../../00_Doc/关卡/场景与美术.md)规定了四系颜色、文字和焦点。成品由 Godot 离线烘焙到 [art/hd2d/alchemy](../../../../02_Prototype/AlchemyGodot/art/hd2d/alchemy)。

| 原稿 | 运行图 | 用途 |
|---|---|---|
| [材料](ingredients.png) | `ingredients.png`，4 × 4 格，每格 32 × 32 | 背包、拖拽和战斗掉落共用轮廓。掉落光晕继续按品质着色 |
| [器具](instruments.png) | `instruments.png`，4 × 3 格，每格 48 × 48 | 星火、潮汐、晶核、以太产物瓶，铜盘、背包、图鉴、炉鼎、碎瓶、密封瓶、火焰和月桂 |
| 材料与器具 | `trays.png`，4 × 4 格，每格 56 × 44 | 先放铜盘，再放材料，最后补铜盘前缘 |
| [工房台面](bench.png) | `bench.png`，320 × 146 | 左侧灯与草药，右侧蒸馏器，中心留给独立炉体 |
| [黄铜炼金炉](../../../../02_Prototype/AlchemyGodot/art/hd2d/ui/cauldron.png) | `furnace.png`，112 × 112 | 炉体、炉火、药液和炼成反馈各自绘制 |

材料和器具的行列顺序见[美术映射](../../../../02_Prototype/AlchemyGodot/scripts/hd2d/alchemy_art.gd)。小图用透明边界裁切，统一到整数像素网格，每个颜色通道保留 5 位，透明度为全透或不透。原稿按现有留白逐行裁正，换原稿时复核裁线，特别注意铜盘两侧提手。

[工房](../../../../02_Prototype/AlchemyGodot/scripts/alchemy/workbench_ui.gd)继续使用原配方、材料检查、交易与图鉴。未知产物只显示密封瓶，成功后按系列显出彩色瓶，失败显示灰色碎瓶。已发现的配方优先读技能图标。低闪模式冻结炉火、气泡和亮点，直接显示结果。经典模式保留原来的控件、手绘炉与材料图，掉落纹理按方案分开缓存。

炉火、炼成火环、亮点沿用项目已有 [PixelFX 星火图集](../../../../02_Prototype/AlchemyGodot/art/vfx/family/NOTICE.md)。`star_wick` 和 `star_spark` 来自[十一项技能](../../../../02_Prototype/AlchemyGodot/art/vfx/eleven/NOTICE.md)及其 [MIT 许可](../../../../02_Prototype/AlchemyGodot/art/vfx/eleven/LICENSE)。`furnace` 火环来自[独立组合](../../../../02_Prototype/AlchemyGodot/art/vfx/fixed_combos/NOTICE.md)及其 [MIT 许可](../../../../02_Prototype/AlchemyGodot/art/vfx/fixed_combos/LICENSE)。上游提交和作者保留在对应目录。

## 复现与检查

在仓库根目录使用 Godot 4.7.2。第一条命令从现有原稿重建五张运行图，验证时可从导入开始。

```powershell
godot --headless --path 02_Prototype/AlchemyGodot --script res://tools/hd2d/alchemy/bake_workbench.gd -- --migration-test
godot --headless --path 02_Prototype/AlchemyGodot --import
godot --headless --path 02_Prototype/AlchemyGodot --script res://tests/hd2d_alchemy_smoke.gd -- --migration-test
godot --headless --path 02_Prototype/AlchemyGodot --script res://tests/workshop_ui_smoke.gd -- --migration-test
godot --headless --path 02_Prototype/AlchemyGodot --script res://tests/reward_rarity_level_smoke.gd -- --migration-test
```

烘焙脚本也支持在独立临时工程中运行，在 `--` 后传 `--alchemy-root=<AlchemyGodot绝对路径>`，输出会写到指定工程。工房专测默认切换两种方案。图形模式下去掉 `--headless`，在 `--` 后另传 `--forge-proof=<截图目录>`，可检查空炉、投料、首次成功、已知配方、失败和经典版。正式流程仍从主菜单进村，在药屋中复核拖拽、键盘、低闪与图鉴回填。

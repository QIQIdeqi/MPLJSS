# 符文与技能面板

![32 个符文图标](../../../../02_Prototype/AlchemyGodot/art/hd2d/runes/runes.png)
![独立普攻魔法弹](../../../../02_Prototype/AlchemyGodot/art/hd2d/runes/bolt.png)

内置 ImageGen 以[工房器具](../Alchemy/instruments.png)为起点制作了[上页](general.png)和[下页](special.png)，[魔法弹](bolt.png)参考[以太系技能](../Spells/aether.png)与游戏中紫色弹丸的拖尾。原稿、参考图和[生成指令](prompts.json)一并保留。[烘焙工具](../../../../02_Prototype/AlchemyGodot/tools/hd2d/runes/bake_runes.gd)复用工房图标的透明边界、像素网格和每通道 5 位色阶。每格 48 × 48。上页的穿透箭略宽，最后一排单独校准了分隔线。

| 行 | 第一列 | 第二列 | 第三列 | 第四列 |
|---|---|---|---|---|
| 1 | 分裂 | 速炼 | 护膜 | 摄取 |
| 2 | 浓炼 | 缓流 | 步炼 | 连心 |
| 3 | 萃能 | 溢流 | 爆裂 | 弹射 |
| 4 | 穿透 | 折返 | 随行 | 诱影 |
| 5 | 聚束 | 钉地 | 封存 | 伏击 |
| 6 | 留剂 | 点金 | 强击 | 扩域 |
| 7 | 增效 | 延控 | 施放距离 | 场地持续时间 |
| 8 | 推拉距离 | 投射物速度 | 回响 | 蓄放 |

青绿珐琅用于通用符文，橙红用于前十二项专用符文，冰蓝用于八项基础数值符文。末尾的两枚紫色符文只在旧版演示中使用。符文等级仍读界面已有的罗马数字。[正式符文目录](../../../../02_Prototype/AlchemyGodot/scripts/skills/quality_rune_catalog.gd)和[旧版改造清单](../../../../02_Prototype/AlchemyGodot/data/alchemy_abilities/alchemy_ability_data.gd)控制实际效果、等级和适配关系。

## 接入

- [符文图标接口](../../../../02_Prototype/AlchemyGodot/scripts/hd2d/rune_icons.gd)按符文类型 ID 调用 `texture(id, fallback)`。按宿主 ID 调用 `host_texture(id, fallback)`，可显示 48 项技能和独立普攻魔法弹。魔法弹没有加入图鉴。经典模式和未知 ID 沿用调用方原图。
- [图鉴与编成](../../../../02_Prototype/AlchemyGodot/scripts/alchemy/quality_workshop_panel.gd)共用一页，列表、详情、槽位和预览遵循已有发现状态。赠送的魂针在图鉴中保持密封，出战页可以查看。未满编的共鸣示意也会隐藏未解锁技能的属性色。
- [奖励与符文袋](../../../../02_Prototype/AlchemyGodot/scripts/upgrade/quality_rune_panel.gd)展示符文图案、可用宿主与装配状态。选定后将卡片收为小图，腾出宿主列表和确认区。[催化预览](../../../../02_Prototype/AlchemyGodot/scripts/resonance_catalyst_panel.gd)在第五槽变化两端显示原技能和临时技能。
- [五槽练习](../../../../02_Prototype/AlchemyGodot/scripts/quality_skill_test_panel.gd)及[旧版演示](../../../../02_Prototype/AlchemyGodot/scripts/skill_test_panel.gd)保留品质图标、边线和组合技独立样式。技能缩略图单独放在选择器旁。[面板样式](../../../../02_Prototype/AlchemyGodot/scripts/hd2d/skill_folio.gd)沿用工房与选关的标题字体、铜线和金色菱形。

## 复核

从仓库根目录用 Godot 4.7.2 运行。第一条从原稿重建运行图，普通验证可从导入开始。

```powershell
godot --headless --path 02_Prototype/AlchemyGodot --script res://tools/hd2d/runes/bake_runes.gd -- --migration-test
godot --headless --path 02_Prototype/AlchemyGodot --import
godot --headless --path 02_Prototype/AlchemyGodot --script res://tests/hd2d_skill_panels_smoke.gd -- --migration-test --panel-range
godot --headless --path 02_Prototype/AlchemyGodot --script res://tests/quality_workshop_smoke.gd -- --migration-test
```

[面板专测](../../../../02_Prototype/AlchemyGodot/tests/hd2d_skill_panels_smoke.gd)以内存档检查图鉴、编成、奖励、符文袋和催化预览。加 `--panel-range` 后进入练习场，以 1 级方解石砧和分裂符文、1 级爆裂药瓶以及两个组成技能均为 1 级的熔火炉检查新旧演示。去掉第三条的 `--headless`，另加 `--panel-proof=<截图目录>` 可保存两套界面的画面。

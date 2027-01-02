# 雾门路线封面候选

基于主干 `9644603d26b54d56e42d147ef00dec90300d5f54`。候选仅含九组源图/运行图与 JSON 映射清单，不修改 UI 代码，也不覆盖已批准的格雷弗德开局图与巡逻救援图。

运行图均为 925×363；原图位于 Godot 项目根目录外。

| 任务 / 关卡 | 语义映射 | 原图 | 运行图 |
|---|---|---|---|
| `greyford_01_manor_pursuit` · 格雷弗德外围追查庄园主 | active task id town_c01_gate and trial.foraged=true; retry/rematch retains same art | 2001x786, 2,779,300 B, `3e43cc0a8fd54efcf8f7e589a8af244d53596361bc4e7d4f8489caeef1f5f21f` | 925x363, 705,129 B, `e1130f4328268715a949d7c3f56ccfb0f98b2e791eadda2e01e1facc8d3e2bf5` |
| `greyford_01_mist_spring` · 格雷弗德外围查验雾泉 | _spring_available=true (task id spring, or optional spring state) | 2001x786, 2,585,234 B, `ad052d4da85bb17807f61bece99b6b5504c85c2c27dbb4e4bcd7573c072d5f2a` | 925x363, 650,716 B, `a5512bb84dd75a89fcf955f7fa8d8f601d57e3ff46459c9aafbacebc3ecbd0f8` |
| `greyford_01_white_root_test` · 格雷弗德外围白根滴试 | task id town_c01_gate after starter/seal when UI badge is 再访·白根滴试 | 2001x786, 2,623,486 B, `b89c37eaaef6ae030969d8f99f1515664a91462a515b69285690b9620b5face6` | 925x363, 670,518 B, `411897c44b6ad29752e3522e01abad7077f12d0b7cd4b0a9c33cbb78702554ec` |
| `trade_road_02_stone_sample` · 旧商路清通与石样 | active task id road_lead or road_retry | 2001x786, 2,672,750 B, `14f7fa5a932439505e1d04aa07c61aa32327dd101b44b6ba956fe98694dab877` | 925x363, 683,902 B, `3ba7b4375b1c77b11536c18d8ce1c6cbf23e5024cfa6b132b9a4741535bb16f2` |
| `trade_road_02_boss_tracking` · 旧商路追踪首领 | active task id hunt_trade_road_02 | 2001x786, 2,469,110 B, `0012579a49148e050d5d187508b4072904bab035915da44c9436b8e80b8dca26` | 925x363, 619,709 B, `f474155682b2de1727b3fcf1549141edef9a8d2740a150cb82883cb28ec16b2d` |
| `manor_03` · 贵族庄园追踪 | direct catalog level preview | 2001x786, 3,244,779 B, `890c4d00b785ff70fd3de8af50454e537f7e0e9fd144779903823dd7e28ac1af` | 925x363, 783,394 B, `20050a27c9f7b794b42d7b152fcb6fc84a99f608e7ee665e72179946c30f3c32` |
| `pilgrimage_04` · 朝圣路追踪 | direct catalog level preview | 2001x786, 2,676,539 B, `46e4e5a26bc858c87b308f500111b6c311a5e44a2f39aa653332ba034d5d3a03` | 925x363, 679,078 B, `b1df77dd290598ac802336c1f1c503ca1e16047cd1de8d824001f5acab5933f3` |
| `capital_05` · 王都下城追踪 | direct catalog level preview | 2001x786, 3,060,805 B, `85ff1d155e7fe25f02168ecfdfb3796938fc929db2dac6905502925e4cd52eb6` | 925x363, 748,197 B, `697051d824e1344bcd4be665c9270d97cf524f965cd089a0967fe3ee28d1c89e` |
| `greyford_wilds` · 无垠边野探索 | direct catalog level preview | 2002x786, 3,112,733 B, `cbe5c203954176bc68acd43aeaeac7304e11e14c4ce764b58370574060f4105d` | 925x363, 752,653 B, `14d31785e17228c37e6bc3295c6174960e1eca8add50afd7c23d8fbedca6a09b` |

## 复用与后续 UI 映射

- 格雷弗德首次采药复用 `greyford_01.png`；巡逻寻找队长、救援、再访哨兵复用 `patrol_c02.png`。
- 追庄园主的重试和庄园主重战复用追庄园主图；`road_retry` 是重新取石样并完成事件，使用石样图，首领追踪图只用于 `hunt_trade_road_02`。
- `greyford_01_white_root_test` 是外围任务子目标，不是新关卡。
- 格雷弗德任务封面需按 `_town_task_definition()` / `_spring_available` 与存档状态动态选择；旧商路按 `road_lead` / `road_retry`（石样图）与 `hunt_trade_road_02`（追踪图）选择。
- 现有 `entry_select_ui.gd` 按 `selected_level` 取封面；主线合并时需把以上状态映射接入 UI，并让 catalog preview 指向 `manor_03`、`pilgrimage_04`、`capital_05` 与 `greyford_wilds` 对应运行图。

# 炼金工房 · 棕色像素炉台

工房在 1440 × 810 的逻辑画布上绘制，由 `scenes/workbench_ui.tscn` 等比缩放。素材、炉子、药面、火焰、角色和特效独立播放。标题、配方、库存、操作提示和收据均由引擎根据当前存档绘制。

## 项目图集

- `room.png` 仅含程序绘制的棕色渐变和不规则棕金阵。场景中的 `Shade` 全屏覆盖，透明度由节点控制，透出当前村庄。选材图层与炉子分别绘制，转场不重复叠加背景。铜框、按钮、品质格、炉身、炉座和搅拌工具由 2026-12-15 工房原型的分层绘制程序单独导出。
- `materials.png` 为项目工房的 16 种素材图标，4 × 4 格，每格 144 × 144。固定索引见 `workshop_canvas.gd` 的 `MATERIAL_ORDER`。背包位置按品质重新排列。
- `flasks.png` 复用 `art/ui/combat/apothecary/focus_vial.png` 和 `glyphs.svg`，每格 160 × 160，四行依次为星火、潮汐、晶核、以太，每行 12 个配方序号。
- `chant.png` 取自 `art/lilita_motion/sprite_gen_sheet.png` 正面第 0 和第 2 列，使用原型已验收的闭眼、嘴型六格序列。每格 160 × 112，身体和握杖位置保持原样。时序、光点和入水节奏见 `workbench_cauldron.gd` 的 `CELLS` 和 `SYLLABLES`。
- `liquid.png` 每行 30 帧，每格 106 × 42，依次为正常药液、回旋、双生、护料和暗色空炉。`hearth.png` 共 30 帧，10 列，每格 72 × 54，由程序炉火和 PixelFX 火苗裁入炉门区域。

## PixelFX

复用工房原型使用的 [patch-gg/pixelfx](https://github.com/patch-gg/pixelfx/tree/5294518ce7c72e48b6100a744596e0acf57f2826) 透明图集。导出命令为 `node tools/render.mjs <id> --sheet`。源图集为每秒 30 帧，按照各段演出时长重映射帧进度，使用最近邻采样。保留同目录 [LICENSE](LICENSE) 和 [NOTICE.md](NOTICE.md)，未使用 gallery 字体。

| 上游 ID | 源帧尺寸 | 锚点 | 列数 / 总帧 | 用法 |
| --- | --- | --- | --- | --- |
| fire/torch | 72 × 120 | 36,94 | 10 / 60 | 炉门内的循环火苗，已烘入 hearth |
| water/splash | 176 × 100 | 88,78 | 7 / 76 | 素材落水、异象完成 |
| water/whirlpool | 128 × 84 | 64,42 | 8 / 90 | 药涡和吟唱的水面 |
| explosions/smoke-bomb | 260 × 176 | 130,156 | 11 / 151 | 失败散烟 |
| holy/sunburst | 128 × 128 | 64,64 | 11 / 120 | 成功背光 |
| pickups/key-glint | 72 × 60 | 36,54 | 8 / 60 | 瓶身高光 |
| pickups/collect-burst | 112 × 108 | 56,94 | 7 / 42 | 成功聚光，复用同一来源的 `art/ui/combat/rune_draft/collect-burst.png` |

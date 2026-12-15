# 炼金符文三选一

`stones.png`、`lit.png`、`mini.png` 为项目原创石刻、金光与孔位图，按 quality_rune_catalog.gd 的 GENERAL + SPECIAL 排序，6 列 5 行，每格分别为 160×168、160×168、90×90。使用装有 @napi-rs/canvas 的 Node 环境运行仓库根目录的 `node 05_Art/ArtSource/UI/rune_draft.cjs` 可重新生成。历史符号资料见 1.5 系统。

以下透明图集来自 [PixelFX](https://github.com/patch-gg/pixelfx/tree/5294518ce7c72e48b6100a744596e0acf57f2826)，保留随附的 LICENSE 与 NOTICE.md。使用对应源文件的 `node tools/render.mjs <id> --sheet` 导出，不包含 gallery 字体。帧率均为 30 FPS，按上游 pivot 和格数在 rune_draft_art.gd 播放。

| 素材 | 使用位置 |
| --- | --- |
| ui/level-up | 三选一展开 |
| impacts/parry | 镶嵌入孔 |
| pickups/collect-burst | 同名升级、精炼和重铸 |
| holy/blessing | 药瓶强化 |

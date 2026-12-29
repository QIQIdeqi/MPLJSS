# 变剂技能像素特效

`motions.png` 和 `bursts.png` 由 [distillery_bake.mjs](distillery_bake.mjs) 使用 [PixelFX 5294518](https://github.com/patch-gg/pixelfx/tree/5294518ce7c72e48b6100a744596e0acf57f2826) 离线生成。`rows` 逐行列出 32 个原生动作的路径、裁切中心、时间段与参数。逐帧运行模拟，合成像素和发光层，保留四系调色、浪尖曲率和地面透视补偿。熔火印与滚石调用 `src/fx/nature/_lib.js` 的 `drawRock` 绘制，印钮、边沿、熔纹和掉渣由项目定制。角色像素不参与导出。

PixelFX © 2026 Patch。部分绘制代码源自 [Sprite Fusion Pixel Art VFX](https://www.spritefusion.com/pixel-art-vfx)，© 2026 Hugo Duprez。两者使用 [MIT 许可](LICENSE)。未使用 PixelFX 字体或示例游戏素材。

在本目录执行下列命令重新导出，将最后一个参数换成上述版本的 PixelFX 源码目录。

```sh
node --input-type=module -e "import {bake} from './distillery_bake.mjs'; await bake(process.argv[1],'motions.png','preview.png')" /path/to/pixelfx
node --input-type=module -e "import {bake} from './ember_bake.mjs'; await bake(process.argv[1],'ember.png')" /path/to/pixelfx
```

`motions.png` 每格 64 × 64，48 行，每行 12 帧。第 0 至 23 行每四行依次对应星火、潮汐、晶核、以太，分别用于弹体、命中、爆发、环、地面与射线。第 24 至 27 行为地裂冲击、焰芯、裂痕和可染色的白色命中星芒。第 28 至 47 行提供各技能的特定形态。`bursts.png` 每格 128 × 128，7 行，依次对应主图集的 8、9、10、11、24、34、35 行。大型效果使用高分辨率帧，保持原作用范围。药瓶飞行沿用游戏原有独立贴图。

`ember.png` 由 PixelFX 的画笔、光照、`floorRing`、`glyph`、`sparkle` 烘焙，每格 64 × 64，每行 12 帧。八行分别为跳火石、焰钻、星火发射法阵、晶核发射镜阵、掌爆药液、镇印、星火束口与晶核束口。施放时按弹道投影调整发射口的朝向。

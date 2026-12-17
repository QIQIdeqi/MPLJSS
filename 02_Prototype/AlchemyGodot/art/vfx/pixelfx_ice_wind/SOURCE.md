# 冰霜、风压与回浪镜的 PixelFX 素材

原有图集均由 Patch 的 [PixelFX 源码快照 5294518ce7c72e48b6100a744596e0acf57f2826](https://github.com/patch-gg/pixelfx/tree/5294518ce7c72e48b6100a744596e0acf57f2826) 绘制。每张按从左到右、从上到下排列 24 帧，共 8 列、3 行。表内像素原点均从单帧左上角计，帧号从 0 起。

|图集|上游效果|单帧、锚点|采样与适配|
|---|---|---|---|
|ice_seal.png|PixelFX `ice/ice-shatter`，沿用本目录 MIT 许可及 NOTICE|52×52，地面 (26,43)|保留冰块成型和初裂，移除炸散片段。前 8 帧从脚下凝结，中部半透明保留敌人轮廓，解冻时沿边裂开。|
|ice_wall.png|[ice/ice-spikes](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx/ice/ice-spikes.js)|104×96，地面 (52,78)|缩短晶簇排列距离。第 0–7 帧拔起，第 8–15 帧成型反光，第 16–23 帧闪裂、碎落。|
|frost_nova.png|[ice/frost-nova](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx/ice/frost-nova.js)|224×112，地面 (112,84)|保留凝霜、由内向外的三层晶粒、贴地霜壳与最后的碎晶。冰晶与墙体使用同一套八阶色。|
|wind_burst.png|[ice/frost-breath](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx/ice/frost-breath.js)|184×104，喷口 (12,50)，正向朝右|完整采样 1.2 秒周期，喷雾使用薄荷青和浅亮黄绿，保留喷口光、紊流和风丝。|
|tide_mirror.png|[water/water-orb](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx/water/water-orb.js)|80×80，镜心 (40,40)|完整采样 3 秒周期。截取水镜与环绕水点，边缘衰减剔除脚下的水纹与投光。|
|tide_wave.png|[water/wave-crash](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx/water/wave-crash.js)|140×96，浪峰下方 (68,72)，朝右|随波峰取景并去除海面底图，保留翻卷、拍击泡沫和水滴。第 0–9 帧涌起，第 10–15 帧拍落，第 16–23 帧散开。|

导出器只绘制特效自身的透明层。它以每秒 60 次固定更新推进上游模拟，按技能阶段取帧，保留像素网格。除单独取帧的 ice_seal.png 外，其他五张图集重新导出时，使用 Node 运行仓库里的 [bake.mjs](../../../../../05_Art/ArtSource/VFX/PixelFXIceWind/bake.mjs)，第一个参数为上述提交的 PixelFX 源码目录，第二个可选参数为输出目录。

本目录附有固定提交中的 [MIT LICENSE](LICENSE) 和 [上游 NOTICE](NOTICE.md)。Hugo Duprez 的 Sprite Fusion 特效贡献以该 NOTICE 为准。图集未引入 gallery 字体、场景底图或示例角色。

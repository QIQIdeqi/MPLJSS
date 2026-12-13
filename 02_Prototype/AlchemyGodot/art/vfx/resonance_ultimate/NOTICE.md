# 炼金共鸣大招的 PixelFX 动画

七张透明图集均由 PixelFX 原模块导出，每张 6 列 × 4 行，共 24 帧。色表、随机种子、图层和选取的时间段记录在 [resonance_ultimate.json](../../../tools/eleven_remix/resonance_ultimate.json)。场景按战斗坐标播放，地面投光、受击位置和镜头反馈由 Godot 驱动。

| 图集 | 上游模块 | 项目适配 |
| --- | --- | --- |
| ultimate_ignition | [big-explosion](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx/explosions/big-explosion.js) | 取爆心形成到烟尘升起的前段。火芯用橙金高光，火舌与碎屑用橙红暗部。 |
| ultimate_firefront | fire/fire-ring | 火舌沿爆心向外铺开，地面与爆心共用同一落点。 |
| ultimate_breaker | [wave-crash](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx/water/wave-crash.js) | 保留浪唇翻起、破碎、飞溅及底部泡沫，导出前景层，移除背景海平线。 |
| ultimate_pool | water/whirlpool | 与浪头同色的汇水和退潮漩涡。 |
| ultimate_soul | shadow/life-steal | 移除上游示例角色蒙版，把流光的起止点分别对准受击目标和移动中的玩家。 |
| ultimate_spires | [ice-spikes](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx/ice/ice-spikes.js) | 青灰晶面沿场地内两道斜向裂隙生长，近侧单独起晶，收尾叠加晶屑。 |
| ultimate_void | [black-hole](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx/shadow/black-hole.js) | 取紫黑旋涡开合，配合实际受击位置与施术者之间的回流。 |

在 Godot 工程目录运行 `node tools/bake_eleven_pixelfx.mjs <PixelFX检出路径> resonance_ultimate` 可复算这七张图集。上游版本为 `5294518ce7c72e48b6100a744596e0acf57f2826`。主图集以外的水珠、火舌、裂纹和棱晶复用工程已引入的 PixelFX 序列。

Copyright © 2026 Patch、Hugo Duprez。本目录保留上游 MIT 许可；水浪等模块使用的 Sprite Fusion 来源说明见上游 NOTICE。[本地许可证](LICENSE) · [上游 NOTICE](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/NOTICE.md) · [PixelFX 创作 skill](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/skills/pixelfx/SKILL.md)

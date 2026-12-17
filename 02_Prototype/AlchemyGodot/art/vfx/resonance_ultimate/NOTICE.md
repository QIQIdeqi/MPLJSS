# 炼金共鸣大招的 PixelFX 动画

## 五同全屏动画

[渲染入口](../../../scripts/skills/resonance_ultimate_fx.gd)按技能时钟播放蓄势、命中与余波。角色、受击点和细节沿用原有 PixelFX 图集。[场景动画层](../../../scripts/skills/resonance_field_animation.gd)将爆心投影到战斗视口，和[全屏着色器](../../../shaders/resonance/)共用同一时间进度。晶面破裂参考并改写 PixelFX [transitions/shatter-wipe](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx/transitions/shatter-wipe.js) 的放射状裂隙与分片运动，复用本目录 MIT 许可。

四系对应火浪、卷浪、晶裂、旋涡。爆心使用 big-explosion，晶核沿用角色凝晶和晶屑，潮汐用原有风浪泡沫，万灵归流沿用 black-hole 和 life-steal。原来的横排冰锥、独立浪贴片、地面火圈和水池不再叠加播放。

强效轮沿用同一套动画和命中时刻。星火只加热浪尖，潮汐抬高卷浪，晶核在棱边出现暖色反光，以太收束时亮起珠光。低闪模式降低场景灯光和画面发光量。

## 混色共鸣

[战斗反应播放](../../../scripts/skills/resonance_mixed_fx.gd)复用下表及[基础效果](../simple_family/NOTICE.md)、[技能效果](../eleven/NOTICE.md)的 PixelFX 透明图集，不附加上游演示人物。每个图集的原始模块和导出配方见相应的来源表。

| 反应 | 使用的 PixelFX 动画 | 表现 |
| --- | --- | --- |
| 强化、领域 | spirit-flame、water-orb、ice-crystal、ball-lightning、arcane-orb | 药滴绕角色运行。晶镜转角和反射起点跟随战斗时钟。 |
| 两拍接力 | fire-ring、big-explosion、whirlpool、splash、ice-spikes、mana-burst | 第一拍在真实目标处聚药，第二拍按结算位置引燃、回卷、折回或回身。 |
| 合击 | arcane-beam、water-jet、wave-crash | 在单招轨迹两侧对向压合，按方印、扫痕、弧线等实际轮廓弯曲采样。 |
| 四系融合 | frost-breath、whirlpool、arcane-beam、ice-spikes 等 | 星火借潮汐向外释放蒸汽，反过来先汇水再爆开。延迟反应由玩法通知最终受击点。 |

## 初版图集与来源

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

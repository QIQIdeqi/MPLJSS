# 十一项基础技能与六组组合技的 PixelFX 动画来源

本目录的 37 组透明序列从 Patch PixelFX 的 26 个现成特效模块离线渲染。维护依据为提交 `5294518ce7c72e48b6100a744596e0acf57f2826`。[上游源码与目录](https://github.com/patch-gg/pixelfx/tree/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx) · [PixelFX skill](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/skills/pixelfx/SKILL.md)

| 技能 | 上游模块（相对 src/fx） | 游戏里的用法 |
| --- | --- | --- |
| 镁带 | `ui/quest-complete`、`arcane/arcane-beam`、`fire/fireball` | 把横幅和银白光纹铺在弯曲带面上，火球头沿同一条曲线推进。 |
| 扑灯火蛾 | `critters/butterfly`、`fire/spirit-flame`、`impacts/hit-spark` | 翅膀和粉尘保留原动画，重心随三只火蛾移动；目标挂火芯，接触时闪出火星。 |
| 赤铜烙印 | `ice/ice-shatter`、`shadow/hex-sigil`、`impacts/ground-slam` | 将方块纹面贴在铜模顶面和侧壁。铜模从高处撞地时叠加地面碎砂与印纹。 |
| 流火摆锤 | `melee/whip-crack`、`ui/quest-complete`、`nature/boulder`、`fire/fireball` | 鞭索与铜色带芯连接角色和锤头，滚石形成锤身，火球提供外侧尾焰。 |
| 冰洲棱镜 | `ice/ice-crystal`、`arcane/arcane-beam` | 冰晶折出三束独立裁切的光带，光带内部保留上游流动纹理。 |
| 合牙石 | `nature/boulder`、`ice/ice-spikes`、`ice/ice-crystal`、`ice/ice-shatter` | 矿石组成厚实的齿根，两排冰刺附在向内倾斜的面上，棱晶从前后两排齿根长出。闭合帧接冰屑。 |
| 云母叠甲 | `pickups/crystal-shard`、`ice/ice-shatter` | 每个防护层挂一片晶体；实际抵扣一次时剥落一片。 |
| 砂晶滚骰 | `ice/ice-shatter`、`explosions/dirt-explosion` | 方块和碎裂沿用同一材质，接入扬尘的后半段，末格留出 0.70 秒落砂。 |
| 缝影梭 | `projectiles/laser-bolt`、`arcane/arcane-beam`、`impacts/hit-spark` | 窄光弹从玩家脚下射出，短光束跟随梭头，第一、第二次碰撞分开闪光。 |
| 沸腾馏液 | `water/geyser` | 取喷泉的沸泡和喷发两段，改为药液色。液面先沿地面移动，五处喷口沿伤害方向依次沸起。 |
| 秤命天平 | `pickups/potion`、`shadow/soul-drain`、`arcane/arcane-beam`、`water/water-orb`、`impacts/hit-spark`、`pickups/heart-pickup` | 药瓶底、支点及细光束构成头顶天平。药珠向敌人飞行，命中闪光与实际恢复提示分别播放。 |

## 六组组合技

| 组合技 | 主要上游动画 | 游戏里的用法 |
| --- | --- | --- |
| 逐火引线 | `ui/quest-complete`、`arcane/arcane-beam`、`fire/fireball`、`impacts/hit-spark` | 横幅切片铺出弯折引线，燃点与火头沿同一条实际判伤路径移动。 |
| 离心铸星 | `nature/boulder`、`ice/ice-shatter`、`fire/fireball`、`impacts/blunt-hit` | 铜色矿质碎片在炉心旋聚成星，第一次撞击时从接触点裂为三枚。 |
| 折光晶牢 | `ice/ice-crystal`、`pickups/crystal-shard`、`arcane/arcane-beam`、`ice/ice-shatter` | 三个固定顶点之间长出半透明晶壁，折光沿晶面汇合，塌缩时迸出碎晶。 |
| 噬晶滚核 | `arcane/arcane-orb`、`pickups/gem-spin`、`explosions/dirt-explosion` | 青金色玻璃壳包住持续翻面的琥珀晶心。命中成长时，碎矿向内聚拢，双轨的跨度随真实判伤宽度变大。贴地砂尘始终落在行进方向后方，折返时晶心和外壳沿来时的角度回滚。 |
| 缝影拉链 | `ui/quest-complete`、`arcane/arcane-beam`、`projectiles/laser-bolt`、`impacts/hit-spark` | 横幅切成链齿，光丝作为影缝，两端梭头同时向中央合扣。 |
| 逆沸天平 | `pickups/potion`、`shadow/soul-drain`、`arcane/arcane-beam`、`ui/quest-complete`、`water/geyser`、`ice/ice-shatter`、`explosions/smoke-bomb` | 沸液盘装填，实挡伤害生成配重。横梁反倾，裁掉罐体的烟团片段从阀嘴排出。 |

新增配方见[星火组合切片](../../../tools/eleven_remix/star_recipes.json)、[晶核组合切片](../../../tools/eleven_remix/crystal_recipes.json)与[以太组合切片](../../../tools/eleven_remix/aether_recipes.json)。折光晶牢沿用基础技能图集。

## 烘焙与许可

在 Godot 工程目录运行 `node tools/bake_eleven_pixelfx.mjs <上述版本的上游源码目录>`。它调用上游 `loadEffect` 和 `renderFrames`，取只含效果的透明 RGBA 帧，按配方选取区域、时间窗和调色参数，并生成每组 6 列 × 4 行的运行图集及预加载清单。逐项参数见[星火](../../../tools/eleven_remix/star.json)、[晶核](../../../tools/eleven_remix/crystal.json)和[以太](../../../tools/eleven_remix/aether.json)。游戏按每次施放的战斗时钟采帧并处理位移、透视和墙边裁切。

PixelFX 版权所有 © 2026 Patch。部分粒子实现与动画改编自 Hugo Duprez 的 Sprite Fusion 开源特效，© 2026 Hugo Duprez。本目录保留[原 MIT 许可](LICENSE)与[上游归属说明](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/NOTICE.md)。导出的序列仅含效果画面。

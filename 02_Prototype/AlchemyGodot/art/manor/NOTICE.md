# 庄园主与稻草人的特效

[PixelFX 源码](https://github.com/patch-gg/pixelfx/tree/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx) · [MIT 许可](PIXELFX_LICENSE.txt) · [图集生成工具](../../tools/hd2d/manor_fx.mjs)

`harvest_fx.png` 使用下列 11 个模块离线渲染，移除演示角色，按招式的命中点对齐。
`nature/thorns` 包含改编自 Hugo Duprez 的 [Sprite Fusion 冰刺](https://www.spritefusion.com/pixel-art-vfx/ice) 动画。此处保留翻土、光照和叶片生成，从荆棘改成带成对籽粒的麦穗，调整了颜色、高度、摇摆及生长节奏。

| 战斗表现 | PixelFX 模块 |
| --- | --- |
| 庄园主划田封垄、拾穗者播种 | `nature/thorns`、`impacts/heavy-landing` |
| 举杖、召集、执锄骨农落锄 | `arcane/spell-charge`、`impacts/ground-slam`、`impacts/heavy-landing` |
| 横杖、拾穗者爪击、监工挥鞭 | `melee/sword-slash`、`melee/double-slash`、`melee/whip-crack` |
| 响鞭催工、收租与护盾 | `impacts/parry`、`holy/blessing`、`holy/divine-shield` |
| 掌眼反噬 | `impacts/crit-hit` |

麦种飞行还复用了 [星火命中亮点](../vfx/eleven/NOTICE.md)。运行时读取 [逐帧参数](../../scripts/manor/harvest_frames.gd)，与图集同步生成。重烘焙时按工具首行指定上游源码与独立输出目录，保留预览用的 `contact.png` 在工程外。

## 粮仓列阵

`harvest_parts.png` 是独立道具图集。麦旗、麦捆、灯火和衣袖为本项目绘制，门扇与手杖分别取自本目录的粮仓和角色原画，粮车和麻袋使用村庄道具。图块由 [场地脚本](../../scripts/hd2d/granary_reveal.gd) 分别布置和驱动；战斗沿用演出结束时的场地。开仓声与点卯声见[音效来源](../../audio/manor_intro/README.md)。

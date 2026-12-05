# 九项基础技能与五组配方使用的 PixelFX 素材

透明图集来自 Patch PixelFX 提交 `5294518ce7c72e48b6100a744596e0acf57f2826`，每张为 6 列、4 行，共 24 帧。水流、火焰和地震等上游效果还包含 Hugo Duprez / Sprite Fusion 的 MIT 作品。工程沿用对应许可及上游署名。[上游源码](https://github.com/patch-gg/pixelfx/tree/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx) · [随工程分发的许可](../eleven/LICENSE)

| 图集 | 上游效果 | 游戏中的用途 |
| --- | --- | --- |
| fire_fan | fire/flamethrower | 百叶灯的五束铜橙扇光 |
| water_bead、water_crown | water/drip、water/splash | 重露、落地水冠和雨幕落点 |
| water_glass、water_jet | pickups/potion、water/water-jet | 洗瓶、喷流、冷凝管与雨柱 |
| water_shutter、water_crest | ice/ice-shatter、water/wave-crash | 折流板的板面、水浪和合闸夹流 |
| water_vapour | explosions/smoke-bomb | 冷凝架上方短暂聚集的薄雾 |
| stone_fault | nature/quake | 矿楔和翻板击地后的裂纹 |
| wax_effigy、wax_seal | critters/ghost、shadow/hex-sigil | 捏扁的代形蜡、唱盘与敌人身上的刻印 |
| wax_resonance | water/ripples | 音叉敲响后扩散的雾紫声波 |

折纸、透镜、晶簧、翻板、叉齿和唱针还使用了现有的[十一招 PixelFX 图集](../eleven/NOTICE.md)。四系共用配色沿用工程的[属性图集](../family/NOTICE.md)。导出所用调色、取帧时间和裁切区域记录在[烘焙配置](../../../tools/eleven_remix/simple_family.json)。在 Godot 工程目录执行 `node tools/bake_eleven_pixelfx.mjs PIXELFX_CHECKOUT simple_family` 可重新生成十二张图集和资源表。

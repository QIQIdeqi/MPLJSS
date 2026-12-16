# 基础技能、配方和战斗命中使用的 PixelFX 素材

透明图集来自 Patch PixelFX 提交 `5294518ce7c72e48b6100a744596e0acf57f2826`，每张为 6 列、4 行，共 24 帧。水流、火焰和地震等上游效果还包含 Hugo Duprez / Sprite Fusion 的 MIT 作品。工程沿用对应许可及上游署名。[上游源码](https://github.com/patch-gg/pixelfx/tree/5294518ce7c72e48b6100a744596e0acf57f2826/src/fx) · [随工程分发的许可](../eleven/LICENSE)

| 图集 | 上游效果 | 游戏中的用途 |
| --- | --- | --- |
| cast_glint | impacts/parry | 起手亮点、熔火射线的闭合圆环和跳火星的原地命中闪光 |
| contact_spark | impacts/hit-spark | 首击与后续命中火花，按入射方向旋转 |
| contact_burst | impacts/crit-hit | 首次击杀或群体命中的重音，独立于伤害暴击判定 |
| fire_fan | fire/flamethrower | 百叶灯的五束铜橙扇光 |
| water_bead、water_crown | water/drip、water/splash | 重露、落地水冠和雨幕落点 |
| water_glass、water_jet | pickups/potion、water/water-jet | 水流鞭、喷流、冷凝水滴与雨柱 |
| water_shutter、water_crest | ice/ice-shatter、water/wave-crash | 碎浪、鞭梢水花和合闸夹流 |
| water_vapour | explosions/smoke-bomb | 冷凝架上方短暂聚集的薄雾 |
| stone_fault | nature/quake | 翻板等地面效果的裂纹 |
| wax_effigy、wax_seal | critters/ghost、shadow/hex-sigil | 诱影符文的替身、共鸣印记、唱盘与敌人身上的刻印 |
| wax_resonance | water/ripples | 音叉敲响后扩散的雾紫声波 |
| salt_arc、salt_charge | lightning/lightning-strike、lightning/zap-hit | 闪电瓶破碎后的落雷与触地电火 |
| oil_column | fire/flame-pillar | 炉心轰燃的火芯 |
| wind_foam、mercury_bead | ice/frost-breath、water/water-orb | 风压的扇形水汽、潮汐的液珠和浪花 |
| frost_petals、skate_shard | ice/snowflake-burst、ice/ice-lance | 旧版扩散、晶体破裂、风纹靴冰刃与残影 |
| wing_fall、vital_root、dew_halo | holy/feather-burst、holy/heal-aoe、holy/blessing | 轻羽药提速、回春瓶药池与实际回复 |
| mana_release、mana_wisp | arcane/mana-burst、lightning/ball-lightning | 紫色蓄能、魔法弹与以太回流 |

折纸、透镜、晶簧、翻板、叉齿和唱针还使用了现有的[十一招 PixelFX 图集](../eleven/NOTICE.md)。四系共用配色沿用工程的[属性图集](../family/NOTICE.md)。导出所用调色、取帧时间、冲击中心和裁切区域记录在[烘焙配置](../../../tools/eleven_remix/simple_family.json)。在 Godot 工程目录执行 `node tools/bake_eleven_pixelfx.mjs PIXELFX_CHECKOUT simple_family` 可重新生成二十七张图集和资源表，随后运行四系调色烘焙。三张冲击图集均保留 Patch 与 Hugo Duprez 的署名和 [MIT 许可](../eleven/LICENSE)，改编来源见 [PixelFX 上游 NOTICE](https://github.com/patch-gg/pixelfx/blob/5294518ce7c72e48b6100a744596e0acf57f2826/NOTICE.md)。

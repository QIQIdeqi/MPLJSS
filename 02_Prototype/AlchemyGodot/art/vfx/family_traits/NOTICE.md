# 家族特性反馈素材来源

四系反馈由 [family_trait_vfx.gd](../../../scripts/family_trait_vfx.gd) 加载。星火、以太和潮汐直接引用下列透明图集，每张按 8 列 × 3 行播放。

| 游戏反馈 | 项目图集 | PixelFX 原效果 | 来源与许可 |
|---|---|---|---|
| 星火上印 | [fire_oil.png](../skill_expansion/fire_oil.png) | `fire/fire-ring` | [移植提交与署名](../skill_expansion/NOTICE.md) · [MIT](../skill_expansion/LICENSE) |
| 星火死亡爆炸 | [furnace.png](../fixed_combos/furnace.png) | `fire/fire-ring` | [移植提交与署名](../fixed_combos/NOTICE.md) · [MIT](../fixed_combos/LICENSE) |
| 以太回血 | [dew_pickup.png](../fixed_combos/dew_pickup.png) | `pickups/xp-orb` | [移植提交与署名](../fixed_combos/NOTICE.md) · [MIT](../fixed_combos/LICENSE) |
| 潮汐减速 | [tide_wave.png](../pixelfx_ice_wind/tide_wave.png) | `water/wave-crash` | [上游提交与导出参数](../pixelfx_ice_wind/SOURCE.md) · [署名](../pixelfx_ice_wind/NOTICE.md) · [MIT](../pixelfx_ice_wind/LICENSE) |

技能测试场使用两张 6 列 × 4 行的透明图集增强星火反馈。印记在目标头顶正中循环播放 `fire/spirit-flame`，死亡时的空中爆发播放 `explosions/grenade`。地面的炉火图集显示实际伤害半径。[火苗图集与来源](../eleven/NOTICE.md) · [火苗导出配方](../../../tools/eleven_remix/star.json) · [爆炸图集与来源](../v2/px_blast_flask/NOTICE.md) · [爆炸图集 MIT 许可](../v2/px_blast_flask/LICENSE)

晶体护片 `guard_shard.png` 从晶门图集第 0 帧裁取 12 × 28 像素，保留菱形轮廓并压暗左侧晶面。原效果为 Patch PixelFX 的 `ice/ice-shatter`，项目图集源自 winkidney/pixelfx-godot 提交 `620f7556f13be39724998ef5cb2157074d5940c1`，沿用 MIT 许可。[原图](../fixed_combos/crystal_gate.png) · [来源与署名](../fixed_combos/NOTICE.md) · [MIT 许可](../fixed_combos/LICENSE)

晶体反击环 `guard_ring.png` 取风压图集第 0 帧的风丝，沿圆周重复采样三次。游戏内按反击半径放大并淡出。原效果为 Patch PixelFX 的 `ice/frost-breath`，源自提交 `5294518ce7c72e48b6100a744596e0acf57f2826`，沿用 MIT 许可。[原图](../pixelfx_ice_wind/wind_burst.png) · [来源记录](../pixelfx_ice_wind/SOURCE.md) · [上游署名](../pixelfx_ice_wind/NOTICE.md) · [MIT 许可](../pixelfx_ice_wind/LICENSE)

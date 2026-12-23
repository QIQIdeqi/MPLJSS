# AI 炼金的图标、书页演示与战斗特效

[魔法书](AI炼金.md)使用同一套图案绘制候选、藏书、槽位和弹头。模型或离线试配提供配方参数，Godot 在内存中绘制图标和特效。取回配方后即可离线重绘。没有调用图像模型，也不需要为每条咒语保存 PNG、脚本或独立资源包。

## 从配方到画面

[协议](../scripts/ai_alchemy/protocol.gd)和[编译器](../scripts/ai_alchemy/compiler.gd)先检查字段，再将规范配方传给[绘图器](../scripts/ai_alchemy/art/spell_art.gd)。纹理尺寸、图集路径、取帧和绘图方法均由游戏固定。配方只能选择下表中的参数。

| 字段 | 选择 | 用途 |
| --- | --- | --- |
| `family` | 星火、潮汐、晶核、以太 | 铜橙火芯、青绿水冠、冷蓝晶屑、雾紫能量 |
| `shape` | 十种施法形态 | 图标的主体轮廓、起手和路线 |
| `motif` | 星芒、晶片、弦月、花瓣、羽翎、符印 | 图标上的纹章、飞弹、轨道和阵心 |
| `trail` | 碎光、织带、螺旋、闪电 | 徽章刻线及飞弹、光束、扇面等路径细节 |
| `palette` | 原色、晨曦、暮色 | 保留四系主色，改变亮部与暗部 |
| `seed` | 0 至 65535 的整数 | 背景星点、碎屑角度与装饰相位，独立于战斗随机数 |

调用 `icon(spec)` 取得 48×48 像素徽章，使用最近邻过滤。每个画面控件可以保有自己的纹理引用。共享缓存按加入顺序最多保存 64 枚徽章，另有最多 72 枚 24×24 纹章、12 块底板及一张 64×64 柔光遮罩。`clear_cache()` 可释放缓存持有的引用。相同艺术参数可重绘相同图标，名称、伤害、冷却不同的技能也可能共享外观。

## 起手、路线与落点

[书页演示](../scripts/ai_alchemy/art/spell_preview.gd)调用 `set_spell(spec)`，传空字典清空。演示在 320×132 的画幅里摆放角色和木桩，再缩放到页面。它展示起手、主攻、附效、尾声和回复，隐藏页面后暂停。场地距离、目标布局与飞行时间为阅读而缩放。要核对真实伤害、目标上限、遮挡和治疗量，请进入木桩试放。

| 形态 | 可观察的动作 |
| --- | --- |
| 追星弹 | 双翼合拢，发出带短尾的追踪弹，后续弹从起手点再出发 |
| 贯穿光束 | 平行双轨同时点亮，束芯连至裁切后的终点 |
| 扇形扫击 | 五枚纹章向前张开，扫过 64 度扇面 |
| 扩散环 | 脚下双环展开，外缘按时间比例匀速扩散 |
| 持续药池 | 落点保持固定，三段内弧旋转，波纹向外散开 |
| 跳跃连锁 | 折线起手，下一段从上一击落点接力 |
| 绕身星轮 | 三颗星从零相位起转一圈，圆心跟随角色 |
| 延时法阵 | 三角封印和内环收束，等待结束后从阵心迸开 |
| 移动足迹 | 每次脉冲在当下脚点留下一个短暂的印记 |
| 回春结界 | 落地后保持固定，十字标明回复区域，实际回血时亮起上升的纹章 |

实战由[施放器](../scripts/ai_alchemy/combat/cast.gd)控制时序。起手 0.14 秒后进入主攻，光束和扇形立即判定，余光留 0.22 秒。扩散环用时 0.4 至 0.85 秒，星轮用时 1 至 2 秒。药池、足迹与结界按持续时间除以段数触发。结束时可有余响、迸裂或回身贯穿。灼烧余伤按 0.4 秒间隔结算两次。

## 战斗接口与回收

1. [战斗运行时](../scripts/ai_alchemy/combat/runtime.gd)在场景的 `Interface` 下挂一个 [InkEffects](../scripts/ai_alchemy/art/spell_fx.gd) 节点，调用 `setup(field)`。战斗层位于 HUD 下方。经典和 HD-2D 均使用战场相机的 `screen_at` 投影地面轮廓和轨迹，二维回退使用画布变换。
2. 调用 `emit_event(spec, event, from, to, seconds, radius_px, extra)`。起点、终点、半径均按世界像素传入，每格 64 像素。主动作使用 `cast`、`flight`、`beam`、`fan`、`ring`、`zone`、`orbit`、`sigil`、`trail`。命中、附效与治疗使用 `impact`、`status`、`heal`。尾声使用 `echo`、`burst`、`return`。范围外缘表示几何范围，受击还要通过战场对障碍、地形及目标的判断。
3. `extra` 仅供游戏内部传参。飞行和星轮可读取 `state.pos`，遇到 `finished` 或对象池代次变化就结束。跟随的状态以 `actor` 及其生命序号识别目标。推拉绘制实际位移线，冻结、定身、减速、灼烧分别显示冰片、地钉、下箭头和火苗。目标离场或复用时丢弃旧效果。
4. 战斗步统一调用 `advance(delta)`。每次前进之间最多接收 24 条指令，其中装饰最多 14 条、普通命中最多 8 条。6 像素内且相隔不足 0.08 秒的普通命中合并。最多保留 40 条效果，优先保留弹道和区域。每条最长 5 秒，半径上限 384 像素，每条飞行轨迹最多 9 个采样点。画质控制装饰密度，低闪光设置降低叠光。绘制不写战斗数据。
5. 切场、重置或离场用 `clear()`，`active_count()` 应归零。所有效果共用一个绘制列表，无单粒子节点和独立计时器。

## 图集与许可

新增徽章、纹章、遮罩和路径均由本项目代码绘制。书中角色取自 `art/lilita_motion/sprite_gen_sheet.png`，木桩取自 `art/hd2d/characters/dummy.png`。战斗使用已有的 6 列 4 行透明图集，未新增外部下载。

- [四系调色图集](../art/vfx/family/NOTICE.md)提供 `cast_glint` 和 `contact_spark`。
- [基础图集及来源清单](../art/vfx/simple_family/NOTICE.md)提供 `water_crown`、`frost_petals`、`mana_wisp`、`water_shutter`、`oil_column`、`vital_root` 和 `wax_seal`。
- 项目沿用 Patch PixelFX 提交 `5294518ce7c72e48b6100a744596e0acf57f2826` 及 Hugo Duprez 的 Sprite Fusion 作品。Godot 移植署名见四系清单。按[导出与打包](导出与打包.md)保留来源说明及完整 [MIT 许可](../art/vfx/eleven/LICENSE)。

## 复现画面验收

使用已完成导入的 Godot 4.7.2 工程，在工程根目录依次运行。渲染脚本需要图形环境，Linux 无桌面时可在对应命令前加 `xvfb-run -a`。若不指定 `AI_ART_PROOF`，只做检查，不输出 PNG。

```bash
export AI_ART_PROOF="$(mktemp -d)"
godot --headless --path . --script res://tests/ai_alchemy/art/spell_art_smoke.gd -- --migration-test
godot --rendering-method gl_compatibility --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/ai_alchemy/art/spell_art_gallery.gd -- --migration-test
godot --rendering-method gl_compatibility --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/ai_alchemy/art/spell_trial_review.gd -- --migration-test --hd2d-art
godot --rendering-method gl_compatibility --audio-driver Dummy --path . --fixed-fps 60 --script res://tests/ai_alchemy/art/spell_trial_review.gd -- --migration-test --classic-art
```

- [无界面检查](../tests/ai_alchemy/art/spell_art_smoke.gd)枚举同一种子下的 2880 组图标和 280 组演示组合，验证重绘、缓存上限、暂停、投影、异常数值、复用、并发和清理。
- [图册](../tests/ai_alchemy/art/spell_art_gallery.gd)对比关闭和开启特效层的同一帧。检查 `ai_spell_cast.png`、`ai_spell_motion.png`、`ai_spell_contact.png` 和两种尺寸的 `icons` 图集。按[战斗表现验收](../../../00_Doc/战斗/表现/战斗表现与验收.md)先看隐藏名字、数字和图标的 `ai_spell_blind.png`。每行从左到右依次为追星弹与连锁、光束与扇面、扩散环与星轮、药池与法阵、足迹与结界。全部使用同色弦月和织带。
- [实景检查](../tests/ai_alchemy/art/spell_trial_review.gd)在自动加载节点就绪后载入真实试放场，每种画面各拍十张。冻结相机，对比指定位置 29×29 像素区域内开关特效层的差异，继续推进至实际伤害或治疗回执，再核对清场。弹体、扇面、连锁使用前方三个固定木桩，以便复核轨迹。
- 这些检查使用固定配方，验证画面和战斗回执。像素差异只能说明渲染结果不同，辨识度仍需看图复核。供应商生成质量、实机帧率和音频听感另行验收。

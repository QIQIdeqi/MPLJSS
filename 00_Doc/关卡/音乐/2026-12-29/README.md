# 旧曲恢复与 V0.2.18 配乐封存

V0.2.26 · 2026-12-29 · 原始封存取自 `b6be83b48642d9d570026343b366c69c6cbd5615`

## 找回的原曲

仓库 `337450a2` 中的 `02_Prototype/AlchemyHD2D/ArtSource/GameAudio` 与 Godot 迁入后的 `02_Prototype/AlchemyGodot/audio` 在换曲前 `fe2bc6ca` 和本次主线三个节点逐文件同 blob。保留这些文件的原字节。生成方法见 `337450a2:02_Prototype/AlchemyHD2D/Tools/GenerateGameAudio.py`。旧项目使用 NumPy 合成，8 bit 指音色风格，源文件都是双声道 44.1 kHz 16 位 PCM。每曲 8 小节，每拍取整到采样帧。

| 原曲 | Git blob | SHA-256 | BPM | 每圈采样帧 | 时长 |
| --- | --- | --- | ---: | ---: | ---: |
| Music_Menu.wav | `a1b7b925bc5e93b5b73e8c8a7ac193e2ed12aa77` | `8896492f4278c204a6e957ff5a336a1669aef1798202124028d356889427045c` | 82 | 1032576 | 23.414422 s |
| Music_Village.wav | `5924774c0a33b3bc651bdc43da0d94844212f22f` | `5cb77c23a0624f308a3492cffd5133e551cdd1554e60fe6b9136eb290b357495` | 104 | 814144 | 18.461315 s |
| Music_Field.wav | `54552e2309287c2a1c9ea90bcace23753fa12c76` | `5db819ac68fddd0de75e2638fef261887c2c5d2e6593753544e4b2489f0b3327` | 116 | 729920 | 16.551474 s |
| Music_Boss.wav | `149e717e79972416ccce0274f5856e92b090cf7c` | `ee9ab9818dff227e75430b5cfdf49b2e7ec100d8eed32296417db8fca180a7c1` | 138 | 613568 | 13.913107 s |

Godot 原导入值 `compress/mode=2`，`edit/loop_mode=0`。原曲和导入参数保留。主菜单沿用原播放器与音量。村庄和野外在副本上设 LOOP_FORWARD，末点设为最后一个有效采样索引 N−1。Godot 4.7.2 的 QOA 解码在缓冲块内部跨末点时，设 N 会读到一个无效采样。实测野外交战第一次环接前后相邻样本的最大跳变由 0.24061 降至 0.00431 以内（运行时用 32 个采样的窗口），同步声部使用相同的末点和拍长。

## 补充场合

V0.2.26 `6c9d8c3d` 沿用上述四个原档。三首新增曲用本项目的 Python 与 NumPy 合成方式独立谱写，不含外部录音或采样。三角波低音、脉冲波主声部与短噪声打击乐共用一个八小节时钟。村庄入夜放松节拍密度，交战加短音与鼓点，事件保留明亮的应答声部。

| 新曲 | 用途 | 源文件 SHA-256 |
| --- | --- | --- |
| Music_VillageNight.wav | 104 BPM，夜村，814144 帧 | `cdb521bfed63a0cf34d8c4ccf286c3f7893eb9e50c132cd1bd40b7eb01a5ec5a` |
| Music_FieldSkirmish.wav | 116 BPM，交战，729920 帧 | `12b3ff7354c568f147048d18ca5c89c9cb73c8456bf5f4a53079b40d72c37506` |
| Music_FieldEvent.wav | 116 BPM，区域事件，729920 帧 | `62548df6b0750d540cb4795ce71a2ca79e80aeb0d8866eaea80918a152f6a86a` |

在 `02_Prototype/AlchemyGodot` 下运行 `python3 tools/audio/greyford_score.py --output /tmp/greyford-score` 到独立目录比较，制作环境 NumPy 2.3.5。默认输出目录是 `audio`，只生成上表三首。

- `scripts/audio/chip_arrangement.gd` 共用场景的 Music 播放器。昼夜亮度按 0.56 / 0.44 双阈值处理。命中后留十拍冷却，事件优先于短时交战。每次在下一拍交接，仅过渡期间两声部等功率混合。独立节速的首领曲先退后进。
- `scripts/audio/score.gd` 管理天气、水边与事件音效。游戏设置中的音乐和音效滑块仍分别控制 Music、SFX。加用户参数 `--mpljss-stock-audio` 可临时听原四首，`--mpljss-audio-trace` 打印曲目、切换拍位和游标。
- 在有音频设备的环境运行 `godot --path . --script res://tests/greyford_chip_smoke.gd -- --migration-test --loops`。不要加固定帧率。该测试检查解码、音量、循环和场合状态，需另从正式菜单试玩核验实景触发。

## 封存和恢复

- [清单](manifest.tsv)列原路径、现路径、Git blob、SHA-256、字节数。完整移出 75 首 Ogg、24 段音乐短句、99 份导入设置及两套控制器源码与 UID。[署名](../../../../02_Prototype/AlchemyGodot/audio/candidate_v0217/CREDITS.md)沿用当时随包原件。
- 封存目录在 Godot 工程之外，不再载入。10 个独立音效仍在 `audio/candidate_v0217/shared`，保留现场录音的作者与许可。天气和事件照常使用 SFX 总线。音乐和现场音效分开暂停，初始药剂选择期间只让村庄音乐继续。
- 仅取回媒体时在独立目录按清单去掉 `res://` 前缀复制，逐项复算 SHA-256。完整还原 V0.2.26 的播放器、事件桥接、设置和曲库，可在仓库另建工作树 `git worktree add --detach ../MPLJSS-audio-baseline 6c9d8c3ddb1ebd3a9d9371eb13f541a49b99cb73`，独立导入运行。不要将两套播放器同时接到一个场景。

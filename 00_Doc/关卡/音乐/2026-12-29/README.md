# 旧曲恢复与 V0.2.18 配乐封存

V0.2.25 · 2026-12-29 · 取自 `b6be83b48642d9d570026343b366c69c6cbd5615`

## 找回的原曲

仓库 `337450a2` 中的 `02_Prototype/AlchemyHD2D/ArtSource/GameAudio` 与 Godot 迁入后的 `02_Prototype/AlchemyGodot/audio` 在换曲前 `fe2bc6ca` 和本次主线三个节点逐文件同 blob。保留这些文件的原字节。生成方法见 `337450a2:02_Prototype/AlchemyHD2D/Tools/GenerateGameAudio.py`。旧项目使用 NumPy 合成，8 bit 指音色风格，源文件都是双声道 44.1 kHz 16 位 PCM。每曲 8 小节，每拍取整到采样帧。

| 原曲 | Git blob | SHA-256 | BPM | 每圈采样帧 | 时长 |
| --- | --- | --- | ---: | ---: | ---: |
| Music_Menu.wav | `a1b7b925bc5e93b5b73e8c8a7ac193e2ed12aa77` | `8896492f4278c204a6e957ff5a336a1669aef1798202124028d356889427045c` | 82 | 1032576 | 23.414422 s |
| Music_Village.wav | `5924774c0a33b3bc651bdc43da0d94844212f22f` | `5cb77c23a0624f308a3492cffd5133e551cdd1554e60fe6b9136eb290b357495` | 104 | 814144 | 18.461315 s |
| Music_Field.wav | `54552e2309287c2a1c9ea90bcace23753fa12c76` | `5db819ac68fddd0de75e2638fef261887c2c5d2e6593753544e4b2489f0b3327` | 116 | 729920 | 16.551474 s |
| Music_Boss.wav | `149e717e79972416ccce0274f5856e92b090cf7c` | `ee9ab9818dff227e75430b5cfdf49b2e7ec100d8eed32296417db8fca180a7c1` | 138 | 613568 | 13.913107 s |

Godot 原导入值 `compress/mode=2`，`edit/loop_mode=0`。播放器在副本上设 LOOP_FORWARD，从 0 到实际导入的总采样帧。未改播放器外的原曲或导入参数。

## 封存和恢复

- [清单](manifest.tsv)列原路径、现路径、Git blob、SHA-256、字节数。完整移出 75 首 Ogg、24 段音乐短句、99 份导入设置及两套控制器源码与 UID。[署名](../../../../02_Prototype/AlchemyGodot/audio/candidate_v0217/CREDITS.md)沿用当时随包原件。
- 封存目录在 Godot 工程之外，不再载入。10 个独立音效仍在 `audio/candidate_v0217/shared`，保留现场录音的作者与许可。天气和事件照常使用 SFX 总线。
- 仅取回媒体时在独立目录按清单去掉 `res://` 前缀复制，逐项复算 SHA-256。完整还原当时的播放器、事件桥接、设置和曲库，可在仓库另建工作树 `git worktree add --detach ../MPLJSS-audio-baseline b6be83b48642d9d570026343b366c69c6cbd5615`，独立导入运行。不要将两套播放器同时接到一个场景。

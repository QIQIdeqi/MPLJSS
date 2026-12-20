# 原谱、逐音变更与 DAW 复现

**版本 V0.2**

## 原始出处与身份
- 源版本固定为 [历史谱面（村庄 / 田野 / 首领）](https://github.com/QIQIdeqi/MPLJSS/blob/337450a2d377ae4e957ab7bf2ce1e4ea649d2588/02_Prototype/AlchemyHD2D/Tools/GenerateGameAudio.py#L109-L123)。只读固定 MIDI 音高、拍偏移与时值；不得执行历史合成器、重采旧混音写新音色。
- 村庄旧旋律 104 BPM、4/4、八小节；开头 G4–A4–B4。田野旧旋律 116 BPM、4/4、八小节；开头 D4–F4–A4–G4，入点 0/.75/1.5/2.5 拍。旧 Boss 138 BPM、4/4、八小节；开头 D4–D4–A4–F4。原谱逐音从历史提交读取，不靠只在试听时猜测，原曲是否保留整个段落由[各区说明](five-region-score-design.md)定义。
- R02 的村庄《井边的晴光》作者源包含 `MPLJSS_Village_Sun_R3.mid`、`.musicxml`、`.tsv`；R03-harp 属于配器音源迭代，不重写这些音符。五关 `Field_02` 作者工作谱有 140 对 MIDI/MusicXML，原始音符比较去合并延音线后音高、起止与力度相符。140 对不等于 140 首入局曲。
- [分关下载与解包说明](./Field-02/README.md)提供五个 ZIP；各 ZIP 的区域目录中含原始 manifest 和逐个文件 SHA-256，解包不改变 140 对谱或 20 张分关表。全区对象、标记、检查三张表作为普通文件保留在分关目录。
- 原谱快照 `MPLJSS-Score-Archive-20261220-v01.zip`（制作档案名，未随本 Git 文档目录提交）：3,185,652 B，880 个核查条目，SHA-256 `5d2bc5b7e4aaeafd0a9b55681c4d57d2e74ec97be0234b9aca2b9805b2211a55`。其中作者原谱、逐音变动记录与索引不引用本目录的实时状态；接手通过项目制作档案领取所需版本，不把它当 playable ZIP。

## 每次迭代怎么存
1. 永久保留原稿原字节：记录作者、日期、稳定 region/cue ID、版本与 SHA、节拍、PPQ、相位/循环区间。日/夜及天气来自同网格时，在导出回执保存共同帧数。
2. **改谱**另存新的 MIDI、MusicXML、表现 TSV；按 `cue / track / bar / tick / event / old / new / reason` 逐音标音高、时值、起音和力度，保留未动范围及原稿 SHA。**只换音源/调整演奏**明确标「谱不变」；另列旧/新录音、实际 F0/移调、力度层、弓法或气息、起止、淡化/CC11 或轨内包络、A/B 测试时码与结果。干净回环、相位和导出规格另列，绝不混入谱面变动栏。
3. 任何批准需挂同一版可听音频 SHA、轨道与身份；不要重命名再覆盖。例：R03-harp 引用 OGG 1,407,619 字节，SHA-256 `1555a8bbf329df518a1abb640801a3327d313776db59601645b92ebdb89f344f`，是一次只换琴且其余三轨不动的记号，不能据此把全换源试验解释成已采用。
4. 只在解决问题之后更新候选状态；技术指标、独立实听和正式 Windows 结果要各自单列，不将第一轮听审套到改过音源的另一版本。

## 如何重开 DAW，而不把原始采样交错
- 优先使用 REAPER 7.86 项目相对路径：工程与记录中写资产 ID，不写个人目录。录音清单保留原作品/作者、准确样本许可和版本、原始文件 SHA、取样范围、编辑内容与署名。用真乐器发音，不强拉跳弓作持续、不能只用音量模拟不同强弱，不使用生成/合成音色填缺。
- 在授权环境内恢复匹配样本后，先独奏与核签各 track（主旋、应答、内声、低音、节奏），用各轨独立曲线。相位循环同帧导出 48 kHz PCM24 双声道母带，另压缩游戏 OGG；从干净目录重渲染并回读首尾/帧数和已登记 SHA。压缩 OGG 可以用于游戏；**带样本的 RPP/项目 ZIP 仅在逐项许可覆盖接收方、允许再分发、并通过隐私/许可检查时提交另行授权的工程归档**。本次 Git 文档交接不带压缩 DAW、母带、独奏分轨、样本库及第三方参考音频，也不包含评审原始通信或临时下载链接。受限音源若仅允许用于成品，项目只可在其许可支持的环境复现，不能分享可提取源样本的工程。
- [Etherealwinds Harp II Community Edition](https://versilian-studios.com/etherealwinds-harp/)：Iona 通过版本只采用 Jordi Francis (Etherealwinds) 与 Versilian Studios LLC 的授权录音，按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 记名并标采样、剪裁、增益调整；不是整个作品授权或背书。[VSCO 2 CE](https://versilian-studios.com/vsco-community/) 原件许可 CC0。其他候选逐文件检查来源及再分发条款，不因下载成功自动获权。
- 如果允许发布某个混音游戏文件，应同时分发该混音的署名清单、准确 SHA、适用路由和正式验收；本目录不部署游戏声库。只有已署名的 [R03-harp 审听候选](./Village/Mix/MPLJSS-Village-Sun-R03-harp.ogg) 可直接下载，其余音频未随本目录分发。DAW 法见 [官方 REAPER 用户手册](https://www.reaper.fm/userguide.php) 和项目实录音频 Skill。

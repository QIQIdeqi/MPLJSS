# 2026-12-20 音乐迭代交接

**版本 V0.2**

本目录保存免费游戏《冒牌炼金术士》0.2 这轮的**音乐设计、技术状态和听审决定**。它不是音轨发布，也不说明游戏已完成换曲。村庄与五关的版本线独立；原谱不覆盖，临时候选不升级成生产资产。

|入口|回答的问题|
|---|---|
|[五关与时段天气](five-region-score-design.md)|每一关的身份、主题继承、真实天气、交战/Boss/事件与相位如何配合|
|[试听、音源与当前缺口](listening-and-release-gates.md)|什么确实听过、什么只经过技术检查、下一次要听什么|
|[谱面和 DAW 复现](score-archive-and-daw.md)|怎样保留原稿、怎么逐音记录改动、哪些材料不应进 Git|
|[技术候选对象 TSV](technical-route-status.tsv)|90 个实渲对象的稳定 ID、精确帧数、原始技术门槛与人工/实机是否签核|

### 随同版本包选入的原稿与审听候选
- 村庄作者原稿：[MIDI](./Village/MPLJSS_Village_Sun_R3.mid) · [MusicXML](./Village/MPLJSS_Village_Sun_R3.musicxml) · [演奏表](./Village/MPLJSS_Village_Sun_R3.tsv)。另含 [此次仅换竖琴的 OGG](./Village/Mix/MPLJSS-Village-Sun-R03-harp.ogg) 及[配套署名](./Village/Mix/CREDITS.md)。该混音是独立过耳审的候选，未覆盖正式声库。
- [五关 Field-02 工作谱](./Field-02/README.md)：每关一个可单独下载的 ZIP，共 140 对原稿 MIDI／MusicXML。包内有区域清单、逐音表现表、控制曲线与校验；五关公用索引直接可读，不放入五关的技术候选音频。
- 逐音迭代记录：[Field-02 配器和演奏变更表](./Revisions/Field-02-R03-performance-decisions.tsv) 与 [发布目录校验](./SHA256SUMS.txt)。原始谱与演奏修订分开，不覆盖历史。

### 先用哪个版本
- **村庄晴昼**：《井边的晴光》R03-harp 是本轮只批准换 Iona 竖琴的艺术候选；同谱、同其余三轨，保留 R02。它与其他 30 小节村庄变奏不共用精确相位，不自动上线。
- **五关**：`Field_02` 作者谱是可接续的工作谱；先按原 ID 接手，90 个混音渲染记录只是技术快照。局部修正和首关 Boss 补齐另列，不暗改旧快照。
- **发布**：正式 Windows 包、五关完整玩家流程和最终听感未签核。未确认的设备听感和新旧音轨双播检查不能由无界面结果替代。

与仓库 [audio-design Skill](../../../../01_Skill/installed/awesome-gamedev-agent-skills/audio-design/SKILL.md) 配合读取。项目专用录音 Skill、编辑工具、声库和 Wwise 接入随实际分支另核，不能由文档推断已经上线。

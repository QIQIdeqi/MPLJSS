# 《冒牌炼金术士》音频接手指南

版本：V0.2.18

## 先跑哪一版

- 游戏日常开发从 [V0.2.18 主干基线](https://github.com/QIQIdeqi/MPLJSS/commit/fe2bc6caec003e1c68c0f23f5bfee793f3bacfdb) 及其后续 main 开始。音频迭代从 `audio/v0218-runtime-integration` 开始，不直接改主干，也不把听审或归档当作正式发布。
- 在授权的独立工作副本拉取 Git LFS，遵循[当前 Godot 工程说明](../../../../02_Prototype/AlchemyGodot/README.md)和[测试规程](../../../../02_Prototype/AlchemyGodot/Docs/测试与验证.md)。先导入 `02_Prototype/AlchemyGodot`、从项目场景实际启动，再改目标区域。不要使用玩家存档。
- [实际音频基线 21f6a83](https://github.com/QIQIdeqi/MPLJSS/commit/21f6a83c5a2b9e2432d81aae9b5011c64704b394)：六区已接 75 首音乐、34 条短音。75 首独立完整听审，74 首无保留；商路干雷夜 R03 约 36.7 秒仍有轻微提示音感，R04A/B 未胜出。Godot 软件路由通过，不是实际玩家混音验收。上述为该提交证据，不沿用给未来成品。

## 谱稿、工程与许可

- [归档索引](README.md)；[音源下载、使用和许可清单](MPLJSS-Audio-Source-Downloads.md)。只提交工程、源谱、来源说明或许可允许的成品，不随工程分发第三方裸采样。按可编辑工程的相对 `Source/` 路径本地重链。
- [村庄晴昼 R3 独立历史原稿](MPLJSS-Village-Sun-R3-Archive.md)：MIDI、MusicXML、逐音 TSV。它不是当前村庄成品或完整 DAW 工程。工程历史见 [REAPER 初批](https://github.com/QIQIdeqi/MPLJSS/commit/67bfbff)、[可重链谱稿](https://github.com/QIQIdeqi/MPLJSS/commit/fd7e02b)及[四区 MIDI 与 MusicXML](https://github.com/QIQIdeqi/MPLJSS/commit/5f7d740)。
- [九首现有材料归档](MPLJSS-Nine-Cues-Archive.md)：四首事件曲的早版与修订工作谱、五首 Boss 工作谱，以及现役 OGG 对照。按 12 月 23 日决定，不再追最终重链参数或最终 DAW 原工程；不把现有谱稿当成最终工程。

## 接手后的第一单

继承旧主旋律，在宿主中用可授权实录采样做配器和力度，保留可编辑谱与版本说明；不要直接生成音乐或音效。用相近气质的参考曲做同响度听比，按时间点记录问题。接线后，用固定候选核对探索昼夜天气、战斗预警、世界事件、Boss、结算和返村切换；单独听曲不能替代游戏混音。仅归档或改文档，不重新发包。

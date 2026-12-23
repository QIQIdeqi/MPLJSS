# AI 炼金 · 魔法书的独立工房

**候选设计与验收计划 · 2026-12-24**　初版基于 QIQIdeqi/MPLJSS 主线 2972171，集成版基于已包含格雷弗德两桥之间的主线 9e33348。正式 44 招、初始强度、配方库存、剧情绘本、符文和共鸣维持原样。这里所说的「模式」是玩法选择，HD-2D 与经典仍是画面选项。

## 为什么这样做

[AI Roguelite 的产品页](https://store.steampowered.com/app/1889620/AI_Roguelite/)说明了以语言关联配方的玩法。[Ubisoft 的 Ghostwriter 介绍](https://news.ubisoft.com/en-gb/article/7Cm07zbBGy4Xml6WgYi25d/the-convergence-of-ai-and-creativity-introducing-ghostwriter)展示了意图、多个候选与人工取舍。[Epic 的 Gameplay Effects 文档](https://dev.epicgames.com/documentation/unreal-engine/gameplay-effects-for-the-gameplay-ability-system-in-unreal-engine)将即时、持续效果与视听反馈分开。这里借鉴这些设计，战斗判定沿用本项目 Godot 场景及伤害接口。没有引用上述产品的代码、素材或未披露的实现。

## 接口调查

- 主菜单加载剧情绘本、配方工房或技能测试场。主线没有用于生成技能的模型接口。原版入口只需识别模式开关。进入 AI 工房之后才加载网络与录音模块。
- [正式目录](../scripts/skills/quality_skill_catalog.gd)由 [词条表](../data/skills/skill_affixes.tres)生成。四系各 11 招，每系普通 6、精良 3、史诗 2。目录的 budget 是配方编号对应的指标。技能伤害与使用频率来自词条和施放代码。
- [SkillManager](../scripts/skills/skill_manager.gd)、[炼金工房](../scripts/alchemy/quality_workshop_panel.gd)、[ProfileStore](../scripts/run/profile_store.gd)对正式 ID、库存和存档版本有各自的约束。外来技能绝不注册到这三者，也不动态加载外部脚本。
- 引擎提供 64 世界像素一格的地形裁切、真实受击与治疗回执。[木桩](../scripts/skill_test_stage.gd)和[无垠边野](../scripts/expedition_rebuild/field_v5.gd)均经过共同的战斗物理步。以派生场景在共同物理步之后接入解释器，同时复用场景的动作、敌人、碰撞和反馈。实战只使用独立编成和原生魔法弹。试放关闭普攻，不写战役或工房试玩存档。

## 实施顺序

1. 分离入口与独立档。在魔法书内选择属性、形态、时机、附效和墨量，保留玩家文本。录音、转写与炼制分别由玩家主动确认。
2. [统一协议](../scripts/ai_alchemy/protocol.gd)生成封闭 JSON Schema。本机 Ollama 或 OpenAI 提出名称、施法、数值和艺术参数。离线试配独立标识，绝不在服务失败时静默替换。
3. [编译器](../scripts/ai_alchemy/compiler.gd)复核标准字段，生成固定分支的施法、命中和尾声指令。拒绝任意路径、外部素材、代码、嵌套及递归。书中展示按实际机制推导的效果和调整记录，允许重炼、木桩试放后再确认归档。
4. 在战斗前再编译，校验五槽及墨量。跨帧目标跟踪核对实体生命期，离场清掉残留效果。复用项目合法特效和音效，新增离线像素徽章与事件特效。画面不决定伤害。
5. 串行完成无界面逻辑回归、真实渲染、模型端到端、打包复查和独立复验。未提前合并至主线。

## 数值与验收依据

基准见[技能与触发条件](../../../00_Doc/战斗/技能.md)、[战斗技能表](../../../00_Doc/数值/战斗技能.md)和[分摊测试](../tests/quality_skills_level_one.gd)。42 招冷却 6 秒，另有闪电瓶 10 / 3 秒、魂针 7、7、6 三针合计 6 秒。喷火管 30、印章 36、爆裂药瓶 42，五名敌人在一次 42 点群伤中各受 14。跳火星整招 4 × 10，单个目标也可回弹。回春瓶整招 12 点，绷带 16，天平 26 伤并在实伤后最多回 8。水牢附控 0.7 秒，冰晶封印冻两只普通怪 1.1 秒。

候选以 10 点墨量为**编成资源**，每招占 1、2 或 3 点，至多五种。档位上限分别 30、36、42，3 秒档降至 10，3 到 6 秒线性插值，超过 6 秒不再提高。治疗每点计 2，冻结与定身每秒计 10，减速按比例与 1.5 秒计，位移每格计 4，额外受控人数加权。再扣除额外目标、射程、范围、段数、持续、跳传、尾声。控制或治疗至少冷却 6 秒。仅对新生成的纯治疗阵，以原版回春瓶 12 点为基准，三档整招回复下限设为 8、10、12，最高 16。已收藏的低回复配方不补改。以上是新模式的保守估算，原始系统数值不变动。

- 正常验证覆盖同一机位多种技能、原始 44 招、两种画面、模式切换、木桩与实际敌人、实伤与地形、转场清理、重开回读和原档原样。
- 异常验证覆盖未知指令、越界数值、重复键、巨量资源、过期目标、压力、服务拒绝、断网、超时、取消、重试、无麦克风、备份恢复与未来版本保护。
- 真实模型必须在游戏中返回至少两种可施放技能，并验证重开后无需模型也能使用。付费服务、实体设备及 Windows 原生体验单独记载。候选需独立 QA，验证与发布分开。

## 检查候选

- 玩家路线见[试玩说明](AI炼金试玩.md)，模型权限、接口、录音时机与费用见[接入说明](AI炼金接入.md)，图标来源、动画与减闪见[美术说明](AI炼金美术.md)。
- 一份配方共 22 个标量。模型能提出咒名、四系属性、形态、时机、选敌、附效、尾声、纹样、尾迹、色调、墨量、目标数、段数、构图编号、冷却、威力、治疗、半径、射程、时长、速度、附效强度。玩家手选优先。咒语明确点名单一形态或附效时，发送前会展示识别到的限制。遇到否定或多义描述交给模型判断。明确的单一段数、目标上限、发动时机、选敌和尾声也会列在发送确认中。锁定在生成规范与编译器中同时生效。数量超出形态能力时会建议调整。意图识别有局限，请核对右页实际配方。
- 原始回复不超过 4 KiB，不接受脚本、数组、路径或下载链接。程序只在固定分支中执行。每次施法最多 32 次接触、42 次结算、48 个动作，整场同时不超过 10 次施法，视觉对象另有 40 个上限。可在[编译器](../scripts/ai_alchemy/compiler.gd)、[战斗运行时](../scripts/ai_alchemy/combat/runtime.gd)和[施放器](../scripts/ai_alchemy/combat/cast.gd)核查。超限时优先修正并列出变化，无法处理就拒绝，保留已有候选。
- [收藏](../scripts/ai_alchemy/archive.gd)只存版本、来源类型、规范配方、标识符和装备顺序。校验和用于发现损坏。每次读取都重新编译，实际开战再验整套预算。此候选是独立单机探索，不向战役、共享库存或联机排名发放奖励。
- 首发演示允许模拟受伤、闪避与敌群时机。边野实战依赖真实条件。单体木桩、分摊群怪和带抗性的首领不保证相同数字。

### 自动验证

在已导入的 `02_Prototype/AlchemyGodot` 使用 Godot 4.7.2 Standard。请在独立检出与测试用户目录串行运行。不对个人存档运行迁移或回放脚本。以下第一组使用确定性数据、本机测试对端或虚拟设备，不会调用模型。

```sh
for t in compiler_smoke combat_smoke route_smoke audio_mix request_flow loadout_stress network/provider_smoke art/spell_art_smoke
do
  godot --headless --path . --script "res://tests/ai_alchemy/$t.gd" -- --migration-test || exit 1
done
```

第二组需要可用图形显示。指定一个尚不存在、位于工程外的输出目录。脚本会创建独立的旧版测试档，点击主菜单、翻书、选择配方、试放、归档、装备、升级魔法弹、进出边野，最后验证旧档字节、收藏结构和装备。再用同一目录启动新进程，无需推理服务，回到原版训练场。两次分别生成日志与截图。Linux 无显示环境可在命令前加 `xvfb-run -a -s "-screen 0 1600x1000x24 -nolisten tcp"`。经典画面可在两次命令中增加 `--classic`，同版编辑器加载发布 PCK 则两次增加 `--pack /绝对路径/AlchemyGodot.pck`。

```sh
python3 -B tools/ai_alchemy/verify_journey.py --gl --out /tmp/alchemy-book-qa
python3 -B tools/ai_alchemy/verify_journey.py --gl --out /tmp/alchemy-book-qa --reload
```

第三组仅限明确授权并已安装本机模型时运行。第一条将测试文本和指定的短 WAV 发到本机服务。省略 `--wav` 则只测试两种文字配方。建议在第一次通过后停止专用推理服务再做回读。最后一条独立检查七句自然语言，记录形态附效命中、修正与木桩表现。模型和采样不同可能得到不同结果。

```sh
python3 -B tools/ai_alchemy/verify_journey.py --gl --out /tmp/alchemy-book-local --confirm-local --ollama gemma4:e2b --wav /绝对路径/合成语音.wav
python3 -B tools/ai_alchemy/verify_journey.py --gl --out /tmp/alchemy-book-local --reload
godot --headless --path . --script res://tests/ai_alchemy/model_bench.gd -- --migration-test --ai-qa-model-confirm --ai-qa-ollama=gemma4:e2b
```

要录制三份真实本机模型归档的木桩与战斗回放，设置 `AI_QA_REPLAY` 为上面含语音样本的测试目录，用相同编辑器执行以下命令。脚本核对旧档标记、来源、三招形态、战斗回执和收藏文件摘要，不会再次推理。

```sh
AI_QA_REPLAY=/tmp/alchemy-book-local godot --path . --rendering-method gl_compatibility --resolution 1280x720 --fixed-fps 24 --write-movie /tmp/alchemy-replay.avi --script res://tests/ai_alchemy/art/record_playback.gd -- --migration-test
```

### 原始模式与格雷弗德交接

在独立的测试用户目录和已导入的工程内使用同一版 Godot。首条命令需要图形环境，依次点击原始标题、魔法书、切回原始模式、新游戏，再按 Esc 打开序章暂停菜单，点击跳过和确认，检查灰驿堡实际加载、书页释放和三草靶存在。可选在测试目录预置 `ai_alchemy_qa_v1.json`，仅用上一候选的合成测试收藏副本，检查编成和文件摘要。测试不会接入模型。另两次步行测试复用[村庄的完整路线](../../../05_Art/ArtSource/HD2D/Greyford/README.md)，含听瀑台、碰撞、魔法弹、改键与指针交互。

```sh
godot --path . --resolution 1280x720 --audio-driver Dummy --script res://tests/ai_alchemy/book_journey.gd -- --migration-test --ai-qa-greyford --hd2d-art
for style in --hd2d-art --classic-art
do
  godot --headless --path . --fixed-fps 60 --script res://tests/greyford_riverside_smoke.gd -- --migration-test "$style"
done
```

### 私有候选打包

在独立的干净检出中按项目的 Windows Desktop 预设导出 `AlchemyGodot.exe` 和同名 PCK。准备官方 4.7.2 版本匹配的 Windows 与 Linux x86_64 发布模板、版本文件和引擎的 LICENSE.txt、COPYRIGHT.txt。用 [打包工具](../tools/ai_alchemy/pack_candidate.py)复核必需脚本、场景、资源、模板与禁止项，生成带隔离启动器、说明和校验表的压缩包。导出目录、许可证、模板和 ZIP 路径均在工程外。该脚本不上传、不签名、不发布。

```sh
godot --headless --path . --export-release "Windows Desktop" "$EXPORT/AlchemyGodot.exe"
python3 -B tools/ai_alchemy/pack_candidate.py --export "$EXPORT" --templates "$TEMPLATES" --godot-licenses "$LICENSES" --zip "$OUTPUT" --commit "$(git rev-parse HEAD)"
```

# AI 炼金的模型和语音

原始玩法和已归档的招式都可以离线运行。点主菜单右上角「AI 炼金」，在「连接魔法书」选择服务和模型，点「本次使用」。选择属性、施法条件与墨量，写下「沿脚下留一道火痕，烧伤追上来的敌人」。核对目的地，点「确认发送并炼制」。模型只能提交[配方字段](../scripts/ai_alchemy/protocol.gd)。[编译器](../scripts/ai_alchemy/compiler.gd)重新核算，预览中的结果才是实际招式。

| 选择 | 所需条件 | 会发出什么 |
| --- | --- | --- |
| 离线试配 | 无账号、无模型依赖 | 本地规则产生演示配方，不发请求、不转写 |
| 本机 Ollama | 运行本机推理服务，预先安装对应模型 | 把咒语、选项和规则发往 `127.0.0.1:11434`。选用转写时另发已确认的短录音 |
| OpenAI | 个人有权使用的 API 项目密钥和模型权限 | 把同类数据通过 HTTPS 发往 `api.openai.com`。转写、炼制和再次炼制分别计费 |

## 本机 Ollama

按 [Ollama 快速开始](https://docs.ollama.com/quickstart)安装，启动应用或运行 `ollama serve`。服务已启动时无需重复启动。以下命令用于准备一种同时支持咒语与语音的模型，首次下载需要联网和数 GB 磁盘空间。游戏不会替玩家下载、安装或启动服务。[模型说明](https://ollama.com/library/gemma4:e2b) · [语音接口](https://docs.ollama.com/api/audio-transcriptions)

```sh
ollama --version
ollama pull gemma4:e2b
ollama list
```

在书中选「本机 Ollama」，模型名与 `ollama list` 一致，例如 `gemma4:e2b`。纯文字模型也可尝试，但需要支持 [JSON Schema 格式输出](https://docs.ollama.com/capabilities/structured-outputs)。语音使用同一个模型，若提示不支持，请换能接收音频的模型或改用手输。

本机服务[不要求 API 密钥](https://docs.ollama.com/api/authentication)。请只使用自己控制的可信服务和本地模型，避免将服务开放给局域网。可按 [Ollama 本地 FAQ](https://docs.ollama.com/faq)在服务进程启动前设置 `OLLAMA_NO_CLOUD=1` 并重启服务。游戏固定连接回环地址，排除名称带 `cloud` 的模型，不发送 OpenAI 授权头。回环地址本身不能保证被用户配置的服务不会转发数据。

## OpenAI

仅在自己信任的桌面环境使用个人项目密钥。先到 [OpenAI API 控制台](https://platform.openai.com/api-keys)确认项目、使用权限和用量限制。填写本次使用的密钥，文本模型默认 `gpt-5.4-mini`，语音固定 `gpt-transcribe`。确认服务和费用后再发送。自有 API 项目独立计费，规则以实际账号为准。[快速开始](https://developers.openai.com/api/docs/quickstart) · [文本模型](https://developers.openai.com/api/docs/models/gpt-5.4-mini) · [转写模型](https://developers.openai.com/api/docs/models/gpt-transcribe) · [定价](https://developers.openai.com/api/docs/pricing)

- 密钥只用于授权请求，暂存在当前书页的进程内，切换成本机服务或离开书页会清除引用。不要把密钥填进模型名或咒语，不要分享密钥、保存含密钥的屏幕截图，或在联机调试、共享终端中输入密钥。发布方若代付，应在受控服务端管理凭据与限额，不能把开发者密钥交给玩家。[授权说明](https://developers.openai.com/api/reference/overview/) · [安全实践](https://developers.openai.com/api/docs/guides/production-best-practices)
- 游戏直接调用[官方 HTTP 接口](https://developers.openai.com/api/docs/libraries)，不需要安装 SDK 或命令行工具。没有读取浏览器 Cookie、ChatGPT、Codex 或 CLI 的登录会话。[使用 ChatGPT 计划的官方授权](https://developers.openai.com/siwc/token-sharing-open-source)另需符合资格的应用、授权流程和独立的推理权限，本候选未集成。
- 文本请求使用 `store: false`，这项设置不能承诺第三方零保留。不要录入个人隐私、第三方语音或凭据。实际数据使用与保留规则见 [OpenAI 的数据控制](https://developers.openai.com/api/docs/guides/your-data)。

## 语音与取消

1. 在「语音咒语」点「同意并录音」后开始说话，点「停止录音」或等到 12 秒自动停止。切出应用会丢弃进行中的录音。游戏只在录音期间临时开启输入，结束后恢复原设置，不将录音写入存档。
2. 也可主动选择自己的 WAV 文件。两种路线仅接受 0.25 至 12 秒、8 至 48 kHz、16 位 PCM、单声道或双声道音频。导入会去掉原文件名和附加标签，重新封装实际音频帧。
3. 核对时长和目的地。点「确认发送并转写」后才发送，识别结果会替换输入框里的文字。先校对同音字、对象和触发条件，再决定是否炼制。发送前可点「取消并清除」。发送后取消会停止本机等待，已到达服务的请求可能仍会处理或计费。
4. 录音设备受限时请检查系统权限。Windows 的 WASAPI 与 Linux 的 PulseAudio 可使用 [Godot 4.7 的输入流](https://docs.godotengine.org/en/4.7/classes/class_audioserver.html#class-audioserver-method-set-input-device-active)，系统拒绝权限也可能只返回[静音](https://docs.godotengine.org/en/4.7/classes/class_projectsettings.html#class-projectsettings-property-audio-driver-enable-input)。可随时改为手输。Windows 也可以自行在输入框按 `Win + H` 调用[系统语音键入](https://support.microsoft.com/zh-cn/accessibility/windows/use-voice-typing-to-talk-instead-of-type-on-your-pc)，该功能独立使用[微软在线识别](https://support.microsoft.com/en-us/windows/privacy/speech-voice-activation-inking-typing-and-privacy)，受操作系统权限控制。

## 失败处理

| 提示 | 可采取的操作 |
| --- | --- |
| 连接失败或超时 | 检查本机服务、模型是否加载完成，或检查网络与证书。客户端不自动重试，也不自动把本机请求改发给云端 |
| 拒绝访问、无权限或额度不足 | 核对自己的 API 项目及模型权限。服务忙时稍后手动重试 |
| 无模型、结构或语音不支持 | 核对模型名称和服务版本。文本、音频能力分别验证 |
| 回答不完整、超限、格式错误或不支持某机制 | 缩小愿望，改用书中可选机制。未通过验证的内容不进入战斗或归档 |

## 接口与验证

[请求模块](../scripts/ai_alchemy/network/provider.gd)使用 Godot [HTTPRequest](https://docs.godotengine.org/en/4.7/classes/class_httprequest.html)，单个工房同时仅允许一个请求。禁止跳转、服务自定义 URL 和隐式重试。OpenAI 超时 90 秒，Ollama 超时 180 秒。响应体上限 96 KiB，配方文本上限 4 KiB，转写上限 240 字。除了本地静态错误说明和 HTTP 状态码，服务的错误信息、请求头和原始响应均不写入日志。

- [Responses](https://developers.openai.com/api/reference/resources/responses/methods/create) 使用 `POST /v1/responses`、非流式 `text.format`、[严格 JSON Schema](https://developers.openai.com/api/docs/guides/structured-outputs)，只读已完成的 assistant 消息。拒绝、截断、模型工具请求和非预期类型均作失败处理。
- [Ollama Chat](https://docs.ollama.com/api/chat) 使用 `POST /api/chat`、`stream: false`、`think: false` 及相同的 `format` 规则，仅取完成消息的内容。
- [录音](../scripts/ai_alchemy/network/voice.gd)和 [WAV 检查](../scripts/ai_alchemy/network/wav.gd)与网络分离。两家转写接口均使用 `POST /v1/audio/transcriptions`，以 multipart 提交 `model` 和 `file`，只回填 `text`。[OpenAI 文件转写](https://developers.openai.com/api/docs/guides/speech-to-text) · [Ollama 文件转写](https://docs.ollama.com/api/audio-transcriptions)

按[测试与验证](测试与验证.md)准备隔离用户目录，从 Godot 工程根目录执行。此项测试只使用独立临时回环端口、合成 PCM 与模拟设备。不会占用玩家的 Ollama 端口、联网调用外部服务或打开实际麦克风。

```sh
godot --headless --path . --script res://tests/ai_alchemy/network/provider_smoke.gd -- --migration-test
```

检查退出码为 0、`AI_NETWORK` 摘要中 `failures=0` 且没有脚本错误。测试覆盖请求内容、鉴权边界、重定向、拒绝与超时、重试与过期回调、错误字段类型、异常编码、录音授权/失焦/取消、静音和文件大小限制。真实账号的联网权限、实际费用和硬件录音效果须各自单独验证。

### 本候选的接入验证

- 在独立 Godot 4.7.2 工程跑上述测试。用 Python OpenAI 3.76.1 和 Ollama 0.6.5 的模拟传输对照请求。OpenAI 文本 JSON、转写字段和 WAV 字节相同，Ollama 文本请求只差 SDK 附加的空工具数组。未调用 OpenAI 付费接口。
- 在云端独立的回环端口运行 Ollama 0.40.25，禁用云端模型。测试替身只替换请求端口。使用 [Docker 的 Gemma 4 E2B](https://hub.docker.com/r/ai/gemma4) 中的 [Q4_K_M 权重](https://huggingface.co/unsloth/gemma-4-E2B-it-GGUF) 和 F16 投影，按 [Apache 2.0](https://ai.google.dev/gemma/docs/gemma_4_license) 许可仅用于测试。将 [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M) 与 [sherpa-onnx](https://k2-fsa.github.io/sherpa/onnx/tts/all/Chinese-English/kokoro-multi-lang-v1_0.html) 离线合成的「我想要一个可以恢复生命的魔法阵」分别经 WAV 导入、PulseAudio 虚拟输入送入 Godot。两次都得到完整中文，录音后输入开关恢复原值。
- 同批样本中「我想发射一个火球」识别为「我想發射一個火球」，部分含「击中」「闪避」的录音出现同音误识。因此转写后保留人工校对步骤。合成样本无法代表真实口音和噪声环境。测试模型、语音和推理服务均不随游戏分发。

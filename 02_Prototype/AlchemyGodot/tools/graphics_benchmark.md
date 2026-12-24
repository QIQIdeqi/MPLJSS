# 无垠边野 · 画质档位基准

目标是验证 **Windows 实体低配机、1280×720、流畅档**，不是用开发机的均值替代最低配置。首轮建议选 Intel UHD 620 / 双通道 8 GB 或相近核显作为候选下限，记录实际处理器、内存通道、GPU 和驱动；这是待验证的目标，不是已支持配置。

## 一次跑完三轮

使用 Godot 4.7.2 Standard 完成资源导入，关闭编辑器。在 `02_Prototype/AlchemyGodot` 执行下面的 PowerShell 命令（`godot` 指向 Godot 的 console 可执行文件）。接好电源，关闭驱动强制同步，保持游戏窗口在前台，不滚轮、不操作输入，不最小化。脚本强制要求 `--migration-test`，不读写正式进度或正式设置。

```powershell
$out = Join-Path $env:TEMP ("wilds-{0:yyyyMMdd-HHmmss}.json" -f (Get-Date))
godot --path . --resolution 1280x720 --script res://tools/graphics_benchmark.gd -- --migration-test --preset=low --rounds=3 --warmup=5 --seconds=30 "--output=$out"
if ($LASTEXITCODE -ne 0 -or !(Test-Path $out)) { throw "本次基准未完成" }
$r = Get-Content -Raw -Encoding UTF8 $out | ConvertFrom-Json
$r.results | Select-Object round,preset,scenario,samples,avg_fps,@{n='P95_ms';e={$_.frame_ms.p95}},low_1pct_fps
$r.target_60fps
```

- `--preset=low|medium|high|all`：流畅、均衡、标准（原画质）或全部。全部档位每轮轮换顺序，默认跑 1 轮，可指定 1 至 3 轮。
- `--suite=all|combat|stream`：默认全部。单测稳定野外与密集事件用 combat；只测跨区加载用 stream。只有完整套件能进入性能判定。
- 默认预热 5 秒且至少绘制 5 帧、模拟 15 个物理步，每场采集 20 秒。两项时长各至少 1 秒，合计不超过 75 秒。跨区若未完成会自动延长，额外超过 90 秒直接失败。测试不接受 headless 或固定帧率。
- 报告保留 API、设备、Godot 版本、驱动后端、窗口和场景实际尺寸、渲染比例、物理步数、抽样帧数。省略输出参数写到 `user://graphics_benchmark.json`；同名覆盖，请以本次 BENCHMARK 路径和退出码为准。

## 场景和口径

固定正式选关场景 `scenes/levels/greyford_wilds.tscn`、种子 26、10 级、默认镜头、日间雨天。关卡初始预建不计时，预热后开始采集。

1. **野外**：首块第一个事件点，主角在中心左右 48 px 往返，每周期 4 个模拟秒。
2. **密集事件**先触发真实 WAVES 事件并核对首波与当前预算。V0.2.20 的 10 级首波为 8 只，低于本测试要求的 16 只。测试脚本调用原有编队和落点逻辑，提前叠加预算中的第二组 10 只，形成 18 只的受控压力场景。单独记录首波和叠加数，不改变游戏里消灭上一波再出下一波的规则。测试期间不再刷普通怪，保留 AI、寻路、自动攻击、HUD 和渲染，保护主角与怪物避免死亡改变负载。怪量漂移、画质档位错误、未推进物理或未发生绘制时中止。
3. **流式跨区**：重建场景，以导航格可通行路径按 240 逻辑像素/模拟秒移动测试角色，穿过东侧接口再折返。邻块不能预先挂载，走正常异步生成和场景挂载流程。记录地表首次挂载帧、首次跨界帧、完整美术挂载状态和最慢帧。刻意屏蔽刷怪，借此隔离视野和流式负载。此项直接驱动位置，不替代真实碰撞步行验收。

`frame_ms` 是相邻 frame_post_draw 墙钟间隔，包含引擎提交及可能的阻塞，不是 GPU 单独耗时。均帧率 = 1000 / 平均帧时；P50、P95、P99 为最近上秩；1% low = 1000 / 最慢向上取整 1% 帧的平均毫秒数。draw_calls 来自引擎监视器；physics_monitor_ms 和 process_monitor_ms 会重复、滞后，不能当作独立逐帧 CPU 采样。留意高负荷下物理补步上限；short_sample 指不足 100 帧，不足以推断稳定尾帧。

每场的 `raw` 保留按采集顺序排列的帧时、绘制调用、提交图元、渲染对象、累计物理步、角色坐标、节点、对象、静态内存、显存及纹理与缓冲区用量。内存单位为字节。`warmup_ms` 单列准备阶段的耗时，第一项从进入该测试场景的采样函数开始计时。`over_16_67` 和 `over_33_3` 为超过相应毫秒阈值的帧数。保留完整启动命令和输出日志。引擎可能消费启动参数，即使脚本通过时钟检查，带 `--fixed-fps` 的命令仍只用于逻辑与画面对照。

**放行条件**：每轮三场各至少 20 秒、1,000 帧，均值 ≥60 FPS，P95 ≤16.67 ms，1% low ≥50 FPS。实测分辨率与档位一致，关闭帧率上限和 VSync。缺场景、非 Windows、已知软件渲染、短样本均不得报告通过。三轮全部通过后还应核对确为目标机器，在实际发行版补测冷启动、村庄雨夜、跨区战斗、Boss 连续技能和奖励结算；脚本不为硬件型号或真人手感背书。不同后端、分辨率或硬件不能直接混算。

# HD-2D 美术制作与实机复核

[视觉基准](../../../00_Doc/关卡/场景与美术.md) · [生成原稿与选稿依据](../../../05_Art/ArtSource/HD2D/README.md) · [战斗关卡接入](../scripts/hd2d/regions/README.md) · [特效接入](../scripts/hd2d/combat/README.md) · [本轮记录](../../../04_工具与协作/AgentTeam/2026-12-15_HD2D美术升级验收.md)

## 先看成品

用 Godot 4.7.2 Standard 打开本目录的上一级。正式流程从 [主菜单](../scenes/menu.tscn) 进入[格雷弗德](../scenes/levels/village_greyford.tscn)。第一次启动使用体素画面。主菜单右下角可切换整套表现，偏好保存在游戏设置的 `presentation/hd2d`。不同方案共用进度、场景、碰撞和数值。切换时不重开剧情、不重置配音与存档。命令行 `-- --classic-art` 与 `-- --hd2d-art` 各自强制本次会话，按钮隐藏，偏好保持原值。

[ArtDirection](../scripts/hd2d/art_direction.gd) 是运行态选择入口。复用旧数据中的立绘、画刷和道具路径，仅在显示时按 ID 或完整资源路径映射。自定义内容未收录时沿用作者提供的图。体素和经典两种版本都做资源包验证。共用的瓶徽、预取、导入修复与构建依赖一并生效，原始策划输入仍可回到基线核对。

## 开始制作

下列命令在 `02_Prototype/AlchemyGodot` 执行，使用 PowerShell 7、Godot 4.7.2 控制台程序、Python 3.10 以上。模型构建需要 NumPy，日常运行与看图不需要 Python。原稿和成品都保存在项目中，首次运行只需正常导入。用专门的终端做测试，另开终端启动正常游戏。临时目录优先使用本机的 `G:\codexwork\godot-qa`，不可用时选择系统临时目录。以下路径仅作用于当前终端及子进程。

```powershell
$godot = (Get-Command godot).Source  # 或指定 Godot 4.7.2 控制台 exe 的绝对路径
$base = if (Test-Path 'G:/codexwork') { 'G:/codexwork/godot-qa' } else { $env:TEMP }
$qa = Join-Path $base ('HD2D-' + [Guid]::NewGuid().ToString('N'))
$env:APPDATA = "$qa/profile"
$env:LOCALAPPDATA = "$qa/local"
New-Item -ItemType Directory -Force $env:APPDATA,$env:LOCALAPPDATA | Out-Null
& $godot --headless --path . --import
```

### 体素资产

| 目录 | 离线模型入口 | 运行态 |
|---|---|---|
| [common](../art/hd2d/models/common) | [common.py](../tools/hd2d/common.py) | 19 件通用树木、花卉、木作、灯与石料 |
| [village](../art/hd2d/models/village) | [village.py](../tools/hd2d/village.py)、[民居](../tools/hd2d/village_arch.py)、[功能建筑](../tools/hd2d/village_shops.py) | 43 件，按[村庄装配](../scripts/hd2d/village/scenery.gd)和[药房](../scripts/hd2d/village/apothecary.gd)的枢轴及插槽组合 |
| [greyford](../art/hd2d/models/greyford) | [greyford.py](../tools/hd2d/greyford.py)、[原建筑细节](../tools/hd2d/greyford_roofs.py) | 30 件河岸、集市、果园及练习院物件。两种画面共用[空间布局](../scripts/hd2d/village/riverside_layout.gd)，见[两桥之间](../../../05_Art/ArtSource/HD2D/Greyford/README.md) |
| [regions](../art/hd2d/models/regions) | [regions.py](../tools/hd2d/regions.py)、[采集物](../tools/hd2d/gathering.py) | 57 件，其中 49 件由[主题清单](../scripts/hd2d/regions/catalog.gd)选择，8 件绑定材料 ID。区域、普通关、首领和试炼场共用 |

1. 用 [Model](../tools/hd2d/voxel.py) 的 `cell`、`box`、`line`、`ellipsoid`、`paste` 落到整数网格。Y 轴向上，+Z 朝前景。100 个游戏像素对应 1 米。默认格宽 0.025 米，小件可选更小格宽。原点为脚底、桥头或转轴，模型层再做旋转与缩放。启用 `socket` 的点按网格单位填写，导出时换算为局部米制坐标。灯心和烟口跟随实例变换。
2. 用六位 sRGB 颜色指定材质。普通、金属 `+`、植被 `~`、发光 `!` 对应四种顶点 Alpha 编码。透明度另由组显隐控制。烘焙去掉内部面，仅在材质、环境遮蔽和露天条件一致时合并共面矩形。UV.x 储存接缝明暗，UV.y 记录顶面是否暴露在天空下。CUSTOM0 记录到四条外凸边的距离，材质据此处理掠光和远景衰减。
3. [Python 烘焙](../tools/hd2d/bake.py) 输出临时 `.meshdata`、`.cells` 与 `catalog.json`。勾选 `shadow_shell` 的模型另有临时 `.caster`，从同一组实心格去除色彩分缝生成，作为仅投影子网格随外观挂载。[Godot 转换器](../tools/hd2d/bake.gd) 将它们写进同一份带遮挡数据的单表面压缩 ArrayMesh。运行时只取 `art/hd2d/models/组名/模型名.res`，缓存网格与材质。保持相同的 ID，避免旧关卡或预览缺件。
4. 只将可见外观放入[整组遮挡](../scripts/projected_scenery/mesh_occluder.gd)。用 [solid_grid](../scripts/hd2d/solid_grid.gd) 对局部压缩体素逐格求交，非体素网格保留三角形查询。烟、轮子、支座与对应建筑共享显隐进度。桥栏成组淡出，桥面、静态投影、碰撞和室内剖视相互独立。原画切片仍按原图透明区域处理。避免使用整块包围盒直接决定淡出。

```powershell
python -B tools/hd2d/bake.py "$qa/mesh" common village greyford regions
if ($LASTEXITCODE) { throw '模型生成失败' }
& $godot --headless --path . --script res://tools/hd2d/bake.gd -- "$qa/mesh"
if ($LASTEXITCODE) { throw '网格转换失败' }
& $godot --headless --path . --script res://tests/hd2d_solid_grid_smoke.gd -- --migration-test --hd2d-art
```

只改一件时，将第一行改为 `python -B tools/hd2d/bake.py "$qa/mesh" village --only village/interior`。可多次传入 `--only`。以本次目录新生成的清单为准。为防止遗漏，文件名重复或找不到指定模型会终止生成。更新模型后重开测试进程，检查灯位、门洞、接地与近景剪影。

### 人物、道具与图标

主菜单、村庄和战斗统一取 [莉莉塔的原版动作图集](../art/lilita_motion/sprite_gen_sheet.png)，入口为 [Lilita.SHEET](../scripts/lilita.gd)。下表中的 HD 主角图集仍保留作美术原稿。居民、怪物和首领继续使用各自的 HD 映射。

完整的像素修正、留白、脚点和色阶规则见各组原稿。只需重烘焙改过的组，最后统一导入。普通角色帧表与首领帧表独立，左向镜像和事件帧沿用游戏中实际的映射。

| 原稿 | 运行规格 | 绑定入口 |
|---|---|---|
| [莉莉塔、NPC、七类怪、五名首领及训练靶](../../../05_Art/ArtSource/HD2D/Characters/README.md) | 30 张图集，383 个有效帧。主角和居民 160 × 112，杂兵 96 × 96，首领 128 × 128，最近邻、无 mipmap | [character_art](../scripts/hd2d/character_art.gd) |
| [工房材料与器具](../../../05_Art/ArtSource/HD2D/Alchemy/README.md) | 16 份材料、12 个器具、托盘、炉体、台面。材料与掉落同源 | [alchemy_art](../scripts/hd2d/alchemy_art.gd) |
| [技能图谱](../../../05_Art/ArtSource/HD2D/Spells/README.md)和[符文](../../../05_Art/ArtSource/HD2D/Runes/README.md) | 48 枚技能、32 枚符文、独立普攻图。未发现时仍遵守原有保密状态 | [spell_icons](../scripts/hd2d/spell_icons.gd) 与 [rune_icons](../scripts/hd2d/rune_icons.gd) |
| [对话与瓶徽](../../../05_Art/ArtSource/HD2D/README.md) | 4 个 120 × 120 头像和 192 × 192 瓶徽。主标题与铜炉大图保存在 [UI](../art/hd2d/ui) | [对话](../scripts/village_dialogue_panel.gd)、[主菜单](../scripts/hd2d/title.gd)、[章节过渡](../scripts/hd2d/chapter_mark.gd) |

```powershell
foreach ($job in 'characters/bake_cast','alchemy/bake_workbench','spells/bake_spells','runes/bake_runes','bake_portraits','bake_emblem') {
    & $godot --headless --path . --script "res://tools/hd2d/$job.gd" -- --migration-test
    if ($LASTEXITCODE) { throw "烘焙失败 $job" }
}
& $godot --headless --path . --import
```

P00 插图保留叙事排线和点色，纸页、翻页、字幕和操作层由 [book](../scripts/hd2d/book) 处理。天赋、地图、出战、战报与 HUD 读取各自的玩法数据，采用[共用配色与控件](../scripts/hd2d/folio.gd)。地图以地格为坐标来源。六张地区预览按[地区说明](../scripts/hd2d/regions/README.md)用独立的 1280 × 720 场景净图烘焙。不要拿画册中的 1080p 截图直接套用预览裁切坐标。

### 光照、相机与质量设置

白天户外压低直射和镜面高光，补足树荫里的环境光。积雪会进一步降低曝光，闪电只收低峰值。调色随室外可见度和灯光渐变，在入室和入夜时淡出。验收时对照井边、边野草地、雪地和夜间灯下的同一机位，同时检查角色轮廓与敌方预警。

- [户外光照](../scripts/hd2d/outdoor_light.gd) 接收原有时间、天气和室外可见度。斜射主光配冷色环境反弹，角色独享补光层。灯心自发光与真实的窗外暖光分开。进入夜晚时人物补光上升，战场对主光和环境光设有最低强度。脚底接触影保持水平。全局着色器输入 `hd2d_weather`、`hd2d_air`、`hd2d_sun` 分别传递积雪湿度、雨量云层和太阳方向等数据。
- [六地光色](../scripts/hd2d/regional_air.gd) 的数组顺序与 `surface` 一致，索引 5 用于边野。材质、雾色、随风漂浮物分开调。先在晴天核对明暗，再看雨雪、闪电、傍晚和夜间。动态雨纹随降雨消退，石面稍后干燥，屋檐下保持原色。室内单独控制受天气影响的比例。
- [体素材质](../shaders/hd2d/voxel.gdshaderinc) 使用烘焙遮蔽、边缘法线和随时间移动的云影。ACES 在三维视图内工作，游戏文字保留独立对比度。[世界视口](../scripts/hd2d/world_frame.gd) 按去除黑边后的窗口区域取像素，HUD、鼠标、追踪与投影仍走逻辑坐标。
- [全局预算](../scripts/settings/quality_profile.gd) 控制三维渲染比例和附属细节。标准、均衡、流畅为 100%、85%、70%。标准档开启 2× MSAA，Forward+ 下可用体积雾。均衡档保留抗暗角的环境补光、景深与 SSAO，流畅档降低草木、灯光、粒子和倒影负担。用户自定义选项优先。画质不能影响敌人数量、碰撞、地形、预警范围、奖励和玩法随机数。

## 回归、打包与画册

基础回归清单见[测试与验证](测试与验证.md)。用两套画面分别跑正式菜单、V01/V02 交互、进出药房、出战和回村。程序化测试显式传 `--region-sweep`。录制和性能采样分开运行。工房试玩会写独立的试玩进度，必须放在隔离的测试目录。日常技能测试只用 1 级，组合技的组成技能与所配符文也只用 1 级。

```powershell
& $godot --headless --path . --script res://tests/hd2d_menu_smoke.gd -- --migration-test --cancel-stress
& $godot --headless --path . --script res://tests/hd2d_regions_smoke.gd -- --migration-test --hd2d-art --region-sweep
& $godot --headless --path . --script res://tests/hd2d_regions_smoke.gd -- --migration-test --classic-art --region-sweep
```

[画册采集器](../tools/hd2d/capture.py) 使用同一版本引擎，在工程外的新目录创建隔离配置，串行运行 22 个场景测试进程，生成 `checks.json`、原帧、日志和 `Review/index.html`。可在首次导入后直接针对工程执行，或传入已导出并解压的 Windows PCK。外部测试脚本通过 Godot 控制台版加载，正式包不附带测试脚本。画册收录 15 类、186 对相同取景或相同操作状态的画面，精选页复用其中 19 对。支持左右键翻页、1/2/3 改显示方式和 F 全屏。地区净图中体素版按显示区域取样，经典版按原 720p 内部视口取样，原图尺寸在画册中标明。

```powershell
# 选择工程或包中的一种。输出目录每轮独立。
python -B tools/hd2d/capture.py $godot "$qa/from-source"
$pack = (Resolve-Path '../../03_Build/Previews/HD2D-20261215/Play/AlchemyGodot.pck').Path
python -B tools/hd2d/capture.py $godot "$qa/from-package" --pack $pack
# 仅更新标题或排列，可从保留的帧目录重新组装。
python -B tools/hd2d/review.py "$qa/from-package/frames" "$qa/another-review"
```

[采集物用例](../tests/hd2d_gathering_smoke.gd) 用两处临近采集点验证按键提示、受遮挡位置与掉落。[交锋用例](../tests/hd2d_crowd_review.gd) 把五个普通关和边野各跑 1,800 个固定步长。每 10 秒补入敌人，恢复玩家生命、保持等级为 1，实测走位、闪避、技能、受击与掉落的组合表现。两套美术用相同输入，读取关卡自己的地形与遭遇。不用于统计实时帧率或判断难度。

[图版生成](../tools/hd2d/review.py) 校验每个源 PNG 的比例和复制前后的 SHA-256，按原文件呈现，离线打开时不访问存档。切图、对照与全屏均在本地执行。正式流程使用固定种子、场景传送与内存进度。技能、序章、地图、战报等专项测试直接设置演示状态。要评价实际任务衔接、按键手感、实时音效和读招难度，仍须在试玩版完整游玩。

[Windows 导出](导出与打包.md) 后运行 [verify_pack.py](../tools/hd2d/verify_pack.py)，逐项校验 PCK 的索引、内容校验和、两套资源与排除清单。Windows 验收包还要按[着色器预热](导出与打包.md#Windows-着色器预热)从原始包的隔离采集中整理 D3D12 中间代码，生成新的 PCK。完整包另核实压缩包与解压文件的 SHA-256。性能测试使用未锁帧的真实渲染器，取消 `HD_FRAMES` 环境变量，避免 PNG 编码干扰时间采样。

```powershell
$env:HD_FRAMES = $null
$env:HD_QUALITY = '2'  # 0 流畅，1 均衡，2 标准
foreach ($test in 'hd2d_frame_profile','hd2d_stream_motion') {
    $driver = (Resolve-Path "tests/$test.gd").Path
    Push-Location -LiteralPath (Split-Path $pack)
    try {
        & $godot --main-pack $pack --audio-driver Dummy --disable-vsync --script $driver -- --migration-test --hd2d-art --full-hd
        if ($LASTEXITCODE) { throw "性能采样失败 $test" }
    } finally {
        Pop-Location
    }
}
```

固定机位预热 84 帧后采集 240 帧，报告帧间隔分位数。移动测试冻结战斗推进，按真实通行格在边野双向过界，保留天气、相机、区块流送和遮挡更新。结果包含 CPU 与 GPU 协作下的帧间隔。比较时注明显卡、渲染器、内部尺寸、档位、种子和是否预热。

## 录制实机导览

[短片脚本](../tests/hd2d_tour.gd) 从游戏包打开主菜单，控制镜头与角色行程。村庄和过桥镜头分别按物理碰撞和边野通行查询逐步检查。出战、技能和首领镜头使用关卡本身的过程，部分场景隐藏界面。脚本在内存里跳过序章、准备对话进度和工房材料，固定种子、预置首领起手并压缩昼夜。沿西阶入室和边野穿峡谷使用指定路线。无垠边野暂停遇敌推进，逐帧更新环境与视图。片头的“脚本导览”、取景地、转场等由采集脚本显示。

沿用上文隔离目录和已导出的 `$pack`。工作目录用解压目录，避免控制台程序访问开发工程里的编辑器插件。完整采集写 4,140 张 1920 × 1080 JPEG 到未使用的绝对路径。可先用另一目录，在参数末尾加 `--tour-proof` 仅保存 138 张 720p 校样。任一碰撞、试验等级或存图错误都应先查明原因。

```powershell
$tour = (Resolve-Path 'tests/hd2d_tour.gd').Path
$env:HD_FILM = "$qa/tour"
Push-Location -LiteralPath (Split-Path $pack)
try {
    & $godot --main-pack $pack --fixed-fps 60 --disable-vsync --audio-driver Dummy --quit-after 15000 --script $tour -- --migration-test --hd2d-art
    if ($LASTEXITCODE) { throw '录制失败' }
} finally {
    Pop-Location
}
# 需要带 libx264 和 AAC 的 FFmpeg。FFmpeg 只用于本地编码。
& ./tools/hd2d/encode_tour.ps1 -Frames $env:HD_FILM -Output "$qa/Greyford-HD2D.mp4"
python -B tools/hd2d/review.py "$qa/from-package/frames" "$qa/Review" --film "$qa/Greyford-HD2D.mp4"
```

[编码脚本](../tools/hd2d/encode_tour.ps1) 按 60 Hz 整帧写入章节，用工程 `Music_Menu`、`Music_Village`、`Music_Field` 和 `Music_Boss` 重新剪配背景音乐，保留相邻曲间的交叉淡化。成片不包含实时环境声、音效和对白。生成后对视频和音频执行完整解码检查。固定步长录像只用来检查画面，性能读数应来自上文的独立计时。

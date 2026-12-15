# 战斗场景体素资源接入

制作依据见[美术手册](../../../../../00_Doc/美术/HD2D/Art_Bible.md)。[catalog.gd](catalog.gd) 是场景装配和[关卡检查](../../../tests/hd2d_regions_smoke.gd)共同读取的清单。普通关与首领场都从 [levels/catalog.tres](../../../levels/catalog.tres) 取得同一地区的 `theme_id`。

## 生成器决定什么

| 来源 | 读取的数据 | 美术适配 |
|---|---|---|
| [地图编辑器](../../../addons/level_layout/map_preview.gd) 与 [LevelLayout](../../level_layout.gd) | 画刷纹理、生成后坐标、抖动后的尺寸、草地标记 | 编辑器保留二维布局、锚点、通行与锁格预览。运行时按纹理完整路径查角色和地区变体。新增的未登记画刷会继续显示自定义纹理。 |
| [无限关卡](../../infinite_field_layout.gd) | `chunk_seed`、地格和道具 | 每个对象归属于原区块，移除时一并注销遮挡组。相机外扩地表只取地格，不另生一次道具。 |
| [边野](../../expedition_rebuild/terrain_chunk_v5.gd) | 112 × 112 格、每格 24 像素，读取 `open`、`gorge`、`bridge`、`bridge_axis` 与[连续地形高差](../../expedition_rebuild/macro_relief_v5.gd) | [relief.gd](relief.gd) 在工作线程组装外露面和岸线采样，主线程分批挂载。[wilds.gd](wilds.gd) 按真实桥宽切板，栏杆只沿相邻深谷布置。古树、行路道具、猎门和首领场读原标记。 |

美术层不改通路、物件数量、碰撞、组合技能、战斗事件或敌人生成。装饰变体通过 `stamp(区块种子, 世界像素锚点, 角色键)` 固定到 1/16 像素。专用随机数生成器只取视觉种子。选款不依赖相机、帧号、节点顺序或玩法随机数。区块首帧、逐帧挂载和重新进入使用同一组规则。

## 新增一件美术资源

1. 在 [regions.py](../../../tools/hd2d/regions.py) 中用 `Model` 建模，并在 `models()` 添加唯一的 `regions/英文小写名`。通用件优先引用 `common/`。Y 向上，+Z 朝镜头，原点在接地中心。长栅栏和墙沿 X 轴。100 游戏像素等于 1 米，常用格宽 0.025 米。桥板顶面为 Y=0，桥柱和桥梁以桥面为连接枢轴。色值取 sRGB，后缀 `+`、`~`、`!` 分别表示金属、植被和发光。
2. 在 `BRUSHES` 注册画刷完整路径。在 `FIT` 指定占用尺寸与旋转上限。X 和 Z 取画刷**生成后宽度**的倍数，Y 取生成后高度的倍数，X 或 Z 为 0 时跟随原模型比例。每件带碰撞的道具要核对其地脚和编辑器碰撞矩形。只让冠叶等上部轮廓向邻格伸出。
3. 地区固定件写入 `DEFAULT_MODELS`。可选变体按稳定顺序写入 `THEMES` 对应角色的数组，重复项增加该款出现频率。首领场北缘地标取 `landmark`，左右陪景取 `wings`，栏杆间的灯座、标牌和花盆取 `marker`，墙脚取 `accent`，草地低花取 `verge`。仅增美术变体时保持原画刷及布局资源不变。
4. 新增边野行路道具时，以 [plain_dressing_v5.gd](../../expedition_rebuild/plain_dressing_v5.gd) 的 `kind` 为 `TRAIL` 键，填入模型 ID、标准长度和高度。装配器按 `bounds`、`vertical` 求真实分段宽度，每段独立采样地脚。组合物件将所有网格放在同一锚点下，注册一次整组淡出。检查实际高度、遮挡恢复和固定投影。
5. 地表通过 `ground_weights` 映射。RGB 分别代表草、土、铺石的线性权重，A>0 选择用户自定义图层。地区材质索引必须与 [regions_field.gdshader](../../../shaders/hd2d/regions_field.gdshader) 同步。沿世界 XZ 采样，区块边缘保持相位。坡面、角色落脚、事件和桥面共用 [terrain_surface_v5.gd](../../expedition_rebuild/terrain_surface_v5.gd) 的高度约定。
6. 边野的回骨商道货车、三隘营地帐亭和引援古垒哨楼使用 `OUTPOSTS`。每个地区依次填主景和两件陪景，每项由模型 ID、米制宽高深、相对目标的格数偏移组成。商道沿生成器返回的道路节点放样，院堡围绕事件中枢和三个据点放样。每个候选必须避让已有树木和地标，且 5 × 5 格基座全部为封闭岩石。基座边长 1.20 米，考虑微小转角后仍须容纳地脚。无合格位置则跳过，严禁改写通行格为装饰让位。相邻 26 格内的重复货物按 `POST_VARIANTS` 列表换款。院场的八角地砖、镶边和无草区共用真实事件半径。

## 地区布景与落地杂物

每个主题用 `stands` 指定首领场北缘左右两个展示件及高度。试炼场单独保留练习布置。`scatter` 是铺石或场心已有低矮画刷的替代模型。控制顶面在 0.009 至 0.012 米之间，低于 0.014 米的事件投影面。普通关和首领场使用同一套模型索引。新增场景不允许复用别处的关卡种子覆盖原关卡。

| 主题 | 北缘细节 | 路面细节 |
|---|---|---|
| 格雷弗德外围 | `harvest_fair`、`hay` | 麦糠 `chaff` |
| 旧商路 | `cloth_stall`、`caravan` | 木片 `chips` |
| 贵族庄园 | 双侧 `rose_arbor` | 花瓣 `petals` |
| 朝圣路 | 双侧 `votives` | 松针 `needles` |
| 王都下城 | 双侧 `royal_standard` | 落叶 `leaves` |

地面纹章由 [court_inlay.gdshaderinc](../../../shaders/hd2d/court_inlay.gdshaderinc) 统一绘制，场地边缘的 [court_boundary.gdshader](../../../shaders/hd2d/court_boundary.gdshader) 使用实际限行边界。高饱和暖色留给蓄力预警，常驻装饰各自检查夜间与雪地。具体播放与合批限制见[战斗特效说明](../combat/README.md)。

## 边野细部

- [地区清单](catalog.gd) 的 `DECK`、`GROUND_COVER`、`CAP_TREES`、`CAP_RUINS` 按稳定顺序维护。桥板三种表面共用 1.44 × 0.24 米外框，最高点为 Y=0。木纹、榫钉与磨损由款式和半周转向组合。柱脚、绳箍、木栏共用一个遮挡组。
- [边野装配](wilds.gd) 在工作线程按固定种子生成低矮植被，每簇五个候选位置。中心取蕨叶或灌木，外围点缀野花和碎石，避让出生点、通路、水面、桥板、事件与行路道具。每块最多 190 个候选，按环境画质抽稀后合批。水岸在闭侧采样，河道配香蒲和湿石，断谷保留石沿。
- [地形外壳](relief.gd) 在原地标和树群预留空间后，按分散顺序筛选最多 16 个封闭高台。5 × 5 格必须全为岩石，并与邻近地标保持间距。仅修平这 25 个禁行格的渲染顶面。矮松和遗墙逐件挂载，各有独立遮挡组。
- [边野地表](../../../shaders/hd2d/regions_wilds.gdshader) 按生成器输出的中枢与三个据点计算局部镶纹。三隘营地为斜铺赭石砖、织带与菱形纹，引援古垒为冷灰长石、垛口与四向短矛纹。地表草斑、湿岸与石面风化按世界坐标采样。

## 性能与回归

每个款式离线合并相邻同材质外露面，烘成一份单表面 ArrayMesh。高物件共用网格和常规材质，各自保留整组遮挡状态和稳定投影。低花草、浅砾、远林及桥板按区块与模型合批，不为每根草或单个体素创建节点。可交互草沿用原画刷开关和质量设置。画质裁减只影响附属装饰。路径中低砾的顶面低于事件圈。

[合批规则](props.gd)以模型 ID 和所属区块为单位。边野低矮植被同款达到 22 件时，按世界 XZ 坐标向下取整分桶，桶宽是区块边长的三分之一，即 8.96 米。负坐标也取 floor，保证越过原点时裁剪范围连续。少量同款、桥板和独立遮挡物保持原批次。物件卸载时整组释放。

每件实体同时烘焙 `.cells` 位图和网格。[网格遮挡](../../projected_scenery/mesh_occluder.gd)先裁剪到局部包围盒，再沿实际体素逐格检查。原画切片仍按透明轮廓判断，可见的非体素网格走三角形检测。头部、肩部、腰部和下摆在同一帧内取样，每棵树分别判断，组内共享透明进度。镜头贴近庄园前排时，前后两棵树可能分别盖住头和裙摆。截图测试还沿主角实际倾斜的像素平面独立采样，检查所有挡住主角的体素组是否都已完成淡出。

边野装饰取最终掩码。岸石从闭侧采样，跳过桥面。交互草在可走草地按世界坐标分簇，路心、浅水、桥板和禁行格不长草。进出猎场时，草随区块从共享天气和踩踏更新列表中注销、恢复。坡道验收从正式地形的 `height_tags` 中选取坡面，断崖验收选取邻近 `gorge` 的合法落脚点。两种朝向均检查窄桥和宽桥。

断谷高桥直接取生成器的平桥掩码。寒溪渡口从 `causeway` 的折线、宽度、实际湿岸与最终通行格生成绘制专用掩码。两种桥共用体素木板、桥柱和栏杆。渡口兼有横坡和纵坡，先按每三格一段向上取整，再把内缝错开最多 0.24 格，每段取九个地面样本贴合坡面。栏杆只装在封闭岸线上，桥面保留战斗预警的高度空间。

从 Godot 工程根目录运行。仅修改地区模型时执行前两行重新烘焙。临时目录设在工程外，正式模型输出在 `art/hd2d/models/regions/`。示例使用 PowerShell、Python 3 与 NumPy、Godot 4.7.2 Standard。

```powershell
python -B tools/hd2d/bake.py "$Env:TEMP/hd2d-battle" regions
godot --headless --path . --script res://tools/hd2d/bake.gd -- "$Env:TEMP/hd2d-battle"
godot --headless --path . --script res://tests/hd2d_regions_smoke.gd -- --migration-test --hd2d-art --region-sweep
godot --headless --path . --script res://tests/hd2d_regions_smoke.gd -- --migration-test --classic-art --region-sweep
godot --headless --path . --script res://tests/hd2d_regions_profile.gd -- --migration-test --hd2d-art
$Env:HD_FRAMES = "$Env:TEMP/hd2d-battle-review"
godot --path . --fixed-fps 60 --script res://tests/hd2d_regions_frames.gd -- --migration-test --hd2d-art
```

[性能探针](../../../tests/hd2d_regions_profile.gd) 固定种子 26，遍历七类真实地形。耗时单位为微秒，`data` 是玩法地形生成，`prep` 是工作线程可执行的美术准备，`max_per_phase` 是每一挂载阶段中最慢的一次调用，`attach_sum` 是整个区块挂载总耗时，`release` 是卸载耗时。每种地形首次挂载后再挂载一次，对比资源复用。该探针不启动渲染器，三角形数量为整块网格估计值，不含单独的投影代理。实机用 [hd2d_frame_profile](../../../tests/hd2d_frame_profile.gd) 采样固定机位，用 [hd2d_stream_motion](../../../tests/hd2d_stream_motion.gd) 沿真实可走格追踪过区、预取、挂载、遮挡和恢复。两者均关闭固定帧率，参数及本轮实测分别见[制作说明](../../../Docs/HD2D美术制作.md)与[验收记录](../../../../../04_工具与协作/AgentTeam/2026-12-15_HD2D美术升级验收.md)。

`--region-sweep` 在正式预览种子外再用 0、1、7、42、127、4096、8831、120615 八组种子。每组重建五地的负坐标区块、卸载再挂载，核对玩法数据哈希和美术变体。边野另取中心四邻格核对东西南北的高度接缝，覆盖横纵桥向、谷地、据点、岩壁与装饰避让。经典路径验证原画和布局，新版额外逐格读取体素外壳高度。

截图命令使用真实渲染器。根目录保留 HUD，`world/` 保存场景净图。设置环境变量 `HD_LEVEL` 可单独截取关卡 ID、`skill_test` 或 `greyford_wilds`。复核经典版时换一个输出目录并传 `--classic-art`。对比同一种子、机位和分辨率。检查画刷缺件、通路变窄、边界断层、桥头缺板、脚底漂浮、整组淡出、镜头高低切换和技能预警。截图固定战斗时刻，实战帧率、连续操作与读招仍需另行试玩。

## 出战地图册与战报

在一整套 1280 × 720 的新版实机净图通过复核后，保持同一 `HD_FRAMES`，按需更新六张 960 × 480 实景图。裁切配置见 [regions_previews.gd](../../../tools/hd2d/regions_previews.gd)。工具还会在截图目录生成 `contact-*.png`，供逐帧比对。正式图启用 mipmap，选关缩略图、详情图及结算横幅共用同一份纹理。关卡编辑器另选的自定义预览图优先，经典版始终读取原总表。

```powershell
godot --headless --path . --script res://tools/hd2d/regions_previews.gd -- --migration-test --hd2d-art
godot --headless --path . --import
$Env:HD_FRAMES = "$Env:TEMP/hd2d-departure-review"
godot --path . --fixed-fps 60 --script res://tests/hd2d_regions_entry_review.gd -- --migration-test --hd2d-art
godot --headless --path . --script res://tests/hd2d_regions_entry_review.gd -- --migration-test --classic-art
```

复核六地切换、满编和空编、技能库存、满材料清单、首领门战报关闭与重开、边野独立结算及重开提示。另以 `tests/entry_prep_ui_smoke.gd` 检查编辑编成返回、键盘取消、重复确认、失败重试、十二目的地滚动和多分辨率适配。

## 八种材料采集点

[采集逻辑](../../alchemy/quality_gathering.gd) 决定材料、数量、位置、采集键、奖励、可达性和保存状态。[采集点外观](gathering.gd) 在镜头更新后读取它的 `sites` 与 `material_ids`。普通关按路线表取两种材料。边野用原有局内编号和独立随机种子选材。本轮不为世界增加采集机会，也不消耗关卡随机数。

- 在[模型源](../../../tools/hd2d/gathering.py)按 `regions/site_<材料 ID>` 出一件网格，中心脚点 Y=0，每格 0.018 米。岩座向下埋入少许，尽量保持地上主体低于 0.30 米。雾苔、硝霜、片岩、赤铜屑、夜光菌丝、凝胶珠、贝壳灰、云母片靠不同轮廓区分。近景图标复用[工房材料](../alchemy_art.gd)，品级按材料表取色。
- 运行时每次至多两件，跟随本场的三维世界节点。读取地表实际高度，向前后左右各偏移 8 个游戏像素估计法线。跨陡坎时使用竖直朝向，避免小物件斜插崖壁。相机和模型用相同的地表查询。采集物不附加碰撞。角色走到物件脚点时整件变淡，采集完成时同时撤下模型和标签。
- 远于 570 游戏像素隐藏实体，450 至 570 逐渐过渡。名字仍按原来的 400 像素范围显示，进入原有的 60 像素交互距离才显示操作、材料名和品质。文字避让玩家、生命和闪避条、地图、底栏和另一个采集点。短引线不得穿过主角或血条。
- 用[采集回归](../../../tests/hd2d_gathering_smoke.gd)检查三个机位各 32 个方向、临界距离、同帧两次按键、远离后回到同处和角色锁定。用[高密度战斗](../../../tests/hd2d_crowd_review.gd)检查按角色脚点投影后的实际标签位置。用例中的固定路线、补怪和模拟位置仅供验收。

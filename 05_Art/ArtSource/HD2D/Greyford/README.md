# 格雷弗德 · 两桥之间

[设计图](river-plan.svg) · [场景标尺](../../../../00_Doc/关卡/场景与美术.md) · [V2 原图与坐标](../../../../00_Doc/关卡/附件/灰驿堡V2坐标/README.md) · [正式场景](../../../../02_Prototype/AlchemyGodot/scenes/levels/village_greyford.tscn)

## 设计前的实机基线

在主线 `2972171` 从开始界面点新游戏，确认跳过绘本。主角从 (-7.40, -1.00) 出现在西桥旁。按 V 切俯视，用同一人物和镜头检查两岸。以下为 1280 × 720、标准画质、Godot 4.7.2 Forward+ 的画面观察。原始帧与测试过程随候选包单独保留。

* 药房是第一眼的目的地，初始镜头里的层叠松林、屋顶和招牌在默认景深下都偏糊。同机位仅改变焦外模糊强度，近处轮廓和招牌笔画可以恢复。
* 从西桥到井边有完整战役动线。北岸到棚西缺一条明确的小径，南岸过菜地之后步行空间很大，视觉去向很少。雾门旁铁匠铺以东是一片草地，主路在草上截断。
* 在正式场景读取了 154 个原碰撞节点。药屋内外、田垄、甲板和两桥的坐标均可保留。已有菜园稻草人供陈设，原技能测试场有魔法弹、木桩、受击和复位逻辑。两者要能一眼分开。

## 取舍与来源

| 实机或制作参照 | 可取之处 | 格雷弗德的做法 |
| --- | --- | --- |
| 魔兽世界 [闪金镇的到达路线与设施](https://worldofwarcraft.blizzard.com/en-us/news/20194253/new-player-guide-human-starting-zone-elwynn-forest-5-10) 与[沿路画面](https://andreaszapf.de/blog/?p=1171) | 在主路上看到不同轮廓的炉火和房舍，来回办事有共同路径 | 井边做短暂停顿，向西回药屋、向东备战、过桥进农园。把预备练习放在铁匠铺一侧 |
| 最终幻想 XIV [格里达尼亚](https://na.finalfantasyxiv.com/a_realm_reborn/sp/world/cities/gridania/) 与[水轮边的视线](https://ff14.tabibun.net/guide/02/0201/020114/) | 木构和河岸彼此咬合，支路可以单纯看水 | 棚西甲板保留通口。另在西桥南岸做能站几人的低台，借河湾、瀑布、药房和两侧枝叶构图 |
| 激战 2 [夏摩尔训练台](https://wiki.guildwars2.com/wiki/Trainer%27s_Terrace) 与[实物靶](https://wiki.guildwars2.com/wiki/Training_Target) | 独立院落、草芯靶、练习与通勤分开 | 开口朝铁匠铺外的东路。三座带圆心的草靶、盾牌和木架围成练习面，退出后仍站在院内 |
| 歧路旅人 II [库罗普提尔画面](https://ffxiv.main.jp/octopath2-map-cropdel/) 与[制作团队访谈](https://www.unrealengine.com/developer-interviews/octopath-traveler-ii-builds-a-bigger-bolder-world-in-its-stunning-hd-2d-style?lang=en) | 通行层有清晰脚点，灯窗、截断的前景和有层次的远景衬托像素角色 | 控制景深，重复用小面积亮边，远崖和树林以宽色阶塑形。走近高物件时按真实体素整组让出视线 |

选择项目自己的 Python 体素格、贪心合面、Godot ArrayMesh 与现有着色器。原始造型、布局与动态装饰在本项目内制作。外部参考只用于研究，未将其美术、角色、音频或地图带入游戏。保留项目已使用资源的来源及授权说明。

## 先定路线，再绘轮廓

1. **主街**。药屋双梯到谷仓，再到井与东雾门。桶、花、药架和挑檐集中在墙根；橙灯映出药屋入口，青光只向东指。新钟楼与谷仓、摊篷合成一组，井边围出开口，任务角色面前保留完整脚点。棚、摊与钟只作陈设。
2. **看水**。北岸从主街向南穿过树丛到棚西，两个系缆桩之间留空。过西桥向西沿岸走到花台，停在靠水的内沿，可看见岩缝落水、灯影、药屋和中间的河道。离开时向东取道水磨与菜地，过南桥回井。没有钓鱼、休息加成或新的任务。
3. **东路**。在原铁匠铺之外做练习院，窄侧保留步行出口，主入口面向街道。重用初始魔法弹与训练木桩，只向场内草靶投射。打靶、结束和离开不接触存档、经验、掉落、任务和正式库存。
4. **两侧纵深**。药屋旁药圃，西南从五条长垄接向果园，东南屋后有晾晒和花架。树丛之间保留天光与远山。外圈用沿地势起伏的石坎、木栅、岩台和林带交代边界。

## 截图与功能复核基准

* 开场、药屋门口与室内、井 (2.14, 3.40)、水磨 (-4.98, 3.74)、南桥 (0.15, 4.05)、菜园 (-5.15, 5.44)、雾门 (4.92, 0.45) 和铁匠铺东路 (10.65, 0.65) 取同角度日景，补俯视、近远滚轮、黄昏、夜间、积雪和雨天。
* 北岸从 (-3.04, 1.28) 经棚西 (-3.59, 2.89) 走到 (-2.93, 3.17)。西岸花台、院内靶、两桥与双梯用玩家实际脚形走到再离开，核查水边和实体阻挡。路面、碰撞与路径两套美术一致。
* 主菜单新档、序章、药屋队长 V01、井边村民 V02、选初始药剂、雾门、首胜返村、V03 报告、V04 旧书和工房、巡逻小路与 V05、士兵分阶段提示、村民专项回报、Q/F、G、J、V、Esc、继续、改键及鼠标提示。出战列表遵守当期任务和存档条件。首胜和选关测试分清自然游玩、脚本输入和预置状态。
* 默认与低档各测。性能采样单跑，记录渲染器和帧间隔，软件渲染不能代表玩家显卡。检查资源可重烘焙、独立包索引、校验和、授权与干净解压启动。

## 实装导览

场景坐标用 X、Z 表示，向东、向南为正。1 米对应行走层 100 像素。下表的站位是人物脚点，任务锚点仍由原故事表和村庄运行时拥有。

| 去处 | 可站的位置 | 从哪里看、如何抵达 |
| --- | --- | --- |
| 西桥起点 | -7.40，-1.00 | 双梯上方是带铜蒸馏器和药草架的药屋。橙色窗灯标出入口。双梯、开门、剖视、队长和旧书都沿用原交互 |
| 听瀑台 | -12.04，2.22 | 西桥往南过河，向西从矮阶登台，南侧阶梯通果园。站近栏边可见岩壁落水和对岸药屋。跟随镜头略侧移，V 俯视及滚轮倍率保持自己的状态 |
| 旧垂钓棚 | -2.93，3.17 | 从井往西走北岸小径，在棚西两根系缆桩间登台。蓝鱼招牌朝河，甲板高 0.16 米，新增听瀑台高 0.125 米 |
| 磨坊与果园 | -4.98，3.74 | 顺流看水轮和垂钓棚。西南旧稻草人仍在 (-5.18，4.35)，五条菜垄与两座水槽保留。果车和林带在田地外侧 |
| 井边 | 2.14，3.40 | 从南桥进村看见铜钟楼、蓝白药草篷与朱红果摊。保留原村民脚点和井周半圈留白。草花、木栏和路缘朝行走层外侧退让 |
| 东路 | 4.92，0.45 | 青白符门前方是备战和返村报告区。锻炉、铁砧和蓝顶铁匠铺把视线带向更东侧的练习院 |
| 练习院 | 11.98，-0.92 | 从 (11.98，1.25) 朝北穿过两面蓝旗。按 F 或点“练习魔法弹”，左右走动切换最近的草靶。再按 F、点结束或退回东路离开。三面圆心对应三具原测试木桩 |

### 修改入口

所有路径相对于 `02_Prototype/AlchemyGodot`。

- `scripts/hd2d/village/riverside_layout.gd` 定义两种画面共用的八段小路、两个院场铺面、台阶、脚印和固体轮廓。裁切水边的普通植被时使用 `scripts/village_v2_grass_surface.gd` 的原有查询。不可进入水体的岸线和原始房舍坐标未移动。
- `scripts/hd2d/village/riverside.gd` 在主线程装配。高物按体素实心格整组淡出，小花、苇丛、睡莲和远景在分区内合批。稀疏、适中与完整三档只改点缀密度。棚柱、树干、路牌、靶子以及碰撞在各档固定。独立投影面保留实体外形，合并阴影里不可见的颜色和环境遮蔽分缝。雾门仍用整门原投影。
- `scripts/hd2d/village/spring.gd` 与两个河岸着色器共用村庄时钟、天气及特效档位。瀑布声通过 SFX 总线播放，按角色距离和室外可见度调节。对话推镜和滚轮不会放大水声。
- `scripts/village_practice_yard.gd` 接入已有城镇候选提示，优先级在剧情人物、雾门、工房和留守士兵之后。只在场内且至少一靶落入原基础弹射程时提供练习。`scenes/village_practice.tscn` 继承原技能测试场，使用独立 World2D，关闭自动处理及渲染。主场景只驱动原初始魔法弹、飞行与命中结算。命中时才触发草靶回弹、PixelFX 命中图集、原音效和伤害浮字。
- `tools/hd2d/greyford*.py` 内有三十件新物件和七处旧地标的源形。新模型有单独的 `art/hd2d/models/greyford/` 目录，七处旧地标仍位于 `village/`。无新增商业包、外部字体、插件或素材下载依赖。水声在 `audio/tools/generate_spring.py` 用确定性噪声和气泡共鸣合成。

### 重建与验证

在**可写的独立工程副本**中运行。烘焙器会写回项目资源。使用项目既有 Python、NumPy 和 Godot 4.7.2。临时网格和截图留在工程外。

```bash
qa="$(mktemp -d)"
godot --headless --path . --import --recovery-mode
python3 -B tools/hd2d/bake.py "$qa/new" greyford
godot --headless --path . --script res://tools/hd2d/bake.gd -- "$qa/new"
python3 -B tools/hd2d/bake.py "$qa/houses" village \
  --only village/apothecary --only village/well --only village/gate \
  --only village/granary --only village/smithy --only village/mill --only village/fishing
godot --headless --path . --script res://tools/hd2d/bake.gd -- "$qa/houses"
python3 -B audio/tools/generate_spring.py
godot --headless --path . --import --recovery-mode
for art in --hd2d-art --classic-art
do
  godot --headless --path . --fixed-fps 60 --script res://tests/greyford_riverside_smoke.gd \
    -- --migration-test "$art"
done
```

以下命令需要真实渲染器。第一组固定机位可将同一个脚本放到基线工程外复用，用 `--script` 传绝对路径。第二组包含新交互，需在新村庄运行。第一组除了初入村的界面照，读取世界视口。第二组读取带交互提示的完整界面。

```bash
HD_FRAMES="$qa/views" godot --path . --audio-driver Dummy --disable-vsync \
  --resolution 1280x720 --fixed-fps 15 --script res://tests/greyford_riverside_review.gd \
  -- --migration-test --hd2d-art
HD_FRAMES="$qa/actions" godot --path . --audio-driver Dummy --disable-vsync \
  --resolution 1280x720 --fixed-fps 15 --script res://tests/greyford_riverside_review.gd \
  -- --migration-test --hd2d-art --practice-review
```

跑战役时另建空的玩家数据目录，从主菜单选新游戏。在 V02 后先选初始药剂，等暂停解除再去雾门。不要在跨关卡首胜测试中使用 `--migration-test`，它会关闭真实进度写入。画面审阅用的固定站位与时间切换也不能作为步行或战役通关证据。

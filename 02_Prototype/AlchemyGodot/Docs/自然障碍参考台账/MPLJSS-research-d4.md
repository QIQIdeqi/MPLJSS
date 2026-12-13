# 《暗黑破坏神 IV》关卡与阻挡考察：从大区到一次战斗

**资料核对日期：2026-12-13。** 本体、Vessel of Hatred、Lord of Hatred。目标是给无垠边野做空间参考，而非复刻地形。首要发现：**应当分别设计“走哪儿”“到那儿做什么”和“站在那里能打到哪儿”**。即使同一张地图，也可以用抢时间、钥匙门、改变通路、清外围再回中心产生完全不同的路径决策。

## 阅读口径

- A：暴雪开发者、版本说明或本人公开演讲摘要，限其明说的机制和时期。B：实际查看的公开截图或地图，限画面可见事实。C：社区可查名录、任务表或流程。D：未核，绝不拿区名、缩略图或素材类型推算完整动线。A、B、C 可共存，不能相互替代。
- 后文逐条目录均附出处或共用的区域索引。**有入口坐标≠有完整室内图；任务名≠独立关卡；一个地牢的多个种子≠多个命名地牢。** 此次未在 D4 客户端内逐关跑测，未逐帧验证碰撞、弹道或怪物仇恨；下文设计建议不是 D4 源码事实。
- 如果只看三处：[Hope’s Light 船骸转绞盘](https://diablo4.wiki.fextralife.com/Hope%27s_Light)看如何改变路网；[Malnok 断桥与中心决战](https://diablo4.wiki.fextralife.com/Malnok)看如何回用同一空间；[暴雪地牢布局纠偏](https://news.blizzard.com/en-gb/article/23938289/diablo-iv-open-beta-retrospective-transforming-feedback-into-change)看为什么分叉并非越多越好。

## 一、证据和可迁移的规则

|观察层|已核事实|对无垠边野的设计推论|
|---|---|---|
|地貌到人造物 A|[2022 环境制作分享](https://news.blizzard.com/en-gb/article/23788294/diablo-iv-quarterly-updatemarch-2022)：斯科斯格伦沿岸，内陆向海岸的过渡先由草的形态和风向提示；风化建筑嵌入岸线。奥贝修道院以孤立建筑和干旱平原对照；基奥瓦沙兼具寒冷与庇护。|先画坡面、岸带与地表材质，再从能解释用途的点长出木桩、船、码头。用草倒向、木屑、残足迹暗示路，不用整圈小石头做碰撞描边。|
|地牢模块 A|同一篇分享区分固定视角下的前景构图、共享组件与不同布景。Flooded Depths 示例由完整干燥堡垒，经绳索过渡至进水毁坏区。|一个越界动作同时交代“为什么断路、哪里能过、过去后环境有何变化”。程序化拼接时为出口约定可走宽度、岸高、视觉连续带；并非证明 D4 用了某种特定寻路或生成算法。|
|减少空跑 A|[公开测试复盘](https://news.blizzard.com/en-gb/article/23938289/diablo-iv-open-beta-retrospective-transforming-feedback-into-change)：调整多个地牢，将部分建筑目标移向主通路，让部分落单怪主动靠近。|把必达交互放在玩家会经过的分叉口；尽头留可选宝箱或能打开回路的捷径。不能靠强制反复跑同一路来增加“复杂度”。|
|负空间 B|[官方 Steam 骑乘画面](https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/2344520/14880a1527241507d9a2d26f439f83fac20c4246/ss_14880a1527241507d9a2d26f439f83fac20c4246.600x338.jpg?t=1796148026)：前景裸土及断面、中央空谷浮尘、对岸岩阶与枯树。截图未标区名。|悬崖不是向上挤出的墙。近岸保留明亮碎石唇，外侧下切，底部压暗，对岸保留连续地面。是否允许弹道飞过由独立规则规定。|
|通路变化 B+C|[Hope’s Light](https://diablo4.wiki.fextralife.com/Hope%27s_Light)：实机图能看见破船甲板、斜向吊索与高处灯台；流程要求操作绞盘、抵抗袭击、找回部件。|让绞盘周围成为回旋场，桥负责收束来敌；桥远端再扩宽。战斗中沉船既是视觉地标，也是路线机关。|
|第二次利用空间 B+C|[Malnok](https://diablo4.wiki.fextralife.com/Malnok)：雪崖、断木桥与镇中战斗均有截图，流程为处理外围风暴施法者再回中心。|同一地标初见用于辨方向、回返时变成战场。不要先假设三个支路完全对称，地图证据不足。|

技术边界：[GDC 1034222 开放世界美术](https://gdcvault.com/play/1034222/-Diablo-IV-The-Art)与 [GDC 1034490 水体技术](https://gdcvault.com/play/1034490/Technical-Artist-Summit-H2O-in)本次仅核对公开讲座页面，未把完整演讲当作看过。没有依据把 D4 野外说成“每局随机连区”，也没有依据把能看见的远岸等同于可以跨谷攻击。

### 迁移到 Godot 时的验收项目（建议，不是 D4 的既有判定）

|阻挡家族|行走和冲刺|直射与视线|俯视镜头验收|
|---|---|---|---|
|巨石、完整城墙、树干|角色和普通追怪同样绕行|默认阻断直射；树冠只处理摄像机遮挡，不改变弹道|贴根走，实心部位不能穿；树冠淡出时根脚仍可辨认|
|断崖、深谷、深水|地面行动不可横穿|对岸在加载范围且无高障碍时允许平射；未加载不是空地|从近岸看到下切和彼岸，不能只有黑色裂缝；碰撞跟岸线而非远景|
|高桥、栈道、索桥|只沿桥面通行，测试普通/大型怪过桥和两端会车|若有实体桥墩单独挡弹；视觉栏绳不默认整片挡弹|对齐两端落脚面；只在出口放宽，桥头留掉头区|
|碎石、铺地、草屑、薄雾|纯装饰不拦；若有真实阻挡须让外观足够明显|不因装饰误挡弹；不可仅以透明度推断实体|近、中、远三档检查可走路线连续，不应依赖 HUD 才发现出口|

同一个种子做两条路线对照：保持起终点、总怪量、镜头和奖励不变，改变一侧桥头的开口与回撤空间。记录选择不同路线比例、贴边卡住次数、无战斗重复路程、远程隔岸误判及近战追逐是否成功。若两条路线的拉怪、撤退和绕行都一样，装饰再丰富也不算增加了关卡选择。

## 二、战役整体与野外层级

战役任务颗粒度详见附录。主干可概括为序章→前三幕分区推进→第四幕过渡→第五幕湿地区域→第六幕卡尔蒂姆至地狱、尾声→资料片纳罕图→斯科沃斯。这里只是编排示意，不能据此推定玩家被迫按唯一顺序逐点前进。资料片编号沿用任务表，不宣称是暴雪统一的幕号。

|区域|地理和玩法样本|可核范围、缺口|
|---|---|---|
|破碎群峰 Fractured Peaks|基奥瓦沙给中央庇护感，Malnok 用断桥与冰雪强化局部通行限制；Tormented Ruins 为先取得钥匙再开门的串联。|A+B+C；地图只能证明区域轮廓，不能给出所有山口数量。|
|斯科斯格伦 Scosglen|沿岸灯台将破船间狭路收束到单点目标；Sarat’s Lair 的分散构筑物目标汇向巢室。|A+B+C；海岸木板不可直接当成全区唯一模块。|
|干燥平原 Dry Steppes|奥贝修道院、商旅哨站与荒地对比；Champion’s Demise 将三件物品送回承台，产生回收路线。|A+B+C；三件物品不证明三条等长分岔。|
|凯基斯坦 Kehjistan|沙漠聚落和遗址与地下洞穴交替；Sirocco Caverns 分成两段不同目标的清理。|B+C；目标段落与地形分层需分开。|
|哈维泽 Hawezar|沼泽聚落和遗迹节点，Blind Burrows 处理三名指定目标再进入终场。|B+C；哪些水面可涉、射线可过待查。|
|纳罕图 Nahantu|库拉斯特地下城用时间和延时敌人制造路线取舍；黑暗堡垒三翼各自推进。|[暴雪机制 A](https://news.blizzard.com/en-us/article/24128995/delve-deeper-into-nahantu-with-mercenaries-dark-citadel-and-more)+B+C；不把三翼画成同一室内平面的三个出口。|
|斯科沃斯 Skovos|[暴雪资料片入口 A](https://news.blizzard.com/en-us/article/24267729/prepare-for-the-reckoning-lord-of-hatred-draws-near)：Temis 是战役后枢纽；Temis Sewers 有先决首领与后续大厅。|C 的海岛地名、据点与地牢索引；已看海港场景示意，非实测地图，完整陆海通路 D。|

### 三、玩法模板另计，不重复算作命名地牢

|模板|拓扑与战斗含义|版本证据与待查|
|---|---|---|
|野外通路、据点、世界事件|大区是底图。据点让局部目标改变进出路线；野外事件是局部战场，不能把每个刷点当独立地牢。|[据点列表 C](https://diablo4.wiki.fextralife.com/Strongholds)；具体事件刷表、军团事件波次与世界首领全场地 D。|
|地狱狂潮、低语、憎恨之地|既有地图换目标或危险分布，主要改变路线优先级，不代表重生成整个世界。|[狂潮 A](https://news.blizzard.com/en-gb/article/24077223/galvanize-your-legend-in-season-4-loot-reborn)；[低语](https://diablo4.wiki.fextralife.com/Whispers_of_the_Dead)、[PvP C](https://diablo4.wiki.fextralife.com/Fields_of_Hatred)；轮换表 D。|
|普通、任务型地牢|关键门、入场、目标、终场可有先后；拼接模块可复用。|[环境分享 A](https://news.blizzard.com/en-gb/article/23788294/diablo-iv-quarterly-updatemarch-2022)，命名目录 C。历史产能目标不能直接当现版本数量。|
|梦魇地牢|常规地牢叠加挑战规则；即便目标相同，也要重新考虑何处停留与怎样回撤。|[梦魇索引 C](https://diablo4.wiki.fextralife.com/Nightmare_Dungeons)；种子、赛季池、词缀组合 D。|
|地下室 / 地窖|通常单室单目标；没有长距离路线，关键在入门安全、怪群压迫和躲避面积。|[类型 C](https://diablo4.wiki.fextralife.com/Cellars)、[暴雪事件与宝箱修订 A](https://news.blizzard.com/en-gb/article/23938289/diablo-iv-open-beta-retrospective-transforming-feedback-into-change)；单间内部的每次变体 D。|
|深坑 The Pit|限时击杀累计到阈值→开门→独立首领场。推进阶段追求高密度，终场需要稳定躲避面。|[第4季首发结构 A](https://news.blizzard.com/en-gb/article/24077223/galvanize-your-legend-in-season-4-loot-reborn)，不沿用首发消耗和时间数值作现行规则。|
|炼狱大军|限时波次→波间选择→最终议会，压力变化由刷新、选择与空间占用产生。|[首发规则 A](https://news.blizzard.com/en-us/article/24119591/slay-endless-demons-in-season-of-the-infernal-hordes)；具体墙体和波次版本 D。|
|库拉斯特地下城|多段限时，精英续时，活动和杀敌提高收益；绕路和赶路可比较成本。|[暴雪 A](https://news.blizzard.com/en-us/article/24128995/delve-deeper-into-nahantu-with-mercenaries-dark-citadel-and-more)；每层布局 D。|
|黑暗堡垒|三翼可分别攻略，多人分工决定同步与会合点。|同上 A；逐翼内部图 D。|
|巢穴首领|独立首领遭遇，不能将召唤、奖励门槛误记成拓扑。历史名单含冰中巨兽、格里高列、齐尔、瓦尔申、Urivar、安达利尔、都瑞尔、憎恨先驱与彼列。|[第8季 A](https://news.blizzard.com/en-us/article/24189530/combat-deception-in-season-8-belials-return)；后续新增不以此表为限。|
|战争计划|将多项活动串成可定制顺序，并用传送连接，属于流程图，不是地形无缝生成。|[Lord of Hatred A](https://news.blizzard.com/en-us/article/24267729/prepare-for-the-reckoning-lord-of-hatred-draws-near)。|
|憎恨回响 Echoing Hatred|波次难度递增，怪物随机，变的是敌群组合，不能据此声称场地随机。|[暴雪演示 A](https://news.blizzard.com/en-us/article/24243862/catch-up-on-the-diablo-30th-anniversary-spotlight)。|
|Waking Nightmares：大型|历史战役再现：崔斯特姆大教堂下、亚瑞特山顶、憎恨囚牢，对应三魔神；多层、可重试的巅峰挑战。|[9 月规则 A](https://news.blizzard.com/en-us/article/24295394/celebrate-30-years-of-diablo-in-season-of-hell-s-legacy)；[12 月延续 A](https://news.blizzard.com/en-us/article/24316979/advance-the-war-against-death-in-season-of-tyraels-gambit)确认保留该季 Capstone 高难版本。|
|Waking Nightmares：标准|以邪恶洞窟为例，9 月所述“固定”指大地图入口；不能证明内部房间、怪群或路线固定。|同上。12 月公告明确较大型 Waking Nightmares 仅持 Chronicle of Nightmares 钥匙进入，不再显示于野外；不把两季规则拼在一起。|
|Waking Nightmares：单间|9 月曾有野外突发单间，例为蜘蛛女王或剥皮者波次。|同上；12 月公告未据此确认单间持续存在，当前池 D。|
|赛季历史：试炼场、机关宝库|[试炼场 A](https://news.blizzard.com/en-gb/article/24062308/undying-glory-awaits-in-trials)周内固定、非线性、反复优化计分路线；[机关宝库 A](https://news.blizzard.com/en-us/article/24053482/unearth-a-looming-threat-in-season-of-the-construct)由陷阱改变局部走位成本。|仅作历史设计对照，不等同于现行常驻模式。|
|高塔、赛季终阶挑战|[高塔 PTR A](https://news.blizzard.com/en-us/article/24242857/the-2-5-0-ptr-what-you-need-to-know)限时多段；[第 11 季目录 C](https://diablo4.wiki.fextralife.com/Subcontent:Dungeons_8_Capstone_Dungeons)另列 Torrid Menagerie、Hellish Descent、Unseen Awakening、Tempest Oasis、Sins of the Many。|PTR 不是正式上线清单；其他赛季、隐藏关及轮换内容仍需独立审计。|

## 四、覆盖核算与证据缺口

|区域|地名索引条目|据点|地牢目录行|地下室原始行|地下室同区同名同分区去重|定位依据|
|---|---|---|---|---|---|---|
| [Fractured Peaks](https://diablo4.wiki.fextralife.com/Fractured_Peaks) | 69 | 3 | 23 | 33 | 33 | [B 区域图](https://static0.fextralifeimages.com/file/diablo4/e/e2/Fractured_peaks_map_diablo4_wiki_guide_300px.png) |
| [Dry Steppes](https://diablo4.wiki.fextralife.com/Dry_Steppes) | 46 | 3 | 21 | 25 | 25 | [B 区域图](https://static0.fextralifeimages.com/file/diablo4/f/f4/Dry_steppes_map_diablo4_wiki_guide_300px.png) |
| [Hawezar](https://diablo4.wiki.fextralife.com/Hawezar) | 49 | 3 | 23 | 34 | 34 | [B 区域图](https://static0.fextralifeimages.com/file/diablo4/6/62/Hawezar_map_diablo4_wiki_guide_300px.png) |
| [Kehjistan](https://diablo4.wiki.fextralife.com/Kehjistan) | 48 | 3 | 23 | 31 | 31 | [B 区域图](https://static0.fextralifeimages.com/file/diablo4/5/50/Kehjistan_map_diablo4_wiki_guide_300px.png) |
| [Scosglen](https://diablo4.wiki.fextralife.com/Scosglen) | 64 | 3 | 25 | 26 | 26 | [B 区域图](https://static0.fextralifeimages.com/file/diablo4/7/7b/Scosglen_map_diablo4_wiki_guide_300px.png) |
| [Nahantu](https://diablo4.wiki.fextralife.com/Nahantu) | 5 | 3 | 20 | 29 | 27 | [B 区域图](https://static0.fextralifeimages.com/file/diablo4/5/53/Nahantu_map_regions_diablo4_wiki_guide_600px.png) |
| [Skovos](https://diablo4.wiki.fextralife.com/Skovos) | 100 | 3 | 17 | 19 | 19 | [B 海港示意，完整地图 D](https://static0.fextralifeimages.com/file/diablo4/1/1b/Diablo_4_lord_of_hatred_skovos_diablo4_wiki_guide_300px.png) |
| 合计 | 381 | 21 | 152 | 197 | 195 | 不是独立关卡总数 |

前六区地牢对照 Wowhead 2025 年版表格，仅取常规条目，训练场（Kyovashad / Kurast Bazaar）另计。Skovos 的 17 行来自资料片社区目录，其中包含主线专用关，**不可当成 17 个同口径常规地牢**。地下室同名可能有不同坐标；下文保留原始行。地名列表中包含城、任务场景、桥、野外地点等，可能与其他表重叠，尤其 Nahantu 源表仅列 5 条，显然不是完整全图。

**待补证**：现行补丁下逐地牢的实际任务和随机池，Skovos 完整可走地图、地下室同名项的坐标复核，所有子场景逐种子录屏、关卡碰撞/射线及新旧赛季迁移。区域目录证据只到区域；逐关观察限上文明确列出的样本，以下检索项不声称已逐一实机进入。

## 附录 A｜主线逐任务索引

来源：[主线任务表](https://diablo4.wiki.fextralife.com/Main_Quests)。每行 C：名称、章节与任务表登记地点；D：关内路线、怪群与镜头。章节按来源分组，尾声三项保留在 VI 末；序号为资料行号，不是强制游玩顺序。链接为源表提供的进一步查询入口，未逐个核验落地页。

### Prologue · 8 条

|序号|任务|地点（来源粒度）|证据|
|---|---|---|---|
| 1 | [Dusk on the Mountain](https://diablo4.wiki.fextralife.com/Dusk_on_the_Mountain) | Nevesk | C／动线 D |
| 2 | [Darkness Within](https://diablo4.wiki.fextralife.com/Darkness_Within) | Chamber of Calling | C／动线 D |
| 3 | [A Hero's Return](https://diablo4.wiki.fextralife.com/A_Hero%27s_Return) | Nevesk | C／动线 D |
| 4 | [A Hero's Reward](https://diablo4.wiki.fextralife.com/A_Hero%27s_Reward) | Nevesk | C／动线 D |
| 5 | [Prayers for Salvation](https://diablo4.wiki.fextralife.com/Prayers_for_Salvation) | Nevesk | C／动线 D |
| 6 | [In Search of Answers](https://diablo4.wiki.fextralife.com/In_Search_of_Answers) | Fractured Peaks | C／动线 D |
| 7 | [Rite of Passage](https://diablo4.wiki.fextralife.com/Rite_of_Passage) | Kyovashad | C／动线 D |
| 8 | [Missing Pieces](https://diablo4.wiki.fextralife.com/Missing_Pieces) | Kyovashad | C／动线 D |

### Act I · 19 条

|序号|任务|地点（来源粒度）|证据|
|---|---|---|---|
| 9 | [Ill Tidings](https://diablo4.wiki.fextralife.com/Ill_Tidings) | Fractured Peaks | C／动线 D |
| 10 | [Tarnished Luster](https://diablo4.wiki.fextralife.com/Tarnished_Luster) | Yelesna | C／动线 D |
| 11 | [The Knight and the Magpie](https://diablo4.wiki.fextralife.com/The_Knight_and_the_Magpie) | Fractured Peaks | C／动线 D |
| 12 | [Undertaking](https://diablo4.wiki.fextralife.com/Undertaking) | Fractured Peaks | C／动线 D |
| 13 | [Below](https://diablo4.wiki.fextralife.com/Below) | Fractured Peaks | C／动线 D |
| 14 | [In Her Wake](https://diablo4.wiki.fextralife.com/In_Her_Wake) | Fractured Peaks | C／动线 D |
| 15 | [Storming the Gates](https://diablo4.wiki.fextralife.com/Storming_the_Gates) | Fractured Peaks | C／动线 D |
| 16 | [The Cost of Knowledge](https://diablo4.wiki.fextralife.com/The_Cost_of_Knowledge) | Fractured Peaks | C／动线 D |
| 17 | [Light's Guidance](https://diablo4.wiki.fextralife.com/Light%27s_Guidance) | Kyovashad | C／动线 D |
| 18 | [Kor Valar](https://diablo4.wiki.fextralife.com/Kor_Valar) | Fractured Peaks | C／动线 D |
| 19 | [Pilgrimage](https://diablo4.wiki.fextralife.com/Pilgrimage) | Fractured Peaks | C／动线 D |
| 20 | [Light's Judgement](https://diablo4.wiki.fextralife.com/Light%27s_Judgement) | Fractured Peaks | C／动线 D |
| 21 | [Light's Protection](https://diablo4.wiki.fextralife.com/Light%27s_Protection) | Fractured Peaks | C／动线 D |
| 22 | [Wayward](https://diablo4.wiki.fextralife.com/Wayward) | Mistral Woods | C／动线 D |
| 23 | [Shroud of the Horadrim](https://diablo4.wiki.fextralife.com/Shroud_of_the_Horadrim) | Darkened Holt | C／动线 D |
| 24 | [Fledgling Scholar](https://diablo4.wiki.fextralife.com/Fledgling_Scholar) | Horadric Vault | C／动线 D |
| 25 | [Crossing Over](https://diablo4.wiki.fextralife.com/Crossing_Over) | Pine Hill | C／动线 D |
| 26 | [Descent](https://diablo4.wiki.fextralife.com/Descent) | Necropolis of the Firstborn | C／动线 D |
| 27 | [Light's Resolve](https://diablo4.wiki.fextralife.com/Light%27s_Resolve) | Fractured Peaks | C／动线 D |

### Act II · 17 条

|序号|任务|地点（来源粒度）|证据|
|---|---|---|---|
| 28 | [An Unforeseen Visit](https://diablo4.wiki.fextralife.com/An_Unforeseen_Visit) | Scosglen | C／动线 D |
| 29 | [Dark Omens](https://diablo4.wiki.fextralife.com/Dark_Omens) | Scosglen | C／动线 D |
| 30 | [Encroaching Shadows](https://diablo4.wiki.fextralife.com/Encroaching_Shadows) | Scosglen | C／动线 D |
| 31 | [Exhuming the Forgotten](https://diablo4.wiki.fextralife.com/Exhuming_the_Forgotten) | Scosglen | C／动线 D |
| 32 | [Harrowed Lament](https://diablo4.wiki.fextralife.com/Harrowed_Lament) | Scosglen | C／动线 D |
| 33 | [Apex of Misery](https://diablo4.wiki.fextralife.com/Apex_of_Misery) | Scosglen | C／动线 D |
| 34 | [Parting Embers](https://diablo4.wiki.fextralife.com/Parting_Embers) | Scosglen | C／动线 D |
| 35 | [Feral Nature](https://diablo4.wiki.fextralife.com/Feral_Nature) | Scosglen | C／动线 D |
| 36 | [The Beast Within](https://diablo4.wiki.fextralife.com/The_Beast_Within) | Scosglen | C／动线 D |
| 37 | [The Path of Rage](https://diablo4.wiki.fextralife.com/The_Path_of_Rage) | Scosglen | C／动线 D |
| 38 | [Fangs of Corruption](https://diablo4.wiki.fextralife.com/Fangs_of_Corruption) | Scosglen | C／动线 D |
| 39 | [Stemming the Flow](https://diablo4.wiki.fextralife.com/Stemming_the_Flow) | Scosglen | C／动线 D |
| 40 | [Buried Secrets](https://diablo4.wiki.fextralife.com/Buried_Secrets) | Scosglen | C／动线 D |
| 41 | [In Ruins](https://diablo4.wiki.fextralife.com/In_Ruins) | Scosglen | C／动线 D |
| 42 | [Entombed Legacy](https://diablo4.wiki.fextralife.com/Entombed_Legacy) | Scosglen | C／动线 D |
| 43 | [Shadow Over Cerrigar](https://diablo4.wiki.fextralife.com/Shadow_Over_Cerrigar) | Scosglen | C／动线 D |
| 44 | [As the World Burns](https://diablo4.wiki.fextralife.com/As_the_World_Burns) | Scosglen | C／动线 D |

### Act III · 16 条

|序号|任务|地点（来源粒度）|证据|
|---|---|---|---|
| 45 | [The Spreading Darkness](https://diablo4.wiki.fextralife.com/The_Spreading_Darkness) | Ked Bardu | C／动线 D |
| 46 | [Whittling Sanity](https://diablo4.wiki.fextralife.com/Whittling_Sanity) | Abahru Canyon | C／动线 D |
| 47 | [Suffering Disquiet](https://diablo4.wiki.fextralife.com/Suffering_Disquiet) | Orbei Monastery | C／动线 D |
| 48 | [A Moment to Collect](https://diablo4.wiki.fextralife.com/A_Moment_to_Collect) | Ked Bardu | C／动线 D |
| 49 | [Brought Low](https://diablo4.wiki.fextralife.com/Brought_Low) | Guulrahn | C／动线 D |
| 50 | [The City of Blood and Dust](https://diablo4.wiki.fextralife.com/The_City_of_Blood_and_Dust) | Guulrahn | C／动线 D |
| 51 | [Small Blessings](https://diablo4.wiki.fextralife.com/Small_Blessings) | The Trail of Bones | C／动线 D |
| 52 | [Whispers from the Past](https://diablo4.wiki.fextralife.com/Whispers_from_the_Past) | Offal Pits | C／动线 D |
| 53 | [Through the Dark Glass](https://diablo4.wiki.fextralife.com/Through_the_Dark_Glass) | Maw of Guulrahn | C／动线 D |
| 54 | [Descent into Flame](https://diablo4.wiki.fextralife.com/Descent_into_Flame) | Temple of the Primes | C／动线 D |
| 55 | [Loose Threads](https://diablo4.wiki.fextralife.com/Loose_Threads) | Altar of Sacrifice | C／动线 D |
| 56 | [Oasis of Memories](https://diablo4.wiki.fextralife.com/Oasis_of_Memories) | Tarsarak | C／动线 D |
| 57 | [Flesh from Bone](https://diablo4.wiki.fextralife.com/Flesh_from_Bone) | Forsaken Chapel | C／动线 D |
| 58 | [Beneath the Mask](https://diablo4.wiki.fextralife.com/Beneath_the_Mask) | The Outer Gardens | C／动线 D |
| 59 | [Piercing the Veil](https://diablo4.wiki.fextralife.com/Piercing_the_Veil) | Exalted Terrace | C／动线 D |
| 60 | [Exhumed Relics](https://diablo4.wiki.fextralife.com/Exhumed_Relics) | Forsaken Chapel | C／动线 D |

### Act IV · 6 条

|序号|任务|地点（来源粒度）|证据|
|---|---|---|---|
| 61 | [Prying the Eye](https://diablo4.wiki.fextralife.com/Prying_the_Eye) | Kehjistan | C／动线 D |
| 62 | [A Master's Touch](https://diablo4.wiki.fextralife.com/A_Master%27s_Touch) | Kyovashad | C／动线 D |
| 63 | [Lost Arts](https://diablo4.wiki.fextralife.com/Lost_Arts) | Mistral Woods | C／动线 D |
| 64 | [A Meeting of the Minds](https://diablo4.wiki.fextralife.com/A_Meeting_of_the_Minds) | Tarsarak | C／动线 D |
| 65 | [Anguish Incarnate](https://diablo4.wiki.fextralife.com/Anguish_Incarnate) | Tarsarak | C／动线 D |
| 66 | [Eye of the Storm](https://diablo4.wiki.fextralife.com/Eye_of_the_Storm) | Tarsarak | C／动线 D |

### Act V · 22 条

|序号|任务|地点（来源粒度）|证据|
|---|---|---|---|
| 67 | [The Path Divided](https://diablo4.wiki.fextralife.com/The_Path_Divided) | Zarbinzet | C／动线 D |
| 68 | [Secrets of the Zakarum](https://diablo4.wiki.fextralife.com/Secrets_of_the_Zakarum) | Ruins of Rakhat Keep Inner Court | C／动线 D |
| 69 | [Entombed Hatred](https://diablo4.wiki.fextralife.com/Entombed_Hatred) | Foul Undercrypts | C／动线 D |
| 70 | [Swamp Hospitality](https://diablo4.wiki.fextralife.com/Swamp_Hospitality) | Wejinhani | C／动线 D |
| 71 | [Witch of the Wastes](https://diablo4.wiki.fextralife.com/Witch_of_the_Wastes) | Cinder Wastes | C／动线 D |
| 72 | [Encumbered Mind](https://diablo4.wiki.fextralife.com/Encumbered_Mind) | Hawezar | C／动线 D |
| 73 | [The Cage of Grief](https://diablo4.wiki.fextralife.com/The_Cage_of_Grief) | Hawezar | C／动线 D |
| 74 | [One Step Forward](https://diablo4.wiki.fextralife.com/One_Step_Forward) | Hawezar | C／动线 D |
| 75 | [Tainted Flesh](https://diablo4.wiki.fextralife.com/Tainted_Flesh) | Hawezar | C／动线 D |
| 76 | [Wrack & Ruin](https://diablo4.wiki.fextralife.com/Wrack_and_Ruin) | Hawezar | C／动线 D |
| 77 | [Cold Blood](https://diablo4.wiki.fextralife.com/Cold_Blood) | Hawezar | C／动线 D |
| 78 | [Judgement of the Swamp](https://diablo4.wiki.fextralife.com/Judgement_of_the_Swamp) | Hawezar | C／动线 D |
| 79 | [The Serpentine Path](https://diablo4.wiki.fextralife.com/The_Serpentine_Path) | Hawezar | C／动线 D |
| 80 | [Dirge of the Mire](https://diablo4.wiki.fextralife.com/Dirge_of_the_Mire) | Hawezar | C／动线 D |
| 81 | [The Slow, Beating Heart](https://diablo4.wiki.fextralife.com/The_Slow,_Beating_Heart) | Hawezar | C／动线 D |
| 82 | [A Cold and Lifeless Shore](https://diablo4.wiki.fextralife.com/A_Cold_and_Lifeless_Shore) | Hawezar | C／动线 D |
| 83 | [Picking Through the Bones](https://diablo4.wiki.fextralife.com/Picking_Through_the_Bones) | Hawezar | C／动线 D |
| 84 | [Beneath the Wine-Dark Sea](https://diablo4.wiki.fextralife.com/Beneath_the_Wine-Dark_Sea) | Hawezar | C／动线 D |
| 85 | [Fragments of Mortality](https://diablo4.wiki.fextralife.com/Fragments_of_Mortality) | Hawezar | C／动线 D |
| 86 | [On the Precipice](https://diablo4.wiki.fextralife.com/On_the_Precipice) | Hawezar | C／动线 D |
| 87 | [Knee-Deep in Faith](https://diablo4.wiki.fextralife.com/Knee-Deep_in_Faith) | Hawezar | C／动线 D |
| 88 | [A Chorus of Voices](https://diablo4.wiki.fextralife.com/A_Chorus_of_Voices) | Hawezar | C／动线 D |

### Act VI · 13 条

|序号|任务|地点（来源粒度）|证据|
|---|---|---|---|
| 89 | [Evil Stirs in Kehjistan](https://diablo4.wiki.fextralife.com/Evil_Stirs_in_Kehjistan) | Tarsarak | C／动线 D |
| 90 | [The Jewel of the East](https://diablo4.wiki.fextralife.com/The_Jewel_of_the_East) | Caldeum | C／动线 D |
| 91 | [The Scouring of Caldeum](https://diablo4.wiki.fextralife.com/The_Scouring_of_Caldeum) | Caldeum | C／动线 D |
| 92 | The Walls Shake | Caldeum | C／动线 D |
| 93 | [Turning the Tide](https://diablo4.wiki.fextralife.com/Turning_the_Tide) | Caldeum | C／动线 D |
| 94 | [Essence of Hatred](https://diablo4.wiki.fextralife.com/Essence_of_Hatred) | Burning Hells | C／动线 D |
| 95 | [In Desolation's Wake](https://diablo4.wiki.fextralife.com/In_Desolation%27s_Wake) | Burning Hells | C／动线 D |
| 96 | [Light Extinguished](https://diablo4.wiki.fextralife.com/Light_Extinguished) | Burning Hells | C／动线 D |
| 97 | [The Blind Eye](https://diablo4.wiki.fextralife.com/The_Blind_Eye) | Burning Hells | C／动线 D |
| 98 | [What Lies Ahead](https://diablo4.wiki.fextralife.com/What_Lies_Ahead) | Burning Hells | C／动线 D |
| 99 | [Promises](https://diablo4.wiki.fextralife.com/Promises) | Hawezar | C／动线 D |
| 100 | [A Heavy Burden](https://diablo4.wiki.fextralife.com/A_Heavy_Burden) | Yelesna | C／动线 D |
| 101 | [Legacy of the Horadrim](https://diablo4.wiki.fextralife.com/Legacy_of_the_Horadrim) | Scosglen | C／动线 D |

### Act VII · 31 条

|序号|任务|地点（来源粒度）|证据|
|---|---|---|---|
| 102 | [Rekindled Faith](https://diablo4.wiki.fextralife.com/Rekindled_Faith) | Kyovashad, Fractured Peaks | C／动线 D |
| 103 | [A Fist of Fire](https://diablo4.wiki.fextralife.com/A_Fist_of_Fire) | Kyovashad, Fractured Peaks | C／动线 D |
| 104 | [Pursuit of Justice](https://diablo4.wiki.fextralife.com/Pursuit_of_Justice) | Eastern Pass, Fractured Peaks | C／动线 D |
| 105 | [A Magpie in Flight](https://diablo4.wiki.fextralife.com/A_Magpie_in_Flight) | Gea Kul, Kehjistan | C／动线 D |
| 106 | [Enmity Rising](https://diablo4.wiki.fextralife.com/Enmity_Rising) | Eastern Basin, Kehjistan | C／动线 D |
| 107 | [Thrust into the Dark](https://diablo4.wiki.fextralife.com/Thrust_into_the_Dark) | Nahantu | C／动线 D |
| 108 | [The Hand Remembers the Blade](https://diablo4.wiki.fextralife.com/The_Hand_Remembers_the_Blade) | Nahantu | C／动线 D |
| 109 | [A Path Laid in Blood](https://diablo4.wiki.fextralife.com/A_Path_Laid_in_Blood) | Nahantu | C／动线 D |
| 110 | [Unknowing Survivors](https://diablo4.wiki.fextralife.com/Unknowing_Survivors) | Nahantu | C／动线 D |
| 111 | [Reaching Through the Veil](https://diablo4.wiki.fextralife.com/Reaching_Through_the_Veil) | Nahantu | C／动线 D |
| 112 | [A Flickering Light](https://diablo4.wiki.fextralife.com/A_Flickering_Light) | Nahantu | C／动线 D |
| 113 | [The Heart of All Rot](https://diablo4.wiki.fextralife.com/The_Heart_of_All_Rot) | Nahantu | C／动线 D |
| 114 | [To Kurast](https://diablo4.wiki.fextralife.com/To_Kurast) | Kurast, Nahantu | C／动线 D |
| 115 | [Madman, Crowned](https://diablo4.wiki.fextralife.com/Madman,_Crowned) | Kurast, Nahantu | C／动线 D |
| 116 | [Fundament of Faith](https://diablo4.wiki.fextralife.com/Fundament_of_Faith) | Kurast Undercity, Nahantu | C／动线 D |
| 117 | [Darkening Clouds](https://diablo4.wiki.fextralife.com/Darkening_Clouds) | Fortress of Hatred, Nahantu | C／动线 D |
| 118 | [Forgotten Gods](https://diablo4.wiki.fextralife.com/Forgotten_Gods) | Nahantu | C／动线 D |
| 119 | [Across the Threshold](https://diablo4.wiki.fextralife.com/Across_the_Threshold) | Nahantu | C／动线 D |
| 120 | [A Deeper Sickness](https://diablo4.wiki.fextralife.com/A_Deeper_Sickness) | Durance of Hate, Nahantu | C／动线 D |
| 121 | [Fragile Blessings](https://diablo4.wiki.fextralife.com/Fragile_Blessings) | Travincal, Nahantu | C／动线 D |
| 122 | [Reunion](https://diablo4.wiki.fextralife.com/Reunion) | Kurast, Nahantu | C／动线 D |
| 123 | [Living Memory](https://diablo4.wiki.fextralife.com/Living_Memory) | Teganze Plateau, Nahantu | C／动线 D |
| 124 | [Burning Crusade](https://diablo4.wiki.fextralife.com/Burning_Crusade) | Nahantu | C／动线 D |
| 125 | [The Way Out is Through](https://diablo4.wiki.fextralife.com/The_Way_Out_is_Through) | Lower Kurast, Nahantu | C／动线 D |
| 126 | [Perspective](https://diablo4.wiki.fextralife.com/Perspective) | Samuk, Nahantu | C／动线 D |
| 127 | [In His Footsteps](https://diablo4.wiki.fextralife.com/In_His_Footsteps) | Forgotten Beach, Nahantu | C／动线 D |
| 128 | [All Good Things](https://diablo4.wiki.fextralife.com/All_Good_Things) | Ahe Orohoh, Nahantu | C／动线 D |
| 129 | [Catharsis](https://diablo4.wiki.fextralife.com/Catharsis) | Reflection's Edge, Nahantu | C／动线 D |
| 130 | [To Walk a Different Path](https://diablo4.wiki.fextralife.com/To_Walk_a_Different_Path) | Yeyahah Trying Grounds, Nahantu | C／动线 D |
| 131 | [Presaging Fate](https://diablo4.wiki.fextralife.com/Presaging_Fate) | Aheh Orohoh, Nahantu | C／动线 D |
| 132 | [Deeds of a Champion](https://diablo4.wiki.fextralife.com/Deeds_of_a_Champion) | Windswept Cabin, Fractured Peaks | C／动线 D |

### Act VIII · 58 条

|序号|任务|地点（来源粒度）|证据|
|---|---|---|---|
| 133 | [Solace Beyond Sight](https://diablo4.wiki.fextralife.com/Solace_Beyond_Sight) | Council Chambers, Nahantu | C／动线 D |
| 134 | [Last of the Horadrim](https://diablo4.wiki.fextralife.com/Last_of_the_Horadrim) | Backwater, Hawezar | C／动线 D |
| 135 | [Hatred's Wake](https://diablo4.wiki.fextralife.com/Hatred%27s_Wake) | Ship on the way to Skovos | C／动线 D |
| 136 | [Crown of the Twin Seas](https://diablo4.wiki.fextralife.com/Crown_of_the_Twin_Seas) | Temis - Docks, Skovos | C／动线 D |
| 137 | [Between Heaven and Hell](https://diablo4.wiki.fextralife.com/Between_Heaven_and_Hell) | Temis, Skovos | C／动线 D |
| 138 | [Subterranean Secrets](https://diablo4.wiki.fextralife.com/Subterranean_Secrets) | Temis Promenade, Skovos | C／动线 D |
| 139 | [The Queen and the Saint](https://diablo4.wiki.fextralife.com/The_Queen_and_the_Saint) | Plaza Overlook, Skovos | C／动线 D |
| 140 | [What's Yet Unseen](https://diablo4.wiki.fextralife.com/What%27s_Yet_Unseen) | Fields of Seryn, Skovos | C／动线 D |
| 141 | [In the Shadow of Another](https://diablo4.wiki.fextralife.com/In_the_Shadow_of_Another) | Vision's End, Skovos | C／动线 D |
| 142 | [She Sleeps Within You](https://diablo4.wiki.fextralife.com/She_Sleeps_Within_You) | The Mind's Eye | C／动线 D |
| 143 | [Tipped Scales](https://diablo4.wiki.fextralife.com/Tipped_Scales) | The Mind's Eye | C／动线 D |
| 144 | [Quelling Hatred](https://diablo4.wiki.fextralife.com/Quelling_Hatred) | Antia's Flame, Skovos | C／动线 D |
| 145 | [The Hellborn Grove](https://diablo4.wiki.fextralife.com/The_Hellborn_Grove) | Eastlook Bluff, Skovos | C／动线 D |
| 146 | [Along the Crimson Trail](https://diablo4.wiki.fextralife.com/Along_the_Crimson_Trail) | Dais of Flagellation, Skovos | C／动线 D |
| 147 | [What Was Given](https://diablo4.wiki.fextralife.com/What_Was_Given) | Zerae's Shore, Skovos | C／动线 D |
| 148 | [Mother's Guidance](https://diablo4.wiki.fextralife.com/Mother%27s_Guidance) | The Mind's Eye | C／动线 D |
| 149 | [A Devil in the Garden](https://diablo4.wiki.fextralife.com/A_Devil_in_the_Garden) | Zerae's Shore, Skovos | C／动线 D |
| 150 | [Hands Stained Red](https://diablo4.wiki.fextralife.com/Hands_Stained_Red) | Noxious Winds, Skovos | C／动线 D |
| 151 | [Seed of Hatred](https://diablo4.wiki.fextralife.com/Seed_of_Hatred) | Temple of Life, Skovos | C／动线 D |
| 152 | [Those Who Remain](https://diablo4.wiki.fextralife.com/Those_Who_Remain) | Temple of Life, Skovos | C／动线 D |
| 153 | [A Blade's Weight](https://diablo4.wiki.fextralife.com/A_Blade%27s_Weight) | Temple of Life, Skovos | C／动线 D |
| 154 | [In Rathma's Footsteps](https://diablo4.wiki.fextralife.com/In_Rathma%27s_Footsteps) | Chamber of the Golem, Skovos | C／动线 D |
| 155 | [The Path of Riddles](https://diablo4.wiki.fextralife.com/The_Path_of_Riddles) | Fragrant Clearing, Skovos | C／动线 D |
| 156 | [A Door Was Opened](https://diablo4.wiki.fextralife.com/A_Door_Was_Opened) | Young Rathma's Refuge, Skovos | C／动线 D |
| 157 | [The Soil, The Seed, The Fruit](https://diablo4.wiki.fextralife.com/The_Soil_The_Seed_The_Fruit) | Ruins of Broken Reason, Skovos | C／动线 D |
| 158 | [The Rising Tide](https://diablo4.wiki.fextralife.com/The_Rising_Tide) | Ruins of Broken Reason, Skovos | C／动线 D |
| 159 | [Threadbare Legacy](https://diablo4.wiki.fextralife.com/Threadbare_Legacy) | Temple of Courage, Skovos | C／动线 D |
| 160 | [Wounded Souls](https://diablo4.wiki.fextralife.com/Wounded_Souls) | Athulua Garrison, Skovos | C／动线 D |
| 161 | [Scattered to the Winds](https://diablo4.wiki.fextralife.com/Scattered_to_the_Winds) | Athulua Garrison, Skovos | C／动线 D |
| 162 | [The Queen's Castaways](https://diablo4.wiki.fextralife.com/The_Queen%27s_Castaways) | Bridge of Portemos, Skovos | C／动线 D |
| 163 | [The Hateborn Sea](https://diablo4.wiki.fextralife.com/The_Hateborn_Sea) | Zerae Amphitheater, Skovos | C／动线 D |
| 164 | [Breaking the Storm](https://diablo4.wiki.fextralife.com/Breaking_the_Storm) | Myssena, Skovos | C／动线 D |
| 165 | [Glint of Light](https://diablo4.wiki.fextralife.com/Glint_of_Light) | Sunken Depths, Skovos | C／动线 D |
| 166 | [Faith and Failings](https://diablo4.wiki.fextralife.com/Faith_and_Failings) | Athulua Garrison, Skovos | C／动线 D |
| 167 | [Fate Laughs at Us All](https://diablo4.wiki.fextralife.com/Fate_Laughs_at_Us_All) | Lamenting Brume, Skovos | C／动线 D |
| 168 | [On the Hunt](https://diablo4.wiki.fextralife.com/On_the_Hunt_(Main_Quest)) | Observatory, Skovos | C／动线 D |
| 169 | [A Withering Curse](https://diablo4.wiki.fextralife.com/A_Withering_Curse) | Unyielding Soils, Skovos | C／动线 D |
| 170 | [The Void](https://diablo4.wiki.fextralife.com/The_Void) | The Cankering Center, Skovos | C／动线 D |
| 171 | [Embers at Twilight](https://diablo4.wiki.fextralife.com/Embers_at_Twilight) | The Cankering Center, Skovos | C／动线 D |
| 172 | [The Land of Fire](https://diablo4.wiki.fextralife.com/The_Land_of_Fire) | Tyrael's Encampment, Skovos | C／动线 D |
| 173 | [Some Fall, Some Jump](https://diablo4.wiki.fextralife.com/Some_Fall_Some_Jump) | Fool's Quarry, Skovos | C／动线 D |
| 174 | [A Still-Beating Heart](https://diablo4.wiki.fextralife.com/A_Still-Beating_Heart) | The Gasping Slopes, Skovos | C／动线 D |
| 175 | [The Needle's Path](https://diablo4.wiki.fextralife.com/The_Needle%27s_Path) | Mount Hefaetrus South Face, Skovos | C／动线 D |
| 176 | [Doorways to the Distant Past](https://diablo4.wiki.fextralife.com/Doorways_to_the_Distant_Past) | Temple of Wisdom, Skovos | C／动线 D |
| 177 | [The Scribe](https://diablo4.wiki.fextralife.com/The_Scribe) | Chamber of Gates, Skovos | C／动线 D |
| 178 | [The Watchman](https://diablo4.wiki.fextralife.com/The_Watchman) | Chamber of Gates, Skovos | C／动线 D |
| 179 | [The Luminary](https://diablo4.wiki.fextralife.com/The_Luminary) | Chamber of Gates, Skovos | C／动线 D |
| 180 | [The Initiate](https://diablo4.wiki.fextralife.com/The_Initiate) | Chamber of Gates, Skovos | C／动线 D |
| 181 | [Horadrim](https://diablo4.wiki.fextralife.com/Horadrim) | Chamber of Gates, Skovos | C／动线 D |
| 182 | [Death](https://diablo4.wiki.fextralife.com/Death_(Main_Quest)) | The Mind's Eye | C／动线 D |
| 183 | [One Eye Closes, One Eye Opens](https://diablo4.wiki.fextralife.com/One_Eye_Closes_One_Eye_Opens) | The First Vault, Skovos | C／动线 D |
| 184 | [The Fools](https://diablo4.wiki.fextralife.com/The_Fools) | The First Vault, Skovos | C／动线 D |
| 185 | [Smothered Flame](https://diablo4.wiki.fextralife.com/Smothered_Flame) | Mount Hefaetrus East Face, Skovos | C／动线 D |
| 186 | [The Age of Hatred](https://diablo4.wiki.fextralife.com/The_Age_of_Hatred) | Akarat's Bulwark, Skovos | C／动线 D |
| 187 | [Delivering a Promise](https://diablo4.wiki.fextralife.com/Delivering_a_Promise) | Temple of Union, Skovos | C／动线 D |
| 188 | [Lord of Hatred](https://diablo4.wiki.fextralife.com/Lord_of_Hatred_(Quest)) | Ritual Chamber, Skovos | C／动线 D |
| 189 | [A New Beginning](https://diablo4.wiki.fextralife.com/A_New_Beginning) | The Odorous Mists, Skovos | C／动线 D |
| 190 | [No Gods No Masters](https://diablo4.wiki.fextralife.com/No_Gods_No_Masters) | Light's Bastion, Skovos | C／动线 D |

## 附录 B｜大区地名与据点

每个地名只确认来源表收录（C），地理细节 D。单独列据点；场景观察与运作机制分栏。[据点源表](https://diablo4.wiki.fextralife.com/Strongholds)。

### [Fractured Peaks](https://diablo4.wiki.fextralife.com/Fractured_Peaks)

地名索引（C／逐处动线 D）：Alabaster Peak · Altar of Penitence · Altar of Martyrdom · Altar of Purity · Ashen Hollow · Baths of Crocell · Bear Tribe Refuge · Blacklung Mountain · Boulder Ridge · Camp Trenchfoot · Cathedral of Light · College of Light · Crags of Ill Wind · Dead Man's Hill · Eastern Pass · Eastern Plain · Father's Cross · Fields of Judgment · Gnarled Timbers · Heretic's Flight · Icehowl Taiga · Kor Benetar · Kor Dragan: Barracks Entry · Kor Rohavan · Kor Valar · Kor Vos · Krol Forest · Kylsik Plateau · Kyovashad · Lake Klokova · Lonely Drifts · Malthus' Perch · Margrave · Melnik's Hill · Mistral Woods · Nevesk · Nostrava · Pauper's Descent · Pine Hill · Radiance Field Cemetery · Savina Falls · Seats of Seir · Shadow Trail · Shivering Wilds · Silvered Edgelands · Sinner's Pass · Southeast Foothills · Surgat's Passage · The Anemic Falls · The Asylum Lot · The Crucible · The Deep White · The Hanged Man · The Murmuring Mill · The Sallow Riverbanks · The Silent House · Trekker's Nook · Trough of Orobas · Tsepilova Pond · Vale of Fools · Velkhova · Virtue's Point · Western Highways · Western Tunnels · Western Ways · Windfall Hollow · Windswept Cabin · Yelesna · Zeleny Lowlands。

|据点|证据|空间观察或待查|
|---|---|---|
| Malnok | B+C | [木桥实机图](https://static0.fextralifeimages.com/file/diablo4/thumb/9/92/Malnok_broken_bridge_strongholds_diablo_4_wiki_guide.png/180px-Malnok_broken_bridge_strongholds_diablo_4_wiki_guide.png)；外围处理风暴→中心迎战。 |
| Nostrava | C | 据点存在；细分路线、通路开关 D |
| Kor Dragan | C | 据点存在；细分路线、通路开关 D |

### [Dry Steppes](https://diablo4.wiki.fextralife.com/Dry_Steppes)

地名索引（C／逐处动线 D）：Akhai Prairie · Alzuuda · Bastard's Pass · Blistered Barrens · Bloodsoaked Ingress · Bluffs of Olzei · Caves of Khalos · Farobru · Foothills of Saraan · Galtmaa Bushland · Hidden Overlook · Horn of Komdor · Jirandai · Ked Bardu · Khurel Passage · Maw of Guulrahn · Orbei Monastery · Path of Stray Souls · Path of the Ill-Fated · Reach of Fulmination · Remnants of Toutai · Rift of a Thousand Eyes · Ruins of Qara-Yisu · Spine of Civo · Steppes Overrun · Tabak Whitepan · Temple of Rot · Temple of Rot: Courtyard · The Ashen Tread · The Barren Steeps · The Bleak Expanse · The Blistering Statue · The Carver's House · The Crown of Fiends · The Field of Broken Spears · The Forlorn Tread · The Onyx Watchtower · The Trail of Bones · The Wretched Strand · Undying Marches · Urlaan Quarry · Valley of the Strayed · Wanderer's Outpost Ruins · Wayfarer's Folly · Wayward Plains · Yolsuun Hold。

|据点|证据|空间观察或待查|
|---|---|---|
| The Onyx Watchtower | B+C | [据点画面](https://static0.fextralifeimages.com/file/diablo4/thumb/e/e6/The_onyx_watchtower_strongholds_diablo_4_wiki_guide.png/280px-The_onyx_watchtower_strongholds_diablo_4_wiki_guide.png)；建筑阴影切入浅土路面，具体碰撞 D。 |
| Temple of Rot | C | 据点存在；细分路线、通路开关 D |
| The Ruins of Qara-Yisu | C | 据点存在；细分路线、通路开关 D |

### [Hawezar](https://diablo4.wiki.fextralife.com/Hawezar)

地名索引（C／逐处动线 D）：Backwater · Banished Lord's Demesne · Bloodstained Altar · Bosun's Woe · Crimson Spoil · Crumbling Pass · Delusions of Zealots · Diseased Embankment · Dromir Riverbank · Exile's Heap · Faith's Edge · Fields of Desecration · Haunted Wreckage · Intruder's Claim · Last Earth · Looming Edifice · Mangrove Snarl · Marsh / Riudge Xfer · Maugan's Folly · Misshapen Labyrinth · Nymyr Highlands · Ottvik's Travail · Path of Desperation · Pilgrim's Cave · Plain's of Attrition · Revenants' Roam · Ruined Tower · Ruins of Rakhat Keep: Inner Court · Sheltered Overhang · Sodden Graveyard · The Accursed Ruins of Esret · The Cinder Wastes · The Creaking Hulls · The Dark Dross · The Endless Decay · The Fallow Tillage · The Lost City of Ureh · The Molting Shore · The Rotting Embankment · The Rustwash · The Swamp of Vanished Souls · The Tree of Whispers · Tibault's Grasp · Tszava's Slough · Unholy Highlands · Vyeresz: Temple Ruins · Wejinhani · Zarbinzet · Zurke's Hut。

|据点|证据|空间观察或待查|
|---|---|---|
| Eriman's Pyre | C | 据点存在；细分路线、通路开关 D |
| Crusader's Monument | C | 据点存在；细分路线、通路开关 D |
| Vyeresz | C | 据点存在；细分路线、通路开关 D |

### [Kehjistan](https://diablo4.wiki.fextralife.com/Kehjistan)

地名索引（C／逐处动线 D）：Abandoned Iron Wolves Garrison · Abandoned Market · Altar of Ruin · Argentek Riverbank · Blasted Scarp · Bleak Dunes · Blistering Descent · Blistering Strand · Caldeum · Central Plateau · Central Raise · Crumbled Bridge · Dahlgur Oasis · Dilapidated Aqueducts · Dimmed Grotto · Dunes of Sorrow · Eastern Basin · Echoing Cavern · Forgotten Coastline · Forgotten Overlook · Forlorn Badlands · Foul Cistern · Gates of Caldeum · Gates to Hell · Gea Kul · Howling Stronghold · Imperial Library · Iron Wolves Encampment · Jagged Coast · Lut Bahadur Outskirts · Omath's Redoubt · Pale Sands · Parched Wanderer Inn · Residential District · Road to Alcarnus · Ruins of Triune · Rusted Sands · Scorched Plateau · Scorching Dunes · Seared Basin · Searing Expanse · Shipwreck Cove · Tamuur Hinterland · Tar Pits · Uldur's Cave · Vault of Karamat · Winding Canyons · Zakarum Chapel。

|据点|证据|空间观察或待查|
|---|---|---|
| Altar of Ruin | C | 据点存在；细分路线、通路开关 D |
| Omath's Redoubt | C | 据点存在；细分路线、通路开关 D |
| Alcarnus | C | 据点存在；细分路线、通路开关 D |

### [Scosglen](https://diablo4.wiki.fextralife.com/Scosglen)

地名索引（C／逐处动线 D）：Abandoned Coast · Ancestor Heights · Ard Lands · Blycroft · Braestaig · Bronagh Expanse · Caen Adar · Carrowcrest Ruins · Cerrigar · Cerrigar Outskirts · Clocheen · Corbach · Di Falnarr · Duin Abbey · Duin Carr · Eldhaime Keep · Fainne, the Defiled Grove · Fading Statue · Firebreak Manor · Gaothmar Grasslands · Garan Brae · Gloom Pine Pass · Greenglen Meadows · Heart of the Moors · Heroes Triumph · Isle of Whispers · Laglend Fen · Lakeside · Loch Raeth · Maddux Hill · Marowen · Old Forest Clearing · Old Heimberg · Outlaws Grove · Path of Learning · Razor Shoals · Recluse Hovel · Scos Strand / High Forest Transfer · Scosglen Graveyard · Shadow Wood · Solitude · Southern Briars · Stormbreak Cove · The Blood Vale · The Cinder Woods · The Cursed Scarps · The Dark Heaths · The Dead Barks Wilderness · The Gaunt Eyrrs · The Scar · The Scorched Orchards · The Shrouded Moors · The Strandflats · The Unhallowed Pit · The Withered Scrubs · Tirmair · Torvstrath · Tur Dulra · Under the Fat Goose Inn · Valley of Passing · Vasily's Reach · Wealaf Rise · Wolden's Gorge · Woodsman's Glade。

|据点|证据|空间观察或待查|
|---|---|---|
| Túr Dúlra | C | 据点存在；细分路线、通路开关 D |
| Hope's Light | B+C | [船骸实机图](https://static0.fextralifeimages.com/file/diablo4/thumb/2/2e/Hopes_light_shipwreck_diablo_4_wiki_guide.png/300px-Hopes_light_shipwreck_diablo_4_wiki_guide.png)；绞盘形成通路，需应付袭击。 |
| Moordaine's Lodge | C | 据点存在；细分路线、通路开关 D |

### [Nahantu](https://diablo4.wiki.fextralife.com/Nahantu)

地名索引（C／逐处动线 D）：Lingering Hatred · Teganze · Travincal · Necropolis · The River Gate。

|据点|证据|空间观察或待查|
|---|---|---|
| The Festering Dark | C | 据点存在；细分路线、通路开关 D |
| Chakhir | C | 据点存在；细分路线、通路开关 D |
| Kichuk | C | 据点存在；细分路线、通路开关 D |

### [Skovos](https://diablo4.wiki.fextralife.com/Skovos)

地名索引（C／逐处动线 D）：Akarat's Bulwark · Antia's Flame · Antia's Leap · Athulua Garrison · Archive of the Makers · Bridge of Portemos · Bridge of the Eye · Catacombs of the Old City · Cenotaph for the Purged · Cetos · Chamber of Gates · Chamber of the Golem · Charybus · Cosmic Archives · Cosmic Archives: Angelic Wing · Cosmic Archives: Infernal Wing · Cosmic Archives: Garden · Dais of Flagellation · Decaying Brinks · Derelict Courtyard · Eastlook Bluff · Fields of Seryn · Fiery End · Fool's Quarry · Foundering Caverns · Fragrant Clearing · Garden's Gate · Hall of Solitude · Heart of Hatred · Lamenting Brume · Last Refuge · Light's Bastion · Mount Hefaetrus East Face · Mount Hefaetrus South Face · Mount Karcheus · Myssena · Noxious Wilds · Observatory · Observatory Approach · Plaza Overlook · Pools of Creation · Portemos · Ritual Chamber · Ruins of Broken Reason · Saltwind · Sanctum of the Fathomless One · Scavenger's Haunt · Serrated Coast · Sewer Junction · Shepherd Hills · Shi Yugong's Haven · Sunken Catacombs · Sunken Depths · Temis · Temis - Docks · Temis Promenade · Temple of Courage · Temple of Life · Temple of the Fathomless · Temple of Union · Temple of Wisdom · The Abandoned Stench · The Anvil · The Austral Ambers · The Birthplace · The Blind Holt · The Bridge of Spring · The Cankering Center · The Closed Way · The Dead Reservoir · The First Vault · The Gasping Slopes · The Golden Boughs · The Gray Hills · The Hall of Echoes · The Odorous Mists · The Palashian Wood · The Pale Halls · The Pit of Mirrors · The Pools of Creation · The Restless Cloisters · The Roiling Maze · The Scarlet Galleries · The Sealed Wing · The Silent Scriptorium · The Sisterlands · The Waning Shore · The Winding Woods · The Wound in the World · Timeless Thicket · Tyrael's Encampment · Unyielding Soils · Vision's End · Wisdom's Reach · Wolf's March · Xanderos · Young Rathma's Refuge · Zerae Amphitheater · Zerae Marina · Zerae's Shore。

|据点|证据|空间观察或待查|
|---|---|---|
| Xanderos | C | 据点存在；细分路线、通路开关 D |
| Saltwind | C | 据点存在；细分路线、通路开关 D |
| Cosmic Archives | C | 据点存在；细分路线、通路开关 D |

## 附录 C｜命名地牢，按区域分表

标注 C 的地图编号是来源地图的图钉号，并非场内布局。A 仅说明官方曾披露案例或改造，不代表核实每个当前种子。没有明确来源的房间、阻挡与射线均为 D。

### [Fractured Peaks](https://www.wowhead.com/diablo-4/guide/dungeons/fractured-peaks)

|场景|分区|图钉|证据|已知目标或缺口|
|---|---|---|---|---|
| Anica's Claim | Malnok | 11 | C | 布局 D |
| Black Asylum | Frigid Expanse | 6 | C | 布局 D |
| Caldera Gate | The Pallid Glade | 14 | A+C | 2023 年布局调整名单；当前布局 D |
| Cultist Refuge | Nostrava | 13 | C | 布局 D |
| Dead Man's Dredge | Gale Valley | 10 | C | 布局 D |
| Defiled Catacomb | Central Taiga | 1 | A+C | 2023 年布局调整名单；当前布局 D |
| Derelict Lodge | The Pallid Glade | 15 | A+C | 2023 年布局调整名单；当前布局 D |
| Forbidden City | Sarkova Pass | 17 | A+C | 2023 年布局调整名单；当前布局 D |
| Forsaken Quarry | Frigid Expanse | 7 | C | 布局 D |
| Hallowed Ossuary | Frigid Expanse | 8 | C | 布局 D |
| Hoarfrost's Demise | Seat of the Heavens | 20 | A+C | 2023 年布局调整名单；当前布局 D |
| Immortal Emanation | Frigid Expanse | 9 | A+C | 2023 年布局调整名单；当前布局 D |
| Kor Dragan Barracks | Sarkova Pass | 18 | A+C | 2023 年布局调整名单；当前布局 D |
| Kor Valar Ramparts | Kor Valar | 23 | C | 布局 D |
| Light’s Watch | Dobrev Taiga | 4 | C | 布局 D |
| Lost Archives | Central Taiga | 2 | C | 布局 D |
| Maulwood | Dobrev Taiga | 5 | A+C | 2023 年布局调整名单；当前布局 D |
| Mercy's Reach | Sarkova Pass | 19 | C | 布局 D |
| Nostrava Deepwood | The Pallid Glade | 16 | C | 布局 D |
| Rimescar Cavern | Malnok | 12 | A+C | 2023 年布局调整名单；当前布局 D |
| Sanguine Chapel | Seat of the Heavens | 21 | C | 布局 D |
| [Tormented Ruins](https://diablo4.wiki.fextralife.com/Tormented_Ruins) | Central Taiga | 3 | C | 取钥匙→开门→清场→终室 |
| Zenith | Seat of the Heavens | 22 | C | 布局 D |

### [Dry Steppes](https://www.wowhead.com/diablo-4/guide/dungeons/dry-steppes)

|场景|分区|图钉|证据|已知目标或缺口|
|---|---|---|---|---|
| Ancient's Lament | Untamed Scarps | 15 | C | 布局 D |
| Betrayer's Row | The Accursed Wastes | 9 | C | 布局 D |
| Bloodsoaked Crag | Untamed Scarps | 16 | C | 布局 D |
| Buried Halls | Jakha Basin | 12 | C | 布局 D |
| Carrion Fields | The Scarred Coast | 21 | C | 布局 D |
| [Champion's Demise](https://diablo4.wiki.fextralife.com/Champion%27s_Demise) | Untamed Scarps | 17 | C | 三件石刻归位→进入首领区 |
| Charnel House | Untamed Scarps | 19 | C | 布局 D |
| Dark Ravine | Abahru Rift | 2 | C | 布局 D |
| Forgotten Depths | Dindai Flats | 20 | C | 布局 D |
| Grinning Labyrinth | Khargai Crags | 5 | C | 布局 D |
| Guulrahn Canals | Jakha Basin | 14 | C | 布局 D |
| Guulrahn Slums | Jakha Basin | 13 | C | 布局 D |
| Komdor Temple | The Scarred Coast | 22 | C | 布局 D |
| Mournfield | Khargai Crags | 4 | C | 布局 D |
| Onyx Hold | The Onyx Watchtower | 6 | C | 布局 D |
| Pallid Delve | Qara Yisu | 10 | C | 布局 D |
| Path of the Blind | Khargai Crags | 3 | C | 布局 D |
| Sealed Archives | Untamed Scarps | 18 | C | 布局 D |
| Seaside Descent | Kotama Grasslands | 1 | C | 布局 D |
| Shifting City | Qara Yisu | 11 | C | 布局 D |
| Whispering Vault | Chambatar Ridge | 8 | C | 布局 D |

### [Hawezar](https://www.wowhead.com/diablo-4/guide/dungeons/hawezar)

|场景|分区|图钉|证据|已知目标或缺口|
|---|---|---|---|---|
| Akkhan's Grasp | Fethis Wetlands | 11 | C | 布局 D |
| Ancient Reservoir | Rotspill Delta | 21 | C | 布局 D |
| Bastion of Faith | Umir Plateau | 4 | C | 布局 D |
| Belfry Zakara | Rotspill Delta | 23 | C | 布局 D |
| [Blind Burrows](https://diablo4.wiki.fextralife.com/Blind_Burrows) | Fethis Wetlands | 8 | C | 三名感染者→巢室首领 |
| Earthen Wound | Umir Plateau | 7 | C | 布局 D |
| Endless Gates | Umir Plateau | 5 | C | 布局 D |
| Faceless Shrine | Forsaken Coast | 17 | C | 布局 D |
| Fetid Mausoleum | The Writhing Mire | 20 | C | 布局 D |
| Ghoa Ruins | Toxic Fens | 16 | C | 布局 D |
| Haunted Refuge | Rotspill Delta | 22 | C | 布局 D |
| Heathen's Keep | Dismal Foothills | 2 | C | 布局 D |
| Iron Hold | Fethis Wetlands | 12 | C | 布局 D |
| Leviathan's Maw | Toxic Fens | 15 | C | 布局 D |
| Light's Refuge | Dismal Foothills | 3 | C | 布局 D |
| Lost Keep | Umir Plateau | 6 | C | 布局 D |
| Maugan's Works | Fethis Wetlands | 9 | C | 布局 D |
| Oblivion | Eriman's Pyre | 1 | C | 布局 D |
| Ruins of Eridu | Toxic Fens | 14 | C | 布局 D |
| Serpent's Lair | Blightmarsh | 19 | C | 布局 D |
| Shadowed Plunge | Vyeresz | 13 | C | 布局 D |
| Steadfast Barracks | Fethis Wetlands | 10 | C | 布局 D |
| Witchwater | Blightmarsh | 18 | C | 布局 D |

### [Kehjistan](https://www.wowhead.com/diablo-4/guide/dungeons/kehjistan)

|场景|分区|图钉|证据|已知目标或缺口|
|---|---|---|---|---|
| Abandoned Mineworks | Scouring Sands | 10 | C | 布局 D |
| Collapsed Vault | Amber Sands | 5 | C | 布局 D |
| Conclave | Southern Expanse | 18 | C | 布局 D |
| Corrupted Grotto | Ragged Coastline | 19 | C | 布局 D |
| Crumbling Hekma | Omath's Stronghold | 16 | C | 布局 D |
| Crusaders' Cathedral | Caldeum | 12 | C | 布局 D |
| Deserted Underpass | Caldeum | 15 | C | 布局 D |
| Fading Echo | Scouring Sands | 8 | C | 布局 D |
| Forgotten Ruins | Ragged Coastline | 22 | C | 布局 D |
| Haken's Refuge | Southern Expanse | 17 | C | 布局 D |
| Halls of the Damned | Scouring Sands | 9 | C | 布局 D |
| Heretic's Asylum | Ragged Coastline | 23 | C | 布局 D |
| Inferno | Amber Sands | 6 | C | 布局 D |
| Prison of Caldeum | Caldeum | 14 | C | 布局 D |
| Putrid Aquifer | Ragged Coastline | 20 | C | 布局 D |
| Renegade's Retreat | Caldeum | 11 | C | 布局 D |
| Sepulcher of the Forsworn | Alter of Ruin | 1 | C | 布局 D |
| Shivta Ruins | Amber Sands | 4 | C | 布局 D |
| [Sirocco Caverns](https://diablo4.wiki.fextralife.com/Sirocco_Caverns) | Scouring Sands | 7 | C | 三座蛛塔→换区→两名召蛛者 |
| Sunken Library | Amber Sands | 3 | C | 布局 D |
| Tomb of the Saints | Amber Sands | 2 | C | 布局 D |
| Uldur's Cave | Ragged Coastline | 21 | C | 布局 D |
| Yshari Sanctum | Caldeum | 13 | C | 布局 D |

### [Scosglen](https://www.wowhead.com/diablo-4/guide/dungeons/scosglen)

|场景|分区|图钉|证据|已知目标或缺口|
|---|---|---|---|---|
| Aldurwood | The Shrouded Moors | 20 | C | 布局 D |
| Broken Bulwark | Westering Lowlands | 7 | C | 布局 D |
| Calibel's Mine | Northshore | 3 | C | 布局 D |
| Demon's Wake | Westering Lowlands | 8 | C | 布局 D |
| Domhainne Tunnels | Strand | 13 | C | 布局 D |
| Feral's Den | Moordaine Lodge | 18 | C | 布局 D |
| Flooded Depths | Hope's Light | 1 | A+C | 2022 年开发展示同名样例：绳索连接干堡和积水区；现版种子 D |
| Garan Hold | Strand | 15 | C | 布局 D |
| Hive | Highland Wilds | 24 | C | 布局 D |
| Howling Warren | Northshore | 4 | C | 布局 D |
| Jalal's Vigil | The Shrouded Moors | 19 | C | 布局 D |
| Luban's Rest | Strand | 14 | C | 布局 D |
| Maddux Watch | Highland Wilds | 23 | C | 布局 D |
| Mariner's Refuge | Strand | 16 | C | 布局 D |
| Oldstones | The Downs | 21 | C | 布局 D |
| Penitent Cairns | Wailing Hills | 11 | C | 布局 D |
| Raethwind Wilds | Wailing Hills | 10 | C | 布局 D |
| [Sarat's Lair](https://diablo4.wiki.fextralife.com/Sarat%27s_Lair) | The Downs | 22 | C | 三座蛛塔→蛛后巢室 |
| Stockades | Cerrigar | 9 | C | 布局 D |
| Sunken Ruins | Northshore | 2 | C | 布局 D |
| Twisted Hollow | Moordaine Lodge | 17 | C | 布局 D |
| Underroot | Tur Dulra | 6 | C | 布局 D |
| Vault of the Forsaken | Wailing Hills | 12 | C | 布局 D |
| Whispering Pines | Highland Wilds | 25 | C | 布局 D |
| Wretched Delve | Tur Dulra | 5 | C | 布局 D |

### [Nahantu](https://www.wowhead.com/diablo-4/guide/dungeons/nahantu)

|场景|分区|图钉|证据|已知目标或缺口|
|---|---|---|---|---|
| Beast Graveyard | Field of Giants | 7 | C | 布局 D |
| Betrayed Tomb | The Festering Dark | 11 | C | 布局 D |
| Caves of Kutokue | Kichuk | 1 | C | 布局 D |
| Farai Cliffs | Teganze Plateau | 3 | C | 布局 D |
| Feeding Grounds | Five Hills | 15 | C | 布局 D |
| Forge of Malice | Lingering Hatred | 20 | C | 布局 D |
| Forgotten Remains | Field of Giants | 5 | C | 布局 D |
| Hallowed Stones | Restless Canopy | 9 | C | 布局 D |
| Hierophant Pyre | Lingering Hatred | 21 | C | 布局 D |
| Iron Cenotaph | Seven Stones | 17 | C | 布局 D |
| Murmuring Spiral | Seven Stones | 18 | C | 布局 D |
| Putrescent Larder | Five Hills | 14 | C | 布局 D |
| Razak's Descent | Seven Stones | 16 | C | 布局 D |
| Remnants of Rage | Lingering Hatred | 19 | C | 布局 D |
| Ruined Wild | Field of Giants | 6 | C | 布局 D |
| Seething Underpass | Five Hills | 13 | C | 布局 D |
| Skatsimi Fane | Teganze Plateau | 2 | C | 布局 D |
| Sleepless Hollow | Teganze Plateau | 4 | C | 布局 D |
| Ularian Sepulcher | Restless Canopy | 10 | C | 布局 D |
| Vile Hive | Restless Canopy | 8 | C | 布局 D |

### [Skovos](https://diablo4.wiki.fextralife.com/Subcontent:Dungeons_7_Skovos)

|场景|分区|图钉|证据|已知目标或缺口|
|---|---|---|---|---|
| [Temis Sewers](https://diablo4.wiki.fextralife.com/Temis_Sewers) | Temis Promenade | - | C | Sewer Junction 击败目标→解锁 Hall of Solitude；主线关联 |
| [Atrapos Grove](https://diablo4.wiki.fextralife.com/Atrapos_Grove) | Eastlook Bluff | - | C | 布局 D |
| [The Mind's Eye](https://diablo4.wiki.fextralife.com/The_Mind%27s_Eye) | Mount Karcheus | - | C | 布局 D |
| [Archive of the Makers](https://diablo4.wiki.fextralife.com/Archive_of_the_Makers) | Temple of Life | - | C | 布局 D |
| [The Closed Way](https://diablo4.wiki.fextralife.com/The_Closed_Way) | Temple of Life | - | C | 布局 D |
| [Labyrinthine Grove](https://diablo4.wiki.fextralife.com/Labyrinthine_Grove) | Fragrant Clearing | - | C | 布局 D |
| [Zerae Marina](https://diablo4.wiki.fextralife.com/Zerae_Marina) | Potermos | - | C | 布局 D |
| [Derelict House](https://diablo4.wiki.fextralife.com/Derelict_House) | Potermos | - | C | 布局 D |
| [Foundering Caverns](https://diablo4.wiki.fextralife.com/Foundering_Caverns) | Myssena | - | C | 布局 D |
| [Bowels of the Old City](https://diablo4.wiki.fextralife.com/Bowels_of_the_Old_City) | The Cankering Center | - | C | 布局 D |
| [Tunnels of Hefaetrus](https://diablo4.wiki.fextralife.com/Tunnels_of_Hefaetrus) | The Gasping Slopes | - | C | 布局 D |
| [Scoriaceous Path](https://diablo4.wiki.fextralife.com/Scoriaceous_Path) | The Gasping Slopes | - | C | 布局 D |
| [Pools of Creation](https://diablo4.wiki.fextralife.com/Pools_of_Creation) | Temple of Union | - | C | 布局 D |
| [Kraken's Corpse](https://diablo4.wiki.fextralife.com/Kraken%27s_Corpse) | Zerae's Shore | - | C | 布局 D |
| [Sunken Villa](https://diablo4.wiki.fextralife.com/Sunken_Villa) | The Odorous Mists | - | C | 布局 D |
| [Treacherous Mineshaft](https://diablo4.wiki.fextralife.com/Treacherous_Mineshaft) | The Gray Hills | - | C | 布局 D |
| [Deadwater Tunnels](https://diablo4.wiki.fextralife.com/Deadwater_Tunnels) | Scavenger's Haunt | - | C | 布局 D |

## 附录 D｜地下室逐项索引

C 表示名录收录及其原始分区字段，D 表示单间图与内部事件未逐一验证。超链接为源表原有定位入口；不以入口 ID 推定关内布局。

### [Fractured Peaks](https://diablo4.wiki.fextralife.com/Subcontent:Fractured_Peaks_2_Fractured_Peaks_Cellars)

|名称|原表分区|证据|
|---|---|---|
| [Abandoned Shack](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18873) | Desolate Highlands | C／室内 D |
| [Forsaken Mine](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16254) | Desolate Highlands | C／室内 D |
| [Frigid Cellar](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18869) | Desolate Highlands | C／室内 D |
| [Frozen Tunnel](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16265) | Desolate Highlands | C／室内 D |
| [Haunted Burrow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16252) | Desolate Highlands | C／室内 D |
| [Iceworn Cellar](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16253) | Desolate Highlands | C／室内 D |
| [Infested Cottage](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16256) | Desolate Highlands | C／室内 D |
| [Red Cellar](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16402) | Desolate Highlands | C／室内 D |
| [Disturbed Grave](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16257) | Dobrev Taiga | C／室内 D |
| [Flooded Mine](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16258) | Dobrev Taiga | C／室内 D |
| [Hermit's Abode](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16255) | Dobrev Taiga | C／室内 D |
| [Savina Hideout](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16267) | Dobrev Taiga | C／室内 D |
| [Bloodstained Cellar](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16262) | Frigid Expanse | C／室内 D |
| [Geyser Sinkhole](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16272) | Frigid Expanse | C／室内 D |
| [Gruesome Storage](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16263) | Frigid Expanse | C／室内 D |
| [Velkhova Inn](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16271) | Frigid Expanse | C／室内 D |
| [Howling Den](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16259) | Gale Valley | C／室内 D |
| [Infested Mill](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16261) | Gale Valley | C／室内 D |
| [Tsepilova Larder](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16260) | Gale Valley | C／室内 D |
| [Frosty Mine](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16249) | Sarkova Pass | C／室内 D |
| [Gambler's Hideout](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16251) | Sarkova Pass | C／室内 D |
| [Icy Grave](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16273) | Sarkova Pass | C／室内 D |
| [Sanctified Study](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18870) | Sarkova Pass | C／室内 D |
| [The Red Cellar](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18871) | Sarkova Pass | C／室内 D |
| [Saint's Hideout](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16270) | Seat of the Heavens | C／室内 D |
| [Saint's Rest](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16269) | Seat of the Heavens | C／室内 D |
| [Collapsed Cavern](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16268) | Seat of the Heavens | C／室内 D |
| [Bitter Cave](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18872) | The Pallid Glade | C／室内 D |
| [Blacklung Mine](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16275) | The Pallid Glade | C／室内 D |
| [Brinewood Delve](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16266) | The Pallid Glade | C／室内 D |
| [Lakeside Retreat](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16274) | The Pallid Glade | C／室内 D |
| [Oleg's Hideout](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16264) | The Pallid Glade | C／室内 D |
| [Secluded Cabin](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=16401) | The Pallid Glade | C／室内 D |

### [Dry Steppes](https://diablo4.wiki.fextralife.com/Subcontent:Dry_Steppes_2_Dry_Steppes_Cellars)

|名称|原表分区|证据|
|---|---|---|
| [Rotting Pit](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18930) | Chambatar Ridge | C／室内 D |
| [Steamy Chasm](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18431) | Chambatar Ridge | C／室内 D |
| [Cannibals' Foothold](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18927) | Dindai Flats | C／室内 D |
| [Family Cellar](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18926) | Dindai Flats | C／室内 D |
| [Monk's Retreat](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18426) | Dindai Flats | C／室内 D |
| [Blood-Soaked Spence](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18428) | Jakha Basin | C／室内 D |
| [Decrepit Hive](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18936) | Khargai Crags | C／室内 D |
| [Arid Tunnel](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18928) | Kotama Grasslands | C／室内 D |
| [Briny Cavern](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18482) | Kotama Grasslands | C／室内 D |
| [Cutpurse's Hoard](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18929) | Kotama Grasslands | C／室内 D |
| [Fetid Pit](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18933) | Kotama Grasslands | C／室内 D |
| [Grain Storage](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18934) | Kotama Grasslands | C／室内 D |
| [Zolaya's Hideout](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18932) | Kotama Grasslands | C／室内 D |
| [Dark Hollow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18892) | The Accursed Wastes | C／室内 D |
| [Desolate Vault](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18891) | The Accursed Wastes | C／室内 D |
| [Dusty Mineshaft](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18527) | The Accursed Wastes | C／室内 D |
| [Eroded Cave](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18925) | The Scarred Coast | C／室内 D |
| [Seaside Cavern](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18512) | The Scarred Coast | C／室内 D |
| [Hinterlands Shelter](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18513) | The Scarred Coast | C／室内 D |
| [Lost Monument Crypt](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18924) | The Scarred Coast | C／室内 D |
| [Abahru Sinkhole](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18931) | Tusmaa Rift | C／室内 D |
| [Barren Cave](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18889) | Untamed Scarps | C／室内 D |
| [Cannibal's Hold](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18510) | Untamed Scarps | C／室内 D |
| [Marauder's Hideaway 1](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18433) | Untamed Scarps | C／室内 D |
| [Sun-Bleached Excavation](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18890) | Untamed Scarps | C／室内 D |

### [Hawezar](https://diablo4.wiki.fextralife.com/Subcontent:Hawezar_2_Hawezar_Cellars)

|名称|原表分区|证据|
|---|---|---|
| [Bleak Basement](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18461) | Blightmarsh | C／室内 D |
| [Slimy Cavern](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18462) | Blightmarsh | C／室内 D |
| [Strange Refuge](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18881) | Blightmarsh | C／室内 D |
| [Swarmed Mineshaft](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18897) | Blightmarsh | C／室内 D |
| [Bloodpox Infestation](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18882) | Dismal Foothills | C／室内 D |
| [Cinder Shack](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18457) | Dismal Foothills | C／室内 D |
| [Feeding Den](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18884) | Dismal Foothills | C／室内 D |
| [Mountain Storeroom](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18883) | Dismal Foothills | C／室内 D |
| [Cursed Cabin](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18900) | Fethis Wetlands | C／室内 D |
| [Dark Catacomb](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18450) | Fethis Wetlands | C／室内 D |
| [Desecrated Cellar](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18901) | Fethis Wetlands | C／室内 D |
| [Swamped Hideout](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18899) | Fethis Wetlands | C／室内 D |
| [Aya's Hideaway](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18570) | Forsaken Coast | C／室内 D |
| [Fetid Hive](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18894) | Forsaken Coast | C／室内 D |
| [Isolated Shack](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18893) | Forsaken Coast | C／室内 D |
| [Tidal Burrow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18896) | Forsaken Coast | C／室内 D |
| [Waterlogged Grave](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18895) | Forsaken Coast | C／室内 D |
| [Belfry Zakara](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18880) | Rotspill Delta | C／室内 D |
| [Decaying Cavern](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18465) | Rotspill Delta | C／室内 D |
| [Flooded Burial Pit](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18877) | Rotspill Delta | C／室内 D |
| [Shipwreck Shack](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18878) | Rotspill Delta | C／室内 D |
| [Swamp Hovel](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18879) | Rotspill Delta | C／室内 D |
| [Eldritch Conclave](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18875) | The Writhing Mire | C／室内 D |
| [Mire Hideout](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18876) | The Writhing Mire | C／室内 D |
| [Sunken Hut](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18874) | The Writhing Mire | C／室内 D |
| [Swamp Nest](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18568) | The Writhing Mire | C／室内 D |
| [Tormented Pit](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18566) | The Writhing Mire | C／室内 D |
| [Rotting Cave](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18577) | Toxic Fens | C／室内 D |
| [Shoreside Shack](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18575) | Toxic Fens | C／室内 D |
| [Toxic Mine](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18460) | Toxic Fens | C／室内 D |
| [Commandeered Lodge](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18903) | Umir Plateau | C／室内 D |
| [Holy Refuge](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18902) | Umir Plateau | C／室内 D |
| [Rocky Burrow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18904) | Umir Plateau | C／室内 D |
| [Shadowed Plunge](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18898) | Vyeresz | C／室内 D |

### [Kehjistan](https://diablo4.wiki.fextralife.com/Subcontent:Kehjistan_2_Kehjista_Cellars)

|名称|原表分区|证据|
|---|---|---|
| [Blighted Burrow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18922) | Amber Sands | C／室内 D |
| [Bone Dust Hollow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18921) | Amber Sands | C／室内 D |
| [Festering Tunnels](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18520) | Amber Sands | C／室内 D |
| [Foul Grotto](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18533) | Amber Sands | C／室内 D |
| [Man-eater's Lair](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18923) | Amber Sands | C／室内 D |
| [Ravaged Ruins](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18907) | Amber Sands | C／室内 D |
| [City Armory](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18913) | Caldeum | C／室内 D |
| [Derelict Tunnel](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18558) | Caldeum | C／室内 D |
| [Deserted Textile Shop](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18908) | Caldeum | C／室内 D |
| [Hideout Entrance](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18914) | Caldeum | C／室内 D |
| [Knight's Lodging](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18910) | Caldeum | C／室内 D |
| [Mysterious Gateway](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18911) | Caldeum | C／室内 D |
| [Osric's Garrison](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18909) | Caldeum | C／室内 D |
| [Penitent Temple](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18912) | Caldeum | C／室内 D |
| [Festering Burrow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18918) | Ragged Coastline | C／室内 D |
| [Forgotten Outpost](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18920) | Ragged Coastline | C／室内 D |
| [Ravan's Folly](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18542) | Ragged Coastline | C／室内 D |
| [Sodden Burrow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18544) | Ragged Coastline | C／室内 D |
| [Triune Hideout](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18919) | Ragged Coastline | C／室内 D |
| [Forlorn Cavern](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18560) | Scouring Sands | C／室内 D |
| [Foul Den](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18905) | Scouring Sands | C／室内 D |
| [Groundskeeper's Shed](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18885) | Scouring Sands | C／室内 D |
| [Hellish Pit](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18886) | Scouring Sands | C／室内 D |
| [Raider's Mine](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18906) | Scouring Sands | C／室内 D |
| [Rancid Vermin Nest](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18888) | Scouring Sands | C／室内 D |
| [Sandy Ruins](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18887) | Scouring Sands | C／室内 D |
| [Commandeered House](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18917) | Southern Expanse | C／室内 D |
| [Hakan's Hot Spring](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18915) | Southern Expanse | C／室内 D |
| [Marauder's Hideaway 2](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18916) | Southern Expanse | C／室内 D |
| [Webbed Den](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18546) | Southern Expanse | C／室内 D |
| [Wicked Sanctum](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18551) | Southern Expanse | C／室内 D |

### [Scosglen](https://diablo4.wiki.fextralife.com/Subcontent:Scosglen_2_Scosglen_Cellars)

|名称|原表分区|证据|
|---|---|---|
| [Fisherman's Rest](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18938) | Deep Forest | C／室内 D |
| [Lost Ritual Site](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18935) | Deep Forest | C／室内 D |
| [Webbed Lode](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18483) | Deep Forest | C／室内 D |
| [Embered Recess](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18948) | Highland Wilds | C／室内 D |
| [Hillside Storage](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18421) | Highland Wilds | C／室内 D |
| [Nefarious Hollow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18949) | Highland Wilds | C／室内 D |
| [Remote Shelter](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18508) | Highland Wilds | C／室内 D |
| [Seared Hollow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18950) | Highland Wilds | C／室内 D |
| [Forgotten Shack](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18489) | Northshore | C／室内 D |
| [Rotting Outhouse](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18492) | Northshore | C／室内 D |
| [Watery Sinkhole](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18942) | Northshore | C／室内 D |
| [Ancient Grave](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18415) | Strand | C／室内 D |
| [Drowned Burrow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18945) | Strand | C／室内 D |
| [Garan Undercroft](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18944) | Strand | C／室内 D |
| [Scorched Cellar](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18940) | Strand | C／室内 D |
| [Abandoned Smuggler's Den](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18946) | The Downs | C／室内 D |
| [Decrepit Cellar](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18413) | The Downs | C／室内 D |
| [Disturbed Arachnid Tunnels](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18505) | The Downs | C／室内 D |
| [Wretch's Stow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18947) | The Downs | C／室内 D |
| [Infested Basement](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18941) | The Emerald Chase | C／室内 D |
| [Moldy Cavern](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18939) | The Emerald Chase | C／室内 D |
| [Infested Pit](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18420) | The Shrouded Moors | C／室内 D |
| [Overgrown Outpost](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18951) | The Shrouded Moors | C／室内 D |
| [Abandoned Cottage](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18943) | Wailing Hills | C／室内 D |
| [Meat Locker](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18937) | Westering Lowlands | C／室内 D |
| [Smuggler's Underpass](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=18424) | Westering Lowlands | C／室内 D |

### [Nahantu](https://diablo4.wiki.fextralife.com/Subcontent:Nahantu_2_Nahantu_Cellars)

|名称|原表分区|证据|
|---|---|---|
| [Kehjan Pinnacles](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20163) | Teganze Plateau | C／室内 D |
| [Bloodstained Heights](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20164) | Teganze Plateau | C／室内 D |
| [Duelling Rivers](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20165) | Teganze Plateau | C／室内 D |
| [The Great Shelf](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20167) | Teganze Plateau | C／室内 D |
| [Seram Trails](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20166) | Teganze Plateau | C／室内 D |
| [Titan's Graveyard](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20191) | Field of Giants | C／室内 D |
| [Ripclaw Cliffs](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20169) | Field of Giants | C／室内 D |
| [Carrions Cradle](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20168) | Field of Giants | C／室内 D |
| [Diregloom Jungle](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20169) | Restless Canopy | C／室内 D |
| [Pestilence](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20171) | Restless Canopy | C／室内 D |
| [Skittering Scars](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20172) | Restless Canopy | C／室内 D |
| [Opayal Ruins](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20173) | Restless Canopy | C／室内 D |
| [The Underbrush](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20175) | Restless Canopy | C／室内 D |
| [Resi Ritual Falls](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20177) | Restless Canopy | C／室内 D |
| [Forgotten Depths](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20190) | The Festering Dark | C／室内 D；同名同区待核 |
| [Forgotten Depths](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20174) | The Festering Dark | C／室内 D；同名同区待核 |
| [Lower Kurast](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20189) | Five Hills | C／室内 D |
| [Nin-Obisu](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20184) | Five Hills | C／室内 D |
| [Vale of The Long Mists](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20185) | Five Hills | C／室内 D；同名同区待核 |
| [Vale of The Long Mists](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20186) | Five Hills | C／室内 D；同名同区待核 |
| [The Clouded Forest](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20188) | Five Hills | C／室内 D |
| [Reflections Edge](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20187) | Five Hills | C／室内 D |
| [Flowing Tears](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20183) | Seven Stones | C／室内 D |
| [Spiritcall Forest](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20182) | Seven Stones | C／室内 D |
| [Nether Valley](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20181) | Seven Stones | C／室内 D |
| [Flayer Jungle](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20180) | Lingering Hatred | C／室内 D |
| [Travincal](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20192) | Lingering Hatred | C／室内 D |
| [Spider Forest](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20179) | Lingering Hatred | C／室内 D |
| [The Sunless Holt](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20178) | Lingering Hatred | C／室内 D |

### [Skovos](https://diablo4.wiki.fextralife.com/Subcontent:Skovos_2_Skovos_Cellars)

|名称|原表分区|证据|
|---|---|---|
| [Karchean Stream](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20571) | Philios | C／室内 D |
| [Idyllic Reach](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20558) | Philios | C／室内 D |
| [Abandoned Undercroft](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20548) | Philios | C／室内 D |
| [Arcadian Grove](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20610) | Lycander | C／室内 D |
| [Corrupted Clearing](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20638) | Lycander | C／室内 D |
| [Tidal Grotto](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20624) | Lycander | C／室内 D |
| [Inundated Cellar](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20663) | Athulua | C／室内 D |
| [Sopping Swallet](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20667) | Athulua | C／室内 D |
| [Unearthed Crypt](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20672) | Athulua | C／室内 D |
| [Emersed Ruin](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20613) | Atanos | C／室内 D |
| [Benthic Trench](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20607) | Atanos | C／室内 D |
| [Abyssal Carcass](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20592) | Atanos | C／室内 D |
| [Ancient Lair](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20493) | Celestia | C／室内 D |
| [Fungal Den](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20499) | Celestia | C／室内 D |
| [Coastal Cavern](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20506) | Celestia | C／室内 D |
| [Igneous Outcrop](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20476) | Skartara | C／室内 D |
| [Hadean Remnant](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20484) | Skartara | C／室内 D |
| [Obsidian Passage](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20457) | Skartara | C／室内 D |
| [Fiery Flow](https://diablo4.wiki.fextralife.com/Interactive_Map?mapId=vm6aa1c99a3ab1741acd1afde2&markerId=20449) | Skartara | C／室内 D |

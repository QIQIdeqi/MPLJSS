# Diablo III：区域目录、生成规则与障碍复核台账

**先定能不能绕，再决定用什么挡。** 同一个东西向连接块，可以有直穿路、绕巨石的双线或断墙旁的折线。玩家能否换边、怪群何时并线、远程能否隔障攻击是三件事。不要拿瓦片接口、画面遮挡或小地图的黑区替另外两项下结论。

## 样本边界

以下为五幕 **295 条目录记录**，不是 295 张不同地图，也不是逐关实机通关。按 [4Fansites 第 I 幕](https://diablo.4fansites.de/zonen_akt_1.php) 至 [第 V 幕](https://diablo.4fansites.de/zonen_akt_5.php) 逐行统计，保留楼层、事件房、城镇、重复地名、特殊区及后加区域；**并非暴雪官方全量关卡表**。用 [路点与悬赏目录](https://raiddex.com/en/diablo-3/act-maps) 对照模式差异：例如该目录第四幕中的命运领域不是下表原始战役的必经路线。第五幕最后一条灰谷岛也不应纳入击败马萨伊尔的必经流程。目录中的类别沿用来源，不能倒推生成算法，更不代表实测碰撞。

| 幕 | 源记录 | 其中标成地牢（含随机、小型） | 其中事件单列 | 图源索引条目 | 已逐帧核验录像 |
|---|---:|---:|---:|---:|---:|
| I |86|38|0|8|0|
| II |83|44|0|2|0|
| III |44|31|0|4|0|
| IV |18|14|0|2|0|
| V |64|19|22|2|0|
| 总计 |295|146|22|18|0|

- **目录核读**：每条有序号及源页定位链接，名称是中文检索简写，非官方译名。第一至四幕事件没有单列，不等于没有事件。第三幕把一处 Randon Dungeon 拼写归为随机地牢。目录存在归类偏差，如第二幕皇宫与女巫巢穴并非都标成首领区。
- **首轮图源定位（第二轮已打开 14 张，见末尾附录）**：18 个区域索引到原图站点，读取的是检索返回的图片说明、来源及相关文字，**未对原图逐张做像素核验**。局部战斗图、玩家路线批注都不算整图证明。其余 277 条没有单独的图源行。直接查看过 [Requnix 流程图，第 1–4 页](https://www.requnix.com/wp-content/uploads/2012/06/Diablo-3-Game-Map.pdf#page=2)（图例 + 第一幕）；这是玩家绘制的 1.0.3 连接关系，不是可行走几何或现行版本。其他幕仅参考文档可读文本。
- **录像**：核对了官方分享条目及图文转述，没有获取可逐帧审查的原片；不填虚构时间戳。[Garfm 速通资料](https://www.speedrun.com/d3_ros/guides/rdkvq)列了第一、二、五幕的部分样图及[带解说录像](https://youtu.be/V-g610SwVMU)，仅作待核索引。没有在 D3 客户端做射线和寻路试验。

## 生成技术：哪些由资料支持

[暴雪官方：Ed Hanes，BlizzCon 2016，Diablo Dungeon Design](https://www.youtube.com/watch?v=tUFvhDOPA_w) 的官方说明确认讲题涵盖布局、程序生成、交互物和怪群。具体编辑器细节来自 [GameRes 图文整理](https://www.gameres.com/869806.html)，并非据早期演示猜测：

1. **固定拼装与动态拼装共用连接规范**。按方向区分接口，但同一组接口可对应不同内路。固定野外也能留出填充位，绿洲是示例。动态拼装可以先定义相邻关系、环和支路，再重抽布局。这里的 Hub/Spoke 指示例中的结构，不等于每层只由中心房辐射。
2. **交互物和怪群分开配**。物件按种类、数量、权重和触发范围配置，怪群按组和数量投放。技术展示还有批量重生成测试；没有证据表明该工具自动评估刷怪节奏或通关时长。
3. **不能通行与阻挡弹体并非同义**。图文整理的导航视图将普通不可走区与硬边界分开；硬边界同时挡移动与弹体。没有材料能证明每一堵墙、树篱、花坛或桥栏都挡所有技能，也不能用镜头遮挡推断 AI 视线。
4. **版本差异**：[2013 年第五幕测试期测绘](https://www.purediablo.com/reaper-of-souls-act-5-westmarch-maps)指出狼门至营地开头较固定，部分外区边界会变，旧区腐溃之林、南部高地则有稳定进出口。图文转述对威斯特玛的措辞自相矛盾；不把这条早期观察外推到正式版全城。

## 五幕怎么读，怎么移植

以下每段第一句是来源能支持的连接关系，后一句是给无垠边野的设计推演，不是声称 D3 实测如此。

- **I · 地下深链与野外填充穿插**。[第 2 页](https://www.requnix.com/wp-content/uploads/2012/06/Diablo-3-Game-Map.pdf#page=2)的公墓连向目标墓穴与旁支，第 3 页苦难旷野挂多个可选点，第 4 页苦痛大厅 2 到 3 之间插入高地通道和监牢。建议让玩家先看见磨坊之类的出口地标，用高树岛分开直线和外圈；外圈给洞口，内侧留能回到主路的缺口，不把每条支路都做成折返。
- **II · 开面找入口，收束进设施**。[第 5–7 页](https://www.requnix.com/wp-content/uploads/2012/06/Diablo-3-Game-Map.pdf#page=6)记录绿洲、东西水渠与沙漠地下入口。做两条通往同一目的地的路：浅滩阻走但不挡普通飞弹，岩脊同时挡走和弹体。远程可隔水输出，近战可绕岩聚怪，两条线需要不同战术。
- **III · 通过口与侧翼打包**。[第 8 页](https://www.requnix.com/wp-content/uploads/2012/06/Diablo-3-Game-Map.pdf#page=8)有战场、桥面流程与可选地下分支。把会合点放在桥后宽区，而非桥中央；桥前提供可绕的箱堆，允许玩家主动压队形或转身绕开，不能让窄道只剩下无脑堵口。
- **IV · 分支的价值取决于返回代价**。[第四幕目录](https://diablo.4fansites.de/zonen_akt_4.php)区分花园、裂隙、支线圣所和尖塔段。做单入口短袋与回环的对照：袋形侧房允许眼前可见的回报，长支路则提供回接，避免空跑。花园图不能证明跨平台射击规则。
- **V · 城区短房、湿地深洞、战场特殊入口**。[资料片成就表](https://rnd-diversions.blogspot.com/2014/05/diablo-3-act-v-books-and-dungeons.html)将瘟疫隧道、骸骨库、险洞与卢雷洞分别挂在老城、高地与湿地，流放者领域入口依赖战场怪物。可以把外形相同的街角分成普通门、短事件和通往双层地牢的深入口三档；深入口需要提前给地标，不能伪装成无关装饰。

## 秘境单列：是抽样池，不是第六幕

- [暴雪《Rift Fishing》](https://news.blizzard.com/en-us/article/20541708/developer-chronicles-rift-fishing)：影响结果的有分支数、房间大小、怪群和守护者。2.4.3 缩小单层平均规模以降低单层极差对整局的支配，并处理天堂大空白等个例。挑战秘境则固定布局、怪群与角色条件，是适合比较同图操作的对照。
- [2.7.3 正式说明](https://news.blizzard.com/en-us/article/23785083/season-26-the-fall-of-the-nephalem-has-ended)：大秘境池加入苦难旷野、凄凉沙漠、荆棘墓园，移除卡尔蒂姆下水道和隐蔽引水渠，地图与怪群概率另调。欧雷克之梦另有筛选池。[2.7.6 说明](https://news.blizzard.com/en-us/article/23999068/season-29-visions-of-enmity-has-concluded)还调整战场等图的检查点。**这是版本增删样本，不是完整现行池**。不把普通秘境、挑战秘境、大秘境和随机种子重复计入目录。
- 无垠边野建议：用同一生成种子固定入口、出口、精英预算和玩家构筑，分别运行开面、绕障、窄口后开面三种结构。记录首群接敌距离、聚怪后能否换边、连续无怪时间、单位进度绕行距离和最差十分位；先修极端长空跑与单出口死堵，再比较平均击杀量。生成校验分“玩家通行 / 最大怪宽度 / 普通弹体 / AI 视线 / 镜头遮挡”五层，尤其要验证围栏端点、坡顶及桥口，不能共用一个遮挡标记。

## 图源逐项索引（待原图和录像核验）

|区域号|原图|可追查的内容与限制|
|---|---|---|
|1.20|[大教堂一层](https://cdn.wikiwiki.jp/to/w/diablo3blizz/The%20Secret%20Level/%3A%3Aref/CathLvl1-Black_Mushroom.png.webp?rev=4da0da6540ad3db6de38250276f4add3&t=20180620083517)|黑蘑菇搜寻路线，不能当成教堂唯一解。|
|1.22|[悲泣荒原](https://i.sstatic.net/1lqok.jpg)|吊树候选点的叠图；候选区不等于每局全出现。|
|1.27|[亵渎墓穴一层](https://di.diablowiki.net/images/f/f1/Defiled_crypts_map4.jpg)|入口后分叉；实例无法推出墓穴分支权重。|
|1.37|[苦难旷野](https://i.sstatic.net/ts4EN.jpg)|多个填充区嵌在同一野外轮廓里；磨坊和地下入口不能当作同类交互点。|
|1.57|[淹没神殿](https://2.bp.blogspot.com/-_wYMKoVsSFE/T7JQyzae8JI/AAAAAAAAFIM/PsNZyjSjIRA/s1600/temple2.jpg)|神殿任务与对话叠层，非全域导航图。|
|1.54|[卡兹拉巢穴](https://www.diablowiki.net/images/0/07/Khazra_den_map.jpg)|卡兹拉巢穴局部支路；洞口位置和内部路线分开看。|
|1.63|[蛛后洞](https://2.bp.blogspot.com/-58xK1GwImps/VAQ_NJ2UUKI/AAAAAAAACyQ/K-8GzULyF9s/s1600/%E3%82%A2%E3%83%A9%E3%83%8D%E3%82%A2%E3%81%AE%E6%B4%9E%E7%AA%9F%EF%BC%92.jpg)|日文标注的分区线路；狭入口之后出现分岔。|
|1.66|[南部高地](https://kb.speeddemosarchive.com/images/e/e9/Diablo3_SouthernHighlands.jpg)|失车候选点散在不同方位，并非唯一坐标。|
|2.43|[达尔格绿洲](https://upload.inven.co.kr/upload/2012/06/11/bbs/i3874816980.jpg?MW=800)|分段拼合的绿洲地形和地下入口，与技术分享的填充块例子对照。|
|2.67|[凄凉沙漠](https://upload.inven.co.kr/upload/2012/06/16/bbs/i4709441722.jpg)|用两种颜色标注位置，需回查标注图例，不从颜色推导引擎权重。|
|3.26|[杀戮战场](https://i.gyazo.com/7ce08afbc8db2d5ce7c5dca7a73427d0.png)|地图边缘多处冰霜洞候选点；不是七个同时存在的洞。|
|3.31|[拉基斯路口](https://www.numerama.com/content/uploads/2017/07/capture-decran-24.png)|战斗片段而非全图；走廊不能证明整条路线都等宽。|
|3.35|[亚瑞特巨坑一层](https://upload.inven.co.kr/upload/2013/04/11/bbs/i3384608359.jpg?MW=800)|玩家标注行进路线及精英位置，巨坑两层为同张资料；不视为保证生成。|
|3.36|[罪罚塔一层](https://push-2739.5centscdn.com/http/diablo/uploads/2020/03/diablo-3-campaign-00846.jpg)|窄桥战斗局部，不据此推断全塔布局。|
|4.3|[希望花园一层](https://i.sstatic.net/stlok.jpg)|路廊与圆形空间连接，目标叠在图上；未验证跨空射击。|
|4.15|[银光尖塔二层](https://cdn.wikiwiki.jp/to/w/diablo3blizz/Set%20Dungeons/%3A%3Aref/locate_monk_02.png.webp?rev=585261a426b1c8129fa9d6830a914b2a&t=20191016204951)|标注套装地下城入口；属于后续模式标记，不等于战役必经。|
|5.22|[贵族墓庭](https://www.supersoluce.com/sites/default/files/node/47351/diablo-iii-les-ames-des-morts-024.jpg)|庭院出口周围有器皿、灯柱；是否阻挡行走和子弹未知。|
|5.36|[溺水之径](https://i.imgur.com/fwVduNP.jpg)|传送点与可选事件分离，不能凭一张图判断事件概率。|

## 逐项覆盖表

序号是本表定位符，非游戏内部 ID。点击名称跳到对应目录文本；同名项按序号和上级区域区分。图源列“待核”表示上节有候选图而未逐张验证；“无”表示仅目录，二者均无逐帧视频证据。

### 第 1 幕 · 86 条

|序号|目录定位（中文简写）|来源分类|图源|
|---|---|---|---|
|1.1|[高路](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Der%20Hochweg)|外区|无|
|1.2|[新崔斯特姆](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Neu-Tristram)|城镇|无|
|1.3|[屠牛旅店](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Gasthaus%20zum%20Geschlachteten%20Kalb)|建筑|无|
|1.4|[莉娅房间](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Leahs%20Zimmer)|建筑|无|
|1.5|[凯恩之家](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Cains%20Haus)|建筑|无|
|1.6|[诅咒地窖](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Keller%20der%20Verdammten)|建筑|无|
|1.7|[旧镇路](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Stra%C3%9Fe%20nach%20Alt-Tristram)|外区|无|
|1.8|[湿窖](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Klammer%20Keller)|随机建筑|无|
|1.9|[霉窖](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Modriger%20Keller)|随机建筑|无|
|1.10|[井下洞](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Die%20H%C3%B6hle%20unter%20dem%20Brunnen)|随机地牢|无|
|1.11|[乱葬坑](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Massengrab)|随机地牢|无|
|1.12|[潮湿地窖](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Feuchter%20Keller)|随机建筑|无|
|1.13|[奇想郡](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Grafschaft%20Launebach)|特殊关|无|
|1.14|[旧镇遗迹](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Die%20alten%20Ruinen)|外区|无|
|1.15|[品质之井](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Quell%20der%20Qualti%C3%A4t)|随机地牢|无|
|1.16|[暗窖](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=D%C3%BCsterer%20Keller)|随机建筑|无|
|1.17|[艾德莉亚小屋](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Adrias%20H%C3%BCtte)|外区|无|
|1.18|[隐秘地窖](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Der%20versteckte%20Keller)|建筑|无|
|1.19|[教堂外区](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Kathedrale)|外区|无|
|1.20|[大教堂一层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Kathedrale%20-%20Ebene%201)|地牢|待核|
|1.21|[李奥瑞克通道](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Leorics%20Korridor)|地牢|无|
|1.22|[悲泣荒原](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Hain%20des%20Wehklagens)|外区|待核|
|1.23|[沉沦魔洞一层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=H%C3%B6hle%20der%20Gefallenen%20-%20Ebene%201)|随机地牢|无|
|1.24|[沉沦魔洞二层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=H%C3%B6hle%20der%20Gefallenen%20-%20Ebene%202)|随机地牢|无|
|1.25|[荒弃公墓](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Friedhof%20der%20Verlassenen)|外区|无|
|1.26|[开发者地狱](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Entwicklerh%C3%B6lle)|随机地牢|无|
|1.27|[亵渎墓穴一层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Entweihte%20Krypta%20-%20Ebene%201)|地牢|待核|
|1.28|[亵渎墓穴二层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Entweihte%20Krypta%20-%20Ebene%202)|地牢|无|
|1.29|[大臣陵墓](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Grabst%C3%A4tte%20des%20Kanzlers)|地牢|无|
|1.30|[教堂花园](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Garten%20der%20Kathedrale)|外区|无|
|1.31|[大教堂二层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Kathedrale%20-%20Ebene%202)|地牢|无|
|1.32|[大教堂三层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Kathedrale%20-%20Ebene%203)|地牢|无|
|1.33|[大教堂四层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Kathedrale%20-%20Ebene%204)|地牢|无|
|1.34|[王室墓穴](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Die%20k%C3%B6niglichen%20Krypten)|地牢|无|
|1.35|[骷髅王陵](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Krypta%20des%20Skelettk%C3%B6nigs)|首领|无|
|1.36|[荒废密室](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Verlassene%20Kammer)|地牢|无|
|1.37|[苦难旷野](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Felder%20des%20Elends)|外区|待核|
|1.38|[食腐兽洞一层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Aasfresserh%C3%B6hle%20-%20Ebene%201)|随机地牢|无|
|1.39|[食腐兽洞二层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Aasfresserh%C3%B6hle%20-%20Ebene%202)|随机地牢|无|
|1.40|[失落矿井一层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Verlorene%20Mine%20-%20Ebene%201)|随机地牢|无|
|1.41|[失落矿井二层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Verlorene%20Mine%20-%20Ebene%202)|随机地牢|无|
|1.42|[腐朽墓穴一层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Verfallende%20Krypta%20-%20Ebene%201)|随机地牢|无|
|1.43|[腐朽墓穴二层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Verfallende%20Krypta%20-%20Ebene%202)|随机地牢|无|
|1.44|[废弃农庄](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Verlassenes%20Geh%C3%B6ft)|随机项|无|
|1.45|[废弃农场](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Verlassener%20Bauernhof)|随机外区|无|
|1.46|[农夫地窖](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Keller%20des%20Bauern)|随机建筑|无|
|1.47|[拉斯家地产](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Grundst%C3%BCck%20der%20Familie%20Rathe)|外区|无|
|1.48|[孤宅](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Einsame%20Behausung)|外区|无|
|1.49|[珍奇屋](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Kuriosit%C3%A4tenhaus)|随机建筑|无|
|1.50|[偏远小屋](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Abgelegene%20H%C3%BCtte)|外区|无|
|1.51|[修补匠小屋](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Kesselflickerh%C3%BCtte)|随机建筑|无|
|1.52|[洗劫民居](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Ausgepl%C3%BCndertes%20Haus)|随机建筑|无|
|1.53|[偏僻林地](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Der%20abgelegene%20Hain)|随机项|无|
|1.54|[卡兹拉巢穴](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=H%C3%B6hle%20der%20Khazra)|地牢|待核|
|1.55|[老磨坊](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Die%20alte%20M%C3%BChle)|外区|无|
|1.56|[腐溃之林](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Die%20schw%C3%A4renden%20W%C3%A4lder)|外区|无|
|1.57|[淹没神殿](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Der%20%C3%BCberflutete%20Tempel)|地牢|待核|
|1.58|[先祖墓穴](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Krypta%20der%20Uralten)|地牢|无|
|1.59|[勇士之陵](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Ruhest%C3%A4tte%20des%20Kriegers)|地牢|无|
|1.60|[沃桑](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Wortham)|外区|无|
|1.61|[沃桑教堂地窖](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Keller%20der%20Kapelle%20von%20Wortham)|建筑|无|
|1.62|[沃桑峭壁](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Klippen%20von%20Wortham)|外区|无|
|1.63|[蛛后洞](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=H%C3%B6hlen%20von%20Araneae)|地牢|待核|
|1.64|[蛛后巢室](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Kammer%20von%20K%C3%B6nigin%20Araneae)|首领|无|
|1.65|[高地路口](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Hochlandkreuzung)|外区|无|
|1.66|[南部高地](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=S%C3%BCdliches%20Hochland)|外区|待核|
|1.67|[卡瑞娜的失车](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Karynas%20verlorener%20Wagen)|外区|无|
|1.68|[废弃仆人居所](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Verlassenes%20Bedienstetenhaus)|建筑|无|
|1.69|[学园](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Das%20Lyzeum)|随机地牢|无|
|1.70|[月族洞一层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=H%C3%B6hle%20des%20Mondklans%20-%20Ebene%201)|随机地牢|无|
|1.71|[月族洞二层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=H%C3%B6hle%20des%20Mondklans%20-%20Ebene%202)|随机地牢|无|
|1.72|[守望塔一层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Wachturm%20-%20Ebene%201)|随机地牢|无|
|1.73|[守望塔二层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Wachturm%20-%20Ebene%202)|随机地牢|无|
|1.74|[远古火葬台](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Uralter%20Scheiterhaufen)|外区|无|
|1.75|[北部高地](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=N%C3%B6rdliches%20Hochland)|外区|无|
|1.76|[李奥瑞克猎场](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Leorics%20Jagdgr%C3%BCnde)|外区|无|
|1.77|[高地洞穴](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Hochlandh%C3%B6hle)|随机地牢|无|
|1.78|[庄园庭院](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Innenhof%20von%20Leorics%20Anwesen)|外区|无|
|1.79|[李奥瑞克庄园](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Leorics%20Anwesen)|外区|无|
|1.80|[苦痛大厅一层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Hallen%20der%20Agonie%20-%20Ebene%201)|地牢|无|
|1.81|[苦痛大厅二层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Hallen%20der%20Agonie%20-%20Ebene%202)|地牢|无|
|1.82|[高地通道](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Hochlandpass)|外区|无|
|1.83|[诅咒监牢](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Die%20verfluchte%20Feste)|地牢|无|
|1.84|[苦痛大厅三层](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Hallen%20der%20Agonie%20-%20Ebene%203)|地牢|无|
|1.85|[苦难密室](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Kammer%20des%20Leidens)|首领|无|
|1.86|[囚室](https://diablo.4fansites.de/zonen_akt_1.php#:~:text=Keller%20der%20Verurteilten)|地牢|无|

### 第 2 幕 · 83 条

|序号|目录定位（中文简写）|来源分类|图源|
|---|---|---|---|
|2.1|[碎裂峡谷](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20zerkl%C3%BCftete%20Schlucht)|外区|无|
|2.2|[嚎风高原](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Heulendes%20Plateau)|外区|无|
|2.3|[废弃矿场](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Verlassenes%20Bergwerk)|外区|无|
|2.4|[福阿德地窖](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Fuads%20Keller)|随机建筑|无|
|2.5|[荒废地窖甲](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Verlassener%20Keller)|随机建筑|无|
|2.6|[热风洞一层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Schirokkoh%C3%B6hle%20-%20Ebene%201)|随机地牢|无|
|2.7|[热风洞二层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Schirokkoh%C3%B6hle%20-%20Ebene%202)|随机地牢|无|
|2.8|[秘密祭坛](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Geheimer%20Altar)|建筑|无|
|2.9|[隐秘集会地](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Verstecktes%20Konklave)|建筑|无|
|2.10|[黑峡桥](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Br%C3%BCcke%20%C3%BCber%20die%20schwarze%20Schlucht)|外区|无|
|2.11|[黑峡矿场](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Schluchtrandminen)|外区|无|
|2.12|[岩虫隧道](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Felswurmtunnel)|随机地牢|无|
|2.13|[血窖](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Keller%20des%20Blutes)|随机建筑|无|
|2.14|[刺骨风区](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20stechenden%20Winde)|外区|无|
|2.15|[荒废地窖乙](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Verlassener%20Keller)|建筑|无|
|2.16|[遗迹一层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20Ruinen%20-%20Ebene%201)|随机地牢|无|
|2.17|[遗迹二层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20Ruinen%20-%20Ebene%202)|随机地牢|无|
|2.18|[遗失神像室](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Kammer%20des%20verlorenen%20G%C3%B6tzen)|随机地牢|无|
|2.19|[崩塌宝库](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Das%20br%C3%B6ckelnde%20Gew%C3%B6lbe)|随机地牢|无|
|2.20|[崩塌宝库内室](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Schatzkammer%20der%20br%C3%B6ckelnden%20Ruine)|随机地牢|无|
|2.21|[失踪商队](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20verlorene%20Karawane)|外区|无|
|2.22|[金库内室](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Gew%C3%B6lbeschatzkammer)|随机地牢|无|
|2.23|[哈迪矿地](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Hadis%20Grubenfeld)|随机地牢|无|
|2.24|[卡辛哨站](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Au%C3%9Fenposten%20von%20Khasim)|外区|无|
|2.25|[指挥所](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Kommandoposten)|外区|无|
|2.26|[通往奥卡纳斯](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Stra%C3%9Fe%20nach%20Alcarnus)|外区|无|
|2.27|[奥卡纳斯](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Alcarnus)|外区|无|
|2.28|[城镇地窖](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Stadtkeller)|建筑|无|
|2.29|[奥卡纳斯地窖](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Keller%20in%20Alcarnus)|随机建筑|无|
|2.30|[沙窖](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Sandiger%20Keller)|随机建筑|无|
|2.31|[女巫巢穴](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Das%20Versteck%20der%20Hexe)|外区|无|
|2.32|[隐秘营地](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Verstecktes%20Lager)|外区|无|
|2.33|[卡尔蒂姆市集](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Basar%20von%20Caldeum)|外区|无|
|2.34|[往燃砂之路](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Zu%20den%20Brennenden%20Sanden)|建筑|无|
|2.35|[卡尔蒂姆城门](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20Tore%20von%20Caldeum)|外区|无|
|2.36|[皇宫](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Kaiserlicher%20Palast)|未知|无|
|2.37|[卡尔蒂姆城](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20Stadt%20Caldeum)|外区|无|
|2.38|[卡尔蒂姆下水道](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Kanalisation%20von%20Caldeum)|地牢|无|
|2.39|[苦难深坑](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20Elendsgrube)|地牢|无|
|2.40|[淹水大厅](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=%C3%9Cberflutete%20Hallen)|地牢|无|
|2.41|[坍塌水渠](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Eingest%C3%BCrzter%20Wasserkanal)|地牢|无|
|2.42|[绿洲小径](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Weg%20zur%20Oase)|外区|无|
|2.43|[达尔格绿洲](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20Oase%20von%20Dahlgur)|外区|待核|
|2.44|[储藏地窖](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Lagerkeller)|建筑|无|
|2.45|[达卡布汗墓](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Grab%20von%20Khan%20Dakab)|随机地牢|无|
|2.46|[萨达尔墓](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Grab%20von%20Sardar)|随机地牢|无|
|2.47|[神秘洞一层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Geheimnisvolle%20H%C3%B6hle%20-%20Ebene%201)|随机地牢|无|
|2.48|[神秘洞二层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Geheimnisvolle%20H%C3%B6hle%20-%20Ebene%202)|随机地牢|无|
|2.49|[发霉地窖](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Modriger%20Keller)|随机建筑|无|
|2.50|[泥泞地窖](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Schlammiger%20Keller)|随机建筑|无|
|2.51|[避风窖](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Sturmschutzkeller)|建筑|无|
|2.52|[水淹洞一层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=%C3%9Cberflutete%20H%C3%B6hle%20-%20Ebene%201)|随机地牢|无|
|2.53|[水淹洞二层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=%C3%9Cberflutete%20H%C3%B6hle%20-%20Ebene%202)|随机地牢|无|
|2.54|[老渔夫地窖](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Keller%20des%20alten%20Fischers)|随机建筑|无|
|2.55|[远古洞一层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Uralte%20H%C3%B6hle%20-%20Ebene%201)|随机地牢|无|
|2.56|[远古洞二层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Uralte%20H%C3%B6hle%20-%20Ebene%202)|随机地牢|无|
|2.57|[洗劫地窖](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Gepl%C3%BCnderter%20Keller)|建筑|无|
|2.58|[遗忘废墟](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20vergessenen%20Ruinen)|地牢|无|
|2.59|[古水道](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Uralte%20Wasserstra%C3%9Fe)|地牢|无|
|2.60|[西渠](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Westlicher%20Kanal)|地牢|无|
|2.61|[西闸](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Westliche%20Ablaufsteuerung)|地牢|无|
|2.62|[东渠](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=%C3%96stlicher%20Kanal)|地牢|无|
|2.63|[东闸](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=%C3%96stliche%20Ablaufsteuerung)|地牢|无|
|2.64|[淹水通道](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=%C3%9Cberfluteter%20Durchgang)|地牢|无|
|2.65|[隐蔽引水渠](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Versteckte%20Aqu%C3%A4dukte)|地牢|无|
|2.66|[古道](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Uralter%20Pfad)|外区|无|
|2.67|[凄凉沙漠](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20Trostlosen%20Sande)|外区|待核|
|2.68|[掘地恐兽洞一层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=H%C3%B6hle%20des%20Grabenden%20Schreckens%20-%20Ebene%201)|随机地牢|无|
|2.69|[掘地恐兽洞二层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=H%C3%B6hle%20des%20Grabenden%20Schreckens%20-%20Ebene%202)|随机地牢|无|
|2.70|[恶臭洞一层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Abscheuliche%20H%C3%B6hle%20-%20Ebene%201)|随机地牢|无|
|2.71|[恶臭洞二层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Abscheuliche%20H%C3%B6hle%20-%20Ebene%202)|随机地牢|无|
|2.72|[羽巢](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Der%20gefiederliche%20Hort)|外区|无|
|2.73|[隐藏财宝](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Der%20verh%C3%BCllte%20Schatz)|随机地牢|无|
|2.74|[刺客地库一层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Assassinengew%C3%B6lbe%20-%20Ebene%201)|地牢|无|
|2.75|[背叛者洞一层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=H%C3%B6hle%20des%20Verr%C3%A4ters%20-%20Ebene%201)|地牢|无|
|2.76|[背叛者洞二层](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=H%C3%B6hle%20des%20Verr%C3%A4ters%20-%20Ebene%202)|地牢|无|
|2.77|[佐敦库勒档案馆](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20Archive%20des%20Zoltun%20Kull)|地牢|无|
|2.78|[中枢](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Der%20Terminus)|地牢|无|
|2.79|[异界深渊入口](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20fremden%20Tiefen%20-%20Eingang)|地牢|无|
|2.80|[异界深渊](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20fremden%20Tiefen)|地牢|无|
|2.81|[风暴大厅](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Die%20Hallen%20des%20Sturms)|地牢|无|
|2.82|[阴影王国](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Das%20Reich%20der%20Schatten)|地牢|无|
|2.83|[灵魂石室](https://diablo.4fansites.de/zonen_akt_2.php#:~:text=Seelensteinkammer)|首领|无|

### 第 3 幕 · 44 条

|序号|目录定位（中文简写）|来源分类|图源|
|---|---|---|---|
|3.1|[要塞瞭望塔](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Wachturm%20der%20Bastion)|外区|无|
|3.2|[要塞军械库](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Waffenkammer%20der%20Bastion)|建筑|无|
|3.3|[要塞据点](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Zitadelle%20der%20Bastion)|城镇|无|
|3.4|[天冠城垛](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Wehrw%C3%A4lle%20der%20Himmelskrone)|外区|无|
|3.5|[壁垒一层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Das%20Bollwerk%20-%20Ebene%201)|地牢|无|
|3.6|[壁垒二层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Das%20Bollwerk%20-%20Ebene%202)|地牢|无|
|3.7|[石垒](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Steinfort)|外区|无|
|3.8|[要塞深处一层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Bastionstiefen%20-%20Ebene%201)|地牢|无|
|3.9|[要塞深处二层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Bastionstiefen%20-%20Ebene%202)|地牢|无|
|3.10|[缺口](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Bresche)|地牢|无|
|3.11|[要塞深处三层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Bastionstiefen%20-%20Ebene%203)|地牢|无|
|3.12|[储藏室](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Speisekammer)|首领|无|
|3.13|[亚瑞特之门](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Das%20Arreattor)|地牢|无|
|3.14|[兵营一层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Kaserne%20-%20Ebene%201)|随机地牢|无|
|3.15|[兵营二层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Kaserne%20-%20Ebene%202)|随机地牢|无|
|3.16|[堡垒地窖一层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Befestigter%20Schutzbau%20-%20Ebene%201)|随机地牢|无|
|3.17|[堡垒地窖二层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Befestigter%20Schutzbau%20-%20Ebene%202)|随机地牢|无|
|3.18|[战场](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Schlachtfelder)|外区|无|
|3.19|[克莱德前哨](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Cryders%20Au%C3%9Fenposten)|随机地牢|无|
|3.20|[前线营舍](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Feldkaserne)|地牢|无|
|3.21|[铸造厂一层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Gie%C3%9Ferei%20-%20Ebene%201)|地牢|无|
|3.22|[铸造厂二层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Gie%C3%9Ferei%20-%20Ebene%202)|地牢|无|
|3.23|[军需仓一层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Feldvorratslager%20-%20Ebene%201)|地牢|无|
|3.24|[军需仓二层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Feldvorratslager%20-%20Ebene%202)|地牢|无|
|3.25|[科尔斯克桥](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Die%20Br%C3%BCcke%20von%20Korsikk)|外区|无|
|3.26|[杀戮战场](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Felder%20des%20Gemetzels)|外区|待核|
|3.27|[落冰洞一层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Eisschlagh%C3%B6hlen%20-%20Ebene%201)|地牢|无|
|3.28|[落冰洞二层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Eisschlagh%C3%B6hlen%20-%20Ebene%202)|地牢|无|
|3.29|[冰霜洞一层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=H%C3%B6hlen%20des%20Frosts%20-%20Ebene%201)|地牢|无|
|3.30|[冰霜洞二层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=H%C3%B6hlen%20des%20Frosts%20-%20Ebene%202)|地牢|无|
|3.31|[拉基斯路口](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Rakkis%C3%BCbergang)|外区|待核|
|3.32|[桥头仓库](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Br%C3%BCckenlager)|地牢|无|
|3.33|[桥下通路](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Der%20Tunnelgang)|地牢|无|
|3.34|[深渊边缘](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Der%20Rand%20des%20Abgrunds)|地牢|无|
|3.35|[亚瑞特巨坑一层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Arreatkrater%20-%20Ebene%201)|地牢|待核|
|3.36|[罪罚塔一层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Turm%20der%20Verdammten%20-%20Ebene%201)|地牢|待核|
|3.37|[罪罚塔二层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Turm%20der%20Verdammten%20-%20Ebene%202)|地牢|无|
|3.38|[罪罚之心](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Das%20Herz%20der%20Verdammten)|首领|无|
|3.39|[亚瑞特巨坑二层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Arreatkrater%20-%20Ebene%202)|地牢|无|
|3.40|[诅咒塔一层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Turm%20der%20Verfluchten%20-%20Ebene%201)|地牢|无|
|3.41|[诅咒塔二层](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Turm%20der%20Verfluchten%20-%20Ebene%202)|地牢|无|
|3.42|[诅咒之心](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Das%20Herz%20der%20Verfluchten)|首领|无|
|3.43|[亚瑞特核心](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Der%20Kern%20des%20Arreat)|地牢|无|
|3.44|[罪恶之心](https://diablo.4fansites.de/zonen_akt_3.php#:~:text=Herz%20der%20S%C3%BCnde)|首领|无|

### 第 4 幕 · 18 条

|序号|目录定位（中文简写）|来源分类|图源|
|---|---|---|---|
|4.1|[钻石之门](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Das%20Diamanttor)|地牢|无|
|4.2|[光明前厅](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Das%20Vestibulum%20des%20Lichts)|地牢|无|
|4.3|[希望花园一层](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=G%C3%A4rten%20der%20Hoffnung%20-%20Ebene%201)|地牢|待核|
|4.4|[命运图书馆](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Bibliothek%20des%20Schicksals)|首领|无|
|4.5|[地狱裂隙](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Tor%20zur%20H%C3%B6lle)|地牢|无|
|4.6|[希望花园二层](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=G%C3%A4rten%20der%20Hoffnung%20-%20Ebene%202)|地牢|无|
|4.7|[圣所](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Heiliges%20Sanktum)|随机地牢|无|
|4.8|[光辉礼拜堂](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Leuchtende%20Kapelle)|随机地牢|无|
|4.9|[赐福圣坛](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Gesegneter%20Altarraum)|随机地牢|无|
|4.10|[美德圣殿](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Sacellum%20der%20Tugend)|随机地牢|无|
|4.11|[水晶柱廊](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Der%20Kristalls%C3%A4ulengang)|地牢|无|
|4.12|[银光尖塔之门](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Tor%20zum%20Silbernen%20Turm)|地牢|无|
|4.13|[银光尖塔一层](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Der%20Silberne%20Turm%20-%20Ebene%201)|地牢|无|
|4.14|[大桥](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Die%20gro%C3%9Fe%20Spanne)|首领|无|
|4.15|[银光尖塔二层](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Der%20Silberne%20Turm%20-%20Ebene%202)|地牢|待核|
|4.16|[天堂之巅](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Die%20Himmelszinne)|地牢|无|
|4.17|[水晶拱门](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Der%20Kristallbogen)|首领|无|
|4.18|[恐惧领域](https://diablo.4fansites.de/zonen_akt_4.php#:~:text=Reich%20des%20Grauens)|首领|无|

### 第 5 幕 · 64 条

|序号|目录定位（中文简写）|来源分类|图源|
|---|---|---|---|
|5.1|[威斯特玛眺望点](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Aussichtspunkt%20%C3%BCber%20Westmark)|外区|无|
|5.2|[狼门](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Das%20Wolfstor)|城镇|无|
|5.3|[威斯特玛街巷](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Strassen%20von%20Westmark)|城镇|无|
|5.4|[教堂庭院](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Innenhof%20der%20Kathedrale)|墓园|无|
|5.5|[萨卡兰姆大教堂](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Zarakum-Kathedrale)|地牢|无|
|5.6|[幸存者营地](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Die%20Enklave%20der%20%C3%9Cberlebenden)|城镇|无|
|5.7|[威斯特玛老城](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Altstadt%20von%20Westmark)|地牢|无|
|5.8|[瘟疫隧道一层](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Pesttunnel%20-%20Ebene%201)|随机地牢|无|
|5.9|[瘟疫隧道二层](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Pesttunnel%20-%20Ebene%202)|随机地牢|无|
|5.10|[图斯汀酒坊](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Tustines%20Brauerei)|事件|无|
|5.11|[旧走私仓库](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Altes%20Schmugglerlager)|事件|无|
|5.12|[黑暗艺术厅](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Halle%20der%20dunklen%20K%C3%BCnste)|事件|无|
|5.13|[屠宰场](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Die%20Schlachtetage)|事件|无|
|5.14|[深悲之家](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Haus%20der%20tiefen%20Trauer)|事件|无|
|5.15|[争夺中的庄园](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Umk%C3%A4mpftes%20Herrenhaus)|事件|无|
|5.16|[遭劫家园](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Gepl%C3%BCnderte%20Heimst%C3%A4tte)|事件|无|
|5.17|[温顿庭院](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Innenhof%20von%20Wyntons%20Anwesen)|事件|无|
|5.18|[法师之室](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Kammer%20der%20Zauberers)|事件|无|
|5.19|[守财奴小屋](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=H%C3%BCtte%20des%20Geizkragens)|事件|无|
|5.20|[基甸巷](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Gideongasse)|外区|无|
|5.21|[荆棘墓园](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Wilddornfriedhof)|外区|无|
|5.22|[贵族墓庭](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Vorhof%20von%20Adelsruh)|外区|待核|
|5.23|[威斯特玛高地](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Adelsviertel%20von%20Westmark)|外区|无|
|5.24|[骸骨库一层](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Knochenlager%20-%20Ebene%201)|随机地牢|无|
|5.25|[骸骨库二层](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Knochenlager%20-%20Ebene%202)|随机地牢|无|
|5.26|[惊惧之屋](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Haus%20der%20Panik)|事件|无|
|5.27|[克利夫顿大厅](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Clyftonhalle)|事件|无|
|5.28|[虫巷](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Geziefergasse)|事件|无|
|5.29|[闹鬼旅店](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Verwunschenes%20Gasthaus)|事件|无|
|5.30|[尸窖](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Leichenkeller)|事件|无|
|5.31|[海尔队长宅](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Hauptmann%20Hailes%20Haus)|事件|无|
|5.32|[疯狂之屋](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Haus%20des%20Wahnsinns)|事件|无|
|5.33|[科雷兰塔](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Turm%20von%20Korelan)|首领|无|
|5.34|[杂草废墟](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=%C3%9Cberwucherte%20Ruinen)|外区|无|
|5.35|[鲜血沼泽](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Blutmarschen)|外区|无|
|5.36|[溺水之径](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Pfade%20der%20Versunkenen)|外区|待核|
|5.37|[卢雷洞一层](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Tiefen%20von%20Luray%20-%20Ebene%201)|随机地牢|无|
|5.38|[卢雷洞二层](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Tiefen%20von%20Luray%20-%20Ebene%202)|随机地牢|无|
|5.39|[险洞一层](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Bedrohliche%20H%C3%B6hle%20-%20Ebene%201)|随机地牢|无|
|5.40|[险洞二层](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Bedrohliche%20H%C3%B6hle%20-%20Ebene%202)|随机地牢|无|
|5.41|[曲折洞穴](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Gewundene%20H%C3%B6hle)|地牢|无|
|5.42|[破屋](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Armselige%20H%C3%BCtte)|事件|无|
|5.43|[沼民庇护所](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Sumpflerunterschlupf)|事件|无|
|5.44|[污秽洞口](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=%C3%9Cbles%20Loch)|随机小地牢|无|
|5.45|[猎手藏身地](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Der%20J%C3%A4gers%20Versteck)|随机小地牢|无|
|5.46|[科沃斯通道](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Durchgang%20nach%20Corvus)|地牢|无|
|5.47|[科沃斯遗迹](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Ruinen%20von%20Corvus)|地牢|无|
|5.48|[大殿](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Die%20Gro%C3%9Fe%20Halle)|首领|无|
|5.49|[疯狂之门](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Das%20Tor%20des%20Wahnsinns)|外区|无|
|5.50|[战争之路](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Pfad%20des%20Krieges)|外区|无|
|5.51|[废弃军营](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Verlassenes%20Feldlager)|外区|无|
|5.52|[永恒战场](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Schlachtfelder%20der%20Ewigkeit)|外区|无|
|5.53|[永恒之石](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Fels%20der%20Ewigkeit)|外区|无|
|5.54|[流放者领域](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Reich%20der%20Vertriebenen)|随机地牢|无|
|5.55|[失落军团巢穴](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Versteck%20der%20verlorenen%20Legion)|事件|无|
|5.56|[占领废墟](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Besetzte%20Ruinen)|事件|无|
|5.57|[感染废墟](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Verseuchte%20Ruinen)|事件|无|
|5.58|[攻城前哨](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Der%20Belagerungsvorposten)|外区|无|
|5.59|[撞锤](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Die%20Ramme)|外区|无|
|5.60|[混沌要塞一层](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Festung%20des%20Wahnsinns%20-%20Ebene%201)|地牢|无|
|5.61|[混沌要塞二层](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Festung%20des%20Wahnsinns%20-%20Ebene%202)|地牢|无|
|5.62|[混沌要塞三层](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Festung%20des%20Wahnsinns%20-%20Ebene%203)|地牢|无|
|5.63|[要塞心室](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Herz%20der%20Festung)|首领|无|
|5.64|[灰谷岛](https://diablo.4fansites.de/zonen_akt_5.php#:~:text=Grautiefeninsel)|外区|无|


## 附录｜第二轮：正式游戏画面与秘境对读

首轮 18 个直链中，**逐图打开 14 张**（含局部和定位不充分的图，非 14 张完整地图）；未核图 1.27、1.54、3.26、5.22。编号对应前文直链。战役区域的截图不等于截图时玩家选择了战役模式。静图按区域和图内位置定位，不编视频时间。未将早期演示、测试服候选图、玩家攻略标记当作正式引擎规则。

### 1. 三组对照：能确认到哪一层？

**开阔地：可走面很大，但离开它未必有很多条路。** [1.37 悲惨之原](https://i.sstatic.net/ts4EN.jpg) 下端很窄，腹地多处可两侧绕行，右上磨坊一带又收束。黄色框是玩家标记，不是模块边界。[2.67 凄凉沙地](https://upload.inven.co.kr/upload/2012/06/16/bbs/i4709441722.jpg) 中部大片黑区，外侧成环，左下细碎、右上空旷。两者均见[暴雪 2.7.3 正式公告](https://news.blizzard.com/en-us/article/23785083/season-26-the-fall-of-the-nephalem-has-ended)大秘境池，**只证实同名环境复用**。[大秘境现场](https://truth.bahamut.com.tw/s01/202209/fbe69b2ab64c30f615926c358787e754.JPG) 能见近处空场、远处暗边和右上分叉小地图，不能确认是哪一张，不能推断复用了磨坊出口。设计试验：在大空间里保持两条绕行边，出口前留汇合湾，比较聚怪后能不能掉头，而不是到处铺碎障碍。

**狭廊：分支数量不等于可换边次数。** [3.35 亚瑞特巨坑](https://upload.inven.co.kr/upload/2013/04/11/bbs/i3384608359.jpg?MW=800) 左侧单路先上升再下降，中下段出现小回环，之后又回到向右上延伸的狭道；绿色路线和红点是批注。[洞穴三图](https://i.imgur.com/N4WmEBg.png) 可见连续弯道，只有局部孔洞提供短绕行；裁切只露 MAP LEVEL 等局部字样，不能单靠它定具体副本。与 [1.63 蜘蛛洞](https://2.bp.blogspot.com/-58xK1GwImps/VAQ_NJ2UUKI/AAAAAAAACyQ/K-8GzULyF9s/s1600/%E3%82%A2%E3%83%A9%E3%83%8D%E3%82%A2%E3%81%AE%E6%B4%9E%E7%AA%9F%EF%BC%92.jpg) 右上小回路、左上长支路、下部多孔腹地对读：同是洞穴，能折返绕背的机会可相差很大。若用在无垠边野，交战前要让玩家看到绕行出口，别把支路末端摆成误导人的退路。

**桥与房间：跨空间隔和室内网格是两种不同节奏。** [4.3 希望花园一层](https://i.sstatic.net/stlok.jpg) 右上 HUD 放大读作 GARDENS OF HOPE 1ST TIER，右侧 Silver Spire 是目标。中央平台伸出左右长桥，下方带孔的大房间连到入口，桥段几乎不能横向绕行。反看[大秘境第 2 层实图](https://livedoor.blogimg.jp/amacup-ebdkdtal/imgs/e/8/e8c719a0.jpg)（[作者走图说明](https://diablo3ama.blog.jp/archives/15462728.html)），右上蓝门、右下橙门之间有成串菱形空洞，左侧和上侧又有旁路；绕孔和走入远支线代价不同。不能由此给这层指认大教堂或花园。试验：让长桥两头有集结台，室内则把至少一条短环放到主线边，记录玩家在哪并怪、脱身和回头。

**严格同名、两侧都能从画面辨认的区域—秘境图对：0 组。** 以上是三组形态对照，不能说是三组同名复刻。没有伤害判定录像，不判断深坑挡不挡弹道、墙体是否断仇恨；应分测近战寻路、远程锁定、投射物碰撞和镜头遮挡。

### 2. 余下已开图补记

|编号|实际可见与限制|
|---|---|
|1.20|大教堂斜长廊旁有半圆凸出，上方绕矩形暗区形成另一回路；攻略标注不等于必刷。|
|1.22|狭长外轮廓北段放宽，内部散落孤岛，南侧若干相邻分区。|
|1.57|局部箭头不足以还原完整路径。|
|1.66|大致菱形地块内有不规则空洞，红色候选标记非碰撞体。|
|2.43|两片宽区通过窄腰相接，底部端点狭窄，不能当作等宽平原。|
|3.31|斜向石道、边缘火焰，画面不足以独立确认具体桥名。|
|3.36|熔岩上方窄路、悬链，局部横向余量小；没有全层地图。|
|4.15|局部 T 形和入口侧图标，不能补全其余支路。|
|5.36|两片带孔区域在中央缩窄处相接；箭头为攻略批注。|

[暴雪开发者文章](https://news.blizzard.com/en-us/article/20541708/developer-chronicles-rift-fishing)的[战斗动图](https://bnetcmsus-a.akamaihd.net/cms/gallery/p2/P2LC1JW5X17Y1486398940157.gif)与[分屏动图](https://bnetcmsus-a.akamaihd.net/cms/gallery/sb/SB0LHDQDDOAY1486398875443.gif)均按第 0、20、40、70 帧抽看（0、0.60、1.20、2.10 秒，按每帧 0.03 秒）。前者从暗场进入冷蓝地面和中心电光交战，后者为多块画面、装备和战斗效果并置。可核实战斗画面，不足以辨认同名楼层或纵览地图。

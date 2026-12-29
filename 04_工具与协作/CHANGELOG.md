# CHANGELOG（Godot 时期）

## V0.2.25 · 2026-12-29

**四系炼金与技能试放**

- 20 种基础技能各有 9 种药剂变体。主材与副材决定基础技能，第三份材料可选形体、机制或触发药剂，每类有 3 种结果。保留材料品质，取消技能品质。
- 重新制作星火、潮汐、晶核、以太的动作和命中反馈。技能测试场可切换木桩与游走怪，支持符文组合试放。
- 追踪仅用于火球，碰撞仅用于日轮。调整火球系列的符文适配、弹道与折返。移除聚束和浸染，读取旧局时按原等级换成适配符文。
- 主城闪避不耗体力，动作结束即可再次闪避。战斗与试法场保留原有消耗。
- 合入霜辙花火的序章、白根滴试、商路、庄园与战场改进，按新版技能适配引导和联动。

## V0.1.3 · 2026-12-17

**五槽炼金共鸣与四系全屏演出**

- **24 种共鸣**　五同色发动全屏爆发，4+1 强化技能，3+2 先铺后收，3+1+1 形成随身领域，2+2+1 沿单招的攻击轮廓合击。2+1+1+1 由主属性搭配另外三系副剂，共有 12 种融合方向。
- **强效轮次**　每隔 2～4 轮触发一次强效共鸣，发动前 2 秒瓶颈亮起双星。催化液换技和续局保留强效进度。失去有效目标时暂停混色强化与蓄能。
- **战斗表现**　重做星火、潮汐、晶核、以太的全屏演出，为混色反应接入 PixelFX 动效和音效。共鸣瓶可查看当前配方、副剂和强效说明。
- **技能测试场**　支持载入全部 24 种配方，直接切换普通轮与强效轮，四系混搭时可指定副剂。

本次更新源码和配套策划，未重新打包 Windows 试玩版。

## V0.1.2 · 2026-12-17

**四系技能重做、暴击与追击符文**

- **四系技能**　星火、潮汐、晶核和以太各保留 11 招，共 44 招。调整闪电瓶、火焰足迹、水流鞭、冰晶封印、回春瓶等技能的动作与命中反馈。双腔药针命中远端目标后沿途扫回，回到角色身上时恢复生命。
- **伤害与治疗**　加入暴击率和暴击伤害，基础暴击率为 10%，暴击造成 1.5 倍伤害。普通伤害统一为象牙白，暴击为橙红色并带叹号。治疗显示绿色加号，玩家受伤显示珊瑚红减号，完全抵挡显示金色盾牌。
- **追击符文**　伤害技能击杀目标后立即再施放一次。三个等级分别最多连续施放 4、5、6 次，含首次施放。同一次施放击杀多名敌人只触发一次追击。
- **工房与旧存档**　硫芯灯、滴流堰、黑曜飞刃、代形蜡及其配方下架。未使用的成品按原配方返还材料，续局时优先以同系、同品质且未携带的技能补位。其余配方编号保持不变。

本次更新源码和配套策划，未重新打包 Windows 试玩版。

## V0.1.1 · 2026-12-16

**雾门出战与技能图标更新**

- **分步出战**　先选目的地，再选携带技能。同关续局直接恢复进度。库存不足五种时药架缩短，未带技能仍可使用魔法弹。
- **药架操作**　单击添加，拖动换位或替换。悬停可查看详情、卸下技能，Ctrl + Z 可撤销。带满五招后，拖动时先预览共鸣变化，松手后再确定顺序。
- **库存与存档**　新局成功入场才扣除每招一份成品。取消、加载失败或继续旧局均不重复扣库。雾门暂不接入主动天赋备战，保留已购天赋、被动效果和已有进度。
- **图标与药瓶**　48 个基础技能恢复简洁符号，补充图标高光、玻璃反光和瓶身阴影，统一工房、雾门和战斗界面的表现。

本次更新源码和配套策划，未重新打包 Windows 试玩版。

## V0.1 · 2026-12-16

**《冒牌炼金术士》V0.1 版本说明**　此版本对应 `main` 的[游戏源码](../02_Prototype/AlchemyGodot/README.md)和[配套策划](../00_Doc/README.md)。[当前玩法与流程](../00_Doc/大纲/当前玩法与流程.md)列出了从新游戏到结算返村的各个环节。

- **炼金与出战**　村庄工房使用两种素材炼制技能，支持炉中异象、批量炼制和结果演出。玩家在出发前最多携带五个技能，探索收集素材，返村后继续炼制、点亮天赋。
- **战斗与构筑**　四系共有 48 个基础技能、30 枚符文和 24 种炼金共鸣。升级时从候选符文中选择并镶嵌，局内可改配。带满五个技能时，按属性数量确定共鸣，同数时优先取靠前的属性。
- **画面与操作**　整合 HD-2D 村庄和战场，恢复原版莉莉塔，调整户外光影、四系特效和命中反馈。局内与工房统一棕金界面，加入旋转法阵和符文悬停说明。
- **项目整理**　将策划分为大纲、文案、关卡、战斗、系统和数值六类，按模块维护。归整开发工具、美术源件和交付物，移除旧网页快照与冗余资源，补齐农场场景引用的木桶贴图，加入工程、素材和试玩包检查。

本次发布源码。下表中的 Windows 试玩包均早于 V0.1，保留用于历史对照。

## 历史记录

下方保留自 2026-11-10 切换到 Godot 主工程（`12b0ef2`）以来的分支说明与提交清单。清单按提交标题整理，未逐条核对运行效果。Unreal 时期的历史在提交 [`fa5c91c`](https://github.com/QIQIdeqi/MPLJSS/tree/fa5c91c74fc1336bb89296af87611b0b8f41ea17)。

## 2026-12-15　美术分支待验收

本节记录 `codex/hd2d-voxel-art` 的工作区改动，起点为 `76db9a9`。下方仍按主线提交和历史试玩包记载。

- 保留经典画面和原有进度。新增动态药房标题、序章纸页、像素角色、体素村庄、五地战场与首领庭院、边野地形和技能测试场。
- 统一主光、角色补光、地表、天气、空间雾与画质分级。新增原生分辨率世界视口、体素遮挡数据和分区批绘，修正了取消序章时贴图过早释放的问题。Windows 验收包预载同版游戏实机采集的 D3D12 着色器，缓解首次进场停顿。
- 更新工房、技能、符文、天赋、地图、对话、出战、战报与战斗提示。给八种采集点补齐贴地模型，提示避让角色和血条。制作说明和本机验收边界见[验收记录](AgentTeam/2026-12-15_HD2D美术升级验收.md)。

## 试玩包与源码对照

| 包 | 日期 | 对应源码 | 说明 |
| --- | --- | --- | --- |
| [AlchemyGodot_Win64_20261111.zip](../03_Build/AlchemyGodot_Win64_20261111.zip) | 2026-11-11 | `4ef6725`（包内 `VERSION.txt`） | 完整菜单版，早于序章、新技能、工房 |
| [AlchemyWorkshop_V2_20261201.zip](../03_Build/AlchemyWorkshop_V2_20261201.zip) | 2026-12-01 | `63c92da` | 村庄双槽工房试玩，`Play.cmd` 启动 |
| [AlchemyGodot_Runes_20261201_Win64.zip](../03_Build/AlchemyGodot_Runes_20261201_Win64.zip) | 2026-12-01 | `f6df04b` | 六符文适配的完整主菜单版 |
| [AlchemyTalents_20261205_Win64.zip](../03_Build/AlchemyTalents_20261205_Win64.zip) | 2026-12-05 | 包内未标注 | 旧版天赋试玩，`Play.cmd` 启动 |

各包的校验文件见 [03_Build](../03_Build/)，构建步骤见[导出与打包](../02_Prototype/AlchemyGodot/Docs/导出与打包.md)。

## 当前状态（2026-12-08，`39bec7b`）

序章 12 页；40 项基础技能（四系各 10）+ 20 张配方（10 独立 + 10 融合）；7 枚符文；Boss 传送阵由随机世界事件开启（第 5 个成功事件必开）；序章期间预取主城并在失败时降级重启，详见[加载与进村流程](../02_Prototype/AlchemyGodot/Docs/加载与进村流程.md)。

## 提交清单

### 2026-12-09

- docs: 文档整理——归档 Unreal 时期文档、重写 README、补齐加载/测试/按键/导出/资源工作流文档、修复失效链接（本条随该提交加入，SHA 见 `git log`）

### 2026-12-08

- `39bec7b` feat(village): 序章预取主城场景并加固加载卡死恢复

### 2026-12-07

- `dc161bf` feat(village): 主城东南环境、仓库开间进深与传送门积雪
- `7c0e43e` feat(village): 对齐炼药房街面入口并调整台阶与周边地形

### 2026-12-06

- `433b8d5` Fix alchemy candidate clipping and improve combat prompts
- `319eb9d` feat: 打磨村庄场景、暖光和可交互镜头
- `11c7ab9` fix: 保留分面道具的雨水与河岸反射
- `bf8fc0c` feat: 统一村庄与战斗场景的原画视差与遮挡
- `7293eca` feat: 整合绘本过场、村庄景深与战斗交互改进
- `9ebfd4d` feat(skills): 四系基础技能各扩充至十项并新增五组配方
- `c840f05` feat(vfx): 统一四系技能配色与 PixelFX 表现

### 2026-12-05

- `563c11b` fix(tests): 从关卡总表加载 10 级 Boss 采样场景
- `3cfbac4` feat: 完善村庄河岸与菜园，接入交互草、水坑和地表脚步
- `976846e` feat: 整合此前全部试玩修改
- `5e93416` fix: 为整本绘本加开场和结束的黑场淡变
- `482d063` feat(skills): 完善符文适配与融合技反馈，重制噬晶滚核
- `f567678` feat: 整合剧情工作台与局内玩法内测版本
- `777cec1` fix(village): 修正进村资源加载提示并覆盖序章重试
- `608d331` feat(skills): 实装六组替换式融合技与十一项基础技能
- `097b07b` Integrate village V2 corner fade and four farm plots with runnable dependencies

### 2026-12-04

- `1fb31c1` art(05_art): 农怪实机图升级为 192×224 并替换为 v2 需求表

### 2026-12-03

- `4e21ec4` feat: 更新主城可视化 UI 布局、灰渡快速炼金与符文适配

### 2026-12-02

- `5e93ec6` docs(memory): 记录 05_Art 入库与首次推送的凭据修复
- `15fb379` art(05_art): 交付首关农场怪物实机图与五关场景概念图
- `d7e2094` feat(alchemy): 实装炼金品质与六件道具出战

### 2026-12-01

- `f6df04b` feat(combat): 完成六符文技能适配并提供 Windows 试玩包
- `2e7f649` feat(village): 落地第四批收官件水井 Well3D
- `440a24d` feat(village): 落地第四批第二件仓库 Warehouse3D（砍SideLeanTo/浅凹CargoRecess/常显HoistArm）
- `63c92da` feat(alchemy): 实装村庄双槽工房与跨局道具并提供 Windows 试玩包
- `5b4c56c` feat(village): 落地第四批首件工坊 Workshop3D（四件分拆遮挡与免雪罩）
- `8b26925` docs(memory): 合并并提交 11 月 28 日至 12 月 1 日项目日志
- `66a7da5` fix(town): 东南退让并压矮House3D_1012/1185及院落套件，解除东路士兵与雾门遮挡
- `fbb7296` fix(town): 挪移Oak(835,465)与退让House3D_505_503及院落套件，解除士兵与村民遮挡
- `8688b19` test(trial): 补齐 talent_tree_smoke 的 V02/V04 门禁与候选防抖夹具

### 2026-11-30

- `835f18e` feat(town): 南区聚落3D院落化、横竖错落、补灯与1185矮墙收薄
- `12b1cb4` feat(vfx): 对齐范围技能并重制四项 PixelFX 特效

### 2026-11-29

- `e619c86` feat(village): 接入管线 B 首栋 3D 民居 House(1012,565) 与 HD 像素手绘净版图集
- `a07b582` 城镇 v2.4 封版
- `aa9a959` feat(godot): 实装炼金天赋树灰盒

### 2026-11-28

- `a6496b8` docs: 收口首关 v3 客户端协作记录
- `e68cec6` feat: 重做净路剂并调整药瓶与落雷表现
- `39a0fb4` feat(greyford): 实装首关 v3 与 Boss 结算重试
- `15f1b37` fix(picture-book): normalize narration line endings
- `a06ae78` fix: 调整五项炼金技能并移除范围描边
- `9cc82cd` fix(audio): 避免 headless 战斗音频播放引发退出资源残留
- `6140280` docs(memory): 合并 11 月 26–28 日项目日志

### 2026-11-27

- `3e4453f` feat: 完善绘本时间轴、开场表现与播放交互
- `d782876` feat: 实装九项独立组合技与专属特效
- `ed525de` feat: 退役旧组合并记录固定配方方案
- `920e738` feat: 扩展炼金技能并接入四种属性
- `0d2de1c` feat: 用刻印替换魔偶并强化分裂反馈

### 2026-11-26

- `db137ff` docs(memory): archive November 2026 project logs with full sync ledger
- `fe8a798` chore(git): ignore local sync backups, old Win64 builds, and rebuildable outputs caches
- `4b46da7` docs(art): update level-1 scene art brief workbook
- `24a9af2` docs(workspace): sync READMEs, workbench, 11-24 audits, and animators skill
- `f6422ed` fix(vfx): flatten mist zones, feather corrosive_mist edge, prioritize ground telegraph
- `19f51c0` feat: 接入莉莉塔新版动画和受击表情

### 2026-11-25

- `d22fef4` feat: 实现分裂炼金和双支技能特效
- `93ab4a3` feat: 优化全部 V2 技能的 PixelFX 表现
- `4512734` feat: connect eight-page prologue to new game flow
- `1ee741a` docs: record five-region delivery verification

### 2026-11-24

- `a0a11ad` feat: add five infinite regions and per-level art briefs
- `4d299ac` feat: 完善 V2 技能特效、组合解锁与冷却 HUD
- `c4bf672` docs: add illustrated level editor walkthrough
- `57b3df4` feat: add level catalog and pre-battle preparation
- `aa3d56d` feat: align combat hit feedback and add monster red flashes
- `5b24403` docs: add project Skill inventory workbook
- `7c209a7` feat: 加入绘本编辑器与剧情编辑器框架
- `37a2b0b` feat: 接入 V2 技能与十五项专属特效

### 2026-11-22

- `455f7e8` feat: 角色动画替换+尺寸放大并微调 + 刷怪频率提升200%
- `762916a` feat: 炼金系统改为隐藏配方实验机制(讨论版)

### 2026-11-18

- `e07874e` fix: 玩法循环核查修复 + 彻底禁用局内炼金入口

### 2026-11-17

- `9380d37` docs: 记录特效交付上传
- `dd16987` feat: 接入十技能独立特效图集
- `b44f89c` feat: 炼金能力与技能联动系统 + V1.1资源闭环 + 技能视觉特效

### 2026-11-11

- `7591638` Publish Godot Windows x64 playtest for 2026-11-11
- `4ef6725` Update Godot battle presentation, editor, and monster animations

### 2026-11-10

- `6b4d83e` feat: 替换角色序列帧动画 + 寒霜环水纹特效
- `12b0ef2` Make Godot the primary playable project

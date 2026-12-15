# MPLJSS · 冒牌炼金术士

当前主线为 [Godot 工程](02_Prototype/AlchemyGodot/README.md)（Godot 4.7.2 Standard）。导入 [project.godot](02_Prototype/AlchemyGodot/project.godot)，按 F5 从开始界面运行；拉取更新后先 `godot --headless --path 02_Prototype/AlchemyGodot --import`。

**当前流程**：封面 → 新游戏十二画序章（P00，播完或确认跳过） → 格雷弗德村庄与炼金工房 → 出战准备 → 关卡探索与战斗 → 发现 Boss 传送阵 → 可选 Boss → 回村。旧档继续直进村庄，未完序章可从头重看。

## 格雷弗德的晨光 · HD-2D 美术分支

`codex/hd2d-voxel-art` 以 `76db9a9` 为起点。首次默认显示像素人物和三维体素场景。主菜单右下角可切回经典画面，保留游玩进度。两套画面都从正式菜单进村，沿用 V2 坐标、同一关卡目录和同一套战斗规则。

本机验收目录为 `03_Build/Previews/HD2D-20261215/`。双击 `Play/Play.cmd` 试玩，打开 `Review/Greyford-HD2D.mp4` 看 69 秒实机导览，双击 `Review/index.html` 查看 186 组对照。验收文件留在本机，未更新下方的公开包或官网。

[美术手册](00_Doc/美术/HD2D/Art_Bible.md) · [程序化战场生产规范](02_Prototype/AlchemyGodot/scripts/hd2d/regions/README.md) · [技术美术与重建步骤](02_Prototype/AlchemyGodot/Docs/HD2D美术制作.md) · [实测与验收记录](04_工具与协作/AgentTeam/2026-12-15_HD2D美术升级验收.md)

## 现状一览

| 项目 | 现状 | 依据 |
| --- | --- | --- |
| 序章 | 12 页（P00-01…12） | `picture_books/prologue/prologue.tres`；[分镜文本](00_Doc/美术/序章绘本/storyboard/P00_十二画.md) |
| 技能 | 四系共 48 项可炼制技能，最多携带 5 项；魔法弹独立于编成 | [工房操作](02_Prototype/AlchemyGodot/README.md#村庄炼金工房) |
| 符文 | 22 枚可装配符文；五槽按属性数量与顺序判共鸣 | [现行共鸣规则](00_Doc/协作策划/五槽炼金共鸣实施方案.md) |
| Boss 门 | 原五关由世界事件进度开启（第 5 个成功事件必开）；无垠边野探索发现 | `scripts/world_events/gate_progress.gd` |
| 难度 | 普通场压力按主角等级换档，每 20 秒活跃期 + 7.5 秒整备，不随时间抬升 | `levels/ordinary_pressure.gd`；[1.6 数值](00_Doc/协作策划/1.6数值.md) |
| 村庄 | HD-2D 透视、实时光照与景深，昼夜、随机天气、积雪与融化 | [工程 README](02_Prototype/AlchemyGodot/README.md#格雷弗德-hd-2d-村庄) |
| 加载 | 序章期间预取主城并预建景物；加载卡死 5 秒快速失败，写降级闩后自动重启走同步加载 | [加载与进村流程](02_Prototype/AlchemyGodot/Docs/加载与进村流程.md) |

玩法与操作入口：

- 主菜单「炼金工房试玩」可直接打开备好材料的独立工房，炼出的道具能带进真实关卡。正式进度在村庄按 Q 开炉，右侧雾门按 F 装配。[操作及配方示例](02_Prototype/AlchemyGodot/README.md#村庄炼金工房) · [按键表（含战斗中 B 打开技能背包）](02_Prototype/AlchemyGodot/Docs/操作与按键.md)
- 主菜单「技能测试场」可直接选技能、配组合、调等级、装配适配符文或一键试放代表搭配。[测试场操作](02_Prototype/AlchemyGodot/README.md#技能测试场) · [技能规格](00_Doc/协作策划/同属性独立技能详细规格.md) · [新增十一项基础技能规格](00_Doc/协作策划/十一项新增基础技能实施规格.md) · [六组新配方与一级判定](00_Doc/协作策划/新增基础技能组合技提案.md) · [九项新招与五组配方](00_Doc/协作策划/四系基础技能扩充_九项新招与五组配方.md)
- 原五关各有独立 Boss 场；「无垠边野 · 无限探索」是雾门选关中的独立目的地。[关卡总表与工具说明](02_Prototype/AlchemyGodot/Docs/关卡总表与出战准备.md) · [关卡方案](00_Doc/协作策划/1.4关卡.md)
- 五关美术需求：[需求 Excel](outputs/five_regions_art_20261124/五关_场景美术需求案.xlsx)（5 页、40 条需求、40 张参考图，尺寸用 px） · [素材联系表](outputs/five_regions_art_20261124/素材联系表.png) · [离线玩法预览 HTML](outputs/infinite_level_preview_20261124/五关玩法预览.html)

## 获取工程

```sh
git lfs install
git clone https://github.com/QIQIdeqi/MPLJSS.git
cd MPLJSS
git lfs pull
```

Git LFS 用于仓库中的部分共享素材和试玩包。

## Windows 试玩

Windows 包落后于 `main`：**三个包都早于 12-02，不含现行五槽炼金、无垠边野、村庄后续更新和 T-5 加载**。要验证最新内容请拉 `main` 从源码运行。

| 包 | 日期 | 对应源码 | 启动 |
| --- | --- | --- | --- |
| [AlchemyGodot_Win64_20261111.zip](03_Build/AlchemyGodot_Win64_20261111.zip)（[SHA-256](03_Build/AlchemyGodot_Win64_20261111.zip.sha256)） | 2026-11-11 | `4ef6725`（包内 `VERSION.txt`） | 解压整个 ZIP，双击 `AlchemyGodot.exe`；`AlchemyGodot.pck` 需在同目录 |
| [AlchemyWorkshop_V2_20261201.zip](03_Build/AlchemyWorkshop_V2_20261201.zip)（[SHA-256](03_Build/AlchemyWorkshop_V2_20261201.zip.sha256)） | 2026-12-01 | `63c92da` | 完整解压，双击 `Play.cmd`（炼金工房试玩，存档在 `PlayData`） |
| [AlchemyGodot_Runes_20261201_Win64.zip](03_Build/AlchemyGodot_Runes_20261201_Win64.zip)（[SHA-256](03_Build/AlchemyGodot_Runes_20261201_Win64.zip.sha256)） | 2026-12-01 | `f6df04b` | 完整解压，双击 `Play.cmd`（六符文版完整主菜单） |

ZIP 走 Git LFS，克隆后要 `git lfs pull`。导出方法与打包约定见[导出与打包](02_Prototype/AlchemyGodot/Docs/导出与打包.md)；各包与提交对照见 [CHANGELOG](CHANGELOG.md)。

## 策划与协作

- 策划正文入口：[1.2 场景](00_Doc/协作策划/1.2场景.md) · [1.4 关卡](00_Doc/协作策划/1.4关卡.md) · [1.5 系统](00_Doc/协作策划/1.5系统.md) · [1.6 数值](00_Doc/协作策划/1.6数值.md) · [协作策划目录索引](00_Doc/协作策划/README.md)。角色、怪物档案和原文案在 wolai 维护，不在仓库里。
- 协作：[制作人工作台](04_工具与协作/AgentTeam/工作台.md)（当前状态与在制任务） · [团队执行说明](04_工具与协作/AgentTeam/执行说明.md) · [项目协作规则 AGENTS.md](AGENTS.md)
- 工程文档：[加载与进村流程](02_Prototype/AlchemyGodot/Docs/加载与进村流程.md) · [测试与验证](02_Prototype/AlchemyGodot/Docs/测试与验证.md) · [操作与按键](02_Prototype/AlchemyGodot/Docs/操作与按键.md) · [导出与打包](02_Prototype/AlchemyGodot/Docs/导出与打包.md) · [资源工作流](02_Prototype/AlchemyGodot/Docs/资源工作流.md) · [CHANGELOG](CHANGELOG.md)
- 官网源码说明：[04_Web](04_Web/README.md)（站点为 Unreal 时期快照，已冻结）。
- 已归档的历史文档（Unreal 时期验收记录、Demo V0.1 策划案等）在各目录的 `归档/` 下：[AgentTeam 归档](04_工具与协作/AgentTeam/归档/README.md) · [00_Doc 归档](00_Doc/归档/README.md) · [协作策划归档](00_Doc/协作策划/归档/README.md)。
- [Unreal 工程与 11 月 9 日试玩包历史快照](https://github.com/QIQIdeqi/MPLJSS/tree/fa5c91c74fc1336bb89296af87611b0b8f41ea17)保留在切换前的提交。

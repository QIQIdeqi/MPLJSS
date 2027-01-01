# MPLJSS · 冒牌炼金术士 V0.3.2 a 试玩版

**本分支：`demo/V0.3.2-a`**　[打包前检查](02_Prototype/AlchemyGodot/Docs/导出与打包.md) · [运行指南](02_Prototype/AlchemyGodot/README.md)

仅开放格雷弗德外围与无垠边野。格雷弗德外围的庄园主是战役终点，通关后仍可返村、使用工房并重玩。试玩存档独立，不读写正式版进度。

用 Godot 4.7.2 Standard 和同版导出模板。在仓库根目录执行 `godot --headless --path 02_Prototype/AlchemyGodot --import`，打开 [project.godot](02_Prototype/AlchemyGodot/project.godot)，按 F5 从主菜单运行。下列历史包、资料和开发入口不代表本次试玩内容。

## 目录导航

| 目录 | 存放内容 | 常用入口 |
| --- | --- | --- |
| [00_Doc](00_Doc/README.md) | 策划正文、模块关系和参数表 | [玩法与流程](00_Doc/大纲/当前玩法与流程.md) · [数值](00_Doc/数值/README.md) |
| [01_Skill](01_Skill/README.md) | 开发辅助技能、安装清单与校验脚本 | [安装脚本](01_Skill/安装脚本/) |
| [02_Prototype](02_Prototype/AlchemyGodot/README.md) | 正式 Godot 工程、游戏资源和自动测试 | [运行说明](02_Prototype/AlchemyGodot/README.md) · [验证](02_Prototype/AlchemyGodot/Docs/测试与验证.md) |
| [03_Build](03_Build/) | 历史 Windows 试玩包和校验文件 | 包对应的源码见下方试玩表 |
| [04_工具与协作](04_工具与协作/) | 团队记录、项目检查、协作工具和交付物 | [工作台](04_工具与协作/AgentTeam/工作台.md) · [交付物](04_工具与协作/交付物/) · [更新记录](04_工具与协作/CHANGELOG.md) |
| [05_Art](05_Art/) | 概念图、可编辑美术原件和交付素材 | [美术源件](05_Art/ArtSource/) · [HD-2D 参考](05_Art/ArtSource/HD2D/README.md) |

根目录的 [AGENTS.md](AGENTS.md) 约定协作方式，[memory](memory/) 按日记录任务。Git 和自动验证使用 `.git`、`.gitattributes`、`.gitignore` 和 [.github](.github/workflows/verify.yml)。

## 格雷弗德的晨光 · HD-2D 美术分支

主菜单可切换 HD-2D 与经典画面。两者使用同一个 Godot 工程、同一个存档和同一套战斗规则。

[美术手册](00_Doc/关卡/场景与美术.md) · [程序化战场生产规范](02_Prototype/AlchemyGodot/scripts/hd2d/regions/README.md) · [技术美术与重建步骤](02_Prototype/AlchemyGodot/Docs/HD2D美术制作.md) · [实测与验收记录](04_工具与协作/AgentTeam/2026-12-15_HD2D美术升级验收.md)

## 现状一览

- [操作与按键](02_Prototype/AlchemyGodot/Docs/操作与按键.md) · [工房](02_Prototype/AlchemyGodot/README.md#村庄炼金工房) · [技能测试场](02_Prototype/AlchemyGodot/README.md#技能测试场) · [关卡与出战](02_Prototype/AlchemyGodot/Docs/关卡总表与出战准备.md)
- [运行检查](02_Prototype/AlchemyGodot/Docs/测试与验证.md) · [工作区与发布包检查](04_工具与协作/项目检查/check_project.py) · [技能原件](01_Skill/README.md)
- 五关美术需求：[需求 Excel](04_工具与协作/交付物/five_regions_art_20261124/五关_场景美术需求案.xlsx)（5 页、40 条需求、40 张参考图，尺寸用 px） · [素材联系表](04_工具与协作/交付物/five_regions_art_20261124/素材联系表.png) · [离线玩法预览 HTML](04_工具与协作/交付物/infinite_level_preview_20261124/五关玩法预览.html)

## 获取工程

```sh
git lfs install
git clone --branch demo/V0.3.2-a https://github.com/QIQIdeqi/MPLJSS.git
cd MPLJSS
git lfs pull
```

Git LFS 用于仓库中的部分共享素材和试玩包。

## Windows 试玩

以下四个包保留各自打包时的玩法。**体验 V0.1.3 请拉取 `main` 从源码运行**，本次未重新打包 Windows 版。

| 包 | 日期 | 对应源码 | 启动 |
| --- | --- | --- | --- |
| [AlchemyGodot_Win64_20261111.zip](03_Build/AlchemyGodot_Win64_20261111.zip)（[SHA-256](03_Build/AlchemyGodot_Win64_20261111.zip.sha256)） | 2026-11-11 | `4ef6725`（包内 `VERSION.txt`） | 解压整个 ZIP，双击 `AlchemyGodot.exe`；`AlchemyGodot.pck` 需在同目录 |
| [AlchemyWorkshop_V2_20261201.zip](03_Build/AlchemyWorkshop_V2_20261201.zip)（[SHA-256](03_Build/AlchemyWorkshop_V2_20261201.zip.sha256)） | 2026-12-01 | `63c92da` | 完整解压，双击 `Play.cmd`（炼金工房试玩，存档在 `PlayData`） |
| [AlchemyGodot_Runes_20261201_Win64.zip](03_Build/AlchemyGodot_Runes_20261201_Win64.zip)（[SHA-256](03_Build/AlchemyGodot_Runes_20261201_Win64.zip.sha256)） | 2026-12-01 | `f6df04b` | 完整解压，双击 `Play.cmd`（六符文版完整主菜单） |
| [AlchemyTalents_20261205_Win64.zip](03_Build/AlchemyTalents_20261205_Win64.zip)（[SHA-256](03_Build/AlchemyTalents_20261205_Win64.zip.sha256)） | 2026-12-05 | 包内未标注 | 完整解压，双击 `Play.cmd`（旧版天赋试玩） |

ZIP 走 Git LFS，克隆后要 `git lfs pull`。导出方法与打包约定见[导出与打包](02_Prototype/AlchemyGodot/Docs/导出与打包.md)。各包与提交对照见 [CHANGELOG](04_工具与协作/CHANGELOG.md)。

## 策划与协作

- 角色、怪物原档及原文案仍在 wolai 维护。[wolai 配置脚本](04_工具与协作/configure-wolai-mcp.ps1) · [QQ 桥使用说明](04_工具与协作/qq-codex-bridge/README.md)
- 协作：[制作人工作台](04_工具与协作/AgentTeam/工作台.md)（当前状态与在制任务） · [团队执行说明](04_工具与协作/AgentTeam/执行说明.md) · [项目协作规则 AGENTS.md](AGENTS.md)
- 工程文档：[加载与进村流程](02_Prototype/AlchemyGodot/Docs/加载与进村流程.md) · [测试与验证](02_Prototype/AlchemyGodot/Docs/测试与验证.md) · [操作与按键](02_Prototype/AlchemyGodot/Docs/操作与按键.md) · [导出与打包](02_Prototype/AlchemyGodot/Docs/导出与打包.md) · [资源工作流](02_Prototype/AlchemyGodot/Docs/资源工作流.md) · [CHANGELOG](04_工具与协作/CHANGELOG.md)
- [历次验收记录](04_工具与协作/AgentTeam/归档/README.md)。旧版策划可在 Git 历史中查阅。
- [Unreal 工程与 11 月 9 日试玩包历史快照](https://github.com/QIQIdeqi/MPLJSS/tree/fa5c91c74fc1336bb89296af87611b0b8f41ea17)保留在切换前的提交。

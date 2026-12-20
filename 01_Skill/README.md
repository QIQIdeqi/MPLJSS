# 项目对应的 Skill 原件

[下载项目 Skill 清单（Excel）](../04_工具与协作/交付物/skill_inventory_20261124/冒牌炼金术士_Skill清单.xlsx)

2026-11-24 核对，共 114 项。表内提供名称、中文作用、使用状态、分类与入口依据，包含 37 项项目工作流技能和 77 项其余已安装技能。工作流中的“可用”表示安装入口已核对，实际调用按状态列和使用记录判断。

远端保留 Skill 原始材料与版本记录，运行环境在本机重建：

- `sprite-gen-3.5.0-source.zip`：来自 `aldegad/sprite-gen` 固定提交 `419f02cd54b4181e33689759d4ee9c1ef0006301` 的源码包，包含 SKILL.md、脚本、文档、上游测试源码和许可证。清单、SHA256 与校验结果见 `sprite-gen-source-original.json`。
- `installed/awesome-gamedev-agent-skills`：已安装的固定版本 Skill 快照；版本记录见同目录上层安装清单。
- `gameplay-creative-director.zip`、`senior-game-systems-designer.zip` 及相应安装目录：策划类 Skill 原件与可读入口。
- `sprite-gen.ps1`、安装说明和安装清单：本项目的 Windows 调用方式与版本信息。

不上传虚拟环境、下载模型、FFmpeg 等工具二进制、个人偏好、临时文件和缓存。sprite-gen 的本机工作安装目录为 `installed/sprite-gen`；从源码包恢复后需按其 pyproject.toml 安装依赖，不能把原件压缩包当作已安装环境。

当前生产资源位于 [AlchemyGodot](../02_Prototype/AlchemyGodot/README.md)，可编辑原稿保留在 [ArtSource](../05_Art/ArtSource) 和 [05_Art](../05_Art)。

## Story Skills

- 来源：https://github.com/danjdewhurst/story-skills
- 版本：0.24.1；固定提交 `87cb3894c73dd8deb1920ca04c213176bb4666fb`。
24 个写作技能和参考文件已收进[原件压缩包](story-skills/story-skills-0.24.1.zip)，按需解压到独立工作目录使用。附[上游说明](story-skills/README.md)、[MIT 许可证](story-skills/LICENSE)和[初始安装清单](story-skills-install.json)。安装清单内的 `.agents` 路径记录原位置。

## 0.2 五区体素制作

- [区域体素工作流](installed/mpljss-voxel-region-kit/SKILL.md)：从确认过的二维设定开始，生产可复烘焙的体素 3D、Godot 模型和同源图标。
- [五区体素场景模块](../05_Art/CampaignV5/README.md)：地标、边界与路缘生产/重建入口。事件道具配方独立，不能与通用场景模型混用。

# 剧情工作台：唯一剧情编辑入口

Godot 4.7.2 资源导入后点顶部「剧情」。独立测试工具可打开
res://addons/story_editor/workbench_shell.tscn 后按 F6；F5 仍运行游戏。正式计划是
res://stories/town_quest_plan.tres。

- **剧情任务**：维护任务串解锁、步骤、完成条件、追踪目标及追加战前/战后绘本与 AVG 的操作。
- **AVG 串**：按步骤设置共享 NPC、地图位置、出现与离场、台词，可从选定一步启动隔离村庄预览。
- **绘本**：选择已有或新建绘本，在同一工作台的“绘本”页内编辑。原有图文布局、拖拽时间轴、放映、转场、快照、另存为和每页后续字幕均在此。来自任务页的「直接编辑绘本」保留返回原页签；切换页签不丢未保存内容。
- **共用 NPC 库 / 交互按钮**：NPC 按稳定 ID 关联，按钮定义与 NPC 配置分开。

保存绘本写入原绘本资源；新文件会自动登记到当前计划但仍需「保存计划」才落盘。返回目录可以继续编辑当前绘本；打开不同绘本或新建前会检查未保存内容。删除引用不会删除绘本原文件。

P00 是该计划「绘本」内的固定新游戏序章 ID。可以更换 P00 指向的绘本，但不能删除这条游戏引用。新游戏与序章未完的继续都从同一正式计划读取 P00，不再使用旧版剧情节点文档。

具体用法见 [工作台](../story_workbench/README.md) 和 [内嵌绘本](../picture_book/README.md)。新剧情使用版本化 story_workbench.progress 存档，不迁移旧剧情标记；直接继续时无当前剧情结构会从开场开始但保留其他数据，显式「开始游戏」仍先备份旧档再写入新档。

## 回归

从 AlchemyGodot 项目目录、使用隔离数据目录执行：

    godot --headless --path . --script res://tests/story_workbench_shell_smoke.gd
    godot --headless --path . --script res://tests/prologue_picture_book_smoke.gd
    godot --headless --path . --script res://tests/new_game_prologue_smoke.gd

### 村内气泡

在「交互按钮」选择「说一句话 / 系统提示」并填写文本；说话者可用自动、互动 NPC、莉莉塔或系统。自动模式在 NPC 互动时把这一句话挂在对方头顶；没有说话人的系统提示继续用提示条。气泡不暂停、不占用正式 AVG 对话。

# HD-2D 角色原稿与图集

这一组沿用[美术手册](../../../../00_Doc/关卡/场景与美术.md)和[角色图版](../03-cast.png)。24 张透明原稿由内置 ImageGen 参考项目素材生成。[提示词清单](prompts.json)按原稿文件名记录输入图片、排列顺序和生成指令。重烘焙使用本目录现有 PNG，不需要重新生图。

## 原稿与交付

| 原稿 | 游戏内用途 | 帧框 | 脚底 | 有效帧 |
|---|---|---|---|---|
| `lilita-idle.png`、`lilita-walk.png`、`lilita-fall.png` | 莉莉塔四向待机、行走及闪避、受击、恢复、倒地 | 160 × 112 | 106 | 110 |
| `town.png` | 队长、提篮村民、守卫、拉结尔，各 4 帧 | 160 × 112 | 103，拉结尔四帧依次为 104、106、104、102 | 16 |
| `*-run.png`、`*-react.png` | 七类普通敌人的四向动作、受击、倒地 | 96 × 96 | 82 | 196 |
| `source.png`、`weaver.png`、`spore.png`、`dusk.png`、`king.png` | 五种独立首领，各 2 帧待机、1 帧蓄势、1 帧出招、3 帧受击、5 帧倒地 | 128 × 128 | 115 | 60 |
| `dummy.png` | 技能测试场训练靶 | 48 × 56 | 54 | 1 |

脚底数值是从帧顶到最后一排可见像素**下沿**的距离。莉莉塔的 106 对应图像坐标 `y = 105`。飞行、跃起和离场动作的高度由游戏控制。各角色沿用原有碰撞、行动节奏与受击闪光。

主角和怪物的行序不同。莉莉塔按下、上、左、右排列，每个方向待机 4 帧，行走 6 帧。第 0–7 行放待机和行走，第 8 行保留正面表情，第 9 行放倒地，第 10–15 行放受击，第 16–21 行放恢复。背向时沿用原姿态。小怪按下、右、上、左排列，每行 4 帧。受击和倒地各用一行，按下、右、上各存两帧，左向由右向镜像。

首领按[关卡目录](../../../../02_Prototype/AlchemyGodot/levels/catalog.tres)的 `boss_style` 依次映射腐化之源、织网型、赤斑菇、突袭型和国王。后四者的剧情与造型确认状态沿用目录记录。新造型属于本分支美术方案。

## 从透明原稿到游戏

[烘焙工具](../../../../02_Prototype/AlchemyGodot/tools/hd2d/characters/bake_cast.gd)按角色单独裁帧，校正原稿中不等宽的留白，用共同的暗梅描边和发色、布料、皮革、金属色阶重新落到整数像素。莉莉塔的瞳孔、闭眼、受击眉眼、靴子、铜扣和前后腿换步有逐帧像素修正。替换原稿时先检查裁切区、眼睛坐标和脚底，特别留意顶卷、枝杖及倒地帧。

运行时共 30 张图、383 个有效帧。村民图集在 [art/village_hd/npcs/hd2d](../../../../02_Prototype/AlchemyGodot/art/village_hd/npcs/hd2d)，其他图集在 [art/hd2d/characters](../../../../02_Prototype/AlchemyGodot/art/hd2d/characters)。保持无损导入、关闭 mipmap、最近邻采样。游戏读取[角色映射](../../../../02_Prototype/AlchemyGodot/scripts/hd2d/character_art.gd)时只替换内置图集。经典版沿用原资源，自定义外观保留自己的路径。

## 复现与检查

在仓库根目录使用 Godot 4.7.2，按顺序运行下列命令。第一条会重新生成本组运行图集。只做验证时可从导入开始。

```powershell
godot --headless --path 02_Prototype/AlchemyGodot --script res://tools/hd2d/characters/bake_cast.gd -- --migration-test
godot --headless --path 02_Prototype/AlchemyGodot --import
godot --headless --path 02_Prototype/AlchemyGodot --script res://tests/hd2d_characters_smoke.gd -- --migration-test
godot --headless --path 02_Prototype/AlchemyGodot --script res://tests/monster_flash_smoke.gd -- --migration-test
```

独立离线运行时，可将烘焙脚本放在空白 Godot 临时工程，在 `--` 后另传 `--cast-root=<AlchemyGodot绝对路径>`。输出仍写入指定工程。角色专测默认切换两种方案并恢复初始选项。加 `--classic-art` 或 `--hd2d-art` 可以固定检查一种方案。

实机从主菜单进村，往返走四个方向，再检查移动中受击是否只变脸、书本唤醒后的翻页、怪物动作与预警的时序、首领受击和倒地时有无跳帧。最后回主菜单切换美术，复核同一流程。

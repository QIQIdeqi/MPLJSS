# 蜜铜月环锅

[二维原稿](moon.svg) 为格雷弗德外围起始区的快速炼金点设计。保留项目原图的铜耳、深色锅腹和蓝绿药液，新增月牙药滴浮雕、嵌石炉脚和炭床。模型以项目体素工具原创，无外部贴图依赖。

[世界层](../../../../02_Prototype/AlchemyGodot/scripts/hd_battle_world.gd) 按原有快速炼金点坐标放置 [单表面网格](../../../../02_Prototype/AlchemyGodot/art/hd2d/models/quick_alchemy/moon.res)。原点在脚底中心，正面为 +Z，Y 向上。原始宽高深 1.04 × 0.82 × 0.80 米，场景缩放 0.76，地表下沉 0.018 米。占用 39,112 个体素，10,930 个三角形。沿用体素材质与整组遮挡，未增加灯光、碰撞或交互点。

## 复烘焙

在仓库根目录使用 Python 3.10 以上、NumPy 和 Godot 4.7.2，提供一个尚不存在的独立输出目录。可用 `--godot` 指定引擎路径。

```sh
python -B 05_Art/ArtSource/HD2D/QuickAlchemy/moon.py <新输出目录>
```

[构建脚本](moon.py) 只在输出目录生成临时工程与 `moon.res`。它直接调用项目 `voxel.py`，在烘焙器的临时副本中固定批准稿的资源局部标识 `ArrayMesh_y662m`，避免 Godot 每次保存时随机生成五位后缀。原始模型流、遮挡数据和压缩模型均输出 SHA-256，可独立比对。审阅通过前不自动覆盖生产文件。

| 数据 | 批准稿 SHA-256 |
| --- | --- |
| model.meshdata | `923ae4fcd9a8eb03038ae5db51ce292741366142040c47e982efd70ede23a398` |
| model.cells | `d50bd59c4449e6f55e12c36261d06c3cdda45f100304ba5405c7d8e037ae51cb` |
| moon.res | `dd449da94154a02361ec6370c1ffd385de12860b9b69ae0d91daa8f9dcfea12c` |

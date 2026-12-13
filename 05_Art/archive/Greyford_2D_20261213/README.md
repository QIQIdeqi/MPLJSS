# 格雷弗德村庄分片资源备份（未正式采用）

2026-12-13：有意探索水井、雾门、桥栏、田埂等物件的高俯角表现，仅制作候选资源供村庄负责同事参考，**本轮未正式执行村庄美术变更**。以下原型资料来自评估时的临时试装，已退出正式工程；历史试装效果、检查数字不能作为当前村庄的交付内容。村庄的场景资源、材质、构图、桥栏和搭建入口沿用原版。

## 来源索引

以下路径相对于 `02_Prototype/AlchemyGodot/`，备份均为文本，不是自动恢复脚本，不参加 Godot 资源导入或导出。

| 备份 | 原始位置或用途 |
| --- | --- |
| `village_relief.gd.txt`、`village_relief.gd.uid.txt` | `scripts/projected_scenery/village_relief.gd` 及其旧标识；井檐、井壁、门柱的原图像素坐标和深度标注 |
| `village_trim.gd.txt`、`village_trim.gd.uid.txt` | `scripts/projected_scenery/village_trim.gd` 及其旧标识；桥栏、沿岸木石和农场边缘的画片组合 |
| `village_recipe_bindings.diff.txt` | `scripts/hd_village_v2_layout.gd` 和 `scripts/village_v2_full_layout.gd` 的临时试装位置，以 5f95150 为基准 |
| `candidate_check.gd.txt` | `tests/painted_trail_facets_smoke.gd` 曾用于试装的检查，只供阅读 |
| `candidate_review.md` | `Docs/全2D美术升级/落地覆盖与验收.md` 的历史记录，不代表正式版本状态 |

原画按引用管理：`art/village_v2/full_restoration/gate.png`、`art/village_v2/se_env_redraw/fence_seg.png` 等均保持原位、未改图。新图集 `art/expedition_rebuild/painted_wilds/forest_salvage.png` 仍由无垠边野使用，不复制、移除或覆盖共享资源。原候选门框中仅供无垠边野使用的空心门框坐标已独立到 `scripts/projected_scenery/trail_gate.gd`，沿用原脚本 UID。若村庄负责人日后另行评估，请分配新 UID，不要将备份原封不动放回工程。

@tool
extends Resource
## One monster and its relative spawn weight in each level-mix anchor.

## 同种小怪的不同配置保留各自的出场权重和数值，编号与存档一致。
@export_enum("镰花螳", "鞭尾鼬 · 1", "麦篓雀 · 2", "鞭尾鼬 · 3", "走根萝卜", "麦篓雀 · 5", "麦篓雀 · 6") var kind := 0
@export var display_name := ""
@export var atlas: Texture2D
@export var mix_weights: PackedFloat32Array
@export_group("战斗数值（测试默认）")
@export_range(0.1, 500.0, 0.1) var base_hp := 3.0
## Zero reuses base_hp. Greyford ordinary/tutorial enemies use a lighter row.
@export_range(0.0, 500.0, 0.1) var ordinary_base_hp := 0.0
@export_range(0.1, 3.0, 0.05) var damage_multiplier := 1.0
@export_range(0.5, 1.2, 0.01) var speed_multiplier := 1.0

## These archetypes spend the regional ranged pressure budget.
static func is_ranged(enemy_kind: int) -> bool:
	return enemy_kind in [2, 5, 6]

func movement_rows() -> int:
	# Farm sheets animate a single facing. Legacy custom atlases have four directions.
	return 3 if atlas and atlas.resource_path.begins_with("res://art/field_fauna/") else 4

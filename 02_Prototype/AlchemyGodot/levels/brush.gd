@tool
extends Resource

@export var display_name := ""
@export var texture: Texture2D
@export var ground := false
## 地表脚步声，也用于区分可积水的土石路和木板。
@export_enum("自动", "草地", "泥地", "石路", "木板") var footstep_surface := 0
## 自动识别工程已有的草地纹理。自定义地面可选择是否生成可交互草。
@export_enum("自动（已有草皮）", "草皮", "无草") var grass_mode := 0:
	set(value):
		if grass_mode != value:
			grass_mode = value
			emit_changed()
@export_range(0, 1000) var weight := 1.0
## X is the minimum and Y the maximum. Each -1 endpoint is unrestricted.
@export var count_range := Vector2i(-1, -1)
## Fraction of all map cells. This intersects Count Range.
@export var density_range := Vector2(-1, -1)
@export var size := Vector2(64, 64)
## Zero means this object is decorative and has no collision.
@export var collision := Vector2.ZERO
@export_range(0.0, 1.0) var foot_fraction := 0.88
@export var boss_interior := false

func grows_grass() -> bool:
	if not ground or texture == null:
		return false
	if grass_mode != 0:
		return grass_mode == 1
	return texture == preload("res://art/grass.png") or texture == preload("res://art/regions/greyford_01/ground.png")

func walking_surface() -> StringName:
	if footstep_surface > 0:
		return [&"", &"grass", &"dirt", &"stone", &"wood"][footstep_surface]
	if grows_grass():
		return &"grass"
	return &"stone" if texture == preload("res://art/cobblestone.png") else &"dirt"

@tool
extends Resource

@export var display_name := ""
## 纹理只用于地表。物件使用区域模型类别，或指定 art/hd2d/models 下的模型编号。
@export var texture: Texture2D
@export_enum("oak", "bush", "crates", "fence", "hay", "sign", "ruin", "cart", "hedge", "urn", "stele", "shrine", "lamp", "brick", "custom") var model_role := "custom"
@export var model_id := ""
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
## 额外的通路预留尺寸（像素）。零表示按模型脚下轮廓自动确定。
@export var collision := Vector2.ZERO
## 仅用于有意允许穿行的摆设。地表、花草和贴地画刷始终不阻挡。
@export var pass_through := false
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

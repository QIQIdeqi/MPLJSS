extends RefCounted
## Spawn rows still own their historical kind, stats, weights and save IDs.
## Only the on-screen actor and its action set are chosen here.
enum Species { RADISH, MANTIS, BIRD, STOAT, CALF }

const BASE_SCALE := 0.624 # scenes/lilita.tscn
const PLAYER_HEIGHT := preload("res://scripts/lilita.gd").STANDING_HEIGHT * BASE_SCALE
# Use painted idle heights, not sheet margins. All actions share the same foot pivot and scale.
const SPRITE_SCALE := [
	PLAYER_HEIGHT * 0.70 / 62.0, # 走根萝卜
	PLAYER_HEIGHT * 0.80 / 60.0, # 镰花螳
	PLAYER_HEIGHT * 0.75 / 70.0, # 麦篓雀
	PLAYER_HEIGHT * 0.80 / 78.0, # 鞭尾鼬
	PLAYER_HEIGHT * 1.50 / 71.0, # 常规和事件盘角犊
]
const STONE_SCALE: float = SPRITE_SCALE[Species.BIRD]
const STONE_RELEASE_HEIGHT := 50.0 * STONE_SCALE
const FPS := 16.0
const STONE_OFFSET := Vector2(0, -2)
const STONE := preload("res://art/field_fauna/stone/stone.png")
const NAMES := ["走根萝卜", "镰花螳", "麦篓雀", "鞭尾鼬", "盘角犊"]
const BY_KIND := [
	Species.MANTIS, Species.STOAT, Species.BIRD, Species.STOAT,
	Species.RADISH, Species.BIRD, Species.BIRD,
]
# Original sheets face left. Offsets are frame center minus authored foot pivot.
const OFFSETS := [
	Vector2(2, -31), Vector2(-24, -45), Vector2(-11, -37),
	Vector2(-44, -38), Vector2(15, -37),
]
const GRIDS := {
	&"idle": Vector2i.ONE, &"move": Vector2i(4, 3), &"hurt": Vector2i(4, 2),
	&"slash": Vector2i(6, 3), &"throw": Vector2i(5, 4), &"lash": Vector2i(6, 3),
	&"charge": Vector2i(6, 4), &"gore": Vector2i(4, 4), &"stone": Vector2i(4, 2),
}
const SHEETS := [
	{
		&"idle": preload("res://art/field_fauna/radish/idle.png"),
		&"move": preload("res://art/field_fauna/radish/move.png"),
		&"hurt": preload("res://art/field_fauna/radish/hurt.png"),
	},
	{
		&"idle": preload("res://art/field_fauna/mantis/idle.png"),
		&"move": preload("res://art/field_fauna/mantis/move.png"),
		&"hurt": preload("res://art/field_fauna/mantis/hurt.png"),
		&"slash": preload("res://art/field_fauna/mantis/slash.png"),
	},
	{
		&"idle": preload("res://art/field_fauna/bird/idle.png"),
		&"move": preload("res://art/field_fauna/bird/move.png"),
		&"hurt": preload("res://art/field_fauna/bird/hurt.png"),
		&"throw": preload("res://art/field_fauna/bird/throw.png"),
	},
	{
		&"idle": preload("res://art/field_fauna/stoat/idle.png"),
		&"move": preload("res://art/field_fauna/stoat/move.png"),
		&"hurt": preload("res://art/field_fauna/stoat/hurt.png"),
		&"lash": preload("res://art/field_fauna/stoat/lash.png"),
	},
	{
		&"idle": preload("res://art/field_fauna/calf/idle.png"),
		&"move": preload("res://art/field_fauna/calf/move.png"),
		&"hurt": preload("res://art/field_fauna/calf/hurt.png"),
		&"charge": preload("res://art/field_fauna/calf/charge.png"),
		&"gore": preload("res://art/field_fauna/calf/gore.png"),
	},
]


static func species_for(kind: int, elite: bool = false) -> int:
	return Species.CALF if elite else BY_KIND[kind]


static func display_name(species: int) -> String:
	return NAMES[species]


static func move_texture(species: int) -> Texture2D:
	return SHEETS[species][&"move"]


static func hurt_texture(species: int) -> Texture2D:
	return SHEETS[species][&"hurt"]


static func stone_texture() -> Texture2D:
	return STONE


static func frame_count(action: StringName) -> int:
	var grid: Vector2i = GRIDS[action]
	return grid.x * grid.y


static func apply(art: Sprite2D, species: int, action: StringName, frame: int,
		face_right: bool) -> void:
	var texture: Texture2D = SHEETS[species][action]
	var grid: Vector2i = GRIDS[action]
	if art.texture != texture or art.hframes != grid.x or art.vframes != grid.y:
		art.frame = 0
		art.region_enabled = false
		art.centered = true
		art.texture = texture
		art.hframes = grid.x
		art.vframes = grid.y
	var anchor: Vector2 = OFFSETS[species]
	if face_right:
		anchor.x = -anchor.x
	# Changing just the animation frame need not dirty the transform.
	var stretch: Vector2 = Vector2.ONE * SPRITE_SCALE[species]
	if art.flip_h != face_right:
		art.flip_h = face_right
	if art.offset != anchor:
		art.offset = anchor
	if art.scale != stretch:
		art.scale = stretch
	art.frame = clampi(frame, 0, grid.x * grid.y - 1)

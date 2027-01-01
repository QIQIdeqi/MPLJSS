extends RefCounted
## One survey in metres, shared by the playable town and the layout tools.
## Old local surveys need only their stable landmark id. No file-name lookup.
const VOX := preload("res://scripts/hd2d/voxel.gd")
const CRESTS := preload("res://scripts/hd2d/village/door_crests.gd")
const ARCH := preload("res://scripts/hd2d/village/high_gate_carpentry.gd")
const DESIGNS := {
	"Alchemy": ["village/apothecary", 0.0],
	"Granary": ["village/granary", -34.0],
	"Smithy": ["village/smithy", -40.0],
	"Runegate": ["village/gate", 0.0],
	"Well": ["carpentry/well", 0.0],
	"Watermill": ["village/mill", 0.0],
	"FishingHut": ["village/fishing", 0.0],
	"RiversideHouse": ["village/riverside", -22.0],
	"NorthHut": ["village/north", 24.0],
	"EastHouse": ["village/east", -19.0],
	"SouthEast1": ["village/se1", -31.0],
	"SouthEast2": ["village/se2", -43.0],
	"SouthEast3": ["village/se3", -43.0],
	"BankHouse": ["village/bank", 16.0],
	"SWCornerHouse": ["village/corner", 0.0],
}

# These pieces are children of the surveyed building, independent of the
# house mesh's own yaw. The story map uses the same pivot and dimensions.
const YARDS := [
	{"parent": "Granary", "model": "common/crates", "at": Vector3(-1.44, 0, .19), "height": .42, "yaw": -22.0},
	{"parent": "Granary", "model": "common/barrel", "at": Vector3(-1.64, 0, -.13), "height": .34, "yaw": 0.0},
	{"parent": "Smithy", "model": "common/barrel", "at": Vector3(-1.20, 0, -.48), "height": .39, "yaw": 0.0},
	{"parent": "EastHouse", "model": "common/bench", "at": Vector3(-.85, 0, -.13), "height": .40, "yaw": -25.0},
]


static func yard_frame(row: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(row.yaw))), row.at)


static func model_id(row: Dictionary) -> String:
	return str(row.get("model", DESIGNS[row.id][0]))


static func yaw(row: Dictionary) -> float:
	return float(row.landing.yaw) if row.id == "FishingHut" else float(DESIGNS[row.id][1])


static func anchor(row: Dictionary) -> Vector3:
	if row.id == "FishingHut":
		return Vector3.UP * (float(row.landing.offset[1]) + float(row.landing.size[1]) * .5)
	return Vector3.ZERO


static func place(root: Node3D, row: Dictionary) -> MeshInstance3D:
	if row.id == "Well":
		ARCH.well(root)
		return root.get_node("WellHeadWindlassAndBucket") as MeshInstance3D
	var part := VOX.create(model_id(row))
	part.position = anchor(row)
	part.rotation_degrees.y = yaw(row)
	root.add_child(part)
	if row.id == "Runegate":
		ARCH.gate(root)
	elif CRESTS.LINTELS.has(String(part.get_meta("voxel_id")).get_file()):
		CRESTS.hang(part)
	if row.id == "Smithy":
		_forge_fire(part)
	return part


static func _forge_fire(shop: MeshInstance3D) -> void:
	# The six-frame fire is an effect inside the solid furnace.
	var atlas := preload("res://art/village_v2/forge_fire/forge_fire_atlas.png")
	var frames := SpriteFrames.new()
	frames.add_animation("loop")
	frames.set_animation_loop("loop", true)
	frames.set_animation_speed("loop", 10.0)
	const FW := 32
	const FH := 32
	for i in 6:
		var cell := AtlasTexture.new()
		cell.atlas = atlas
		cell.region = Rect2(i * FW, 0, FW, FH)
		cell.filter_clip = true
		frames.add_frame("loop", cell, 1.0)
	var fire := AnimatedSprite3D.new()
	fire.name = "ForgeFire"
	fire.sprite_frames = frames
	fire.animation = &"loop"
	fire.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	fire.shaded = false
	fire.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	fire.transparent = true
	fire.double_sided = true
	fire.centered = true
	fire.offset = Vector2(0, FH * 0.5)  # bottom-center anchor in pixel space
	fire.pixel_size = .48 / float(FH)
	fire.position = Vector3(.53, .228, .402)
	fire.render_priority = 2
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shop.add_child(fire)
	fire.play("loop")

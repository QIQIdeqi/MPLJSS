extends Node3D
## The doorway follows CottageInterior. The cutaway and whole-object
## occlusion both contribute to the visible exterior.

const STATE := preload("res://scripts/cottage_interior.gd")
const VILLAGE_LAYOUT := preload("res://scripts/village_v2_gameplay_runtime.gd")
const VOX := preload("res://scripts/hd2d/voxel.gd")
const MESH_OCCLUDER := preload("res://scripts/projected_scenery/mesh_occluder.gd")
var obstruction := MESH_OCCLUDER.new()
var object_fade := preload("res://scripts/projected_object_fade.gd").new()
var door_light: OmniLight3D
var door_lettering: Label3D
var last_opacity := -1.0


func build(threshold: Vector3) -> void:
	var center_x := ((STATE.DOOR_LEFT + STATE.DOOR_RIGHT) * 0.5 - STATE.DOOR.x) / VILLAGE_LAYOUT.PIXELS_PER_METER
	position = threshold + Vector3.RIGHT * center_x
	var shell := VOX.create("village/apothecary")
	shell.name = "VoxelApothecary"
	# Local entrance centre in the baked shell is grid point (6, 0, 9).
	shell.position = Vector3(-0.15, 0.0, -0.225)
	add_child(shell)
	var sill := VOX.create("village/sill")
	sill.name = "DoorSill"
	# Match the old 2 cm projection beyond the jambs. The west stair
	# approach clears the outside of the door frame at this depth.
	sill.position = Vector3(0.0, 0.003, 0.020)
	add_child(sill)
	obstruction.setup(self, VOX.FADE)
	preload("res://scripts/hd2d/village/hearth.gd").chimney(shell, obstruction.group_fade)
	door_lettering = Label3D.new()
	door_lettering.name = "DoorLettering"
	door_lettering.text = "药房"
	door_lettering.position = Vector3(0, 0.916, 0.084)
	door_lettering.font_size = 36
	door_lettering.pixel_size = 0.004
	door_lettering.modulate = Color("#ffe5a4")
	door_lettering.outline_modulate = Color("#382715")
	door_lettering.outline_size = 2
	door_lettering.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(door_lettering)
	door_light = OmniLight3D.new()
	door_light.name = "EntryLamplight"
	door_light.position = Vector3(0.39, 0.62, 0.19)
	door_light.light_color = Color("#ffc88c")
	door_light.omni_range = 0.97
	add_child(door_light)
	set_opacity(1.0)


func update_occlusion(eye: Vector3, feet: Vector3, body_height: float, delta: float) -> void:
	var blocked := false
	if visible and global_position.distance_squared_to(feet) <= 36.0:
		var up := Vector3.UP * body_height
		blocked = obstruction.blocks(eye, [feet + up * 0.32, feet + up * 0.68, feet + up * 0.92])
	var previous := object_fade.coverage
	object_fade.update(blocked, delta)
	if object_fade.coverage != previous:
		apply_visibility()


func set_opacity(opacity: float) -> void:
	if is_equal_approx(last_opacity, opacity):
		return
	last_opacity = opacity
	apply_visibility()


func apply_visibility() -> void:
	var amount := clampf(last_opacity, 0.0, 1.0) * object_fade.coverage
	# Shadow proxies remain solid through an ordinary occlusion. A complete
	# interior cut must hide the whole exterior, including its roof shadow.
	visible = amount > 0.0
	obstruction.group_fade.occluded_coverage = amount
	obstruction.group_fade.update(true, 0.0, true)
	door_lettering.modulate.a = amount
	door_lettering.outline_modulate.a = amount
	door_light.light_energy = amount * 0.36

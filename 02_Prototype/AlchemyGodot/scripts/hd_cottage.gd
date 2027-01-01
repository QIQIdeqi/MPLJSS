extends Node3D

const STATE := preload("res://scripts/cottage_interior.gd")
const VILLAGE_LAYOUT := preload("res://scripts/village_v2_gameplay_runtime.gd")
const VOXEL_EXTERIOR := preload("res://scripts/hd2d/village/apothecary.gd")
const VOX := preload("res://scripts/hd2d/voxel.gd")
# Floor from the baked interior's actual 87 x 60 voxel slab in
# tools/hd2d/village_shops.py (25 mm per voxel), not a narrow doorway proxy.
const ROOM_FLOOR := Rect2(-1.025, -1.15, 2.175, 1.50)

var exterior: VOXEL_EXTERIOR
var lamp: OmniLight3D
var exit_beacon: MeshInstance3D
var beacon_material: StandardMaterial3D
var voxel_room: MeshInstance3D
var room_surface: ShaderMaterial
var room_transition: ShaderMaterial

func setup(mapping: VILLAGE_LAYOUT) -> void:
	voxel_room = VOX.create("village/interior")
	voxel_room.name = "OpenApothecary"
	voxel_room.position.y = -0.020
	room_surface = VOX.material().duplicate()
	room_surface.set_shader_parameter("exposure_to_weather", 0.0)
	room_transition = ShaderMaterial.new()
	room_transition.shader = VOX.FADE
	room_transition.set_shader_parameter("exposure_to_weather", 0.0)
	add_child(voxel_room)
	mapping.bind_model(voxel_room, "CottageCabinet")
	exterior = VOXEL_EXTERIOR.new()
	exterior.name = "ReferenceExterior"
	add_child(exterior)
	exterior.build(to_local(mapping.world_at(STATE.DOOR)))
	lamp = OmniLight3D.new()
	lamp.name = "CottageInteriorLight"
	lamp.light_color = Color("#FFB968")
	lamp.omni_range = 2.6
	add_child(lamp)
	lamp.global_position = mapping.world_at(Vector2(333, 211)) + Vector3.UP * 0.88
	exit_beacon = MeshInstance3D.new()
	exit_beacon.name = "ExitBeacon"
	var strip := QuadMesh.new()
	strip.size = Vector2(0.30, 0.08)
	exit_beacon.mesh = strip
	exit_beacon.rotation_degrees.x = -90.0
	exit_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon_material = StandardMaterial3D.new()
	beacon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beacon_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beacon_material.render_priority = -1
	exit_beacon.material_override = beacon_material
	add_child(exit_beacon)
	exit_beacon.global_position = mapping.world_at(STATE.EXIT_BEACON) + Vector3.UP * 0.017
	apply(0.0)

func apply(t: float) -> void:
	exterior.set_opacity(1.0 - t)
	lamp.light_energy = 0.84 * t
	lamp.visible = t > 0.0
	exit_beacon.visible = t > 0.0
	beacon_material.albedo_color = Color(1.0, 0.72, 0.4, 0.33 * t)
	voxel_room.visible = t > 0.0
	if t > 0.0 and t < 1.0:
		room_transition.set_shader_parameter("card_opacity", t)
		voxel_room.material_override = room_transition
	elif voxel_room.material_override != room_surface:
		voxel_room.material_override = room_surface

func update_exterior_occlusion(eye: Vector3, feet: Vector3, body_height: float, delta: float) -> void:
	exterior.update_occlusion(eye, feet, body_height, delta)


func project_hull(camera: Camera3D) -> PackedVector2Array:
	var points := PackedVector2Array()
	# A convex box seen from outside projects to at most six points. The
	# same outline clips the vignette and shelters the room from weather.
	var bounds := voxel_room.get_aabb()
	# The plinth is buried in the terrace. Keeping the mask at the
	# floor avoids lighting the strip of road below the cutaway.
	bounds.size.y += bounds.position.y
	bounds.position.y = 0.0
	for i in 8:
		points.append(camera.unproject_position(voxel_room.to_global(bounds.get_endpoint(i))))
	var outline := Geometry2D.convex_hull(points)
	outline.remove_at(outline.size() - 1)
	if Geometry2D.is_polygon_clockwise(outline):
		outline.reverse()
	return outline

extends "res://scripts/village_v2_faceted_landmark.gd"

## Authored faces for the 84 × 156 roadside lamp illustration. One atlas;
## each rigid face gets a rigid plane instead of warping the whole fixture.
## Shared pixel+depth seams keep the glass, cap and pedestal corners welded.
const LAMP_LIGHTING := preload("res://shaders/village_road_lamp.gdshader")
const CANVAS := Vector2(84, 156)
const VIEW_SLOPE := 2.90 / 6.24
const FOOT_Y := 152.0

const POST_CAP_LEFT := Vector3(17, 9, -9)
const POST_CAP_FRONT := Vector3(30, 16, 4)
const POST_CAP_RIGHT := Vector3(41, 9, -9)
const POST_BASE_LEFT := Vector3(17, 123, -9)
const POST_BASE_FRONT := Vector3(30, 129, 4)
const POST_BASE_RIGHT := Vector3(41, 122, -9)
const BASE_TOP_LEFT := Vector3(10, 127, -18)
const BASE_TOP_FRONT := Vector3(30, 136, 2)
const BASE_TOP_RIGHT := Vector3(49, 126, -18)
const LAMP_CAP_APEX := Vector3(62, 53, 6)
const LAMP_LEFT := Vector3(42, 68, 4)
const LAMP_FRONT := Vector3(62, 77, 23)
const LAMP_RIGHT := Vector3(81, 68, 4)

var original_card: Sprite3D
var pixel_world_size := 0.0
var structure_ink: ShaderMaterial
var panes_ink: ShaderMaterial


func build_from_card(card: Sprite3D) -> bool:
	if card.texture == null or not card.texture.get_size().is_equal_approx(CANVAS):
		return false
	original_card = card
	position = card.position
	pixel_world_size = card.pixel_size * card.scale.x
	# Two shared material states per fixture (not one GPU instance parameter
	# per facet). Ground OmniLights retain the existing lighting budget.
	structure_ink = build_ink(false)
	panes_ink = build_ink(true)

	# Stone foot and metal post on their own planes; no curved depth template.
	add_painted_plane("StoneLeft", [BASE_TOP_LEFT, BASE_TOP_FRONT,
		Vector3(30, 153, 2), Vector3(10, 144, -18)], Vector3.BACK)
	add_painted_plane("StoneRight", [BASE_TOP_FRONT, BASE_TOP_RIGHT,
		Vector3(49, 144, -18), Vector3(30, 153, 2)], Vector3.BACK)
	add_painted_plane("StoneTop", [Vector3(14, 119, -23), POST_BASE_LEFT, POST_BASE_FRONT,
		POST_BASE_RIGHT, Vector3(46, 120, -23), BASE_TOP_RIGHT, BASE_TOP_FRONT, BASE_TOP_LEFT], Vector3.UP)
	add_painted_plane("PostLeft", [POST_CAP_LEFT, POST_CAP_FRONT, POST_BASE_FRONT, POST_BASE_LEFT], Vector3.BACK)
	add_painted_plane("PostRight", [POST_CAP_FRONT, POST_CAP_RIGHT, POST_BASE_RIGHT, POST_BASE_FRONT], Vector3.BACK)
	add_painted_plane("PostCap", [POST_CAP_LEFT, Vector3(30, 1, -22), POST_CAP_RIGHT, POST_CAP_FRONT], Vector3.UP)

	# The bracket is one flat iron/wood assembly, not a curved tube. Keep its
	# ink holes and retain the existing insertion line into the post.
	add_painted_plane("Arm", [POST_CAP_RIGHT, Vector3(75, 24, 16), Vector3(75, 53, 16),
		LAMP_CAP_APEX, Vector3(53, 53, -1), Vector3(47, 72, -5), Vector3(41, 78, -9)], Vector3.BACK)

	add_painted_plane("HangerCollar", [Vector3(54, 52, 0), Vector3(69, 52, 10),
		Vector3(68, 59, 10), Vector3(56, 59, 2)], Vector3.BACK)

	# The lampshade has two independently projected glass panes and rain-cap
	# pitches. Their corner and eaves weld to the same positions in all views.
	add_painted_plane("LanternCapLeft", [LAMP_CAP_APEX, LAMP_FRONT, LAMP_LEFT], Vector3.UP)
	add_painted_plane("LanternCapRight", [LAMP_CAP_APEX, LAMP_RIGHT, LAMP_FRONT], Vector3.UP)
	add_painted_plane("LanternGlassLeft", [LAMP_LEFT, LAMP_FRONT,
		Vector3(62, 107, 23), Vector3(42, 96, 4)], Vector3.BACK)
	add_painted_plane("LanternGlassRight", [LAMP_FRONT, LAMP_RIGHT,
		Vector3(81, 96, 4), Vector3(62, 107, 23)], Vector3.BACK)
	return true


func add_painted_plane(label: String, marks: Array[Vector3], outward: Vector3) -> void:
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var pixels := PackedVector2Array()
	for mark in marks:
		var px := Vector2(mark.x, mark.y)
		var depth := mark.z * pixel_world_size
		pixels.append(px)
		points.append(Vector3((px.x - CANVAS.x * 0.5) * pixel_world_size,
			(FOOT_Y - px.y) * pixel_world_size / cos(atan(VIEW_SLOPE)) + depth * VIEW_SLOPE, depth))
		uvs.append((px - Vector2(4.5, 4.5)) / (CANVAS - Vector2(9, 9)))
	var topology := Geometry2D.triangulate_polygon(pixels)
	if topology.is_empty():
		push_error("Road-lamp atlas contains an invalid outline: " + label)
		return
	var normal := (points[topology[1]] - points[topology[0]]).cross(
		points[topology[2]] - points[topology[0]]).normalized()
	if normal.dot(outward) < 0.0:
		normal = -normal
	# Lamp cards did not cast hard shadows; keep the existing lighting budget.
	var ink := panes_ink if label.begins_with("LanternGlass") else structure_ink
	add_face(points, range(points.size()), uvs, normal, label, null, false, [], topology, original_card.texture, ink)


func build_ink(glass: bool) -> ShaderMaterial:
	var ink := ShaderMaterial.new()
	ink.shader = LAMP_LIGHTING
	ink.set_shader_parameter("albedo_texture", original_card.texture)
	ink.set_shader_parameter("emits_glass", glass)
	return ink

extends "res://scripts/village_v2_faceted_landmark.gd"

# Origin is the original cottage's front doorstep. All depth extends behind it.
const HALF_WIDTH := 0.86
const DEPTH := 0.86
const EAVE := 0.98
const RIDGE := 1.58
const PLINTH := 0.21
const WALL_UV_SPLIT := 0.754

var foundation := Node3D.new()
var foundation_part_count := 0
var building_occluded := false
var building_coverage := 1.0

func build_corner(layout: Node3D) -> void:
	foundation.name = "Foundation"
	add_child(foundation)
	var left := -HALF_WIDTH
	var right := HALF_WIDTH
	var back := -DEPTH
	var ridge_z := back * 0.5
	var ends := [
		[Vector3(left, 0, 0), Vector3(right, 0, 0), Vector3.BACK, "sw_corner_front"],
		[Vector3(right, 0, back), Vector3(left, 0, back), Vector3.FORWARD, "sw_corner_side"],
		[Vector3(left, 0, back), Vector3(left, 0, 0), Vector3.LEFT, "sw_corner_side"],
		[Vector3(right, 0, 0), Vector3(right, 0, back), Vector3.RIGHT, "sw_corner_side"],
	]
	for end in ends:
		var a: Vector3 = end[0]
		var b: Vector3 = end[1]
		var foot_a := a + Vector3.UP * PLINTH
		var foot_b := b + Vector3.UP * PLINTH
		panel(layout, [a, b, foot_b, foot_a], end[2], end[3], rectangle_uv(WALL_UV_SPLIT, 1.0), true)
		panel(layout, [foot_a, foot_b, b + Vector3.UP * EAVE, a + Vector3.UP * EAVE],
			end[2], end[3], rectangle_uv(0.0, WALL_UV_SPLIT))
	# Give the visible base a top so the stone still has a surface behind faded walls.
	panel(layout, [Vector3(left, PLINTH, 0), Vector3(right, PLINTH, 0),
		Vector3(right, PLINTH, back), Vector3(left, PLINTH, back)], Vector3.UP,
		"sw_corner_side", rectangle_uv(0.78, 0.91), true)

	var gable_uv := PackedVector2Array([Vector2(0.08, 0.975), Vector2(0.963, 0.975), Vector2(0.523, 0.043)])
	panel(layout, [Vector3(right, EAVE, 0), Vector3(right, EAVE, back), Vector3(right, RIDGE, ridge_z)],
		Vector3.RIGHT, "sw_corner_dormer", gable_uv)
	panel(layout, [Vector3(left, EAVE, back), Vector3(left, EAVE, 0), Vector3(left, RIDGE, ridge_z)],
		Vector3.LEFT, "sw_corner_dormer", gable_uv)
	var pitch := (RIDGE - EAVE) / (-ridge_z)
	var drip_y := EAVE - 0.045 * pitch
	for direction in [1.0, -1.0]:
		var drip_z: float = 0.045 if direction > 0 else back - 0.045
		var roof_points := PackedVector3Array([
			Vector3(left - 0.06, drip_y, drip_z), Vector3(right + 0.06, drip_y, drip_z),
			Vector3(right + 0.06, RIDGE, ridge_z), Vector3(left - 0.06, RIDGE, ridge_z)])
		var normal := Vector3(0, 1, pitch * direction).normalized()
		panel(layout, roof_points, normal, "sw_corner_roof", rectangle_uv())
		panel(layout, roof_points, -normal, "eave", rectangle_uv(), false, false)

	# The original house has a projecting half-timbered dormer above the right window.
	var dormer_left := Vector3(0.028, drip_y, 0.066)
	var dormer_right := Vector3(0.875, drip_y, 0.066)
	var apex := Vector3(0.48, 1.57, 0.066)
	var valley := Vector3(apex.x, apex.y, ridge_z + (RIDGE - apex.y) / pitch)
	panel(layout, [dormer_left, dormer_right, apex], Vector3.BACK, "sw_corner_dormer", gable_uv)
	for eave_point: Vector3 in [dormer_left, dormer_right]:
		var normal := (valley - apex).cross(eave_point - apex).normalized()
		if normal.y < 0:
			normal = -normal
		panel(layout, [eave_point, apex, valley], normal, "sw_corner_roof",
			PackedVector2Array([Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)]))

	var chimney_center := Vector3(-0.52, 0, ridge_z + 0.04)
	var chimney_half := Vector3(0.081, 0, 0.077)
	var corners := [Vector3(-1, 0, 1), Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]
	var normals := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT]
	var cap := PackedVector3Array()
	for i in 4:
		var a: Vector3 = chimney_center + corners[i] * chimney_half
		var b: Vector3 = chimney_center + corners[(i + 1) % 4] * chimney_half
		panel(layout, [a + Vector3.UP * 1.39, b + Vector3.UP * 1.39,
			b + Vector3.UP * 1.86, a + Vector3.UP * 1.86],
			normals[i], "sw_corner_chimney", rectangle_uv())
		cap.append(a + Vector3.UP * 1.86)
	panel(layout, cap, Vector3.UP, "sw_corner_chimney", rectangle_uv(0.10, 0.34))

func rectangle_uv(top: float = 0.0, bottom: float = 1.0) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, bottom), Vector2(1, bottom), Vector2(1, top), Vector2(0, top)])

func panel(layout: Node3D, vertices: PackedVector3Array, normal: Vector3, asset: String,
		uv: PackedVector2Array, in_foundation: bool = false, casts: bool = true) -> void:
	var first_child := get_child_count()
	add_face(vertices, range(vertices.size()), uv, normal, asset, layout, casts)
	if in_foundation:
		var layer: Dictionary = layers.back()
		var children := get_children().slice(first_child)
		for child in children:
			if child == layer.node:
				child.name = "foundation_%02d_%s" % [foundation_part_count, asset]
				foundation_part_count += 1
			child.reparent(foundation, false)

func update_fade(eye: Vector3, feet: Vector3, dt: float) -> void:
	var occluded := false
	if global_position.distance_squared_to(feet) <= 25.0:
		var from := to_local(eye)
		var head := to_local(feet + Vector3.UP * 0.67)
		var chest := to_local(feet + Vector3.UP * 0.43)
		for layer in layers:
			if hit(layer, from, head) or hit(layer, from, chest):
				occluded = true
				break
	building_occluded = occluded
	var target := 0.25 if occluded else 1.0
	building_coverage = move_toward(building_coverage, target, dt * (8.0 if target < 1.0 else 4.5))
	for layer in layers:
		if layer.coverage != building_coverage:
			layer.coverage = building_coverage
			(layer.node as MeshInstance3D).set_instance_shader_parameter("card_opacity", building_coverage)

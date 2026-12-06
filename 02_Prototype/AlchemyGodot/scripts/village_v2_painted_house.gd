extends "res://scripts/village_v2_faceted_landmark.gd"

## Project the original painted walls/roof into one shared, shallow 3D shell.
## Source pixels stay in one atlas; the shared pixel/depth pairs keep seams welded.
const VIEW_SLOPE := 2.90 / 6.24

var contours: Dictionary = {}
var original_card: Sprite3D
var foot_px: float
var canvas: Vector2
var pixel_scale: float


func build_from_card(card: Sprite3D, asset: String, profile: Dictionary,
		roof_mask: Texture2D, layout: Node3D) -> bool:
	if card.texture == null:
		return false
	original_card = card
	position = card.position
	canvas = card.texture.get_size()
	foot_px = canvas.y - float(card.texture.get_meta("foot_padding_px", 0))
	pixel_scale = card.pixel_size * card.scale.x

	var left: Vector2 = profile.eave_left
	var joint: Vector2 = profile.eave_joint
	var right: Vector2 = profile.eave_right
	var gable: Vector2 = profile.gable
	var on_left: bool = profile.gable_left
	var toe: Vector3 = profile.toe_y
	var left_z := ground_depth(toe.x)
	var joint_z := ground_depth(toe.y)
	var right_z := ground_depth(toe.z)
	var gable_z := lerpf(left_z, joint_z, inverse_lerp(left.x, joint.x, gable.x)) if on_left \
			else lerpf(joint_z, right_z, inverse_lerp(joint.x, right.x, gable.x))
	var seam := {left: left_z, joint: joint_z, right: right_z, gable: gable_z}
	var eaves := PackedVector2Array([left, joint, right])
	eaves.insert(1 if on_left else 2, gable)
	var wall_left := PackedVector2Array([left, joint, Vector2(joint.x, canvas.y), Vector2(0, canvas.y)])
	var wall_right := PackedVector2Array([joint, right, Vector2(canvas.x, canvas.y), Vector2(joint.x, canvas.y)])
	if on_left:
		wall_left.insert(1, gable)
	else:
		wall_right.insert(1, gable)
	var roof := PackedVector2Array([Vector2.ZERO, Vector2(canvas.x, 0)])
	var cap_back: Vector2 = profile.ridge_back
	var plane_start := left if not on_left else right
	# Continue the painted slope behind the nearest gable; the transparent
	# margins of the source image follow the same plane, not a second card.
	var cap_depth := float(seam[plane_start]) - 0.17
	for i in range(eaves.size() - 1, -1, -1):
		roof.append(eaves[i])
	var faces := [
		{"name": "LeftWall", "pixels": wall_left, "depth": Vector2(left_z, joint_z),
			"bounds": Vector2(left.x, joint.x), "outward": Vector3.BACK},
		{"name": "RightWall", "pixels": wall_right, "depth": Vector2(joint_z, right_z),
			"bounds": Vector2(joint.x, right.x), "outward": Vector3.BACK},
		{"name": "PaintedRoof", "pixels": roof, "outward": Vector3.UP},
	]
	for face in faces:
		var polygon: PackedVector2Array = face.pixels
		var topology := Geometry2D.triangulate_polygon(polygon)
		if topology.is_empty():
			return false
		var points := PackedVector3Array()
		var uvs := PackedVector2Array()
		for px in polygon:
			var z: float
			if seam.has(px):
				z = seam[px]
			elif face.name == "PaintedRoof":
				z = roof_depth(px, plane_start, joint, cap_back, float(seam[plane_start]), joint_z, cap_depth)
			else:
				z = lerpf(face.depth.x, face.depth.y, inverse_lerp(face.bounds.x, face.bounds.y, px.x))
			points.append(project_source(px, z))
			# add_face applies its normal half-texel padding; invert it here
			# because these coordinates already address the source atlas.
			uvs.append((px - Vector2(4.5, 4.5)) / (canvas - Vector2(9, 9)))
		var normal := (points[topology[1]] - points[topology[0]]).cross(
				points[topology[2]] - points[topology[0]]).normalized()
		if normal.dot(face.outward) < 0:
			normal = -normal
		if face.name == "PaintedRoof":
			normal = (project_source(joint, joint_z) - project_source(plane_start, seam[plane_start])).cross(
					project_source(cap_back, cap_depth) - project_source(plane_start, seam[plane_start])).normalized()
			if normal.y < 0:
				normal = -normal
		add_face(points, range(points.size()), uvs, normal, asset, layout, true, [], topology)
		var part: MeshInstance3D = layers.back().node
		part.name = face.name
		var material := part.material_override as ShaderMaterial
		material.set_shader_parameter("surface_kind", 9)
		material.set_shader_parameter("snow_mask_texture", roof_mask)
		contours[face.name] = points
	return true


func ground_depth(pixel_y: float) -> float:
	return -((foot_px - pixel_y) * pixel_scale) / (cos(atan(VIEW_SLOPE)) * VIEW_SLOPE)


func project_source(px: Vector2, depth: float) -> Vector3:
	# Inverse street-view projection: changing depth moves the vertex along
	# the viewing direction, so the original silhouette is the reference.
	# The live Camera3D then renders that geometry from every playable angle.
	var plane_y := (foot_px - px.y) * pixel_scale / cos(atan(VIEW_SLOPE))
	return Vector3((px.x - canvas.x * 0.5) * pixel_scale, plane_y + depth * VIEW_SLOPE, depth)


func roof_depth(p: Vector2, a: Vector2, b: Vector2, c: Vector2,
		za: float, zb: float, zc: float) -> float:
	var denominator := (b - a).cross(c - a)
	var w_b := (p - a).cross(c - a) / denominator
	var w_c := (b - a).cross(p - a) / denominator
	return za + (zb - za) * w_b + (zc - za) * w_c

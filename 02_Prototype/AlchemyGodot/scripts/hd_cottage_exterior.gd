extends "res://scripts/village_v2_faceted_landmark.gd"

## Exterior-only depth shell of the enterable medicine cottage. The source
## Roof and FrontWall textures share one 439 x 395 canvas. Mark the seams once
## in those pixels, then lift each rigid face along the reference camera ray.
## The indoor set remains an independent authored cutaway.
const SOURCE_SIZE := Vector2(439.0, 395.0)
const CORNER_X := 222.0
const WEST_EAVE := Vector2(0, 187)
const CENTER_EAVE := Vector2(CORNER_X, 239)
const RIDGE := Vector2(325, 75)
const RIDGE_BEHIND := Vector2(128, 18)
const ROOF_RIGHT := Vector2(439, 176)
const ROOF_X_SPLIT := 326.0
const REFERENCE_PITCH := 2.90 / 6.24
const WEST_WALL_Z := -0.32
const FRONT_CORNER_Z := 0.45
const EAST_WALL_Z := -0.31
# Three orthographic tread / riser pairs in the source art, from the door
# threshold to the terrace. Adjacent panels reuse the exact seam vertices.
const STAIR_ROWS := [
	[Vector2(267,343), Vector2(314,333)],
	[Vector2(280,356), Vector2(339,339)],
	[Vector2(280,364), Vector2(340,348)],
	[Vector2(291,370), Vector2(351,353)],
	[Vector2(291,377), Vector2(351,362)],
	[Vector2(306,382), Vector2(364,365)],
	[Vector2(306,390), Vector2(365,376)],
]
const STAIR_HEIGHTS := [0.14, 0.14, 0.094, 0.094, 0.048, 0.048, 0.002]

var cutaway_take := 0.0
var _card: Sprite3D
var _source_pixels: Dictionary[Texture2D, Image] = {}

func build_exterior(roof_card: Sprite3D, front_card: Sprite3D, roof_material: ShaderMaterial, wall_material: ShaderMaterial) -> void:
	_card = roof_card
	# The two visible walls share the post at x=222. Build the whole painted
	# silhouette as vertical faces instead of bending the card or splitting at
	# an arbitrary y. The actual door opening stays in the front wall alpha.
	_wall(front_card.texture, wall_material, "WestWall",
			[WEST_EAVE, CENTER_EAVE, Vector2(CORNER_X,395), Vector2(0,395)], true)
	_door_wall_and_steps(front_card.texture, wall_material)
	# Gable and door-facing wall lie on the same real plane. Extend a few
	# transparent pixels outside the actual ink so no ridge or trim is lost.
	_wall(roof_card.texture, roof_material, "DoorGable",
			[CENTER_EAVE, RIDGE, Vector2(ROOF_X_SPLIT,0), Vector2(439,0), ROOF_RIGHT], false)
	# Roof contains a second isolated painted lamp visible through the door.
	# Keep that atlas island on the same plane as its jambs.
	_wall(roof_card.texture, _wall_material_for_roof(roof_card.texture), "DoorLightInset",
			[Vector2(258,239), Vector2(309,239), Vector2(309,339), Vector2(258,339)], false, -0.012)

	var roof_z := Vector3(_wall_z(WEST_EAVE.x, true), FRONT_CORNER_Z, _wall_z(RIDGE.x, false))
	var roof_uv: PackedVector2Array = [Vector2(0,0), Vector2(ROOF_X_SPLIT,0), RIDGE, CENTER_EAVE, WEST_EAVE]
	var roof_points := PackedVector3Array()
	for pixel in roof_uv:
		roof_points.append(_lift(pixel, _plane_depth(pixel, WEST_EAVE, CENTER_EAVE, RIDGE, roof_z)))
	_add_panel("VisibleRoofSlope", roof_card.texture, roof_material, roof_uv, roof_points, Vector3.UP)

	# The hidden north-facing pitch has no separate art. Reuse the inner
	# run of original shingles and join the exact ridge vertices, without
	# pretending a separate facade can be recovered from the front painting.
	var near_ridge := _lift(RIDGE, roof_z.z)
	var far_ridge := _lift(RIDGE_BEHIND, _plane_depth(RIDGE_BEHIND, WEST_EAVE, CENTER_EAVE, RIDGE, roof_z))
	var near_far_eave := _lift(Vector2(420,178), _wall_z(420, false))
	var far_far_eave := near_far_eave + (far_ridge - near_ridge)
	var hidden_points := PackedVector3Array([far_ridge, near_ridge, near_far_eave, far_far_eave])
	var shingle_uv := PackedVector2Array([Vector2(142,57), Vector2(258,92), Vector2(203,194), Vector2(84,157)])
	_add_panel("FarRoofSlope", roof_card.texture, roof_material, shingle_uv, hidden_points, Vector3.UP)



func _door_wall_and_steps(texture: Texture2D, material: ShaderMaterial) -> void:
	var wall := PackedVector2Array([CENTER_EAVE, ROOF_RIGHT, Vector2(439,395), Vector2(365,395)])
	for i in range(STAIR_ROWS.size() - 1, -1, -1):
		wall.append(STAIR_ROWS[i][1])
	wall.append(STAIR_ROWS[0][0])
	# Continue around the painted end faces; the steps touch the bottom of
	# the frame so the wall polygon remains one simple contour.
	for point in [Vector2(273,353), Vector2(274,372), Vector2(286,383), STAIR_ROWS[6][0],
			Vector2(306,395), Vector2(CORNER_X,395)]:
		wall.append(point)
	_wall(texture, material, "DoorWall", wall, false)

	for row in range(STAIR_ROWS.size() - 1):
		var pixels := PackedVector2Array([
			STAIR_ROWS[row][0], STAIR_ROWS[row][1], STAIR_ROWS[row + 1][1], STAIR_ROWS[row + 1][0]])
		var points := PackedVector3Array()
		for i in range(pixels.size()):
			var height: float = STAIR_HEIGHTS[row] if i < 2 else STAIR_HEIGHTS[row + 1]
			points.append(_lift_to_height(pixels[i], height))
		var tread := row % 2 == 0
		_add_panel("DoorTread%d" % (row / 2) if tread else "DoorRiser%d" % (row / 2),
				texture, material, pixels, points, Vector3.UP if tread else Vector3.BACK)

	var left_pixels := PackedVector2Array([STAIR_ROWS[0][0], STAIR_ROWS[1][0], STAIR_ROWS[2][0],
			STAIR_ROWS[3][0], STAIR_ROWS[4][0], STAIR_ROWS[5][0], STAIR_ROWS[6][0],
			Vector2(286,383), Vector2(274,372), Vector2(273,353)])
	var left_points := PackedVector3Array()
	for i in range(left_pixels.size()):
		left_points.append(_lift_to_height(left_pixels[i], STAIR_HEIGHTS[i] if i < 7 else 0.002))
	_add_panel("DoorStepEnd", texture, material, left_pixels, left_points, Vector3.LEFT)


func _lift_to_height(pixel: Vector2, height: float) -> Vector3:
	var from_atlas := _painted_point(pixel)
	return Vector3(from_atlas.x, height, from_atlas.z + (height - from_atlas.y) / REFERENCE_PITCH)


func _wall_material_for_roof(texture: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = MATERIAL
	material.render_priority = 2
	material.set_shader_parameter("surface_kind", 8)
	material.set_shader_parameter("albedo_texture", texture)
	return material


func set_cutaway(value: float) -> void:
	if cutaway_take == value:
		return
	cutaway_take = value
	for layer in layers:
		_set_piece_alpha(object_fade.coverage, layer.node)


func _wall(texture: Texture2D, material: ShaderMaterial, label: String, pixels: PackedVector2Array,
		west: bool, inset: float = 0.0) -> void:
	var points := PackedVector3Array()
	for point in pixels:
		points.append(_lift(point, _wall_z(point.x, west) + inset))
	_add_panel(label, texture, material, pixels, points, Vector3.BACK)


func _wall_z(x: float, west: bool) -> float:
	return lerpf(WEST_WALL_Z, FRONT_CORNER_Z, x / CORNER_X) if west else (
			lerpf(FRONT_CORNER_Z, EAST_WALL_Z, (x - CORNER_X) / (439.0 - CORNER_X)))


func _lift(pixel: Vector2, depth: float) -> Vector3:
	var plane_point := _painted_point(pixel)
	return Vector3(plane_point.x, plane_point.y + (depth - plane_point.z) * REFERENCE_PITCH, depth)


func _painted_point(pixel: Vector2) -> Vector3:
	return _card.transform * (Vector3(pixel.x - SOURCE_SIZE.x * 0.5, SOURCE_SIZE.y - pixel.y, 0.0) * _card.pixel_size)


func _plane_depth(p: Vector2, a: Vector2, b: Vector2, c: Vector2, depths: Vector3) -> float:
	var determinant := (b - a).cross(c - a)
	var wb := (p - a).cross(c - a) / determinant
	var wc := (b - a).cross(p - a) / determinant
	return depths.x + (depths.y - depths.x) * wb + (depths.z - depths.x) * wc


func _add_panel(label: String, texture: Texture2D, material: ShaderMaterial, pixels: PackedVector2Array,
		points: PackedVector3Array, outward: Vector3) -> void:
	var topology := Geometry2D.triangulate_polygon(pixels)
	if topology.is_empty():
		return
	var normal := (points[topology[1]] - points[topology[0]]).cross(points[topology[2]] - points[topology[0]]).normalized()
	if normal.dot(outward) < 0:
		normal = -normal
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var texture_size := Vector2(texture.get_size())
	var triangles: Array[PackedVector3Array] = []
	var mapped: Array[PackedVector2Array] = []
	for i in range(0, topology.size(), 3):
		var a := topology[i]
		var b := topology[i + 1]
		var c := topology[i + 2]
		var tri := PackedVector3Array()
		var uv_tri := PackedVector2Array()
		for index in ([a,b,c] if (points[c] - points[a]).cross(points[b] - points[a]).dot(normal) >= 0.0 else [a,c,b]):
			var uv := pixels[index] / texture_size
			var point := points[index]
			builder.set_uv(uv)
			builder.set_normal(normal)
			builder.add_vertex(point)
			tri.append(point)
			uv_tri.append(uv)
		triangles.append(tri)
		mapped.append(uv_tri)
	var piece := MeshInstance3D.new()
	piece.name = label
	piece.mesh = builder.commit()
	piece.material_override = material
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	if not _source_pixels.has(texture):
		var rgba := texture.get_image()
		if rgba.is_compressed():
			rgba.decompress()
		_source_pixels[texture] = rgba
	layers.append({"node": piece, "triangles": triangles, "uv": mapped, "image": _source_pixels[texture], "normal": normal})
	object_fade.register_piece(piece, _set_piece_alpha.bind(piece))


func _set_piece_alpha(coverage: float, piece: MeshInstance3D) -> void:
	piece.visible = cutaway_take < 1.0
	piece.set_instance_shader_parameter("card_opacity", coverage * (1.0 - cutaway_take))

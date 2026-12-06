extends "res://scripts/village_v2_faceted_landmark.gd"
## A rigid carved trough. Only the original stone/water atlas supplies the ink.
## These are authored planes, not a silhouette relief: the rim stays straight,
## and the water is a level surface recessed inside four real interior walls.

const ATLAS := preload("res://art/village_v2/block1_sw/prop_stone_trough.png")
const TROUGH_MATERIAL := preload("res://shaders/village_stone_trough.gdshader")

@export var rim_height_fraction := 0.195
@export var water_height_fraction := 0.153

var facets: Dictionary = {}
var _stone_builder := SurfaceTool.new()
var _liquid_builder := SurfaceTool.new()
var _shadow_builder := SurfaceTool.new()


func build_trough(length: float) -> void:
	for builder: SurfaceTool in [_stone_builder, _liquid_builder, _shadow_builder]:
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_width := length * 0.50
	var half_depth := length * 0.16
	var inset_width := length * 0.43
	var inset_depth := length * 0.102
	var rim := length * rim_height_fraction
	var water := length * water_height_fraction
	var outer := _ring(half_width, half_depth, rim)
	var feet := _ring(half_width, half_depth, 0.0)
	var inner := _ring(inset_width, inset_depth, rim)
	var water_edge := _ring(inset_width, inset_depth, water)
	var wall_ink := [
		Rect2(8, 54, 96, 20), Rect2(85, 56, 19, 18),
		Rect2(7, 57, 96, 17), Rect2(9, 57, 18, 17),
	]
	var rim_ink := [
		PackedVector2Array([Vector2(7, 54), Vector2(105, 54), Vector2(97, 50), Vector2(14, 50)]),
		PackedVector2Array([Vector2(104, 53), Vector2(99, 30), Vector2(94, 36), Vector2(97, 49)]),
		PackedVector2Array([Vector2(98, 30), Vector2(12, 30), Vector2(18, 35), Vector2(92, 35)]),
		PackedVector2Array([Vector2(12, 30), Vector2(7, 53), Vector2(14, 49), Vector2(18, 36)]),
	]
	var normals := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT]
	for side in 4:
		var next := (side + 1) % 4
		var normal: Vector3 = normals[side]
		_rect_face("StoneWall%d" % side, [outer[side], outer[next], feet[next], feet[side]],
				normal, wall_ink[side], true)
		_face("StoneRim%d" % side, [outer[side], outer[next], inner[next], inner[side]],
				Vector3.UP, rim_ink[side], true)
		_rect_face("BasinLining%d" % side, [inner[side], inner[next], water_edge[next], water_edge[side]],
				-normal, Rect2(18, 32, 20, 4), false)
	_face("WaterSurface", [water_edge[0], water_edge[1], water_edge[2], water_edge[3]],
			Vector3.UP, [Vector2(17, 49), Vector2(95, 49), Vector2(92, 39), Vector2(19, 39)], false, true)

	# The fountain is attached to the rear coping rather than floating above
	# the water picture. Its carved outlet and jet use separate atlas regions.
	var pedestal_front := -half_depth + length * 0.056
	_box("FountainPier", Vector3(-0.087 * length, rim, -half_depth),
			Vector3(0.087 * length, length * 0.389, pedestal_front),
			Rect2(48, 15, 16, 19), Rect2(46, 16, 4, 19), Rect2(49, 12, 14, 2))
	_box("FountainCap", Vector3(-0.102 * length, length * 0.375, -half_depth - length * 0.008),
			Vector3(0.102 * length, length * 0.456, pedestal_front + length * 0.009),
			Rect2(47, 6, 18, 7), Rect2(46, 6, 3, 7), Rect2(47, 5, 18, 5))
	var jet_top := length * 0.323
	var x := length * 0.015
	_face("FallingWater", [
		Vector3(-x, jet_top, pedestal_front + length * 0.001),
		Vector3(x, jet_top, pedestal_front + length * 0.001),
		Vector3(x, water, -inset_depth + length * 0.042),
		Vector3(-x, water, -inset_depth + length * 0.042),
	], Vector3.BACK, [Vector2(54.3, 24), Vector2(56.6, 24), Vector2(56.6, 41), Vector2(54.3, 41)], false, true)
	_finish_batches()


func _ring(x: float, z: float, y: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(-x, y, z), Vector3(x, y, z),
			Vector3(x, y, -z), Vector3(-x, y, -z)])


func _box(label: String, a: Vector3, b: Vector3, front: Rect2, side: Rect2, top: Rect2) -> void:
	var t := PackedVector3Array([Vector3(a.x, b.y, b.z), b,
			Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z)])
	var foot := PackedVector3Array([Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z),
			Vector3(b.x, a.y, a.z), a])
	var normals := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT]
	for j in 4:
		var n := (j + 1) % 4
		_rect_face(label + "Wall%d" % j, [t[j], t[n], foot[n], foot[j]], normals[j],
				front if j == 0 else side, true)
	_rect_face(label + "Top", t, Vector3.UP, top, true)


func _rect_face(label: String, xyz: PackedVector3Array, normal: Vector3, region: Rect2, casts: bool) -> void:
	var a := region.position
	var b := region.end
	_face(label, xyz, normal, [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)], casts)


func _face(label: String, xyz: PackedVector3Array, normal: Vector3, pixels: PackedVector2Array,
		casts: bool, liquid := false) -> void:
	var xyz_triangles: Array[PackedVector3Array] = []
	var uv_triangles: Array[PackedVector2Array] = []
	var dimensions := Vector2(ATLAS.get_size())
	var builder := _liquid_builder if liquid else _stone_builder
	for i in [1, 2]:
		var winding := [0, i, i + 1]
		if (xyz[i + 1] - xyz[0]).cross(xyz[i] - xyz[0]).dot(normal) < 0.0:
			winding.reverse()
		var points := PackedVector3Array()
		var uv := PackedVector2Array()
		for corner: int in winding:
			var texel := pixels[corner] / dimensions
			builder.set_normal(normal)
			builder.set_uv(texel)
			builder.add_vertex(xyz[corner])
			if casts:
				_shadow_builder.set_normal(normal)
				_shadow_builder.set_uv(texel)
				_shadow_builder.add_vertex(xyz[corner])
			points.append(xyz[corner])
			uv.append(texel)
		xyz_triangles.append(points)
		uv_triangles.append(uv)
	facets[label] = {"triangles": xyz_triangles, "uv": uv_triangles, "normal": normal, "liquid": liquid}


func _finish_batches() -> void:
	# Using one display per material preserves real terrain shadows while
	# avoiding a new display and shader instance buffer slot for every plane.
	var stone := _display_batch("StoneBasin", _stone_builder.commit(), false)
	var liquid := _display_batch("Liquid", _liquid_builder.commit(), true)
	var image := ATLAS.get_image()
	if image.is_compressed():
		image.decompress()
	for facet: Dictionary in facets.values():
		facet.node = liquid if facet.liquid else stone
		facet.image = image
		layers.append(facet)

	var proxy := MeshInstance3D.new()
	proxy.name = "StableShadow"
	proxy.mesh = _shadow_builder.commit()
	proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	var shadow := StandardMaterial3D.new()
	shadow.cull_mode = BaseMaterial3D.CULL_DISABLED
	shadow.albedo_texture = ATLAS
	shadow.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	shadow.alpha_scissor_threshold = 0.46
	proxy.material_override = shadow
	add_child(proxy)
	_stone_builder = null
	_liquid_builder = null
	_shadow_builder = null


func _display_batch(label: String, mesh: ArrayMesh, liquid: bool) -> MeshInstance3D:
	var display := MeshInstance3D.new()
	display.name = label
	display.mesh = mesh
	display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var surface := ShaderMaterial.new()
	surface.shader = TROUGH_MATERIAL
	surface.set_shader_parameter("albedo_texture", ATLAS)
	if liquid:
		surface.set_shader_parameter("snow_slope_threshold", 1.0)
	display.material_override = surface
	# Same reflection enrollment as the old short card, including the shallow water.
	display.set_meta("projected_world_card", true)
	add_child(display)
	object_fade.register_piece(display, _set_coverage.bind(surface))
	return display


func _set_coverage(coverage: float, surface: ShaderMaterial) -> void:
	surface.set_shader_parameter("card_opacity", coverage)

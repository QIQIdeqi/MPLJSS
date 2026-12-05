extends Node3D

const TERRAIN := preload("res://scripts/hd_village_terrain.gd")
const HOUSE_3D := preload("res://scripts/hd_village_house3d.gd")
const SNOW_SHADER := preload("res://scripts/hd_village_prop_snow.gdshader")
const ATLAS := preload("res://art/village_hd/well_3d_atlas.png")
const SNOW_MASK := preload("res://art/village_hd/well_3d_snow_mask.png")
const DIAMETER := 0.58
const STONE_DEPTH := 0.44
const RIM_HEIGHT := 0.32
const SIDES := 12
const FADED_OPACITY := 0.25

enum Tile { SHINGLES, WOOD, STONE, COPING, INNER, WATER, HOOPS }

var snow_material: ShaderMaterial
var occluders: Array[MeshInstance3D] = []

func setup(anchor: Vector2, height: float, on_flat_site: bool = false) -> ShaderMaterial:
	if not on_flat_site:
		position = TERRAIN.world_at(anchor)
		position.y = TERRAIN.rendered_ground_y(position)
	snow_material = ShaderMaterial.new()
	snow_material.shader = SNOW_SHADER
	snow_material.set_shader_parameter("surface_kind", 7)
	snow_material.set_shader_parameter("albedo_texture", ATLAS)
	snow_material.set_shader_parameter("snow_mask_texture", SNOW_MASK)
	snow_material.set_shader_parameter("snow_slope_threshold", 0.45)
	snow_material.set_shader_parameter("shadow_floor", 0.55)

	var outer := Vector2(DIAMETER, STONE_DEPTH) * 0.5
	var inner := outer - Vector2(0.062, 0.056)
	var stone := _begin_mesh()
	for i in SIDES:
		var a := Vector2.from_angle(TAU * i / SIDES)
		var b := Vector2.from_angle(TAU * (i + 1) / SIDES)
		var low_a := _point(a * outer, 0)
		var low_b := _point(b * outer, 0)
		low_a.y = -0.035 if on_flat_site else TERRAIN.rendered_ground_y(position + low_a) - position.y - 0.035
		low_b.y = -0.035 if on_flat_site else TERRAIN.rendered_ground_y(position + low_b) - position.y - 0.035
		var outer_a := _point(a * outer, RIM_HEIGHT)
		var outer_b := _point(b * outer, RIM_HEIGHT)
		var inner_a := _point(a * inner, RIM_HEIGHT)
		var inner_b := _point(b * inner, RIM_HEIGHT)
		var outward := _point((a + b).normalized(), 0)
		_quad(stone, [outer_a, outer_b, low_b, low_a], outward, Tile.STONE)
		_quad(stone, [outer_a, outer_b, inner_b, inner_a], Vector3.UP, Tile.COPING)
		_quad(stone, [inner_a, inner_b, _point(b * inner, 0.075), _point(a * inner, 0.075)], -outward, Tile.INNER)
	_add_mesh(self, &"StoneRim", stone)

	var water := _begin_mesh()
	for i in SIDES:
		var a := Vector2.from_angle(TAU * i / SIDES)
		var b := Vector2.from_angle(TAU * (i + 1) / SIDES)
		_triangle(water, [Vector3.ZERO, _point(a * inner, 0), _point(b * inner, 0)],
			[Vector2(0.5, 0.5), (a + Vector2.ONE) * 0.5, (b + Vector2.ONE) * 0.5],
			Vector3.UP, Tile.WATER)
	var water_plane := _add_mesh(self, &"WaterPlane", water)
	water_plane.position.y = 0.13
	var water_material := StandardMaterial3D.new()
	water_material.albedo_texture = ATLAS
	water_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	water_material.roughness = 0.42
	water_plane.material_override = water_material
	water_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var frame := Node3D.new()
	frame.name = "TimberFrame"
	frame.rotation_degrees.y = -32.0
	add_child(frame)
	var roof := Node3D.new()
	roof.name = "Canopy"
	frame.add_child(roof)
	var eave := height - 0.17
	var post_top := height - 0.044
	var pitch := atan2(0.145, 0.23)
	var roof_size := Vector3(0.61, 0.04, Vector2(0.145, 0.23).length())
	for side: int in [-1, 1]:
		var slope := _add_box(roof, &"NorthSlope" if side < 0 else &"SouthSlope",
			Vector3(0, eave + 0.0725, side * 0.115), roof_size, Tile.WOOD, Tile.SHINGLES)
		slope.rotation.x = pitch * side
		slope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		occluders.append(slope)
		var post := _add_box(frame, &"LeftPost" if side < 0 else &"RightPost",
			Vector3(side * 0.218, (post_top + RIM_HEIGHT) * 0.5, 0),
			Vector3(0.066, post_top - RIM_HEIGHT + 0.014, 0.062), Tile.WOOD, Tile.WOOD)
		occluders.append(post)
	var ridge := _add_box(roof, &"RidgeCap", Vector3(0, height - 0.019, 0),
		Vector3(0.62, 0.038, 0.05), Tile.WOOD, Tile.SHINGLES)
	ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	occluders.append(ridge)

	_add_box(frame, &"Windlass", Vector3(0, 0.57, 0), Vector3(0.53, 0.036, 0.036), Tile.WOOD, Tile.WOOD)
	_add_box(frame, &"Crank", Vector3(0.26, 0.54, 0), Vector3(0.024, 0.073, 0.023), Tile.WOOD, Tile.WOOD)
	_add_box(frame, &"Rope", Vector3(0, 0.48, 0), Vector3(0.014, 0.17, 0.014), Tile.WOOD, Tile.WOOD)
	_add_bucket(frame)
	return snow_material

func update_occlusion(eye: Vector3, feet: Vector3, body_height: float, delta: float) -> void:
	var head := feet + Vector3.UP * body_height * 0.84
	var torso := feet + Vector3.UP * body_height * 0.54
	for mesh in occluders:
		var box := mesh.get_aabb()
		var local_eye := mesh.to_local(eye)
		var hit := HOUSE_3D.segment_hits_aabb(local_eye, mesh.to_local(head), box) \
			or HOUSE_3D.segment_hits_aabb(local_eye, mesh.to_local(torso), box)
		var target := FADED_OPACITY if hit else 1.0
		var opacity := float(mesh.get_instance_shader_parameter("card_opacity"))
		var next := target if delta <= 0.0 else move_toward(opacity, target, delta * (8.0 if hit else 4.5))
		if not is_equal_approx(opacity, next):
			mesh.set_instance_shader_parameter("card_opacity", next)

func _add_bucket(parent: Node3D) -> void:
	var surface := _begin_mesh()
	for i in 8:
		var a := Vector2.from_angle(TAU * i / 8)
		var b := Vector2.from_angle(TAU * (i + 1) / 8)
		var normal := _point((a + b).normalized(), 0)
		var outer_a := _point(a * 0.047, 0.40)
		var outer_b := _point(b * 0.047, 0.40)
		var inner_a := _point(a * 0.037, 0.40)
		var inner_b := _point(b * 0.037, 0.40)
		_quad(surface, [outer_a, outer_b, _point(b * 0.035, 0.31), _point(a * 0.035, 0.31)], normal, Tile.HOOPS)
		_quad(surface, [outer_a, outer_b, inner_b, inner_a], Vector3.UP, Tile.WOOD)
		_quad(surface, [inner_a, inner_b, _point(b * 0.031, 0.32), _point(a * 0.031, 0.32)], -normal, Tile.WOOD)
		_triangle(surface, [Vector3(0, 0.32, 0), _point(a * 0.031, 0.32), _point(b * 0.031, 0.32)],
			[Vector2(0.5, 0.5), (a + Vector2.ONE) * 0.5, (b + Vector2.ONE) * 0.5], Vector3.UP, Tile.WOOD)
	_add_mesh(parent, &"Bucket", surface)

func _point(planar: Vector2, y: float) -> Vector3:
	return Vector3(planar.x, y, planar.y)

func _begin_mesh() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface

func _add_mesh(parent: Node3D, node_name: StringName, surface: SurfaceTool) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	mesh.mesh = surface.commit()
	mesh.material_override = snow_material
	mesh.set_instance_shader_parameter("card_opacity", 1.0)
	parent.add_child(mesh)
	return mesh

func _add_box(parent: Node3D, node_name: StringName, center: Vector3, box_size: Vector3, side: Tile, top: Tile) -> MeshInstance3D:
	var surface := _begin_mesh()
	var half := box_size * 0.5
	var a := Vector3(-half.x, half.y, -half.z)
	var b := Vector3(half.x, half.y, -half.z)
	var c := Vector3(half.x, half.y, half.z)
	var d := Vector3(-half.x, half.y, half.z)
	var drop := Vector3.DOWN * box_size.y
	_quad(surface, [a, b, c, d], Vector3.UP, top)
	_quad(surface, [a + drop, b + drop, c + drop, d + drop], Vector3.DOWN, side)
	_quad(surface, [a, b, b + drop, a + drop], Vector3.FORWARD, side)
	_quad(surface, [b, c, c + drop, b + drop], Vector3.RIGHT, side)
	_quad(surface, [c, d, d + drop, c + drop], Vector3.BACK, side)
	_quad(surface, [d, a, a + drop, d + drop], Vector3.LEFT, side)
	var mesh := _add_mesh(parent, node_name, surface)
	mesh.position = center
	return mesh

func _quad(surface: SurfaceTool, vertices: Array[Vector3], normal: Vector3, tile: Tile) -> void:
	_triangle(surface, [vertices[0], vertices[1], vertices[2]],
		[Vector2.ZERO, Vector2.RIGHT, Vector2.ONE], normal, tile)
	_triangle(surface, [vertices[0], vertices[2], vertices[3]],
		[Vector2.ZERO, Vector2.ONE, Vector2.DOWN], normal, tile)

func _triangle(surface: SurfaceTool, vertices: Array[Vector3], uv: Array[Vector2], normal: Vector3, tile: Tile) -> void:
	# Godot front faces wind clockwise. Keep the UVs attached when reversing a face.
	var clockwise := (vertices[2] - vertices[0]).cross(vertices[1] - vertices[0]).dot(normal) > 0.0
	var tile_start := Vector2(tile % 3, floori(float(tile) / 3.0)) * 72.0 + Vector2(4.5, 4.5)
	for i: int in ([0, 1, 2] if clockwise else [0, 2, 1]):
		surface.set_uv((tile_start + uv[i] * 63.0) / 256.0)
		surface.set_normal(normal)
		surface.add_vertex(vertices[i])

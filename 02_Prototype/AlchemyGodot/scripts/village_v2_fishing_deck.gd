extends RefCounted

const GRAIN := preload("res://art/village_hd/WoodGrain.png")
const TIMBER_SHADER := preload("res://shaders/village_fishing_timber.gdshader")

# One walkable slab under the joined boards keeps a continuous footing from
# the shed to the water's edge. The material grain follows each piece of timber.
static func build(host: Node3D, hut: Node3D, center: Vector3, size: Vector3, yaw: float) -> void:
	var oak := ShaderMaterial.new()
	oak.shader = TIMBER_SHADER
	oak.set_shader_parameter("wood_grain", GRAIN)

	var deck: StaticBody3D = host._solid(hut, "Landing", center, size)
	deck.rotation_degrees.y = yaw
	var unit := BoxMesh.new().surface_get_arrays(0)
	var planks := SurfaceTool.new()
	planks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := roundi(size.x / 0.14)
	var width := size.x / count
	for i in count:
		var x := (i + 0.5) * width - size.x * 0.5
		var value := 0.84 + 0.14 * absf(sin(i * 3.72))
		timber_box(planks, unit, Vector3(x, 0, 0), Vector3(width - 0.007, size.y, size.z),
			Color(value, value * 0.97, value * 0.92), Vector3.AXIS_Z, i * 0.17)
	# Fascia beams meet the front row of piles immediately under the plank ends.
	var front := size.z * 0.5
	timber_box(planks, unit, Vector3(0, -size.y * 0.5 - 0.035, front - 0.075),
		Vector3(size.x, 0.07, 0.095), Color("#958773"), Vector3.AXIS_X, 0.31)
	for sign_x in [-1.0, 1.0]:
		timber_box(planks, unit, Vector3(sign_x * (size.x * 0.5 - 0.055), -size.y * 0.5 - 0.03, -0.012),
			Vector3(0.075, 0.065, size.z - 0.14), Color("#a09483"), Vector3.AXIS_Z, 0.51)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.name = "PlankFloor"
	floor_mesh.mesh = planks.commit()
	floor_mesh.material_override = oak
	floor_mesh.set_meta("village_fishing_deck_top", true)
	deck.add_child(floor_mesh)

	# A single tread in the open west aisle meets dry ground at the north edge.
	var tread_size := Vector3(0.62, 0.08, 0.24)
	var tread_pos: Vector3 = host.chain_xform(deck) * Vector3(-size.x * 0.5 + 0.33, 0.04 - center.y, -front - 0.095)
	var step: StaticBody3D = host._solid(hut, "ShoreStep", host.chain_xform(hut).affine_inverse() * tread_pos, tread_size)
	step.rotation_degrees.y = yaw
	var tread := SurfaceTool.new()
	tread.begin(Mesh.PRIMITIVE_TRIANGLES)
	timber_box(tread, unit, Vector3.ZERO, tread_size, Color("#cbbba3"), Vector3.AXIS_X, 0.23)
	var tread_mesh := MeshInstance3D.new()
	tread_mesh.name = "Tread"
	tread_mesh.mesh = tread.commit()
	tread_mesh.material_override = oak
	tread_mesh.set_meta("village_fishing_deck_top", true)
	step.add_child(tread_mesh)

	var posts := SurfaceTool.new()
	posts.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pile_shape := CylinderMesh.new()
	pile_shape.radial_segments = 9
	pile_shape.rings = 0
	pile_shape.top_radius = 0.5
	pile_shape.bottom_radius = 0.5
	pile_shape.height = 1.0
	var cylinder := pile_shape.surface_get_arrays(0)
	var outer := size.x * 0.5 - 0.12
	# The outer pair are mooring posts that rise above the boards. Intermediate
	# piles sit closer to the fascia, exposing their shafts down into the river.
	for x: float in [-outer, -outer / 3.0, outer / 3.0, outer]:
		var mooring := absf(x) > outer * 0.9
		var z := front - (0.12 if mooring else 0.012)
		var top := size.y * 0.5 + 0.18 if mooring else -size.y * 0.5
		var radius := 0.078 if mooring else 0.069
		piling(posts, cylinder, Vector2(x, z), -0.55 - center.y, top, radius)
		if mooring:
			var bottom := -0.55 - center.y
			var midpoint := Vector3(x, (top + bottom) * 0.5, z)
			var body: StaticBody3D = host._solid(hut, "Pier", host.chain_xform(hut).affine_inverse() * (host.chain_xform(deck) * midpoint),
				Vector3(0.14, top - bottom, 0.14))
			body.rotation_degrees.y = yaw
	for side in [-1.0, 1.0]:
		piling(posts, cylinder, Vector2(side * outer, -0.04), -0.55 - center.y, -size.y * 0.5, 0.075)
	var pile_mesh := MeshInstance3D.new()
	pile_mesh.name = "TimberPiles"
	pile_mesh.mesh = posts.commit()
	pile_mesh.material_override = oak
	deck.add_child(pile_mesh)

static func timber_box(surface: SurfaceTool, unit: Array, at: Vector3, size: Vector3, tint: Color, grain_axis: int, offset: float) -> void:
	for index in unit[Mesh.ARRAY_INDEX]:
		var p: Vector3 = unit[Mesh.ARRAY_VERTEX][index] * size + at
		var n: Vector3 = unit[Mesh.ARRAY_NORMAL][index]
		var cross_axis := Vector3.AXIS_X if grain_axis == Vector3.AXIS_Z else Vector3.AXIS_Z
		var along := p[grain_axis] if absf(n[grain_axis]) < 0.5 else p[cross_axis]
		var across := p[cross_axis] if absf(n.y) > 0.5 else p.y
		surface.set_normal(n)
		surface.set_color(tint)
		surface.set_uv(Vector2(along * 0.43 + offset, across * 0.65 + offset))
		surface.add_vertex(p)

static func piling(surface: SurfaceTool, cylinder: Array, at: Vector2, bottom: float, top: float, radius: float) -> void:
	for index in cylinder[Mesh.ARRAY_INDEX]:
		var v: Vector3 = cylinder[Mesh.ARRAY_VERTEX][index]
		var normal: Vector3 = cylinder[Mesh.ARRAY_NORMAL][index]
		var p := Vector3(at.x + v.x * radius * 2.0, lerpf(bottom, top, v.y + 0.5), at.y + v.z * radius * 2.0)
		var uv: Vector2 = cylinder[Mesh.ARRAY_TEX_UV][index]
		var tint := Color("#c7a17c") if normal.y > 0.5 else Color("#9c8c7c")
		surface.set_normal(normal)
		surface.set_color(tint)
		surface.set_uv(Vector2(p.y * 0.92 + at.x, uv.x * 0.42) if absf(normal.y) < 0.5 else Vector2(v.x, v.z) * 0.24)
		surface.add_vertex(p)

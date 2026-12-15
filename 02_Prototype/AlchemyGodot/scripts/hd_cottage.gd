extends Node3D

const STATE := preload("res://scripts/cottage_interior.gd")
const BUILDING := preload("res://scripts/hd_village_building.gd")
const TERRAIN := preload("res://scripts/hd_village_terrain.gd")
const APOTHECARY := preload("res://scripts/village_v2_apothecary.gd")
const ART_DIRECTION := preload("res://scripts/hd2d/art_direction.gd")
const VOXEL_EXTERIOR := preload("res://scripts/hd2d/village/apothecary.gd")
const VOX := preload("res://scripts/hd2d/voxel.gd")
const BASE := preload("res://art/village_hd/cottage/Cottage_InteriorBase.png")
const FOUNDATION := preload("res://art/village_hd/cottage/Cottage_InteriorFoundation.svg")
const BENCH := preload("res://art/village_hd/cottage/Cottage_Workbench.png")
const INTERIOR_FRONT := preload("res://art/village_hd/cottage/Cottage_InteriorFrontWall.png")
const SILHOUETTE := [
	Vector2(52, 362), Vector2(297, 285), Vector2(548, 353),
	Vector2(546, 489), Vector2(303, 565), Vector2(55, 498),
]

# Lower edge of the two painted stone faces in Cottage_InteriorFoundation.svg.
const STONE_EDGE := [Vector2(51, 493), Vector2(302, 562), Vector2(549, 486)]
const GROUND_OVERLAP := 0.014

const VILLAGE_LAYOUT := preload("res://scripts/village_v2_gameplay_runtime.gd")
var mapping: VILLAGE_LAYOUT
var stone_support: MeshInstance3D
var door_step: MeshInstance3D
var contact_materials: Array[StandardMaterial3D] = []
var roof_snow: ShaderMaterial
var exterior: APOTHECARY
var base: Sprite3D
var foundation: Sprite3D
var bench: Sprite3D
var interior_front: Sprite3D
var lamp: OmniLight3D
var exit_beacon: MeshInstance3D
var beacon_material: StandardMaterial3D
var voxel_room: MeshInstance3D
var room_surface: ShaderMaterial
var room_transition: ShaderMaterial

func setup(world: Node3D, height: float, coordinates: VILLAGE_LAYOUT) -> void:
	mapping = coordinates
	if ART_DIRECTION.enabled():
		voxel_room = VOX.create("village/interior")
		voxel_room.name = "OpenApothecary"
		voxel_room.position.y = -0.020
		room_surface = VOX.material().duplicate()
		room_surface.set_shader_parameter("exposure_to_weather", 0.0)
		room_transition = ShaderMaterial.new()
		room_transition.shader = VOX.FADE
		room_transition.set_shader_parameter("exposure_to_weather", 0.0)
		add_child(voxel_room)
		exterior = VOXEL_EXTERIOR.new()
	else:
		var interior_height := height * (592.0 / 395.0)
		foundation = add_slice(world, FOUNDATION, "InteriorFoundation", interior_height, -4)
		build_ground_contact()
		base = add_slice(world, BASE, "InteriorBase", interior_height, -3)
		bench = add_slice(world, BENCH, "Workbench", interior_height, -2)
		interior_front = add_slice(world, INTERIOR_FRONT, "InteriorFrontWall", interior_height, 3)
		exterior = APOTHECARY.new()
	exterior.name = "ReferenceExterior"
	add_child(exterior)
	exterior.build(height, to_local(mapping.world_at(STATE.DOOR)), mapping)
	roof_snow = exterior.roof_snow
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
	exit_beacon.global_position = mapping.world_at(STATE.EXIT_BEACON) + Vector3.UP * (0.017 if voxel_room else 0.22)
	apply(0.0)

func add_slice(world: Node3D, texture: Texture2D, part: String, height: float, priority: int) -> Sprite3D:
	var card: Sprite3D = world.make_card(texture, height)
	card.name = part
	# Register the painted doorway and landing with the playable entrance.
	card.position = Vector3(-0.32, 0.0, 0.46)
	card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	card.render_priority = priority
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(card)
	return card

func stone_anchor(pixel: Vector2) -> Vector3:
	var local := Vector3(pixel.x - FOUNDATION.get_width() * 0.5, FOUNDATION.get_height() - pixel.y, 0)
	return foundation.to_global(local * foundation.pixel_size)


func ground_height(point: Vector3) -> float:
	return mapping.sample_rendered_floor(point)

func ground_contact(point: Vector3) -> Vector3:
	point.y = ground_height(point) - GROUND_OVERLAP
	return point


func build_ground_contact() -> void:
	var stones := SurfaceTool.new()
	stones.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in STONE_EDGE.size() - 1:
		var a := stone_anchor(STONE_EDGE[side])
		var b := stone_anchor(STONE_EDGE[side + 1])
		var cuts := mapping.floor_edge_cuts(a, b)
		for i in range(cuts.size() - 1):
			if cuts[i + 1] - cuts[i] < 0.000001:
				continue
			var left := a.lerp(b, cuts[i])
			var right := a.lerp(b, cuts[i + 1])
			# A raised terrace can end halfway along a wall. The two pieces
			# on either side must meet the upper and lower floor separately.
			var plane := mapping.floor_plane_at(left.lerp(right, 0.5))
			var ground_left := left
			var ground_right := right
			ground_left.y = VILLAGE_LAYOUT.height_on_plane(plane, left) - GROUND_OVERLAP
			ground_right.y = VILLAGE_LAYOUT.height_on_plane(plane, right) - GROUND_OVERLAP
			left.y += 0.025
			right.y += 0.025
			for point in [left, right, ground_left, right, ground_right, ground_left]:
				stones.set_uv(Vector2(point.x, -point.y) * 2.0)
				stones.add_vertex(to_local(point))
	stone_support = finish_contact_mesh(stones, "GroundedStoneBase", Color("#c6b29d"))

	var step := SurfaceTool.new()
	step.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Start beneath the painted front edge and build outward along the landing.
	var inner := stone_anchor(STONE_EDGE[1])
	var outer := stone_anchor(STONE_EDGE[2])
	var center := mapping.world_at(STATE.DOOR)
	var edge := inner.lerp(outer, inverse_lerp(inner.x, outer.x, center.x))
	var entry_lift := edge.y + 0.025 - ground_height(edge)
	for i in 2:
		var depth := -0.025 + i * 0.13
		var lift := entry_lift * (1.0 - i * 0.55)
		for j in 8:
			var x := center.x - 0.24 + j * 0.06
			var a := inner.lerp(outer, inverse_lerp(inner.x, outer.x, x)) + Vector3.BACK * depth
			var b := inner.lerp(outer, inverse_lerp(inner.x, outer.x, x + 0.06)) + Vector3.BACK * depth
			var c := a + Vector3.BACK * 0.13
			var d := b + Vector3.BACK * 0.13
			var floor_c := ground_contact(c)
			var floor_d := ground_contact(d)
			a.y = ground_height(a) + lift
			b.y = ground_height(b) + lift
			c.y = floor_c.y + GROUND_OVERLAP + lift
			d.y = floor_d.y + GROUND_OVERLAP + lift
			for point in [a, b, c, b, d, c]:
				step.set_uv(Vector2(point.x, point.z) * 2.0)
				step.add_vertex(to_local(point))
			for point in [c, d, floor_c, d, floor_d, floor_c]:
				step.set_uv(Vector2(point.x, -point.y) * 2.0)
				step.add_vertex(to_local(point))
	door_step = finish_contact_mesh(step, "GroundedDoorStep", Color("#e0c6a8"))


func finish_contact_mesh(surface: SurfaceTool, node_name: String, color: Color) -> MeshInstance3D:
	surface.generate_normals()
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = surface.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := BUILDING.material(color, TERRAIN.COBBLE)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.render_priority = -5
	node.material_override = material
	contact_materials.append(material)
	add_child(node)
	return node


func apply(t: float) -> void:
	exterior.set_opacity(1.0 - t)
	lamp.light_energy = (0.84 if voxel_room else 1.15) * t
	lamp.visible = t > 0.0
	exit_beacon.visible = t > 0.0
	beacon_material.albedo_color = Color(1.0, 0.72, 0.4, 0.33 * t)
	if voxel_room:
		voxel_room.visible = t > 0.0
		if t > 0.0 and t < 1.0:
			room_transition.set_shader_parameter("card_opacity", t)
			voxel_room.material_override = room_transition
		elif voxel_room.material_override != room_surface:
			voxel_room.material_override = room_surface
		return
	interior_front.modulate.a = t * 0.28
	interior_front.visible = t > 0.0
	base.modulate.a = t
	base.visible = t > 0.0
	foundation.modulate.a = t
	foundation.visible = t > 0.0
	stone_support.visible = t > 0.0
	door_step.visible = t > 0.0
	for material in contact_materials:
		var color := material.albedo_color
		color.a = t
		material.albedo_color = color
	bench.modulate.a = t
	bench.visible = t > 0.0

func update_exterior_occlusion(eye: Vector3, feet: Vector3, body_height: float, delta: float) -> void:
	exterior.update_occlusion(eye, feet, body_height, delta)


func project_hull(camera: Camera3D) -> PackedVector2Array:
	var points := PackedVector2Array()
	if voxel_room:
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
	for pixel in SILHOUETTE:
		var local := Vector3(pixel.x - BASE.get_width() * 0.5, BASE.get_height() - pixel.y, 0)
		points.append(camera.unproject_position(base.to_global(local * base.pixel_size)))
	return points

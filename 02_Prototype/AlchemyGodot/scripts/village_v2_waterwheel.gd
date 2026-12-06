extends Node3D

const WOOD_SHADER := preload("res://scripts/hd_village_prop_snow.gdshader")
const SPEED := 26.0 # Degrees per second.
const RADIUS_PX := 56.0
const DRUM_DEPTH_PX := 37.0
const WALL_CLEARANCE := 0.085

var rotor := Node3D.new()
var axle := Node3D.new()
var rim_radius := 0.0
var inner_rim_z := 0.0
var outer_rim_z := 0.0
var support_z := 0.0

func build(layout: Node3D, pixel_world_size: float, inlet_depth: float, inlet_y: float) -> void:
	rim_radius = RADIUS_PX * pixel_world_size
	var wheel_depth := DRUM_DEPTH_PX * pixel_world_size
	outer_rim_z = maxf(inlet_depth + 0.035, WALL_CLEARANCE + wheel_depth)
	inner_rim_z = outer_rim_z - wheel_depth
	support_z = outer_rim_z + 0.064

	# The mill places this wheel in a wall-authored basis: +Z outward from the
	# stonework, +Y vertical. Only the drum rotates around the axle.
	axle.name = "AxlePlane"
	add_child(axle)
	axle.position.z = outer_rim_z
	axle.scale = Vector3.ONE * pixel_world_size
	rotor.name = "Rotor"
	axle.add_child(rotor)

	var rim_material := wood(layout.texture("full_restoration/mill_wheel_face.png"))
	var back_material := rim_material.duplicate() as ShaderMaterial
	back_material.set_shader_parameter("tint", Color(0.69, 0.65, 0.58))
	add_card(rotor, "BackRim", Vector2(114, 114), Vector3(0, 0, -DRUM_DEPTH_PX), back_material)

	var timber := wood(layout.texture("full_restoration/watermill_clean.png"))
	# A painted horizontal timber from the original facade.
	timber.set_shader_parameter("texture_offset", Vector2(38.5 / 222.0, 118.5 / 217.0))
	timber.set_shader_parameter("texture_scale", Vector2(30.0 / 222.0, 5.0 / 217.0))
	var paddles := MeshInstance3D.new()
	paddles.name = "Paddles"
	paddles.mesh = paddle_mesh()
	paddles.material_override = timber
	rotor.add_child(paddles)
	add_card(rotor, "FrontRim", Vector2(114, 114), Vector3.ZERO, rim_material)

	# A single solid shaft connects the bearing in the masonry to the outer
	# support. Its hub crosses both painted rim centres and never moves with
	# camera angle. The post feet land on the two sides of the inlet.
	add_timber_box("WallBearing", timber, Vector3(0, 0, 0.012), Vector3(0.14, 0.14, 0.066))
	var shaft := MeshInstance3D.new()
	shaft.name = "ThroughAxle"
	var cylinder := CylinderMesh.new()
	var shaft_begin := -0.018
	var shaft_end := support_z + 0.037
	cylinder.height = shaft_end - shaft_begin
	cylinder.top_radius = 0.028
	cylinder.bottom_radius = 0.028
	cylinder.radial_segments = 10
	cylinder.rings = 0
	shaft.mesh = cylinder
	shaft.material_override = timber
	shaft.position.z = (shaft_end + shaft_begin) * 0.5
	shaft.rotation.x = PI * 0.5
	add_child(shaft)

	var support_floor := inlet_y - 0.035
	var support_height := 0.065 - support_floor
	var support_width := support_height * (60.0 / 67.0)
	# The upper bearing pixel is directly on the axle line. Solid diagonal
	# braces behind the artwork keep the feet and bearings legible side-on.
	add_timber_box("OutboardBearing", timber, Vector3(-0.01, 0.012, support_z - 0.018),
			Vector3(0.13, 0.080, 0.09))
	for side in [-1.0, 1.0]:
		var foot := Vector3(-0.01 + side * support_width * 0.34, support_floor + 0.025, support_z - 0.032)
		var top := Vector3(-0.01 + side * 0.034, 0.02, support_z - 0.032)
		var beam := add_timber_box("LeftBrace" if side < 0.0 else "RightBrace", timber, (foot + top) * 0.5,
				Vector3(0.052, foot.distance_to(top), 0.048))
		beam.rotation.z = -atan2(top.x - foot.x, top.y - foot.y)
	add_card(self, "Trestle", Vector2(support_width, support_height),
		Vector3(-0.01, support_floor + support_height * 0.5, support_z + 0.028),
		wood(layout.texture("full_restoration/mill_wheel_trestle.png")))

func _process(delta: float) -> void:
	rotor.rotate_z(-deg_to_rad(SPEED) * delta)

func blocks(eye: Vector3, target: Vector3) -> bool:
	var start := to_local(eye)
	var end := to_local(target)
	for rim in [inner_rim_z, outer_rim_z]:
		var intersection: Variant = Plane(Vector3.BACK, rim).intersects_segment(start, end)
		if intersection != null:
			var p: Vector3 = intersection
			if Vector2(p.x, p.y).length_squared() <= rim_radius * rim_radius:
				return true
	return false

func wood(texture: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = WOOD_SHADER
	material.set_shader_parameter("albedo_texture", texture)
	material.set_shader_parameter("surface_kind", 7)
	material.set_shader_parameter("facet_screen_dither", true)
	return material

func add_timber_box(label: String, material: ShaderMaterial, center: Vector3, dimensions: Vector3) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = label
	var box := BoxMesh.new()
	box.size = dimensions
	piece.mesh = box
	piece.material_override = material
	piece.position = center
	add_child(piece)
	return piece

func add_card(parent: Node3D, label: String, size: Vector2, center: Vector3, material: ShaderMaterial) -> MeshInstance3D:
	var face := MeshInstance3D.new()
	face.name = label
	var quad := QuadMesh.new()
	quad.size = size
	face.mesh = quad
	face.material_override = material
	face.position = center
	parent.add_child(face)
	return face

func paddle_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var angle := i * TAU / 8
		var radial := Vector3(cos(angle), sin(angle), 0)
		var tangent := Vector3(-radial.y, radial.x, 0) * 2.0
		var lip := radial * RADIUS_PX
		var root := radial * (RADIUS_PX - 9.0)
		var back := Vector3.FORWARD * DRUM_DEPTH_PX
		add_plank(surface, [root, lip, lip + back, root + back])
		add_plank(surface, [lip, lip + tangent, lip + tangent + back, lip + back])
	return surface.commit()

func add_plank(surface: SurfaceTool, vertices: PackedVector3Array) -> void:
	var uv := PackedVector2Array([Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(1,0)])
	var normal := (vertices[2] - vertices[0]).cross(vertices[1] - vertices[0]).normalized()
	for index in [0,1,2,0,2,3]:
		surface.set_normal(normal)
		surface.set_uv(uv[index])
		surface.add_vertex(vertices[index])

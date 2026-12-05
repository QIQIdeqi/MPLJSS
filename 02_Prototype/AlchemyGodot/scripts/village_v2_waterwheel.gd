extends Node3D

const WOOD_SHADER := preload("res://scripts/hd_village_prop_snow.gdshader")
const SPEED := 26.0 # Degrees per second.
const RADIUS_PX := 56.0
const DEPTH_PX := 23.0

var rotor := Node3D.new()

func build(layout: Node3D, pixel_world_size: float) -> void:
	# Rotate a round wheel first, then project the axle at a fixed angle.
	# Source art has a 40 x 56 px face radius and shows the left edge of the drum.
	var projection := Node3D.new()
	projection.name = "AxlePlane"
	projection.transform.basis = Basis(
		Vector3(0.71, 0.015, -0.44),
		Vector3.UP,
		Vector3(0.68, -0.22, 0.82)
	).scaled(Vector3.ONE * pixel_world_size)
	add_child(projection)
	rotor.name = "Rotor"
	projection.add_child(rotor)

	var rim_material := wood(layout.texture("full_restoration/mill_wheel_face.png"))
	var back_material := rim_material.duplicate() as ShaderMaterial
	back_material.set_shader_parameter("tint", Color(0.67, 0.63, 0.57))
	add_card(rotor, "BackRim", Vector2(114,114), Vector3(0,0,-DEPTH_PX), back_material)

	var paddle_material := wood(layout.texture("full_restoration/watermill_clean.png"))
	# A painted horizontal timber from the original facade.
	paddle_material.set_shader_parameter("texture_offset", Vector2(38.5/222.0, 118.5/217.0))
	paddle_material.set_shader_parameter("texture_scale", Vector2(30.0/222.0, 5.0/217.0))
	var paddles := MeshInstance3D.new()
	paddles.name = "Paddles"
	paddles.mesh = paddle_mesh()
	paddles.material_override = paddle_material
	rotor.add_child(paddles)
	add_card(rotor, "FrontRim", Vector2(114,114), Vector3.ZERO, rim_material)

	# The bearing and trestle are fixed to the ground. Their plate follows the
	# face in depth, with the feet slightly nearer the observer than the hub.
	var trestle := add_card(self, "Trestle", Vector2(60,67) * pixel_world_size,
		Vector3(17,-26.5,-2.4) * pixel_world_size, wood(layout.texture("full_restoration/mill_wheel_trestle.png")))
	trestle.transform.basis = Basis(Vector3(1,0,-0.62), Vector3(0,1,-0.12), Vector3.BACK)

func _process(delta: float) -> void:
	rotor.rotate_z(-deg_to_rad(SPEED) * delta)

func wood(texture: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = WOOD_SHADER
	material.set_shader_parameter("albedo_texture", texture)
	material.set_shader_parameter("surface_kind", 7)
	material.set_shader_parameter("facet_screen_dither", true)
	return material

func add_card(parent: Node3D, label: String, size_px: Vector2, center: Vector3, material: ShaderMaterial) -> MeshInstance3D:
	var face := MeshInstance3D.new()
	face.name = label
	var quad := QuadMesh.new()
	quad.size = size_px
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
		var back := Vector3.FORWARD * DEPTH_PX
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

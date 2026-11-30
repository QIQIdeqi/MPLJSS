extends RefCounted

const SHADER := preload("res://shaders/v2_skill_ground.gdshader")
enum Pattern { RIPPLE = 0, VORTEX = 2, MIST = 4, LEGACY_ACID = 5, BLAST = 6, CRYSTAL = 7, ECHO = 8 }

static func add_to(parent: Node3D, radius: float, pattern: Pattern, tint: Color, accent: Color, height: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("pattern", pattern)
	material.set_shader_parameter("tint", tint)
	material.set_shader_parameter("accent", accent)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (2.0 * radius)
	var disc := MeshInstance3D.new()
	disc.name = "GroundFootprint"
	disc.mesh = quad
	disc.material_override = material
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.position.y = height
	disc.rotation_degrees.x = -90.0
	parent.add_child(disc)
	return material

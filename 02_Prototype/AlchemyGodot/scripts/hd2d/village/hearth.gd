extends RefCounted
## Sockets are baked by the same functions that lay the windows and brickwork.
## Nodes remain in the real building's frame, including on the rotated mill.

const SMOKE := preload("res://shaders/hd2d/woodsmoke.gdshader")
const COUNT := 16
static var _puffs: MultiMesh
static var _smoke: ShaderMaterial


static func dress(rig: Node3D, building: Node3D, fade: RefCounted) -> void:
	for node: Node in building.get_children():
		var shell := node as MeshInstance3D
		if shell == null or not shell.mesh:
			continue
		if shell.mesh.has_meta("sconce"):
			# Soft light onto nearby timber and the street. The visual core is
			# part of the mesh, so it remains even with decorative lights off.
			var lamp: OmniLight3D = rig.add_lamp_at_world(
					shell.to_global(shell.mesh.get_meta("sconce")), 1.26)
			lamp.name = "WindowBounce"
			lamp.set_meta("window_bounce", true)
			lamp.light_color = Color("#ff9d49")
			lamp.omni_attenuation = 1.12
			lamp.light_volumetric_fog_energy = .46
			lamp.distance_fade_enabled = true
			lamp.distance_fade_begin = 9.1
			lamp.distance_fade_length = 3.2
		chimney(shell, fade)


static func chimney(shell: MeshInstance3D, fade: RefCounted = null) -> void:
	if not shell.mesh.has_meta("chimney"):
		return
	if _puffs == null:
		_smoke = ShaderMaterial.new()
		_smoke.shader = SMOKE
		_puffs = MultiMesh.new()
		_puffs.transform_format = MultiMesh.TRANSFORM_3D
		_puffs.use_custom_data = true
		_puffs.mesh = BoxMesh.new()
		_puffs.instance_count = COUNT
		_puffs.custom_aabb = AABB(Vector3(-1,-.15,-1), Vector3(2.45,1.6,2.0))
		var rng := RandomNumberGenerator.new()
		rng.seed = 357101
		for i in COUNT:
			_puffs.set_instance_transform(i, Transform3D.IDENTITY)
			_puffs.set_instance_custom_data(i, Color(float(i) / COUNT, rng.randf(), rng.randf(), rng.randf()))
	var trail := MultiMeshInstance3D.new()
	trail.name = "Woodsmoke"
	trail.multimesh = _puffs
	trail.material_override = _smoke
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.position = shell.mesh.get_meta("chimney")
	shell.add_child(trail)
	if fade:
		fade.register_piece(trail)

extends RefCounted
## The existing village clock drives the falls and spray.
const FADE := preload("res://scripts/projected_object_fade.gd")
const FALLS := preload("res://shaders/hd2d/spring_falls.gdshader")
const MOTES := preload("res://shaders/hd2d/river_motes.gdshader")


var pool: Vector3
var cascade: AudioStreamPlayer


func place(parent: Node3D, spring: MeshInstance3D, fade: FADE) -> void:
	var edge: Vector3 = spring.to_global(spring.mesh.get_meta("spring"))
	var veil := MeshInstance3D.new()
	veil.name = "RunningWater"
	var sheet := BoxMesh.new()
	sheet.subdivide_height = 6
	veil.mesh = sheet
	var material := ShaderMaterial.new()
	material.shader = FALLS
	veil.material_override = material
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.custom_aabb = AABB(Vector3(-0.52,-2.24,-0.10),Vector3(1.04,2.28,0.59))
	parent.add_child(veil)
	veil.global_position = edge
	pool = Vector3(edge.x,-0.12,edge.z+0.31)
	cascade = AudioStreamPlayer.new()
	cascade.name = "Cascade"
	var sound := preload("res://audio/S_GreyfordSpring.wav").duplicate() as AudioStreamWAV
	sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sound.loop_end = roundi(sound.get_length() * sound.mix_rate)
	cascade.stream = sound
	cascade.bus = &"SFX"
	cascade.volume_db = -80.0
	parent.add_child(cascade)
	fade.register_piece(veil)
	fade.register_piece(_motes(parent, pool, true))
	for at in [Vector3(-12.02,0,1.09),Vector3(-3.28,0,3.15),
			Vector3(-8.22,0,6.58),Vector3(3.65,0,2.24)]:
		_motes(parent, at, false)


## Listen at Lilita's feet. A zoom, overview or dialogue camera move should
## never amplify the water. The same transition as the roof closes the sound.
func listen(feet: Vector3, outside: float) -> void:
	var gain := 0.15 * outside * (1.0 - smoothstep(2.2, 6.9, feet.distance_to(pool)))
	cascade.volume_linear = maxf(gain, 0.0001)
	if gain <= 0.0001:
		if cascade.playing:
			cascade.stop()
	elif not cascade.playing and DisplayServer.get_name() != "headless":
		cascade.play()


static func _motes(parent: Node3D, at: Vector3, spray: bool) -> MultiMeshInstance3D:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = BoxMesh.new()
	mesh.use_custom_data = true
	mesh.instance_count = 36 if spray else 16
	mesh.custom_aabb = AABB(Vector3(-1.70,-0.10,-0.91),Vector3(3.40,1.22,1.82))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4138 + roundi(at.x * 121)
	for i in mesh.instance_count:
		mesh.set_instance_transform(i, Transform3D.IDENTITY)
		mesh.set_instance_custom_data(i,Color(float(i)/mesh.instance_count,rng.randf(),rng.randf(),rng.randf()))
	var effect := MultiMeshInstance3D.new()
	effect.name = "Spray" if spray else "Fireflies"
	effect.multimesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = MOTES
	mat.set_shader_parameter("spray",spray)
	effect.material_override = mat
	effect.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(effect,true)
	effect.global_position = at
	return effect

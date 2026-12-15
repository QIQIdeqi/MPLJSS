extends "res://scripts/hd_outdoor_rig.gd"
## A close-up of the playable apothecary. No gameplay nodes, saves, spawns,
## physics or random state are consumed by this small menu set.
const VOX := preload("res://scripts/hd2d/voxel.gd")
const CAST := preload("res://scripts/hd2d/character_art.gd")
const TERRAIN := preload("res://shaders/hd2d/village_terrain.gdshader")
const HERO := preload("res://scripts/lilita.gd")
const AIM := Vector3(-1.06, 0.77, -0.25)
const CAMERA_OFFSET := Vector3(-1.51, 1.16, 4.76)
var _girl: Sprite3D
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _idle := -1


func _ready() -> void:
	_rng.seed = 407
	environment_setup("Clear", true)
	preload("res://scripts/settings/graphics.gd").attach(self)
	build_horizon()
	camera.fov = 35.6
	lens.dof_blur_near_distance = 3.88
	lens.dof_blur_near_transition = 1.17
	lens.dof_blur_far_distance = 5.96
	lens.dof_blur_far_transition = 2.9
	_frame_camera()
	_ground()
	_shop()
	_garden()
	_cast()
	_fireflies()
	_process(0.0)


func _frame_camera() -> void:
	var drift := sin(_time * .13)
	camera.position = AIM + CAMERA_OFFSET.rotated(Vector3.UP, drift * .033)
	camera.position.y += .041 * sin(_time * .21)
	camera.look_at(AIM + Vector3(0.04 * drift, 0, 0))


func _process(delta: float) -> void:
	_time += delta
	_frame_camera()
	cycle_time = 13.9 + 2.3 * sin(_time * .087)
	update_time_of_day(delta)
	var frame := int(_time * 4.0) % 4
	if frame != _idle:
		_idle = frame
		_girl.region_rect = Rect2(frame * HERO.FRAME_WIDTH, 0, HERO.FRAME_WIDTH, HERO.FRAME_HEIGHT)


func _place(id: String, at: Vector3, height := 0.0, yaw := 0.0) -> MeshInstance3D:
	var obj := VOX.create(id, height)
	obj.position = at
	obj.rotation.y = yaw
	add_child(obj)
	return obj


func _platform(at: Vector3, dimensions: Vector3, surface: int, tile: Texture2D) -> void:
	var geo := BoxMesh.new()
	geo.size = dimensions
	var shader := ShaderMaterial.new()
	shader.shader = TERRAIN
	shader.set_shader_parameter("ground_tile", tile)
	shader.set_shader_parameter("surface_id", surface)
	geo.material = shader
	var foundation := MeshInstance3D.new()
	foundation.mesh = geo
	foundation.position = at - Vector3.UP * dimensions.y * .5
	add_child(foundation)


func _ground() -> void:
	_platform(Vector3(0, -.045, -5), Vector3(50, .5, 19), 0, preload("res://art/grass.png"))
	_platform(Vector3(0, 0, -.40), Vector3(3.6, .12, 2.0), 2, preload("res://art/cobblestone.png"))
	_platform(Vector3(-.59, -.006, 1.5), Vector3(4.47, .15, 1.91), 1, preload("res://art/dirt.png"))
	_platform(Vector3(-.6, -.02, 3.6), Vector3(1.25, .14, 2.50), 2, preload("res://art/cobblestone.png"))


func _shop() -> void:
	var shell := _place("village/apothecary", Vector3(-.15, 0.0, -.225))
	preload("res://scripts/hd2d/village/hearth.gd").chimney(shell)
	_place("village/sill", Vector3(0, .003, .020))
	_place("common/barrel", Vector3(-.97, 0, .15), .38)
	_place("common/crate", Vector3(-1.25, 0, .31), .29, .21)
	_place("common/planter", Vector3(1.29, 0, .35), .32)
	_place("common/lantern", Vector3(-1.17, 0, 1.0), 1.02, .17)
	_lamp(Vector3(-.95, .585, 1.0), 1.05)
	_lamp(Vector3(.36, .59, .22), 1.22)
	_lamp(Vector3(-.6, .48, .03), .82)
	_lamp(Vector3(1.19, .69, .21), .86)
	# Glowing bottle sign, as in the game. Keep the lettering independent
	# of the shell so changes to the UI language never require a new mesh.
	var label := Label3D.new()
	label.text = "药房"
	label.font_size = 38
	label.pixel_size = .0036
	label.position = Vector3(0, .916, .084)
	label.modulate = Color("#ffe5a4")
	label.outline_modulate = Color("#271825")
	label.outline_size = 3
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)


func _lamp(at: Vector3, radius: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = Color("#ffad4f")
	lamp.omni_range = radius
	lamp.light_volumetric_fog_energy = 0.5
	lamp.set_meta("quality_ambient_lamp", true)
	add_child(lamp)
	local_lights.append(lamp)


func _garden() -> void:
	# Near and distant vegetation are distributed differently so the path
	# opens in the middle and the title remains on a dark mass of leaves.
	for j in 3:
		for i in range(-5, 9):
			var kind: String = ["pine_b", "oak", "pine_c", "pine"][posmod(i + j, 4)]
			var x := i * 1.64 + _rng.randf_range(-.36, .36)
			var depth := -3.65 - j * 1.9 + _rng.randf_range(-.5, .5)
			var h := _rng.randf_range(1.56, 2.85) + .18 * j
			if x < 0.0:
				h *= .76
			_place("common/" + kind, Vector3(x, -.053, depth), h, _rng.randf() * TAU)
	_place("village/bank", Vector3(-2.88, -.048, -2.15), 1.78, .30)
	_place("village/east", Vector3(2.9, -.048, -2.10), 1.84, -.3)
	_place("common/oak_b", Vector3(-2.94, -.047, .18), 2.60, .9)
	_place("common/bush", Vector3(-1.76, -.04, -.13), .82)
	_place("common/foxglove", Vector3(-1.56, -.04, .17), .55, 1.3)
	_place("common/pine", Vector3(1.92, -.048, -.7), 2.62, .32)
	_place("common/pine_c", Vector3(2.72, -.048, .48), 2.03)
	_place("common/fence", Vector3(1.44, -.035, 1.04), .45, PI * .49)
	_place("common/fence", Vector3(.92, -.035, 1.60), .45, .18)
	_place("common/fence", Vector3(-1.71, -.035, 1.60), .45, -.18)
	_place("common/lantern", Vector3(1.42, -.02, 1.5), 1.03, 2.95)
	_lamp(Vector3(1.21, .49, 1.45), 1.31)
	for side in [-1.0, 1.0]:
		for i in 16:
			var z := .38 + i * .124
			var x := float(side) * (1.34 - .13 * z + _rng.randf_range(-.22, .2)) - .23 * z
			if i < 7:
				x += .36 * float(side)
			var height := _rng.randf_range(.18, .36) + z * .078
			var plant: String = ["foxglove", "bush", "flowers", "foxglove", "flowers"][i % 5]
			_place("common/" + plant, Vector3(x, -.043, z), height, _rng.randf() * TAU)
	for i in 9:
		_place("common/bush", Vector3(-.14 + i * .226, -.045, 2.41 + .13 * sin(i)),
				_rng.randf_range(.41, .67), _rng.randf() * PI)
	_place("common/foxglove", Vector3(-.31, -.04, 2.36), .64)
	_place("common/flowers", Vector3(-.1, .075, 2.29), .52)


func _cast() -> void:
	_girl = Sprite3D.new()
	_girl.name = "Lilita"
	_girl.texture = CAST.hero(null)
	_girl.region_enabled = true
	_girl.offset.y = float(HERO.FEET_OFFSET)
	_girl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_girl.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_girl.alpha_scissor_threshold = .45
	_girl.shaded = true
	_girl.pixel_size = .657 / HERO.STANDING_HEIGHT
	_girl.position = Vector3(-.35, .006, 1.00)
	_girl.rotation.y = -.36
	add_child(_girl)
	lighting.dress_actor(_girl, .5)


func _fireflies() -> void:
	var p := CPUParticles3D.new()
	p.name = "Fireflies"
	p.position = Vector3(.2, .82, .9)
	p.amount = 50
	p.lifetime = 5.0
	p.preprocess = p.lifetime
	p.use_fixed_seed = true
	p.seed = 54
	p.gravity = Vector3(0, .012, 0)
	p.direction = Vector3(.56, 1.0, 0)
	p.spread = 95.0
	p.initial_velocity_min = .085
	p.initial_velocity_max = .17
	p.scale_amount_min = .51
	p.scale_amount_max = 1.11
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(3.2, .61, 1.64)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var tex := GradientTexture2D.new()
	tex.gradient = Gradient.new()
	tex.gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.0)])
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(.5, .5)
	tex.fill_to = Vector2(1.0, .5)
	tex.width = 32
	tex.height = 32
	mat.albedo_texture = tex
	var quad := QuadMesh.new()
	quad.size = Vector2(.033, .033)
	quad.material = mat
	p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tint := Color("#ffe998f7")
	p.color_ramp = Gradient.new()
	p.color_ramp.offsets = PackedFloat32Array([0.0, .21, .55, 1.0])
	p.color_ramp.colors = PackedColorArray([Color(tint, 0), tint, Color(tint, tint.a * .57), Color(tint, 0)])
	p.add_to_group("quality_village_emitter")
	p.set_meta("quality_base_count", p.amount)
	add_child(p)

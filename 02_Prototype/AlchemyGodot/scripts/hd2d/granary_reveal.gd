extends Node3D
## Rigid moving sets around the playable edge. Seek is driven by the existing
## encounter clock so pausing, skipping and restoring need no parallel tween.
const PROPS := preload("res://scripts/hd2d/regions/props.gd")
const CRAFT := preload("res://scripts/hd2d/harvest_joinery.gd")
const DOOR := preload("res://scripts/hd2d/double_door.gd")
const HUSK := preload("res://shaders/hd2d/harvest_chaff.gdshader")
const GLOW := preload("res://shaders/hd2d/harvest_glow.gdshader")
const TRACK_Z := -0.333

var door := DOOR.new()
var _north: float
var _standards: Array[MeshInstance3D] = []
var _lights: Array[MeshInstance3D] = []
var _clusters: Array[Node3D] = []
var _spark: Array[MeshInstance3D] = []
var _cane: MeshInstance3D
var _ring: MeshInstance3D
var _glow: MeshInstance3D
var _chaff: MultiMeshInstance3D
var _wind: ShaderMaterial
var _cloth := PROPS.VOX.material().duplicate() as ShaderMaterial
var _stores_ink := PROPS.VOX.material().duplicate() as ShaderMaterial
var _orb := SphereMesh.new()


func configure(half: Vector2) -> void:
	_north = -half.y
	var frame := Node3D.new()
	frame.name = "BarnDoors"
	frame.position = Vector3(0, .006, _north + TRACK_Z)
	add_child(frame)
	door.build(1.80, 1.50, true)
	door.mount(frame)
	_orb.radial_segments = 16
	_orb.rings = 8
	for side: float in [-1.0, 1.0]:
		for j in 2:
			var x := side * (2.13 if j == 0 else 3.57)
			var banner := CRAFT.piece(self, &"HarvestStandard", CRAFT.standard,
					Vector3(x, 2.05, _north - .77))
			banner.material_override = _cloth
			banner.scale.x = .64 if j == 0 else .91
			_standards.append(banner)
			var at := Vector3(side * (2.52 + .49 * j), .59, _north - 1.27)
			var pane := CRAFT.piece(self, &"LitWindow", CRAFT.window, at)
			_light(pane, 3.46 + _lights.size() * .013)
			_flare(at + Vector3(0, .32, .14), 1.57, 3.56 + .07 * j)
		_flare(Vector3(side * 1.94, .97, _north + .17), 1.79, 3.53 + side * .05)
		_stores(half, side)
	_flare(Vector3(0, 2.01, _north - .38), 1.42, 3.34)
	_cane = CRAFT.piece(self, &"Ferrule", CRAFT.cane)
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = .399
	torus.outer_radius = .42
	torus.rings = 48
	torus.ring_segments = 6
	_ring.mesh = torus
	var brass := StandardMaterial3D.new()
	brass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	brass.albedo_color = Color("#ffd06c")
	_ring.material_override = brass
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position = Vector3(0, .024, _north + .06)
	add_child(_ring)
	_glow = _flare(Vector3(0, .08, _north + .085), .94, -1.0)
	for i in 12:
		_spark.append(CRAFT.piece(self, &"Grain", CRAFT.grain))
	_cloud(half)


func _light(model: MeshInstance3D, at: float) -> void:
	model.material_override = PROPS.VOX.material().duplicate()
	model.set_meta("start", at)
	_lights.append(model)


func _flare(at: Vector3, size_m: float, start: float) -> MeshInstance3D:
	var glow := MeshInstance3D.new()
	glow.name = "Corona"
	glow.mesh = _orb
	glow.scale = Vector3.ONE * size_m
	glow.position = at
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := ShaderMaterial.new()
	ink.shader = GLOW
	glow.material_override = ink
	add_child(glow, true)
	if start >= 0.0:
		glow.set_meta("start", start)
		_lights.append(glow)
	return glow


func _stores(half: Vector2, side: float) -> void:
	for j in 6:
		var cluster := Node3D.new()
		var point := Vector3(side * (half.x + .44), 0, lerpf(_north, half.y, (j - .25) / 4.0))
		var retreat := Vector3(side * .94, 0, 0)
		if j == 0:
			point = Vector3(side * 2.59, 0, _north - .34)
			retreat = Vector3(side * .74, 0, -.6)
		elif j >= 4:
			point = Vector3(side * (half.x * (.51 if j == 4 else .82)), 0, half.y + .88)
			retreat = Vector3(side * .47, 0, .85)
		cluster.name = "HarvestStores"
		cluster.set_meta("rest", point)
		cluster.set_meta("retreat", retreat)
		cluster.set_meta("start", 3.68 + .234 * j + .048 * side)
		add_child(cluster, true)
		_clusters.append(cluster)
		var height := .60 if j < 4 else .51
		var bale := CRAFT.piece(cluster, &"Sheaf", CRAFT.bundle, Vector3(side * .33, 0, -.22))
		bale.scale = Vector3.ONE * height * 1.86
		bale.rotation.y = side * .19
		match (j if side < 0 else j + 1) % 3:
			0:
				PROPS.part(cluster, "common/crates", Vector3.ZERO, Vector3(.68, height, .42), side * .11)
			1:
				for k in 2:
					PROPS.part(cluster, "common/barrel", Vector3((k - .5) * .33, 0, .06 * k),
							Vector3(.32, height * (1.0 - .17 * k), .32), .26 * k)
			2:
				var sacks := CRAFT.piece(cluster, &"GrainSacks", CRAFT.sacks)
				sacks.scale = Vector3.ONE * height / .52
		if j in [0, 4]:
			PROPS.part(cluster, "regions/cart", Vector3(side * .97, 0, -.05),
					Vector3(1.02, .79, .53), .14 if side < 0 else PI - .14)
		for item: MeshInstance3D in cluster.get_children():
			item.material_override = _stores_ink
		if j in [1, 3, 4]:
			var lamp := point + Vector3(-side * .13, 0, .28)
			var post := PROPS.part(self, "common/lantern", lamp, Vector3(0, 1.12, 0), PI if side > 0 else 0.0)
			_light(post, 3.66 + .224 * j)
			_flare(lamp + Vector3(-side * .145, .53, .14), 1.94, 3.66 + .224 * j)


func _cloud(half: Vector2) -> void:
	# One instanced draw call for the yellow dust moving with the field.
	_chaff = MultiMeshInstance3D.new()
	_chaff.name = "Winnowing"
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	var husk := QuadMesh.new()
	husk.size = Vector2(0.105, 0.027)
	batch.mesh = husk
	batch.instance_count = 1056
	var rng := RandomNumberGenerator.new()
	rng.seed = 7391
	for i in batch.instance_count:
		batch.set_instance_transform(i, Transform3D.IDENTITY)
		batch.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	_chaff.multimesh = batch
	_wind = ShaderMaterial.new()
	_wind.shader = HUSK
	_wind.set_shader_parameter("half_room", half)
	_chaff.material_override = _wind
	_chaff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chaff.custom_aabb = AABB(Vector3(-half.x - 2.0, -0.2, -half.y - 2.0),
		Vector3(half.x * 2 + 4, 1.1, half.y * 2 + 4))
	add_child(_chaff)


func seek(t: float) -> void:
	door.seek(.21 * smoothstep(1.22, 1.80, t) + .79 * smoothstep(8.04, 8.62, t))
	var reach := smoothstep(1.83, 2.38, t)
	var raised := 1.0 - smoothstep(2.65, 2.80, t) + .64 * smoothstep(4.30, 5.08, t) * (1.0 - smoothstep(5.38, 5.50, t))
	_cane.visible = t >= 1.83 and t < 8.31
	_cane.position.y = .195 * raised + .009
	_cane.position.z = _north - .32 + .38 * reach
	_cane.rotation.z = .11 * raised
	_cane.transparency = 1.0 - reach * (1.0 - smoothstep(8.02, 8.31, t))
	var tap := t - (5.50 if t > 5.0 else 2.80)
	_ring.visible = tap >= 0.0 and tap < .38
	_glow.visible = _ring.visible
	if _ring.visible:
		_ring.scale = Vector3.ONE * lerpf(.12, 1.0, smoothstep(-.11, .34, tap))
		_ring.transparency = 1.0 - .88 * (1.0 - tap / .38)
		_glow.material_override.set_shader_parameter("strength", .85 * exp(-tap * 10.0))
	for i in _standards.size():
		var flag := _standards[i]
		var age := t - 3.23 - (i % 2) * .20 - (i / 2.0) * .04
		var extension := 1.0 - pow(1.0 - clampf(age / .56, 0.0, 1.0), 3)
		flag.visible = age > 0.0
		if flag.visible:
			flag.scale.y = maxf(.001, extension * (1.0 + sin(age * 17.0) * .075 * exp(-age * 2.8)))
			flag.rotation.z = .022 * sin(age * 4.4 + i) * (1.0 - smoothstep(11.5, 14.5, t))
	for light in _lights:
		var age := t - float(light.get_meta("start"))
		light.visible = age > 0.0
		if light.visible and light.mesh == _orb:
			var intensity := smoothstep(0.0, .14, age) * (.57 + .34 * exp(-3.7 * age) + .05 * sin(9.0 * age))
			light.material_override.set_shader_parameter("strength", intensity)
	for cluster in _clusters:
		var age := t - float(cluster.get_meta("start"))
		cluster.visible = age > 0.0
		if cluster.visible:
			var rest: Vector3 = cluster.get_meta("rest")
			var out: Vector3 = cluster.get_meta("retreat")
			cluster.position = rest + out * pow(1.0 - clampf(age / .68, 0.0, 1.0), 3.0)
			cluster.scale = Vector3.ONE * lerpf(.08, 1.0, smoothstep(0.0, .37, age))
	_chaff.visible = (t > 3.65 and t < 5.28) or (t > 8.39 and t < 8.97)
	if _chaff.visible:
		_wind.set_shader_parameter("opening", t)
	var age := t - (10.02 if t >= 10.02 else 9.58)
	for i in _spark.size():
		var seed := _spark[i]
		seed.visible = age >= 0 and age <= .43
		if seed.visible:
			var u := age / .43
			seed.position = Vector3(.31 - u * (.37 + .18 * sin(i * .76)),
					.45 + sin(i * 3.8) * u * .13 - u * u * .28, _north + .56)
			seed.rotation.z = i + u * 8.0
			seed.transparency = u


func dusk(amount: float) -> void:
	_cloth.set_shader_parameter("pigment", Color.WHITE.lerp(Color("#6b486c"), smoothstep(.29, .95, amount)))
	_stores_ink.set_shader_parameter("pigment", Color.WHITE.lerp(Color("#a497b3"), smoothstep(.3, 1.0, amount)))
	for i in _standards.size():
		var fall := smoothstep(.04 * i, .39 + .04 * i, amount)
		_standards[i].scale.y = 1.0 + fall * .064
	for light in _lights:
		var delay := clampf((float(light.get_meta("start")) - 3.34) * .43, 0.0, .56)
		var fade := smoothstep(.23 + delay, .44 + delay, amount)
		if light.mesh == _orb:
			light.material_override.set_shader_parameter("strength", (1.0 - fade) * .57)
		else:
			light.material_override.set_shader_parameter("pigment", Color.WHITE.lerp(Color("#42334b"), fade))

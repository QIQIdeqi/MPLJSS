extends Node3D
## All positions in metres relative to the existing yard. These are individual
## cutouts around the voxel building, not a fullscreen backdrop. Decorative
## items remain beyond the walkable perimeter and have no collision layers.
const PARTS := preload("res://art/manor/harvest_parts.png")
const HUSK := preload("res://shaders/hd2d/harvest_chaff.gdshader")
const BANNER := Rect2(0, 0, 192, 276)
const CART := Rect2(0, 286, 238, 225)
const STACK := Rect2(410, 301, 152, 145)
const SHEAF := Rect2(600, 299, 127, 174)
const BAGS := Rect2(249, 281, 136, 103)
const BARRELS := Rect2(648, 145, 118, 111)
const FLARE := Rect2(404, 130, 144, 144)
const GLOVE := Rect2(409, 0, 68, 120)
const RING := Rect2(577, 0, 100, 100)
const SHUTTER := Rect2(487, 0, 80, 106)
const POST := Rect2(575, 131, 64, 136)
const ACTOR_TILT := preload("res://scripts/projected_scenery/world_projection.gd").BATTLE_CARD_TILT

var _north: float
var _leaves: Array[Sprite3D] = []
var _standards: Array[Sprite3D] = []
var _light: Array[Sprite3D] = []
var _clusters: Array[Node3D] = []
var _spark: Array[Sprite3D] = []
var _cane: Sprite3D
var _ring: Sprite3D
var _glow: Sprite3D
var _chaff: MultiMeshInstance3D
var _wind: ShaderMaterial


func _card(holder: Node3D, area: Rect2, at: Vector3, height: float, soft := false) -> Sprite3D:
	var card := Sprite3D.new()
	card.texture = PARTS
	card.region_enabled = true
	card.region_rect = area
	card.position = at
	card.pixel_size = height / area.size.y
	card.offset.y = area.size.y * 0.5
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if soft else SpriteBase3D.ALPHA_CUT_DISCARD
	card.alpha_scissor_threshold = 0.39
	card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	holder.add_child(card)
	return card


func _lit(area: Rect2, point: Vector3, size_m: float, start: float, soft := false) -> Sprite3D:
	var light := _card(self, area, point, size_m, soft)
	light.set_meta("start", start)
	if soft:
		light.offset = Vector2.ZERO
		light.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_light.append(light)
	return light


func configure(half: Vector2) -> void:
	_north = -half.y
	# The original granary mesh's frontmost door relief ends at north - .47.
	# Overlay jambs and let the wooden leaves recede into that same doorway.
	_card(self, Rect2(198, 136, 200, 129), Vector3(0, 0.005, _north - 0.416), 1.53)
	for sign_x in [-1.0, 1.0]:
		var side: float = sign_x
		var right: bool = side > 0.0
		var leaf := _card(self, Rect2(298 if right else 198, 0, 100, 129),
				Vector3(side * 0.44, 0.006, _north - 0.399), 1.535)
		leaf.scale.x = 0.78
		_leaves.append(leaf)
		for j in 2:
			var x := side * (1.40 if j == 0 else 3.56)
			var cloth := _card(self, BANNER, Vector3(x, 2.05, _north - 0.03),
					2.06 if j == 0 else 2.30)
			cloth.offset.y = -BANNER.size.y * 0.5
			cloth.scale.x = 0.88 if j == 0 else 1.0
			_standards.append(cloth)
			var window := Vector3(side * (2.30 + 0.49 * j), 0.51, _north - 1.19)
			var pane := _lit(SHUTTER, window, 0.61, 3.46 + _light.size() * 0.013)
			pane.modulate = Color(1.42, 1.2, 1.0)
			_lit(FLARE, window + Vector3(0, 0.32, 0.14), 1.57, 3.56 + 0.07 * j, true)
		_lit(FLARE, Vector3(side * 1.94, 0.97, _north + 0.17), 1.79, 3.53 + side * 0.05, true)
		_stores(half, side)

	_lit(FLARE, Vector3(0, 2.01, _north - 0.38), 1.42, 3.34, true)
	_cane = _card(self, GLOVE, Vector3(0, 0, _north + 0.06), 0.91, true)
	_cane.offset.x = 9
	_cane.rotation.x = ACTOR_TILT
	_ring = _card(self, RING, Vector3(0, 0.012, _north + 0.06), 0.84, true)
	_ring.offset = Vector2.ZERO
	_ring.rotation.x = -PI * 0.5
	_glow = _card(self, FLARE, Vector3(0, 0.08, _north + 0.085), 0.94, true)
	_glow.offset = Vector2.ZERO
	_glow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	for j in 12:
		var flake := _card(self, Rect2(493, 24, 7, 11), Vector3.ZERO, 0.025, true)
		flake.rotation.x = ACTOR_TILT
		_spark.append(flake)
	_cloud(half)


func _stores(half: Vector2, side: float) -> void:
	# Low stacks on the sides, and the crates at the back. Keep the south
	# approach open and leave a clear strip in front of the player.
	for j in 6:
		var cluster := Node3D.new()
		var point := Vector3(side * (half.x + 0.17), 0.0, lerpf(_north, half.y, (j - 0.25) / 4.0))
		var retreat := Vector3(side * 0.94, 0, 0)
		if j == 0:
			point = Vector3(side * 2.59, 0.0, _north - 0.10)
			retreat = Vector3(side * 0.74, 0.0, -0.6)
		elif j >= 4:
			point = Vector3(side * (half.x * (0.51 if j == 4 else 0.82)), 0.0, half.y + 0.80)
			retreat = Vector3(side * 0.47, 0.0, 0.85)
		cluster.set_meta("rest", point)
		cluster.set_meta("retreat", retreat)
		cluster.set_meta("start", 3.68 + 0.234 * j + 0.048 * side)
		add_child(cluster)
		_clusters.append(cluster)
		var group := j if side < 0.0 else j + 1
		var bale := _card(cluster, SHEAF, Vector3(side * 0.30, 0.0, -0.22),
				0.88 if j < 4 else 0.67)
		bale.rotation.x = ACTOR_TILT * 0.4
		bale.rotation.z = side * 0.12
		var obj := _card(cluster, [STACK, BARRELS, BAGS][group % 3], Vector3.ZERO,
				0.60 if j < 4 else 0.51)
		obj.flip_h = side > 0
		obj.rotation.x = ACTOR_TILT
		if j in [0, 4]:
			var truck := _card(cluster, CART, Vector3(side * 0.92, 0.0, -0.04), 0.79)
			truck.flip_h = side < 0.0
			truck.rotation.x = ACTOR_TILT
		if j in [1, 3, 4]:
			var lamp := point + Vector3(-side * (0.02 if j < 4 else 0.11), 0, 0.24)
			_lit(POST, lamp, 1.12, 3.66 + 0.224 * j).flip_h = side > 0.0
			_lit(FLARE, lamp + Vector3(-side * 0.145, 0.53, 0.14), 1.94,
					3.66 + 0.224 * j, true)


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
	var opening := 0.21 * smoothstep(1.22, 1.80, t) + 0.78 * smoothstep(8.04, 8.62, t)
	for i in _leaves.size():
		_leaves[i].scale.x = 0.78 * (1.0 - opening)
		_leaves[i].position.x = (-1.0 if i == 0 else 1.0) * (0.46 + 0.46 * opening)
		_leaves[i].visible = opening < 0.98
	var reach := smoothstep(1.83, 2.38, t)
	var raised := 1.0 - smoothstep(2.65, 2.80, t) + 0.64 * smoothstep(4.30, 5.08, t) * (1.0 - smoothstep(5.38, 5.50, t))
	_cane.visible = t >= 1.83 and t < 8.31
	_cane.modulate.a = reach * (1.0 - smoothstep(8.02, 8.31, t))
	_cane.position.y = 0.195 * raised + 0.009
	_cane.position.z = _north - 0.32 + 0.38 * reach
	_cane.rotation.z = 0.11 * raised
	var tap := t - (5.50 if t > 5.0 else 2.80)
	_ring.visible = tap >= 0.0 and tap < 0.38
	_glow.visible = _ring.visible
	if _ring.visible:
		_ring.scale = Vector3.ONE * lerpf(0.12, 1.0, smoothstep(-0.11, 0.34, tap))
		_ring.modulate.a = 0.88 * (1.0 - tap / 0.38)
		_glow.modulate.a = 0.85 * exp(-tap * 10.0)
	for i in _standards.size():
		var flag := _standards[i]
		var age := t - 3.23 - (i % 2) * 0.20 - (i / 2.0) * 0.04
		var extension := 1.0 - pow(1.0 - clampf(age / 0.56, 0.0, 1.0), 3)
		flag.visible = age > 0.0
		if flag.visible:
			flag.scale.y = extension * (1.0 + sin(age * 17.0) * 0.075 * exp(-age * 2.8))
			flag.rotation.z = 0.022 * sin(age * 4.4 + i) * (1.0 - smoothstep(11.5, 14.5, t))
	for element in _light:
		var age := t - float(element.get_meta("start"))
		element.visible = age > 0.0
		if element.visible and element.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
			element.modulate.a = smoothstep(0.0, 0.14, age) * (0.61 + 0.35 * exp(-3.7 * age) + 0.058 * sin(9.0 * age))
	for cluster in _clusters:
		var age := t - float(cluster.get_meta("start"))
		cluster.visible = age > 0.0
		if cluster.visible:
			var rest: Vector3 = cluster.get_meta("rest")
			var out: Vector3 = cluster.get_meta("retreat")
			cluster.position = rest + out * pow(1.0 - clampf(age / 0.68, 0.0, 1.0), 3.0)
			cluster.scale = Vector3.ONE * lerpf(0.08, 1.0, smoothstep(0.0, 0.37, age))
	_chaff.visible = (t > 3.65 and t < 5.28) or (t > 8.39 and t < 8.97)
	if _chaff.visible:
		_wind.set_shader_parameter("opening", t)
	var age := t - (10.02 if t >= 10.02 else 9.58)
	for i in _spark.size():
		var seed := _spark[i]
		seed.visible = age >= 0 and age <= 0.43
		if seed.visible:
			var u := age / 0.43
			seed.position = Vector3(0.31 - u * (0.37 + 0.18 * sin(i * 0.76)),
					0.45 + sin(i * 3.8) * u * 0.13 - u * u * 0.28, _north + 0.56)
			seed.rotation.z = i + u * 8.0
			seed.modulate.a = 1.0 - u


func dusk(amount: float) -> void:
	for i in _standards.size():
		var flag := _standards[i]
		var fall := smoothstep(0.04 * i, 0.39 + 0.04 * i, amount)
		flag.scale.y = 1.0 + fall * 0.095
		flag.modulate = Color.WHITE.lerp(Color("#6b486c"), smoothstep(0.29, 0.95, amount))
	# Extinguish each pane, corona and post, in the order it lit up.
	for element in _light:
		var delay := clampf((float(element.get_meta("start")) - 3.34) * 0.43, 0.0, 0.56)
		var fade := smoothstep(0.23 + delay, 0.44 + delay, amount)
		if element.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
			element.modulate.a = (1.0 - fade) * 0.61
		else:
			var tint := Color(1.42, 1.2, 1.0) if element.region_rect == SHUTTER else Color.WHITE
			element.modulate = tint.lerp(Color("#42334b"), fade)
	for cluster in _clusters:
		for stock in cluster.get_children():
			stock.modulate = Color.WHITE.lerp(Color("#a497b3"), smoothstep(0.3, 1.0, amount))

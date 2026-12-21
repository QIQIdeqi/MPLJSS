extends MeshInstance3D
## The root is the only ground receiver. Everything upright is a solid voxel
## outside the two existing movement rectangles. Coordinates are local metres.
const PROPS := preload("res://scripts/hd2d/regions/props.gd")
const RELIEF := preload("res://scripts/hd2d/regions/relief.gd")
const INK := preload("res://shaders/hd2d/abandoned_granary.gdshader")
const ACTOR_SCALE := 1.32
const WHEAT := "regions/granary_wheat"
const MARGIN := 21.0
const STEP := 0.6

static var _yards: Dictionary[Vector2, ArrayMesh] = {}
var bounds: Rect2
var lamps: Array[OmniLight3D] = []
var projection := PROPS.PROJECTION.new()
var _half: Vector2
var _tilt := 0.0


static func bounds_for(field) -> Rect2:
	if field.level_id == &"greyford_01_boss" and field.stage_is_boss:
		return field.player.movement_bounds
	if field.level_id in [&"greyford_wilds", &"greyford_wilds_lab"] and not field.arena_gate.is_empty():
		return field._rift_arena
	return Rect2()


## Overhead survey of the yard. Keep the cart ruts registered to the same
## ellipse as the dirt shader, even when the window extends past the fences.
static func survey(room: Rect2, window: Rect2) -> Image:
	var n := Vector2i((window.size / 6.0).round()).clamp(Vector2i(4, 4), Vector2i(220, 220))
	var page := Image.create_empty(n.x, n.y, false, Image.FORMAT_RGBA8)
	page.fill(Color("#4b5b38"))
	var step := window.size / Vector2(n)
	var first := window.position - room.get_center() + step * 0.5
	var half := room.size * 0.5
	for y in n.y:
		for x in n.x:
			var p := first + Vector2(x, y) * step
			if absf(p.x) > half.x or absf(p.y) > half.y:
				continue
			var track := (p / (half - Vector2(55, 48))).length()
			var tint := Color("#ac8058") if absf(track - 1.0) > 0.045 else Color("#896149")
			page.set_pixel(x, y, tint.darkened(posmod(hash(Vector2i(x,y)), 5) * 0.013))
	return page


func configure(room: Rect2, unit: float) -> void:
	name = "AbandonedGranary"
	bounds = room
	var center := room.get_center() * unit
	position = Vector3(center.x, 0, center.y)
	_half = room.size * unit * 0.5
	if not _yards.has(_half):
		_yards[_half] = RELIEF.arena(Rect2(-_half, 2.0 * _half), MARGIN, STEP, _ridge)
	mesh = _yards[_half]
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var soil := ShaderMaterial.new()
	soil.shader = INK
	soil.set_shader_parameter("half_room", _half)
	material_override = soil

	var groups := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5129
	_north(groups, rng)
	_sides(groups, rng)
	_entrance(groups, rng)
	PROPS.flush(self, groups, 5.0)


static func _ridge(at: Vector2, field: Rect2) -> float:
	# Keep the whole court and the foundations level. The woodland rises
	# only behind the roofs so a low camera still looks into the treeline.
	var outside := maxf(absf(at.x) - field.end.x, field.position.y - at.y)
	return smoothstep(3.75, 9.5, outside) * (3.9 + 0.66 * sin(at.x * 1.8) + 0.40 * cos(at.y * 1.5))


func _lamp(at: Vector3, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.name = "YardLantern"
	lamp.position = at
	lamp.light_color = Color("#ffab55")
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.32
	lamp.light_energy = 0.13
	lamp.light_volumetric_fog_energy = 0.46
	lamp.set_meta("quality_ambient_lamp", true)
	add_child(lamp, true)
	lamps.append(lamp)


func _north(groups: Dictionary, rng: RandomNumberGenerator) -> void:
	var back := -_half.y
	var barn := PROPS.part(self, "regions/granary", Vector3(0, 0, back - 2.27), Vector3.ZERO)
	for socket in [&"west_lamp", &"east_lamp"]:
		var point: Vector3 = barn.mesh.get_meta(socket)
		_lamp(barn.transform * point, 2.4)
	PROPS.part(self, "regions/granary_mill", Vector3(-4.99, 0, back - 1.03), Vector3(0, 2.33, 0), 0.22)
	PROPS.part(self, "regions/cart", Vector3(4.65, 0, back - 0.95), Vector3(0, 1.05, 0), 0.26)
	PROPS.part(self, "regions/hay", Vector3(-3.55, 0, back - 0.87), Vector3(0, 1.03, 0), -0.21)
	PROPS.part(self, "common/barrel", Vector3(2.56, 0, back - 0.52), Vector3(0, 0.62, 0))
	PROPS.part(self, "common/crates", Vector3(3.22, 0, back - 0.8), Vector3(0, 0.86, 0), -0.26)
	for side in [-1, 1]:
		for i in 9:
			var at := Vector3(side * (1.15 + 0.35 * i), 0, back - rng.randf_range(0.12, 0.32))
			PROPS.collect(groups, "common/flowers" if i % 3 else "common/foxglove", at, rng.randf_range(0.13, 0.29), i)
		for i in 6:
			var at := Vector3(side * (4.24 + i * 0.84), 0, back - rng.randf_range(1.91, 2.31))
			PROPS.collect(groups, WHEAT, at, rng.randf_range(0.72, 0.96), 0.12 * side)
		for i in 4:
			var at := Vector3(side * (4.53 + i * 1.88), 0, back - rng.randf_range(3.22, 4.29))
			at.y = RELIEF.arena_height(Vector2(at.x, at.z), Rect2(-_half, 2.0 * _half), MARGIN, STEP, _ridge)
			PROPS.collect(groups, "common/oak" if i % 2 else "common/oak_b", at, rng.randf_range(2.56, 3.71), i)
	for row in 2:
		for i in range(-8, 9):
			var p := Vector2(i * 1.48 + row * 0.74, back - 5.1 - 1.64 * row - rng.randf())
			var y := RELIEF.arena_height(p, Rect2(-_half, 2.0 * _half), MARGIN, STEP, _ridge)
			var at := Vector3(p.x, y - 0.17, p.y)
			PROPS.collect(groups, "common/fir_far", at, rng.randf_range(2.38, 4.07), i)


func _sides(groups: Dictionary, rng: RandomNumberGenerator) -> void:
	var count := ceili(_half.y * 2.0 / 1.45)
	var step := 2.0 * _half.y / count
	for side in [-1, 1]:
		var edge: float = (_half.x + 0.38) * side
		for i in count:
			var z := (i + 0.5) * step - _half.y
			PROPS.mount(self, null, "common/fence", Vector3(edge, 0, z), 0.57, PI * 0.5, step)
		for i in 2:
			var at := Vector3(edge, 0, -_half.y if i == 0 else _half.y * 0.44)
			var yaw := 0.0 if side < 0 else PI
			PROPS.mount(self, null, "common/lantern", at, 1.02, yaw)
			_lamp(at + Vector3(-side * 0.23, 0.57, 0), 1.92)
		for i in range(-2, count * 2 + 2):
			var z := (i + 0.5) * step * 0.5 - _half.y
			var at := Vector3(edge + side * 0.62, 0, z)
			PROPS.collect(groups, WHEAT, at, rng.randf_range(0.65, 0.86), rng.randf_range(-0.15, 0.15))
			if i >= 0 and i < count * 2 and PROPS.QUALITY.keep(i + 51 * side, PROPS.QUALITY.current().ambient_density):
				at.x = edge - side * 0.17
				PROPS.collect(groups, "common/flowers" if i % 3 else "common/bush", at, rng.randf_range(0.12, 0.28), i)
				at.x = edge - side * rng.randf_range(0.58, 1.33)
				PROPS.collect(groups, "regions/chaff", at, 0.01, i)
		for i in 6:
			var at := Vector3(edge + side * 2.43, 0, i * 1.66 - _half.y - 1.7)
			PROPS.collect(groups, "common/fir_far", at, rng.randf_range(1.38, 2.51), i)


func _entrance(groups: Dictionary, rng: RandomNumberGenerator) -> void:
	# The south walk is centred on the Wilds return gate. Group foreground
	# pieces for the same per-voxel sightline test used by the village.
	for i in 18:
		var plank: String = PROPS.CATALOG.DECK[i % 3]
		var at := Vector3(0, 0.016, _half.y + 0.26 + i * 0.24)
		if not groups.has(plank):
			groups[plank] = []
		groups[plank].append(Transform3D(Basis.from_scale(Vector3(2.18 / 1.44, 1, 1)), at))
	for side in [-1, 1]:
		var foot := Vector3(1.33 * side, 0, _half.y + 1.39)
		PROPS.mount(self, projection, "common/lantern", foot, 0.86, PI if side > 0 else 0.0)
		_lamp(foot + Vector3(-side * 0.18, 0.48, 0), 1.83)
		for i in 3:
			var at := Vector3(side * (2.10 + i * 1.42), 0, _half.y + 1.05)
			PROPS.mount(self, projection, "common/fence", at, 0.42, 0.0, 1.43)
			PROPS.collect(groups, "common/bush", at + Vector3.BACK * 0.15, 0.37, i)
		for i in 6:
			var at := Vector3(side * (1.68 + i * 0.88), 0, _half.y + 1.88 + rng.randf() * 0.22)
			PROPS.collect(groups, WHEAT, at, rng.randf_range(0.52, 0.71), 0.15 * i)
			at += Vector3(side * 0.24, 0, 0.66)
			PROPS.collect(groups, WHEAT, at, 0.69 + 0.12 * cos(i), -0.21 * i)
			at.z += 0.7
			PROPS.collect(groups, WHEAT, at, 0.76 + 0.13 * sin(i), 0.22 * i)
		for i in 10:
			var at := Vector3(side * (1.26 + i * 0.46), 0, _half.y + rng.randf_range(0.53, 0.78))
			PROPS.collect(groups, "common/flowers" if i % 2 else "common/rock", at, rng.randf_range(0.14, 0.26), i)


func frame_camera(camera: Camera3D, goal: Vector3, player: Vector3, angle: float,
		zoom: float, weight: float) -> Vector3:
	_tilt = lerpf(_tilt, angle * 2.0 - 1.0, weight)
	var pitch := deg_to_rad(36.0 - 6.0 * (_half.y - 3.1) + _tilt * 10.0)
	# Frame both southern corners in perspective. The longer Wilds yard needs
	# a shallower pitch so the return gate stays above the bottom HUD.
	var focus := position.lerp(goal, maxf(zoom, 0.0) * 0.55)
	var distance := 13.5 * (1.0 - 0.19 * zoom)
	camera.position = focus + Vector3(0, sin(pitch), cos(pitch)) * distance
	camera.fov = 37.5
	var at := player - position
	material_override.set_shader_parameter("feet", Vector2(at.x, at.z))
	return focus

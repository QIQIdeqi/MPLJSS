@tool
extends Node3D

## The sampler accepts world XZ and returns the root height, or NAN outside grass.
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const CHUNK_SIZE := 3.0
const VISIBLE_RADIUS := 3
const GrassSettings := preload("res://levels/grass_settings.gd")
const SHADER := preload("res://shaders/interactive_grass.gdshader")
const DIRECTION := preload("res://scripts/hd2d/art_direction.gd")

static var tuft_mesh: ArrayMesh
static var reed_mesh: ArrayMesh
var _profile_mesh: ArrayMesh
var _material := ShaderMaterial.new()
var _bounds: Rect2
var _sample_height: Callable
var _seed: int
var _density: float
var _visual_density := -1.0
var _visible_radius := VISIBLE_RADIUS
var _height: float
var _chunks: Dictionary[Vector2i, MultiMeshInstance3D] = {}
var _pending: Array[Vector2i] = []
var _center := Vector2i.MAX
var _has_actor := false
var _previous_feet := Vector3.ZERO
var _trailing_feet := Vector3.ZERO
var _puddle_mask: Texture2D
var _puddle_bounds := Rect2()
var _puddle_spread := 0.0

func set_puddle_mask(texture: Texture2D, bounds: Rect2, spread: float) -> void:
	if texture != _puddle_mask:
		_puddle_mask = texture
		_material.set_shader_parameter("puddle_mask", texture)
	if bounds != _puddle_bounds:
		_puddle_bounds = bounds
		if bounds.has_area():
			_material.set_shader_parameter("puddle_uv", Vector4(bounds.position.x, bounds.position.y,
				1.0 / bounds.size.x, 1.0 / bounds.size.y))
	if not is_equal_approx(spread, _puddle_spread):
		_puddle_spread = spread
		_material.set_shader_parameter("puddle_spread", spread)


func configure(bounds_xz: Rect2, sample_height: Callable, seed_value: int,
		density: float = GrassSettings.DEFAULT_DENSITY, blade_height: float = GrassSettings.DEFAULT_HEIGHT) -> void:
	for patch: MultiMeshInstance3D in _chunks.values():
		if patch != null:
			patch.free()
	_chunks.clear()
	_pending.clear()
	_center = Vector2i.MAX
	_has_actor = false
	_visual_density = -1.0
	top_level = true
	transform = Transform3D.IDENTITY
	_bounds = bounds_xz.abs()
	_sample_height = sample_height
	_seed = seed_value
	_density = clampf(density, 0.0, 32.0)
	_height = clampf(blade_height, 0.0, 0.32)
	_material.shader = SHADER
	var clustered := DIRECTION.enabled()
	_material.set_shader_parameter("clustered", clustered)
	if clustered:
		if reed_mesh == null:
			reed_mesh = make_reeds()
		_profile_mesh = reed_mesh
	else:
		if tuft_mesh == null:
			tuft_mesh = make_tuft()
		_profile_mesh = tuft_mesh


func update_actor(feet: Vector3, delta: float, snow_cover: float = 0.0, wind_strength: float = 1.0) -> void:
	if _density <= 0.0 or _height <= 0.0:
		return
	var density := 1.0 if Engine.is_editor_hint() else float(QUALITY.current().ambient_density)
	if not is_equal_approx(density,_visual_density):
		_visual_density = density
		_visible_radius = 2 if density < .5 else VISIBLE_RADIUS
		for patch: MultiMeshInstance3D in _chunks.values():
			if is_instance_valid(patch):
				patch.hide()
				remove_child(patch)
				patch.queue_free()
		_chunks.clear()
		_pending.clear()
		_center = Vector2i.MAX
	if not _has_actor or _previous_feet.distance_squared_to(feet) > 4.0:
		_trailing_feet = feet
	else:
		_trailing_feet = _trailing_feet.lerp(feet, 1.0 - exp(-8.0 * delta))
	_has_actor = true
	_previous_feet = feet
	_material.set_shader_parameter("actor_feet", feet)
	_material.set_shader_parameter("trailing_feet", _trailing_feet)
	_material.set_shader_parameter("snow_cover", clampf(snow_cover, 0.0, 1.0))
	_material.set_shader_parameter("wind_strength", clampf(wind_strength, 0.0, 3.0))

	var center := Vector2i((Vector2(feet.x, feet.z) / CHUNK_SIZE).floor())
	if center != _center:
		_center = center
		queue_nearby_chunks()
	# Sample in small batches as the actor explores. Revisiting a chunk rebuilds
	# the same tufts, independent of the order other chunks were loaded.
	for i in mini(2, _pending.size()):
		var key: Vector2i = _pending.pop_back()
		_chunks[key] = build_chunk(key)


func queue_nearby_chunks() -> void:
	_pending.clear()
	for key: Vector2i in _chunks.keys():
		if maxi(absi(key.x - _center.x), absi(key.y - _center.y)) > _visible_radius:
			var old := _chunks[key]
			if old != null:
				old.free()
			_chunks.erase(key)
	for z in range(-_visible_radius, _visible_radius + 1):
		for x in range(-_visible_radius, _visible_radius + 1):
			var key := _center + Vector2i(x, z)
			var area := Rect2(Vector2(key) * CHUNK_SIZE, Vector2.ONE * CHUNK_SIZE)
			if not _chunks.has(key) and area.intersects(_bounds):
				_pending.append(key)
	_pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(_center) > b.distance_squared_to(_center))


func build_chunk(key: Vector2i) -> MultiMeshInstance3D:
	var corner := Vector2(key) * CHUNK_SIZE
	var random := RandomNumberGenerator.new()
	random.seed = hash(Vector3i(_seed, key.x, key.y))
	var offset := Vector2(random.randf(), random.randf())
	var transforms: Array[Transform3D] = []
	var desired := _density * CHUNK_SIZE * CHUNK_SIZE
	var count := maxi(1,floori(desired * maxf(.01,_visual_density) + random.randf()))
	for i in count:
		# R2 low-discrepancy points avoid both grid lines and large random gaps.
		var fraction := (offset + i * Vector2(0.75487767, 0.56984029)).posmod(1.0)
		var at := corner + fraction * CHUNK_SIZE
		var yaw := random.randf_range(0.0, TAU)
		var scale_factor := _height * random.randf_range(0.77, 1.16)
		if not _bounds.has_point(at):
			continue
		var floor_y: float = _sample_height.call(at)
		if not is_finite(floor_y):
			continue
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_factor)
		transforms.append(Transform3D(basis, Vector3(at.x - corner.x, floor_y, at.y - corner.y)))
	if transforms.is_empty():
		return null

	var patch := MultiMeshInstance3D.new()
	patch.name = "Grass_%d_%d" % [key.x, key.y]
	patch.position = Vector3(corner.x, 0.0, corner.y)
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.extra_cull_margin = _height
	patch.material_override = _material
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = _profile_mesh
	mesh.instance_count = transforms.size()
	for i in transforms.size():
		mesh.set_instance_transform(i, transforms[i])
	patch.multimesh = mesh
	add_child(patch)
	return patch


## Three slim square stems per root. All rotations, density and gameplay
## sampling are shared with the original interactive grass.
static func make_reeds() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector3(-1,0,-1), Vector3(1,0,-1), Vector3(1,0,1), Vector3(-1,0,1)]
	for stem in 3:
		var direction := Vector3(cos(stem * 2.09), 0, sin(stem * 2.09))
		var base := direction * (0.08 if stem == 0 else 0.21)
		var tip: Vector3 = base + direction * 0.12 + Vector3.UP * [0.71, 0.47, 0.93][stem]
		var radius := 0.066 if stem == 0 else 0.055
		for side in 5:
			var vertices: Array[Vector3] = []
			var normal := Vector3.UP
			if side == 4:
				for p: Vector3 in corners:
					vertices.append(tip + p * radius)
			else:
				var a: Vector3 = corners[side] * radius
				var b: Vector3 = corners[(side + 1) % 4] * radius
				normal = (Vector3.UP * 0.12 + a + b).normalized()
				vertices.assign([base + a, base + b, tip + b, tip + a])
			for i in [0, 1, 2, 0, 2, 3]:
				var p := vertices[i]
				surface.set_normal(normal)
				surface.set_uv(Vector2(stem * 0.5, p.y / tip.y))
				surface.add_vertex(p)
	surface.index()
	return surface.commit()


static func make_tuft() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var angle := i * TAU / 6.0 + 0.23 * sin(float(i + 1))
		var lean := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-lean.z, 0, lean.x)
		var base := lean * (0.10 if i % 2 == 0 else 0.19)
		var height := 0.73 + 0.23 * sin(i * 2.3)
		var curl := side * (0.08 * sin(1.31 + i * 2.8))
		var mid := base + lean * 0.11 + curl * 0.22 + Vector3.UP * height * 0.54
		var tip := base + lean * (0.21 + 0.13 * cos(i * 1.7)) + curl + Vector3.UP * height
		var verts := [base - side * 0.094, base + side * 0.094, mid - side * 0.071, mid + side * 0.071, tip]
		for j: int in [0, 2, 1, 1, 2, 3, 2, 4, 3]:
			var p: Vector3 = verts[j]
			surface.set_uv(Vector2(float(i) / 5.0, p.y / height))
			surface.set_normal((Vector3.UP + lean * 0.24).normalized())
			surface.add_vertex(p)
	surface.index()
	return surface.commit()

extends RefCounted
## Placement adapters. Coordinates in metres, Y up, +Z foreground.
## Parent the entire placement under its stream scope so unload releases it.

const FOOT := preload("res://scripts/hd2d/model_footprint.gd")
const VOX := preload("res://scripts/hd2d/voxel.gd")
const CATALOG := preload("res://scripts/hd2d/regions/catalog.gd")
const PROJECTION := preload("res://scripts/projected_scenery/world_projection.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const LAYOUT := preload("res://scripts/level_layout.gd")
const UNIT := 0.01
static var _pigments: Dictionary[Color, ShaderMaterial] = {}


static func part(parent: Node3D, id: String, at: Vector3, size: Vector3, yaw := 0.0) -> MeshInstance3D:
	var piece := VOX.create(id)
	piece.scale = VOX.fit(id, size)
	piece.rotation.y = yaw
	piece.position = at
	parent.add_child(piece)
	return piece


static func mount(parent: Node3D, projection: PROJECTION, id: String, at: Vector3, height: float,
		yaw := 0.0, width := 0.0, depth := 0.0, tint := Color.WHITE) -> Node3D:
	var anchor := Node3D.new()
	anchor.name = "Voxel_" + id.get_file()
	anchor.position = at
	anchor.rotation.y = yaw
	parent.add_child(anchor, true)
	var model := part(anchor, id, Vector3.ZERO, Vector3(width, height, depth))
	if tint != Color.WHITE:
		if not _pigments.has(tint):
			var ink := VOX.material().duplicate() as ShaderMaterial
			ink.set_shader_parameter("pigment", Color.WHITE.lerp(tint, .34))
			_pigments[tint] = ink
		model.material_override = _pigments[tint]
	if projection:
		projection.register_mesh_group(anchor, VOX.FADE)
	return anchor


## Only low, non-blocking ground cover / distant, unreachable scenery is
## instanced in batches. Occluders always get their own group and shadow.
static func collect(groups: Dictionary, id: String, at: Vector3, height: float, yaw: float) -> void:
	if not groups.has(id):
		groups[id] = []
	var scale := height / maxf(0.0001, VOX.mesh(id).get_aabb().size.y)
	groups[id].append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale), at))


static func flush(parent: Node3D, groups: Dictionary, cell_size := 0.0) -> void:
	for id: String in groups:
		var transforms: Array = groups[id]
		if cell_size <= 0.0 or transforms.size() < 22:
			_batch(parent, id, transforms)
			continue
		# Keep a dense field of reeds or ferns from sharing one enormous
		# bounding box across a streamed chunk and all its shadow cascades.
		var areas := {}
		for transform: Transform3D in transforms:
			var at := transform.origin
			var area := Vector2i(floori(at.x / cell_size), floori(at.z / cell_size))
			if not areas.has(area):
				areas[area] = []
			areas[area].append(transform)
		for area: Vector2i in areas:
			_batch(parent, id, areas[area])


static func _batch(parent: Node3D, id: String, transforms: Array) -> void:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = VOX.mesh(id)
	mesh.instance_count = transforms.size()
	for i in transforms.size():
		mesh.set_instance_transform(i, transforms[i])
	var group := MultiMeshInstance3D.new()
	group.name = "Cluster_" + id.get_file()
	group.multimesh = mesh
	group.material_override = VOX.material()
	group.set_meta("voxel_id", id)
	if id in ["common/fir_far", "common/pine_b", "regions/burnt"] or id in CATALOG.DECK:
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(group, true)


## Reuse the same deterministic model, pivot, yaw and non-uniform scale
## as mount(). The authored flags still own passability and phase rules.
static func solid(source: Dictionary) -> StaticBody2D:
	if source.collision == Vector2.ZERO:
		return null
	var id: String = source.model_id
	var mesh := VOX.mesh(id)
	var body := StaticBody2D.new()
	body.name = "Solid_" + id.get_file()
	body.position = source.position
	body.set_meta(&"voxel_id", id)
	var basis := Basis(Vector3.UP, source.yaw).scaled_local(VOX.fit(id, source.model_size))
	FOOT.mount(body, id, mesh, Transform3D(basis, Vector3.ZERO), 1.0 / UNIT)
	if body.get_child_count() == 0:
		body.free()
		return null
	body.set_meta(&"fixed_model_bounds", FOOT.local_bounds(body))
	if source.role == "crates":
		body.set_meta(&"gate_crossable", true)
	return body


static func field_props(parent: Node3D, projection: PROJECTION, sources: Array, theme: Dictionary,
		seed_value: int, tiles: Array, ring := Vector2.INF) -> void:
	var clusters := {}
	var bounds := Rect2()
	if not tiles.is_empty():
		# LevelLayout tiles arrive in row-major order, including negative chunks.
		bounds = tiles.front().rect.merge(tiles.back().rect)
	var light_density: float = QUALITY.current().light_density
	var density: float = QUALITY.current().ambient_density
	for source: Dictionary in sources:
		var role: String = source.role
		var profile: Dictionary = CATALOG.FIT.get(role, CATALOG.CUSTOM)
		var id: String = source.model_id
		var key: int = source.key
		var at := Vector3(source.position.x, 0.0, source.position.y) * UNIT
		var authored: Vector2 = source.size * UNIT
		var size: Vector3 = source.model_size
		var yaw: float = source.yaw
		if profile.get("low", false):
			var ground := LAYOUT.tile_at(source.position, tiles, bounds)
			var paved := not ground.is_empty() and CATALOG.ground_weights(ground.texture, 0).b > 0.5
			if paved or (ring.is_finite() and ring.distance_squared_to(Vector2(at.x,at.z)) < 3.45 * 3.45):
				# Keep the authored site on the stone, below the event overlay.
				collect(clusters, theme.scatter, at, .009 + .001 * float(key & 3), yaw)
			else:
				collect(clusters, id, at, minf(0.26, size.y), yaw)
			continue
		var anchor := mount(parent, projection, id, at, size.y, yaw, size.x, size.z)
		anchor.set_meta("source_kind", role)
		if profile.has("lantern") and QUALITY.keep(key, light_density):
			light(anchor, size.y * float(profile.lantern))
		# A quiet strip of verge stays against the original solid foot.
		# It never becomes a second gameplay placement.
		if role in ["oak", "sign", "brick", "stele", "fence", "hedge"] and QUALITY.keep(key ^ 577, 0.55 * density):
			var side := -1.0 if key & 1 else 1.0
			var base := at + Vector3(minf(authored.x * 0.21, 0.24) * side, 0.0, 0.125)
			collect(clusters, theme.accent, base, 0.13 + 0.026 * float((key >> 2) & 3), yaw)
	_verge(clusters, tiles, theme, seed_value, density, ring)
	flush(parent, clusters)


static func _verge(groups: Dictionary, tiles: Array, theme: Dictionary, seed_value: int, density: float, ring: Vector2) -> void:
	# A single pass over the tiles owned by this gameplay chunk. Never roll
	# against the moving camera lookup. No new collider or blocking silhouette.
	var flowers: Array = theme.verge
	for tile: Dictionary in tiles:
		var rect: Rect2 = tile.rect
		var key := CATALOG.stamp(seed_value, rect.get_center(), "verge")
		if key & 15 or not QUALITY.keep(key, density):
			continue
		var dye := CATALOG.ground_weights(tile.texture, 0)
		if dye.a > 0.0:
			continue
		var x := float((key >> 5) & 31) / 62.0 + 0.25
		var z := float((key >> 10) & 31) / 62.0 + 0.25
		var p := (rect.position + rect.size * Vector2(x, z)) * UNIT
		if ring.is_finite() and p.distance_squared_to(ring) < 3.43 * 3.43:
			continue
		var at := Vector3(p.x, 0.0, p.y)
		var yaw := float((key >> 15) & 31) * (TAU / 32.0)
		if tile.get("grass", false):
			var id: String = flowers[(key >> 20) % flowers.size()]
			var height := 0.18 + float((key >> 24) & 7) * 0.013
			collect(groups, id, at, height, yaw)
			if key & 16:
				collect(groups, id, at + Vector3.RIGHT.rotated(Vector3.UP, yaw) * 0.125, height * 0.76, yaw + 1.0)
		elif dye.g > 0.1 or (key & 16):
			# Shallow loose stones on the dust. Tops remain below 2D telegraph
			# projection height. The same mesh is used at larger scale in V5.
			var id := "common/rock"
			if not groups.has(id):
				groups[id] = []
			var size := Vector3(0.084 + x * 0.062, 0.011, 0.069) / VOX.mesh(id).get_aabb().size
			groups[id].append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), at))


static func light(parent: Node3D, height: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.name = "LanternPool"
	lamp.position = Vector3(0.0, height, 0.19)
	lamp.light_color = Color("#FFA34E")
	lamp.light_energy = 0.72
	lamp.omni_range = height + 1.0
	lamp.omni_attenuation = 1.35
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 9.0
	lamp.distance_fade_length = 2.7
	lamp.shadow_enabled = false
	parent.add_child(lamp)


static func backdrop(parent: Node3D, field: Rect2, theme: Dictionary, ground: Callable,
		practice: bool, seed_value: int) -> void:
	# No scenic piece inside the finite arena. Leave its southern entrance,
	# skill markers and full centre unobstructed in all camera poses.
	var rng := RandomNumberGenerator.new()
	rng.seed = CATALOG.stamp(seed_value, field.position, "stands")
	var center := field.get_center()
	var landmark: String = "regions/farmhouse" if practice else theme.landmark
	var fence: String = theme.fence[0]
	var far := {}
	for i in range(-6, 7):
		var at := Vector2(center.x + i * 1.32, field.position.y - 0.54)
		var floor_y: float = ground.call(at, field)
		var id: String = fence if i % 3 else ("common/lantern" if practice else theme.marker)
		var h := 0.47 if i % 3 else (1.22 if practice or id == "regions/lamp" else 0.81)
		mount(parent, null, id, Vector3(at.x, floor_y - 0.02, at.y), h,
				rng.randf_range(-0.07, 0.07), 1.3 if i % 3 else 0.0)
		var edging: String = theme.accent if posmod(i,3) != 1 else theme.verge[posmod(i,theme.verge.size())]
		collect(far, edging, Vector3(at.x + .21 + .075 * sin(i*4.), floor_y, at.y + .24),
				.19 + .046*cos(i*5.), -.26 + .43*sin(i*2.))
	if not practice:
		for side in [-1, 1]:
			var accent: Array = theme.stands[0 if side < 0 else 1]
			var at := Vector2(center.x + side * 2.33, field.position.y - 1.07)
			var floor_y: float = ground.call(at + Vector2(0,.34), field)
			var box := VOX.mesh(accent[0]).get_aabb()
			var depth := minf(.61, box.size.z * accent[1] / box.size.y)
			var display := mount(parent, null, accent[0], Vector3(at.x, floor_y - .02, at.y),
					accent[1], -.075 * side, 0., depth)
			if accent[0] in ["regions/rose_arbor", "regions/votives"] and QUALITY.current().light_density > 0.6:
				light(display, accent[1] * .58)
			# Plants grow at the foot of the enclosure, not through the flags.
			for j in range(4):
				var p := Vector3(at.x + side * (.43 + .15*j), floor_y, field.position.y - .23)
				collect(far, theme.accent if j%2 else theme.verge[0], p, .14 + .045*j, side*.4*j)
	for i in range(-2, 3):
		var at := Vector2(center.x + i * 3.35, field.position.y - 1.72 - absf(i) * 0.19)
		if not practice and i == 0 and theme.surface == 1:
			at.y -= .65 # The torn canopy projects further than the other facades.
		var id: String = landmark if i % 2 == 0 else theme.oak[posmod(i, theme.oak.size())]
		var height := rng.randf_range(2.55, 3.05) if i % 2 == 0 else rng.randf_range(2.0, 2.7)
		if absi(i) == 2:
			id = theme.wings[0 if i < 0 else 1]
			height *= 0.58 if id in ["regions/brick", "regions/ruin"] else 0.89
		var yaw := i * -0.073
		var floor_y: float = ground.call(at, field)
		if i % 2 == 0:
			# The visible front corners can lie several steps below the centre
			# on the two outer banks. Set the footing into the lowest tread.
			var box := VOX.mesh(id).get_aabb()
			for offset in [box.position.x, box.get_center().x, box.end.x]:
				var foot := Vector2(offset, box.end.z).rotated(-yaw) * height / box.size.y
				floor_y = minf(floor_y, ground.call(at + foot, field))
		mount(parent, null, id, Vector3(at.x, floor_y - 0.033, at.y), height, yaw)
	for side in [-1, 1]:
		for i in range(-3, 4):
			var at := Vector2(center.x + (field.size.x * 0.5 + 0.48) * side, center.y + i * 1.17)
			var floor_y: float = ground.call(at, field)
			mount(parent, null, fence, Vector3(at.x, floor_y - 0.02, at.y), 0.49, PI * 0.5, 1.16)
			var x := at.x + float(side) * 0.95
			collect(far, "common/fir_far", Vector3(x, floor_y - 0.1, at.y), rng.randf_range(1.32, 2.82), 0.5 * i)
	for row in 4:
		for column in 18:
			var at := Vector2(center.x + (column - 8) * 1.48, field.position.y - 3.33 - row * 1.47)
			at += Vector2(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.4, 0.4))
			var floor_y: float = ground.call(at, field)
			collect(far, "common/fir_far", Vector3(at.x, floor_y - 0.14, at.y), rng.randf_range(1.46, 3.46), column)
	# Break up the exposed stair treads behind the stands. All pieces are
	# outside the walkable rectangle, resting on the actual snapped height.
	for row in 2:
		for i in range(-10, 11):
			var at := Vector2(center.x + i * .91 + .31 * row, field.position.y - 2.20 - row * 1.57)
			var key := CATALOG.stamp(seed_value, at / UNIT, "hillside")
			if (key & 3) == 0 or (row == 0 and absf(at.x-center.x) < 1.7):
				continue
			var at_y: float = minf(ground.call(at, field), ground.call(at+Vector2(0,.29),field))
			var id := "common/bush" if theme.surface != 1 and (key & 4) else "common/rock"
			collect(far, id, Vector3(at.x,at_y-.053,at.y), .40 + .055*float((key>>4)&7), i*.71)
			if (key & 256) and row == 0:
				var base := at + Vector2(-.21,.11)
				collect(far, theme.accent, Vector3(base.x,ground.call(base,field)-.025,base.y), .30, i*.32)
	flush(parent, far)

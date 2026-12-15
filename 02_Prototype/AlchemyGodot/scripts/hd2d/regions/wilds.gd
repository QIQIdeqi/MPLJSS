extends RefCounted
## Adapt the final V5 masks. All positions below are chunk-local metres.

const PROPS := preload("res://scripts/hd2d/regions/props.gd")
const CATALOG := preload("res://scripts/hd2d/regions/catalog.gd")
const SURFACE := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
const PROJECTION := preload("res://scripts/projected_scenery/world_projection.gd")
const FIELD := preload("res://shaders/hd2d/regions_field.gdshader")
const RELIEF := preload("res://scripts/hd2d/regions/relief.gd")


static func grass_floor(at: Vector2, grid: Dictionary, wet: PackedFloat32Array,
		paths: PackedFloat32Array, unit: float) -> float:
	var world := at / unit
	var cell := Vector2i(((world - grid.origin) / grid.cell_size).floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= grid.size.x or cell.y >= grid.size.y:
		return NAN
	var i: int = cell.x + cell.y * grid.size.x
	if not grid.open[i] or wet[i] > 0.15 or paths[i] > 0.23 or (grid.has("bridge") and grid.bridge[i]):
		return NAN
	# Deterministic glades between the denser patches of meadow.
	var growth := sin(1.43 * at.x + at.y) + sin(2.2 * at.y - at.x * 0.3) + cos(3.0*at.x - 1.9*at.y)
	if growth < -1.18:
		return NAN
	return SURFACE.sample_grid(grid, world) * unit - 0.004


static func shore(groups: Dictionary, data: PackedVector3Array, biome: String) -> void:
	var density: float = PROPS.QUALITY.current().ambient_density
	for i in range(0, data.size(), 2):
		var root := data[i]
		var style := data[i+1]
		if not PROPS.QUALITY.keep(hash(root),density):
			continue
		var height := 0.136 + 0.017 * style.y
		var water := style.x > 0.0
		var id := "common/rock" if style.y < 4.0 else "common/bush"
		if water:
			if style.y >= 4.0:
				id = "regions/reed"
				height *= 1.57
			else:
				# Long stone banks would cantilever into the ravine or cross
				# the bridge. A single low boulder fits the sampled shelf.
				height *= 0.86
		elif style.y == 4.0:
			id = "regions/fern"
		PROPS.collect(groups, id, root, height, style.z)
		if style.y < 2.0 or (style.y > 6.0 and not water):
			var plant := "common/foxglove" if biome in ["valley", "maze"] else "common/flowers"
			PROPS.collect(groups, plant, root + Vector3(0.07,0.035,0), height*1.3, -style.z)


static func trail(anchor: Node3D, projection: PROJECTION, kind: String, bounds: Vector2,
		floor_at: Callable, key: int) -> bool:
	if not CATALOG.TRAIL.has(kind):
		return false
	var recipe: Dictionary = CATALOG.TRAIL[kind]
	var crates := kind == "crate_stack"
	var count := maxi(1, roundi(bounds.x / recipe.length))
	var rows := maxi(1, roundi(bounds.y / recipe.length)) if crates else 1
	var span := bounds / Vector2(count, rows)
	var width := span.x * (0.94 if crates else 1.0)
	var depth := span.y * (0.57 if kind == "fence" else 0.94)
	for row in rows:
		for col in count:
			var center := (Vector2(col, row) + Vector2.ONE * 0.5) * span - bounds * 0.5
			var base: float = floor_at.call(center.x, center.y)
			var at := Vector3(center.x, base, center.y)
			var bits := hash([key, row, col])
			var height: float = recipe.height
			if crates:
				height = minf(height, minf(span.x, span.y))
			elif kind == "stump":
				height *= 0.76 + 0.07 * float(bits & 3)
			var size := Vector3(width, height, depth)
			PROPS.part(anchor, recipe.id, at, size, PI if bits & 4 else 0.0)
			if crates and ((bits & 1) or (row == 0 and col == key % count)):
				PROPS.part(anchor, recipe.id, at + Vector3.UP * height, size * 0.85, 0.06)
	# One transition, including every plank or stacked crate at this anchor.
	projection.register_mesh_group(anchor, PROPS.VOX.FADE)
	return true


## One entry per transverse plank. Z stores its width in cells. Keep this
## query pure so editor tooling can audit both rotated crossing footprints.
static func bridge_spans(grid: Dictionary, along: Vector2i) -> Array[Vector3i]:
	var spans: Array[Vector3i] = []
	var deck: PackedByteArray = grid.bridge
	var across := Vector2i(along.y, along.x)
	var row: int = across.x + across.y * grid.size.x
	var limit: int = grid.size.x if across.x else grid.size.y
	for i in deck.size():
		if not deck[i]:
			continue
		var cell := Vector2i(i % grid.size.x, i / grid.size.x)
		var begin := cell.x * across.x + cell.y * across.y
		if begin > 0 and deck[i - row]:
			continue
		var span := 1
		while begin + span < limit and deck[i + row * span]:
			span += 1
		spans.append(Vector3i(cell.x, cell.y, span))
	return spans


## Worker-safe. Store panel dimensions in metres and defer the conversion
## to shared mesh coordinates until the first visible frame of the chunk.
static func prepare(chunk: Dictionary, wet: PackedFloat32Array, unit: float, paths: PackedFloat32Array) -> Dictionary:
	var result := RELIEF.prepare(chunk, wet, unit)
	var low: bool = not result.ford.is_empty()
	var grid: Dictionary = result.ford if low else chunk.grid
	if low or chunk.get("canyon", false):
		result.crossing = _crossing(grid, chunk.bridge_axis, unit, low, chunk.seed)
	result.clumps = _clumps(chunk, grid, wet, paths, unit)
	return result


## One scatter pass on the worker. Store metres and a small style code;
## the main thread only submits retained instances to the chunk's batches.
static func _clumps(chunk: Dictionary, grid: Dictionary, wet: PackedFloat32Array,
		paths: PackedFloat32Array, unit: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	var seeds := PackedVector2Array()
	var size: Vector2i = grid.size
	var start: Vector2 = chunk.get("start",grid.origin+Vector2(size)*grid.cell_size*0.5)
	var rng := RandomNumberGenerator.new()
	rng.seed = CATALOG.stamp(chunk.seed, grid.origin, "meadow-clumps")
	if chunk.biome == "plain":
		for d in [Vector2(-194,-54), Vector2(104,-158), Vector2(-243,144), Vector2(246,171),
				Vector2(-385,-154), Vector2(-136,219), Vector2(-76,-239)]:
			seeds.append(start-grid.origin+d)
	for group: Dictionary in chunk.get("dressing_clusters",[]):
		seeds.append(group.center-grid.origin + Vector2.from_angle(rng.randf()*TAU)*85.0)
	# Stratified pockets prevent a dense part of the map from consuming
	# the entire budget. Each has a low rosette core, buds and loose flint.
	for z in 7:
		for x in 7:
			seeds.append((Vector2(x,z)+Vector2(rng.randf(),rng.randf())) * Vector2(size) * (grid.cell_size/7.0))
	var deck: PackedByteArray = grid.get("bridge",PackedByteArray())
	var walk: PackedByteArray = grid.open
	var edge := Rect2(Vector2.ZERO,Vector2(size)*grid.cell_size).grow(-35.0)
	var obstacles: Array[Rect2] = []
	for prop: Dictionary in chunk.get("dressing_props",[]):
		obstacles.append(prop.bounds.grow(18.0))
	for site: Dictionary in chunk.get("sites",[]):
		obstacles.append(Rect2(site.position-Vector2.ONE*85.0,Vector2.ONE*170.0))
	for core in seeds:
		var key := CATALOG.stamp(chunk.seed,grid.origin+core,"leaf")
		var spin := (key & 255) * TAU/256.0
		for j in 5:
			var p := core + Vector2.from_angle(spin+j*2.4) * (10.0+j*10.5)
			if not edge.has_point(p):
				continue
			var cell := Vector2i((p / grid.cell_size).floor())
			var i := cell.x + cell.y*size.x
			if not walk[i] or wet[i] > 0.10 or paths[i] > 0.18 or (not deck.is_empty() and deck[i]):
				continue
			var at: Vector2 = p + grid.origin
			var skip := at.distance_squared_to(start) < 64.0*64.0
			for rect in obstacles:
				if rect.has_point(at):
					skip = true
					break
			if skip:
				continue
			var style := hash(Vector2i(key,j))
			var index := 0
			if j == 0:
				index = 4 if key & 4 else 0
			elif j == 1 or j == 3:
				index = (1 if key & 8 else 2) if key & 2 else 3
			var h := 0.116 + 0.012 * (style & 7)
			if index == 3:
				h *= 0.53
			var floor_y := SURFACE.sample_grid(grid,at) * unit
			points.append(Vector3(p.x*unit, floor_y-0.015, p.y*unit))
			points.append(Vector3(index,h,((style>>5)&127)*TAU/128.0))
			if points.size() >= CATALOG.COVER_LIMIT * 2:
				return points
	return points


static func understory(groups: Dictionary, data: PackedVector3Array) -> void:
	var density: float = PROPS.QUALITY.current().ambient_density
	for i in range(0,data.size(),2):
		var base := data[i]
		if PROPS.QUALITY.keep(hash(base),density):
			var style := data[i+1]
			PROPS.collect(groups,CATALOG.GROUND_COVER[int(style.x)],base,style.y,style.z)


static func _crossing(grid: Dictionary, along: Vector2i, unit: float, low: bool, seed_value: int) -> Dictionary:
	var gorge: PackedByteArray = grid.gorge
	var across := Vector2i(along.y, along.x)
	var row: int = across.x + across.y * grid.size.x
	var step: float = grid.cell_size * unit
	var yaw := PI * 0.5 if along.x else 0.0
	var runs := {}
	var transforms := []
	var timber := PackedByteArray()
	# Each transverse board ends exactly at the last deck pixel, including
	# the two differently sized crossings, in either stream orientation.
	for plank: Vector3i in bridge_spans(grid, along):
		var cell := Vector2i(plank.x, plank.y)
		var i: int = cell.x + cell.y * grid.size.x
		var span := plank.z
		var mid := Vector2(cell) + Vector2.ONE * 0.5 + Vector2(across) * (span - 1) * 0.5
		var plank_key := CATALOG.stamp(seed_value,grid.origin + mid*grid.cell_size,"sleeper")
		if low:
			# Valley paths grade across the river as well as along it. A full
			# rigid board would cut through that slope at one bank.
			var count := ceili(span / 3.0)
			var width := float(span) / count
			var left := -span*0.5
			for section in count:
				var cut := hash(Vector2i(plank_key,section))
				var jitter := (float(cut & 63)/63.0 - 0.5) * 0.48 if section+1 < count else 0.0
				var right := (section+1)*width - span*0.5 + jitter
				var center := mid + Vector2(across) * ((left+right)*0.5)
				transforms.append(_ford_panel(grid,center,along,right-left,unit))
				timber.append((cut >> 8) % (CATALOG.DECK.size()*2))
				left = right
		else:
			var at := _deck_point(grid, mid, unit)
			var scale := Vector3(span * step, 1.0, step)
			transforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scale), at))
			timber.append((plank_key >> 8) % (CATALOG.DECK.size()*2))
		for side: int in [-1, 1]:
			var adjacent := i + row * (-1 if side < 0 else span)
			if adjacent >= 0 and adjacent < gorge.size() and gorge[adjacent]:
				var edge := cell.x * across.x + cell.y * across.y + (0 if side < 0 else span)
				var key := Vector2i(edge, side)
				if not runs.has(key):
					runs[key] = []
				runs[key].append(cell.x * along.x + cell.y * along.y)
	return {"panels":transforms, "timber":timber, "runs":runs, "axis":along, "low":low}


static func bridge(host: Node3D, projection: PROJECTION, grid: Dictionary, plan: Dictionary, unit: float) -> void:
	var along: Vector2i = plan.axis
	var across := Vector2i(along.y, along.x)
	var low: bool = plan.low
	var yaw := PI * 0.5 if along.x else 0.0
	var step: float = grid.cell_size * unit
	var root := Node3D.new()
	root.name = "CausewayTimbers" if low else "HighBridgeTimbers"
	host.add_child(root)
	var runs: Dictionary = plan.runs
	var batches := {}
	var model := PROPS.VOX.mesh("regions/deck").get_aabb().size
	var fit := Basis.from_scale(Vector3(1.0 / model.x, 1.0, 1.0 / model.z))
	var reversed := fit * Basis.from_scale(Vector3(-1,1,-1))
	for i in plan.panels.size():
		var panel: Transform3D = plan.panels[i]
		var variant: int = plan.timber[i]
		var id: String = CATALOG.DECK[variant >> 1]
		if not batches.has(id):
			batches[id] = []
		batches[id].append(Transform3D(panel.basis * (reversed if variant & 1 else fit), panel.origin))
	PROPS.flush(root, batches)
	# Never span an open bank with a rail. Only continuous runs with gorge
	# on the other side may carry a truss, and its posts sit outside the deck.
	for key: Vector2i in runs:
		var cells: Array = runs[key]
		var begin := 0
		while begin < cells.size():
			var end := begin + 1
			while end < cells.size() and cells[end] == cells[end - 1] + 1:
				end += 1
			if end - begin > 1:
				var start: Vector2 = Vector2(along) * cells[begin] + Vector2(across) * (key.x + key.y * 0.109 / step)
				_truss(root, projection, grid, start, Vector2(along), end - begin, yaw, unit, low)
			begin = end


static func _deck_point(grid: Dictionary, cell: Vector2, unit: float) -> Vector3:
	var p: Vector2 = cell * grid.cell_size
	var h := SURFACE.sample_grid(grid, grid.origin + p)
	return Vector3(p.x, h, p.y) * unit + Vector3.UP * 0.0025


static func _ford_panel(grid: Dictionary, center: Vector2, along: Vector2i,
		width: float, unit: float) -> Transform3D:
	# Fit the two local horizontal axes to the terrain, preserving their XZ
	# footprint exactly. Choose the least lift covering all nine samples.
	var u := Vector2(along)
	var v := u.orthogonal() * width
	var du := _deck_point(grid, center + u*0.5, unit) - _deck_point(grid, center - u*0.5, unit)
	var dv := _deck_point(grid, center + v*0.5, unit) - _deck_point(grid, center - v*0.5, unit)
	var at := _deck_point(grid, center, unit)
	for i: float in [-0.5, 0.0, 0.5]:
		for j: float in [-0.5, 0.0, 0.5]:
			var probe := _deck_point(grid, center + i*u + j*v, unit)
			at.y = maxf(at.y, probe.y - i * du.y - j * dv.y)
	return Transform3D(Basis(dv, Vector3.UP, du), at)


static func _truss(root: Node3D, projection: PROJECTION, grid: Dictionary, start: Vector2,
		along: Vector2, length: int, yaw: float, unit: float, low: bool) -> void:
	var rail := Node3D.new()
	rail.name = "BridgeRail"
	root.add_child(rail, true)
	var sections := maxi(1, roundi(length * 0.25))
	var span := (length - 0.7) / sections
	var length_m: float = span * grid.cell_size * unit
	rail.position = _deck_point(grid, start + along * 0.35, unit)
	for i in sections + 1:
		var point := start + along * (0.35 + span * i)
		var column := _deck_point(grid, point, unit) - rail.position
		var post := PROPS.part(rail, "regions/post", column, Vector3.ZERO, yaw)
		if i == 0 or i == sections:
			# End stones follow the *outside* of a guarded span. Their narrow
			# footprint leaves the entire deck and every open exit clear.
			PROPS.part(rail,"regions/abutment",column,Vector3(0.206,0.0,0.25),yaw)
		if low:
			post.scale.y *= 0.61
		if not low and rail.position.y + column.y > -0.005:
			# The two crossings are at different absolute heights. Sleeve the
			# high deck's piles down to the bed without stretching the cap.
			PROPS.part(rail, "regions/post", column + Vector3.DOWN * 2.54, Vector3.ZERO, yaw)
		if i < sections:
			var joint := _deck_point(grid, point + along * span * 0.5, unit) - rail.position
			var beam := PROPS.part(rail, "regions/rail", joint, Vector3(0.0, 0.0, length_m), yaw)
			if low:
				var rise := _deck_point(grid, point + along * span, unit).y - rail.position.y - column.y
				var axes := beam.basis
				axes.y *= 0.61
				axes.z.y = rise / beam.get_aabb().size.z
				beam.basis = axes
				beam.position.y = column.y + rise * 0.5
	projection.register_mesh_group(rail, PROPS.VOX.FADE)


## The three hunter chambers use the gate's pre-existing identity. Keep
## walkable bounds, the retreat point, combat and portal placement untouched.
static func arena(root: Node3D, size: Vector2, identity: int) -> void:
	var realm := posmod(identity, 3)
	var image := Image.create_empty(1, 1, false, Image.FORMAT_RGBAH)
	image.fill(Color(0, 0, 1, 0))
	var ground := MeshInstance3D.new()
	ground.name = "RiftCourt"
	var field := Rect2(-size*0.5, size)
	ground.mesh = RELIEF.arena(field, 16.0, 0.50, _rim)
	var mat := ShaderMaterial.new()
	mat.shader = FIELD
	mat.set_shader_parameter("tile_lookup", ImageTexture.create_from_image(image))
	mat.set_shader_parameter("region", [2, 4, 3][realm])
	mat.set_shader_parameter("arena", true)
	mat.set_shader_parameter("arena_center", Vector2(root.position.x, root.position.z))
	ground.material_override = mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.position.y = -0.004
	root.add_child(ground)
	var monument: String = ["regions/elder", "regions/gate", "regions/belfry"][realm]
	var colonnade: String = ["common/bank", "regions/brick", "regions/balustrade"][realm]
	var backdrop: String = ["common/fir_far", "regions/burnt", "common/pine_b"][realm]
	var verge: String = ["common/foxglove", "regions/dry", "regions/lavender"][realm]
	var far := {}
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	PROPS.mount(root, null, monument, Vector3(0.0, 0.0, -hz - 2.16), 3.48)
	for i in range(-7, 8):
		var x := i * 1.14
		if absf(x) < hx:
			PROPS.mount(root, null, colonnade, Vector3(x, 0, -hz-0.35), 0.55, 0.0, 1.14, 0.44)
			PROPS.collect(far, verge, Vector3(x + 0.18, 0, -hz-0.10), 0.21, i * 0.33)
		for j in 3:
			var h := 1.88 + float(hash([i, j, realm]) & 15) * 0.142
			var at := Vector3(x + 0.31 * j, 0, -hz - 3.10 - j * 1.28)
			at.y = RELIEF.arena_height(Vector2(at.x, at.z), field, 16.0, 0.50, _rim) - 0.075
			PROPS.collect(far, backdrop, at, h, i * 0.45)
	for side: int in [-1, 1]:
		for i in range(-3, 4):
			var z := i * 1.12
			PROPS.mount(root, null, colonnade, Vector3(side*(hx+0.34), 0, z), 0.51, PI*0.5, 1.12, 0.40)
			PROPS.collect(far, backdrop, Vector3(side*(hx+1.55), 0, z), 2.25, 0.46*i)
			if i in [-3, 0, 3]:
				var pillar := PROPS.mount(root, null, "regions/beacon", Vector3(side*(hx+0.40), 0, z), 1.69)
				PROPS.light(pillar, 1.42)
		for i in 4:
			PROPS.collect(far, "common/bank", Vector3(side*(1.74 + i*1.05), 0, hz+0.51), 0.35, 0.08*i)
	PROPS.flush(root, far)


static func _rim(at: Vector2, field: Rect2) -> float:
	var ridge := maxf(absf(at.x) - field.size.x*0.5, -at.y - field.size.y*0.5)
	return smoothstep(1.22, 7.3, ridge) * (3.3 + 0.71*sin(at.x*1.21) + 0.40*cos(at.y*1.65))

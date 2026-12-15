extends RefCounted
## Exposed faces of a height field. No box nodes, colliders, scene resources or
## random draws in prepare(). Both the worker and the synchronous entry use it.
const BOUNDARY := preload("res://scripts/expedition_rebuild/natural_boundary_v5.gd")
const CATALOG := preload("res://scripts/hd2d/regions/catalog.gd")
const ROCK_SHADER := preload("res://shaders/hd2d/regions_relief.gdshader")
const HEIGHT_STEP := 0.16

var _size: Vector2i
var _step: float
var _origin := Vector2.ZERO
var _levels := PackedFloat32Array()
var _type := PackedByteArray()
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()


static func prepare(chunk: Dictionary, wet: PackedFloat32Array, unit: float) -> Dictionary:
	var mask := BOUNDARY.voxel_mask(chunk, wet, unit)
	var builder := new()
	builder._size = chunk.grid.size
	builder._step = chunk.grid.cell_size * unit
	builder._type = mask.art_types
	builder._wild_heights(chunk, mask.distance, unit)
	var posts := builder._outposts(chunk, mask)
	builder._shelves(chunk, mask, posts)
	var arrays := builder._shell()
	var ford := ford_grid(chunk, wet)
	return {"groves": mask.groves, "levels": builder._levels, "surface": arrays, "ford":ford,
			"posts":posts, "biome":chunk.biome, "span": Vector2(builder._size) * builder._step,
			"verge":builder._verge(chunk, wet, unit, ford)}


func _outposts(chunk: Dictionary, mask: Dictionary) -> Array:
	if not CATALOG.OUTPOSTS.has(chunk.biome):
		return []
	var grid: Dictionary = chunk.grid
	var targets := PackedVector2Array()
	if chunk.get("major_event", false) and not chunk.sites.is_empty():
		var site: Dictionary = chunk.sites[0]
		targets.append((site.position - grid.origin) / grid.cell_size)
		for pad: Vector2 in site.get("placements", []):
			targets.append((pad - grid.origin) / grid.cell_size)
	elif chunk.biome == "fishbone":
		# Intersections, caravan bays and side routes rotate with the generator.
		targets.append(Vector2(_size) * 0.5)
		for route: Dictionary in chunk.paths:
			var points: PackedVector2Array = route.points
			if points.size() >= 5 and targets.size() < 5:
				var middle := floori(points.size() / 2.0)
				targets.append((points[middle] - grid.origin) / grid.cell_size)
	if targets.is_empty():
		return []
	var occupied := PackedVector2Array()
	for i in range(0, mask.groves.size(), 2):
		var root: Vector3 = mask.groves[i]
		occupied.append(Vector2(root.x, root.z) / _step)
	var cells := PackedVector2Array()
	var depth: PackedByteArray = mask.distance
	for z in range(5, _size.y - 5):
		for x in range(5, _size.x - 5):
			var index := x + z * _size.x
			if depth[index] != 4 or _type[index] != BOUNDARY.ROCK:
				continue
			# With a Manhattan depth of four only the four corners of the
			# footprint could still reach an open cell. Reject those too.
			if _clear_plinth(index):
				cells.append(Vector2(x, z))
	var assets: Array = CATALOG.OUTPOSTS[chunk.biome]
	var posts := []
	for target in targets:
		for n in assets.size():
			var offset: Vector2 = assets[n][2]
			var desired: Vector2 = target + offset
			var best := 17.0 * 17.0
			var picked := Vector2.INF
			for cell in cells:
				var d := cell.distance_squared_to(desired)
				if d >= best:
					continue
				var free := true
				for other in occupied:
					if other.distance_squared_to(cell) < 39.0:
						free = false
						break
				if free:
					picked = cell
					best = d
			if not picked.is_finite():
				continue
			occupied.append(picked)
			# Level only the inaccessible rock cap. Every foot sits on the
			# visible top shell and every navigable sample remains untouched.
			var index := int(picked.x) + int(picked.y) * _size.x
			var base := _levels[index]
			for dz in range(-2,3):
				for dx in range(-2,3):
					_levels[index + dx + dz * _size.x] = base
			var p := picked + Vector2.ONE * 0.5
			var key := CATALOG.stamp(chunk.seed, grid.origin + p*grid.cell_size, "outpost")
			var at := Vector3(p.x*_step, base - 0.012, p.y*_step)
			var asset := _distinct_stop(assets[n], Vector2i(picked), posts)
			posts.append({"model":asset[0], "size":asset[1], "at":at,
					"cell":Vector2i(picked), "yaw":(float(key & 31)/31.0 - 0.5) * 0.105})
	return posts


func _shelves(chunk: Dictionary, mask: Dictionary, posts: Array) -> void:
	# Sparse copses and lost walls occupy only inaccessible rock. Reuse
	# outpost clearances and the same grouped occlusion registration.
	var occupied := PackedVector2Array()
	for post: Dictionary in posts:
		occupied.append(Vector2(post.cell))
	for i in range(0,mask.groves.size(),2):
		var foot: Vector3 = mask.groves[i]
		occupied.append(Vector2(foot.x,foot.z)/_step)
	var seed_value := hash([chunk.seed,chunk.grid.origin,"sealed-shelf"])
	var built := 0
	var depth: PackedByteArray = mask.distance
	var ruins: bool = chunk.biome in ["fishbone","three_yards","reinforcement_keep"]
	var gate: Dictionary = chunk.get("boss_gate",{})
	var gate_cell := Vector2i.ZERO
	var attempts := 0
	if not gate.is_empty():
		gate_cell = Vector2i(((gate.position-chunk.grid.origin)/chunk.grid.cell_size).floor())
		attempts = 12
	# Scan in a fixed permutation to spread the limited set across the
	# entire chunk even when its first rows are solid rock.
	for n in range(-attempts,144):
		var k := posmod(n*53+seed_value,144)
		var stamp := hash(Vector2i(seed_value,k))
		var p := Vector2i(5+(k%12)*9+(stamp&3),5+(k/12)*9+((stamp>>3)&3))
		if n < 0:
			p = gate_cell+Vector2i((Vector2.from_angle(n*2.4)*float(10+(stamp&7))).round())
		if p.x < 4 or p.y < 4 or p.x >= _size.x-4 or p.y >= _size.y-4:
			continue
		var i := p.x+p.y*_size.x
		if depth[i] < 4 or not _clear_plinth(i):
			continue
		var clear := true
		for other in occupied:
			if Vector2(p).distance_squared_to(other) < 56.0:
				clear = false
				break
		if not clear:
			continue
		var base := _levels[i]
		for dz in range(-2,3):
			for dx in range(-2,3):
				_levels[i + dx + dz * _size.x] = base
		var at := Vector3((p.x+0.5)*_step,base-0.012,(p.y+0.5)*_step)
		var wall := ruins and n >= 0 and (stamp >> 8) % 3 == 0
		var model: String = (CATALOG.CAP_RUINS if wall else CATALOG.CAP_TREES)[(stamp>>11)%3]
		var size := Vector3(0.89,0.48,0.48) if wall else Vector3(0.0,1.04,0.0)
		size.y += float((stamp>>14)&7) * (0.031 if wall else 0.061)
		var yaw := float((stamp>>18)&31) * (0.004 if wall else 0.195)
		if wall and stamp&128:
			yaw += PI*0.5
		posts.append({"model":model, "size":size, "at":at, "cell":p, "yaw":yaw, "shelf":stamp})
		occupied.append(Vector2(p))
		built += 1
		if built == CATALOG.CAP_LIMIT:
			break


func _distinct_stop(spec: Array, at: Vector2i, posts: Array) -> Array:
	if not CATALOG.POST_VARIANTS.has(spec[0]):
		return spec
	var nearby := {}
	for post: Dictionary in posts:
		if at.distance_squared_to(post.cell) < 26 * 26:
			nearby[post.model] = true
	if nearby.has(spec[0]):
		for variant: Array in CATALOG.POST_VARIANTS[spec[0]]:
			if not nearby.has(variant[0]):
				return variant
	return spec


func _clear_plinth(index: int) -> bool:
	for dz in range(-2,3):
		for dx in range(-2,3):
			if _type[index + dx + dz*_size.x] != BOUNDARY.ROCK:
				return false
	return true


## The low crossing has a causeway path, not a canyon bridge. Derive a
## presentation-only deck from its real, rotated width and final wet banks.
## Never change the navigation grid or place a rail over a legal exit.
static func ford_grid(chunk: Dictionary, wet: PackedFloat32Array) -> Dictionary:
	if chunk.get("canyon", false) or chunk.get("biome", "") != "valley":
		return {}
	var grid: Dictionary = chunk.grid
	var size: Vector2i = grid.size
	var along: Vector2i = chunk.bridge_axis
	var across := Vector2i(along.y, along.x)
	var stride := across.x + across.y * size.x
	var floor_mask: PackedByteArray = grid.open
	var deck := PackedByteArray()
	var river := PackedByteArray()
	deck.resize(floor_mask.size())
	river.resize(floor_mask.size())
	var mapped := false
	for path: Dictionary in chunk.paths:
		if path.get("kind") != "causeway" or path.points.size() < 2 or path.widths.is_empty():
			continue
		var a: Vector2 = path.points[0]
		var b: Vector2 = path.points[1]
		var center := Vector2i(((a.lerp(b, 0.5) - grid.origin) / grid.cell_size).floor())
		var radius := floori(a.distance_to(b) * 0.5 / grid.cell_size)
		var half := floori(float(path.widths[0]) * 0.5 / grid.cell_size)
		var first := radius + 1
		var last := -radius - 1
		for u in range(-radius, radius + 1):
			var p := center + along * u
			for sign_: int in [-1, 1]:
				var bank := p + across * sign_ * (half + 1)
				if not Rect2i(Vector2i.ZERO, size).has_point(bank):
					continue
				var i := bank.x + bank.y * size.x
				if not floor_mask[i] and wet[i] > 0.22:
					river[i] = 1
					first = mini(first, u)
					last = maxi(last, u)
		if last < first:
			continue
		for u in range(first - 1, last + 2):
			var p := center + along * u
			if not Rect2i(Vector2i.ZERO, size).has_point(p - across * half) or not Rect2i(Vector2i.ZERO, size).has_point(p + across * half):
				continue
			var midpoint := p.x + p.y * size.x
			for v in range(-half, half + 1):
				var i := midpoint + v * stride
				if floor_mask[i]:
					deck[i] = 1
					mapped = true
	if not mapped:
		return {}
	var result := grid.duplicate()
	result.bridge = deck
	result.gorge = river
	return result


func _verge(chunk: Dictionary, wet: PackedFloat32Array, unit: float, ford: Dictionary) -> PackedVector3Array:
	# Closed-side edge samples only. The second point packs water, style
	# and angle for deferred instancing, with no rendering RIDs on workers.
	var result := PackedVector3Array()
	var grid: Dictionary = chunk.grid
	var walk: PackedByteArray = grid.open
	var deck: PackedByteArray = ford.get("bridge", grid.get("bridge", PackedByteArray()))
	var seed_value := hash([chunk.seed, grid.origin, "bank-verge"])
	for z in range(2, _size.y - 2):
		for x in range(2, _size.x - 2):
			var i := x + z * _size.x
			if walk[i] or (not _type[i] and wet[i] < 0.28):
				continue
			var water := _type[i] == BOUNDARY.GORGE or wet[i] >= 0.28
			var key := hash(Vector2i(i, seed_value))
			var patch := hash(Vector2i(x / 4,z / 4)+Vector2i(seed_value,0))
			if not water and _type[i] == BOUNDARY.ROOTS:
				# Small ferns break up the flat closed forest floor. Keep the
				# sparse understorey inside the cell and out of open lanes.
				var strip := walk[i-1] or walk[i+1] or walk[i-_size.x] or walk[i+_size.x]
				if key % (4 if strip else 17) == 0 and (strip or (patch&3) != 0):
					var angle := float((key >> 10) & 31)*TAU/32.0
					var foot := Vector2(x+.5,z+.5)*_step + Vector2.from_angle(angle)*.047
					result.append(Vector3(foot.x, _levels[i]-.035, foot.y))
					result.append(Vector3(0.0, 4 if key&64 else 5, angle))
				continue
			var cliff := _type[i] == BOUNDARY.GORGE
			if cliff and key % 4:
				continue
			if not cliff and key % (2 if water else 7) and (not water or (patch&3) != 0):
				continue
			for d: Vector2i in BOUNDARY.CARDINAL:
				var j := i + d.x + d.y * _size.x
				if not walk[j] or (not deck.is_empty() and deck[j]):
					continue
				if water and not deck.is_empty() and (deck[j-1] or deck[j+1] or deck[j-_size.x] or deck[j+_size.x]):
					continue
				var p := Vector2(x+0.5, z+0.5) * _step
				var y := _levels[i]
				if water:
					# Keep the bank irregular while staying on the supporting
					# shelf. High gorges cannot grow reeds in mid-air.
					var apron := 0.74 if cliff else 0.23 + float(key&7)*0.05
					p += Vector2(d) * _step * apron
					p += Vector2(d).orthogonal() * _step * (float((key>>4)&7)*0.064-0.22)
					y = BOUNDARY.SURFACE.sample_grid(grid, grid.origin + p / unit) * unit
				result.append(Vector3(p.x, y-0.045, p.y))
				var style := (key >> 7) & 7
				if cliff:
					style = style % 3
				elif water and (patch&3) == 0:
					style = maxi(style,4)
				result.append(Vector3(float(water), style, float((key >> 13) & 31)*TAU/32.0))
				break
	return result


func _wild_heights(chunk: Dictionary, depth: PackedByteArray, unit: float) -> void:
	var elevation: PackedFloat32Array = chunk.grid.get("height_px", PackedFloat32Array())
	var origin: Vector2 = chunk.grid.origin / chunk.grid.cell_size
	var scale: float = BOUNDARY.PROFILES.get("canyon" if chunk.get("canyon", false) else chunk.biome, BOUNDARY.PROFILES.plain)[0]
	_levels.resize(_type.size())
	for z in _size.y:
		for x in _size.x:
			var i := x + z * _size.x
			var ground := elevation[i] * unit if not elevation.is_empty() else 0.0
			match _type[i]:
				0:
					_levels[i] = ground - 0.06
				BOUNDARY.GORGE:
					_levels[i] = -2.13
				BOUNDARY.ROOTS:
					# Sub-centimetre differences used to expose a thin vertical
					# face on every cell. Merge the litter into shallow ledges.
					_levels[i] = roundf(ground / .065) * .065 + .074
				BOUNDARY.BANK:
					_levels[i] = ground + 0.056
				_:
					# A border has the same height rule on both sides even when
					# the adjacent biome hasn't been generated yet.
					var edge := mini(mini(x, _size.x - x - 1), mini(z, _size.y - z - 1))
					var blend := smoothstep(0.0, 5.0, float(edge))
					var p := origin + Vector2(x, z)
					# Continuous strata produce plateaux instead of isolated
					# stepped squares on every adjacent cell.
					var large := 0.5+0.28*sin(p.x*0.43+p.y*0.17)+0.22*cos(p.y*0.48-p.x*0.28)
					var small := 0.5+0.5*sin(p.x*1.26+p.y*0.66)
					var rise := (0.12 + minf(0.9, depth[i] * 0.109)) * (0.85 + large * 0.33)
					rise += small * 0.044
					var h := lerpf(0.56, rise * scale, blend)
					# Snap the absolute cap, preserving gameplay heights on all
					# open cells. Consecutive equal caps collapse to one quad.
					_levels[i] = roundf((ground + h) / 0.085) * 0.085


## The finite arenas keep the old mountain silhouette, sampled at voxel centres.
static func arena(field: Rect2, margin: float, step: float, sample: Callable) -> ArrayMesh:
	var builder := new()
	var area := field.grow(margin)
	builder._size = Vector2i((area.size / step).ceil())
	builder._step = step
	builder._origin = area.position
	var count: int = builder._size.x * builder._size.y
	builder._levels.resize(count)
	builder._type.resize(count)
	builder._type.fill(BOUNDARY.ROCK)
	for z in builder._size.y:
		for x in builder._size.x:
			var p := area.position + (Vector2(x,z) + Vector2.ONE * 0.5) * step
			builder._levels[x + builder._size.x * z] = arena_height(p, field, margin, step, sample)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, builder._shell())
	return mesh


static func arena_height(p: Vector2, field: Rect2, margin: float, step: float, sample: Callable) -> float:
	var origin := field.position - Vector2.ONE * margin
	var cell := ((p - origin) / step).floor() + Vector2.ONE * 0.5
	var h: float = sample.call(origin + cell * step, field)
	return roundf(h / HEIGHT_STEP) * HEIGHT_STEP


func _shell() -> Array:
	# Merge equal top runs. Only a neighbour lower than the current cell
	# receives a side face. At an exterior seam both chunks seal downwards.
	for z in _size.y:
		var x := 0
		while x < _size.x:
			var i := x + z * _size.x
			if not _type[i]:
				x += 1
				continue
			var begin := x
			var h := _levels[i]
			while x < _size.x and _levels[x + z * _size.x] == h and _type[x + z * _size.x] == _type[i]:
				_sides(x, z, x + z * _size.x, h)
				x += 1
			var a := Vector3(_origin.x + begin * _step, h, _origin.y + z * _step)
			var u := Vector3.RIGHT * ((x - begin) * _step)
			var v := Vector3.BACK * _step
			_face(a, a+u, a+u+v, a+v, Vector3.UP, _type[i])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_INDEX] = _indices
	return arrays


func _sides(x: int, z: int, i: int, h: float) -> void:
	var a := Vector3(_origin.x + x * _step, h, _origin.y + z * _step)
	var b := a + Vector3.RIGHT * _step
	var c := b + Vector3.BACK * _step
	var d := a + Vector3.BACK * _step
	_side(a,b, Vector3.FORWARD, i, i - _size.x if z > 0 else -1)
	_side(b,c, Vector3.RIGHT, i, i + 1 if x + 1 < _size.x else -1)
	_side(c,d, Vector3.BACK, i, i + _size.x if z + 1 < _size.y else -1)
	_side(d,a, Vector3.LEFT, i, i - 1 if x > 0 else -1)


func _side(a: Vector3, b: Vector3, normal: Vector3, i: int, neighbour: int) -> void:
	var low := _levels[neighbour] if neighbour >= 0 else -1.25
	if neighbour >= 0 and not _type[neighbour] and _type[i] != BOUNDARY.GORGE:
		# Cover the lower edge of a sloping neighbour, not just its centre.
		low -= 0.12
	var delta := a.y - low
	if delta > 0.0001:
		var down := Vector3.DOWN * delta
		_face(a, a+down, b+down, b, normal, _type[i])
	elif _type[i] == BOUNDARY.GORGE and neighbour >= 0 and not _type[neighbour]:
		# The open bank is rendered by the walkable surface, never a rock cell.
		var up := Vector3.UP * (low - a.y + 0.058)
		_face(a, a+up, b+up, b, -normal, BOUNDARY.GORGE)


func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, kind: int) -> void:
	var first := _vertices.size()
	_vertices.append(a)
	_vertices.append(b)
	_vertices.append(c)
	_vertices.append(d)
	for i in 4:
		_normals.append(normal)
		_uv.append(Vector2(float(kind), float(int(i == 0 or i == 3))))
	_indices.append(first)
	_indices.append(first+1)
	_indices.append(first+2)
	_indices.append(first)
	_indices.append(first+2)
	_indices.append(first+3)


static func mount(parent: Node3D, data: Dictionary, coverage: float) -> ShaderMaterial:
	var arrays: Array = data.surface
	if arrays[Mesh.ARRAY_VERTEX].is_empty():
		return null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var rock := MeshInstance3D.new()
	rock.name = "VoxelEscarpment"
	rock.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = ROCK_SHADER
	material.set_shader_parameter("occluded_coverage", coverage)
	material.set_shader_parameter("chunk_size", data.span)
	material.set_shader_parameter("chunk_origin", Vector2(parent.position.x, parent.position.z))
	material.set_shader_parameter("district", {"fishbone":1, "three_yards":2, "reinforcement_keep":3}.get(data.biome, 0))
	rock.material_override = material
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(rock)
	# The body of the terrain is continuous. A local sightline cut must
	# never change the silhouette casting onto the traversable floor.
	var shadow := MeshInstance3D.new()
	shadow.name = "StableShadow"
	shadow.mesh = mesh
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	rock.add_child(shadow)
	return material

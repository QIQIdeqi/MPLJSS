extends RefCounted
## Deterministic roadside preference on the final collision mask. One instance per
## chunk build. No player state, event rolls, or new streaming requests here.

const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const REACH := 900.0
const MIN_PAD := 192.0
const VERSION := "route-sites-v1"

var _width: int
var _cell: float
var _origin: Vector2
var _prefix: PackedInt32Array
var _distance := PackedByteArray()
var _exit := PackedInt32Array()
var _owned: Array[Vector2i] = []
var _chunk: Dictionary
var _key_seed: int


func arrange(chunk: Dictionary, options: Array[Dictionary], prefix: PackedInt32Array, major_edges: Array[Vector2i]) -> void:
	if chunk.sites.is_empty():
		return
	_chunk = chunk
	_origin = chunk.grid.origin
	_width = chunk.grid.size.x
	_cell = chunk.grid.cell_size
	_prefix = prefix
	var key: Vector2i = chunk.key
	var seed_: int = hash([VERSION, chunk.seed, chunk.get("campaign_region", "")])
	_key_seed = hash([seed_, key])
	# Same horizontal direction for every three rows, vertical for three columns.
	# Opposite sides of a seam cannot both point to it, regardless of load order.
	_owned.append(Vector2i.LEFT if hash([seed_, "x", floori(key.y / 3.0)]) & 1 else Vector2i.RIGHT)
	_owned.append(Vector2i.UP if hash([seed_, "y", floori(key.x / 3.0)]) & 1 else Vector2i.DOWN)
	for d in major_edges:
		if not _owned.has(d):
			_owned.append(d)
	_map_openings()
	var preferred := {}
	var farther := {}
	for candidate in options:
		_consider(candidate.position, candidate, preferred, farther)
	if preferred.is_empty() and farther.is_empty():
		# At most eight alternate samples. Keep a seam's center lane clear.
		var sampled := {}
		for d: Vector2i in _owned.slice(0, 2):
			var seam: Dictionary = chunk.seams[d]
			var side := Vector2i(-d.y, d.x)
			for depth: int in [22, 28]:
				for offset: int in [-6, 6]:
					var q := _shoulder(seam.cell - d * depth + side * offset, d, sampled)
					if q.x < 0:
						continue
					sampled[q] = true
					_consider(_origin + (Vector2(q) + Vector2.ONE * .5) * _cell, {}, preferred, farther)
	var pool := farther if preferred.is_empty() else preferred
	if pool.is_empty():
		return
	# Draw an exit first, so a wide plain cannot outvote a narrow pass.
	var edges := pool.keys()
	var direction: Vector2i = edges[posmod(_key_seed, edges.size())]
	var bag: Array = pool[direction]
	var total := 0
	for entry: Dictionary in bag:
		total += int(entry.weight)
	var roll := posmod(hash([_key_seed, chunk.seams[direction].token]), total)
	for entry: Dictionary in bag:
		roll -= int(entry.weight)
		if roll < 0:
			chunk.sites[entry.index] = entry.site
			return


# Snap each of the eight shoulder samples onto a nearby clear pad. A post or
# a corner on the exact sample must not disqualify an otherwise open roadside.
func _shoulder(aim: Vector2i, dir: Vector2i, sampled: Dictionary) -> Vector2i:
	var best := Vector2i(-1,-1)
	var cost := 1000
	for dy in range(-5,6):
		for dx in range(-5,6):
			var p := aim + Vector2i(dx,dy)
			if sampled.has(p) or not _clear(p.x,p.y,9):
				continue
			var i := p.y * _width + p.x
			var distance := (float(_distance[i]) - .5) * _cell
			if distance < 480.0 or distance > REACH or DIRS[floori(float(_exit[i])/(_width*_width))] != dir:
				continue
			var score := dx*dx + dy*dy + (0 if _clear(p.x,p.y,12) else 51)
			if score < cost:
				cost = score
				best = p
	return best

func _index(world: Vector2) -> int:
	var p := Vector2i(((world - _origin) / _cell).floor())
	return p.y * _width + p.x


func _clear(x: int, y: int, r: int) -> bool:
	if x < r or y < r or x + r >= _width or y + r >= _width:
		return false
	var n := _width + 1
	var a := (y - r) * n + x - r
	var b := (y + r + 1) * n + x - r
	var offset := 2 * r + 1
	return _prefix[a] + _prefix[b + offset] == _prefix[a + offset] + _prefix[b]


func _map_openings() -> void:
	# A single four-neighbour flood from the whole width of each opening. Work
	# stops at 900 px. A 5x5 footprint keeps a 96px lane through every turn.
	# A source is two cells inside the seam. Its center is 2.5 cells from it.
	var count := _width * _width
	_distance.resize(count)
	_exit.resize(count)
	var queue := PackedInt32Array()
	queue.resize(count)
	var tail := 0
	for k in DIRS.size():
		var dir: Vector2i = DIRS[k]
		var seam: Dictionary = _chunk.seams[dir]
		var tangent := Vector2i(-dir.y, dir.x)
		var half := (int(seam.width_cells) >> 1) - 2
		for offset in range(-half, half + 1):
			var p: Vector2i = seam.cell + tangent * offset - dir * 2
			if not _clear(p.x, p.y, 2):
				continue
			var i := p.y * _width + p.x
			_exit[i] = k * count + i
			_distance[i] = 3
			queue[tail] = i
			tail += 1
	var head := 0
	var steps := [-1, 1, -_width, _width]
	var last := floori(REACH / _cell + .5)
	while head < tail:
		var i := queue[head]
		head += 1
		if _distance[i] >= last:
			break
		for step: int in steps:
			var j := i + step
			if _distance[j] != 0 or not _clear(j % _width, floori(float(j) / _width), 2):
				continue
			_distance[j] = _distance[i] + 1
			_exit[j] = _exit[i]
			queue[tail] = j
			tail += 1


func _consider(at: Vector2, authored: Dictionary, preferred: Dictionary, farther: Dictionary) -> void:
	var i := _index(at)
	var x := i % _width
	var y := floori(float(i) / _width)
	if x < 10 or y < 10 or x >= _width - 10 or y >= _width - 10:
		return
	var distance := (float(_distance[i]) - .5) * _cell
	if distance < 480.0 or distance > REACH:
		return
	var count := _width * _width
	var d: Vector2i = DIRS[floori(float(_exit[i]) / count)]
	if not _owned.has(d):
		return
	var source := _exit[i] % count
	var cell := Vector2i(source % _width, floori(float(source) / _width))
	var exit := _origin + (Vector2(cell) + Vector2.ONE * .5 + Vector2(d) * 2.5) * _cell
	var index := -1
	for k in _chunk.sites.size():
		if _chunk.sites[k].position == at:
			index = k
			break
	var move := index < 0
	var radius := float(authored.get("radius", MIN_PAD))
	if move:
		# Use the dressed mask, including fence ends. A square at least nine
		# cells deep also clears the configured event reserves and prop margin.
		var r := 9
		if not _clear(x, y, r):
			return
		while r < 14 and _clear(x, y, r + 1):
			r += 1
		radius = float(r) * _cell
		for prop: Dictionary in _chunk.dressing_props:
			var rect: Rect2 = prop.bounds
			if at.distance_to(at.clamp(rect.position, rect.end)) <= radius + 20.0:
				return
		index = _replacement(at, radius)
		if index < 0:
			return
	# A clear 192px radius provides a ring at r=132, with 48px clearance
	# on either side. This bypass stays completely outside the 72px F disc.
	if radius < MIN_PAD or at.distance_to(_chunk.start) < 238.0:
		return
	for boss: Vector2 in _chunk.boss_candidates:
		if at.distance_to(boss) < maxf(420.0, radius + 110.0):
			return
	for pack: Dictionary in _chunk.combat_sites:
		if at.distance_to(pack.position) < (radius + float(pack.radius) if move else 140.0):
			return
	var site: Dictionary = _chunk.sites[index].duplicate()
	if move:
		site.route_original = {"position":site.position, "radius":site.radius, "profile":site.profile}
		site.position = at
		site.radius = radius
	site.route_dir = d
	site.route_exit = exit
	site.route_distance = distance
	var weight := 1
	var side := _side_distance(at, d)
	if side >= 96.0 and side <= 192.0:
		weight *= 2
	# Reward an uninterrupted vista toward the opening beyond the clear pad.
	var ahead := at.direction_to(exit)
	if _clear_at(at + ahead * (radius + 60)) and _clear_at(at + ahead * (radius + 120)):
		weight *= 2
	for k in _chunk.sites.size():
		if k != index and _distance[_index(_chunk.sites[k].position)] == 0:
			weight *= 2
			break
	var group := preferred if distance <= 720.0 else farther
	var bag: Array = group.get_or_add(d, [])
	bag.append({"site":site, "index":index, "weight":weight})


func _clear_at(at: Vector2) -> bool:
	var pos := Vector2i(((at - _origin) / _cell).floor())
	return _clear(pos.x, pos.y, 1)


func _side_distance(at: Vector2, d: Vector2i) -> float:
	var closest := INF
	for path: Dictionary in _chunk.paths:
		var points: PackedVector2Array = path.points
		for i in range(1, points.size()):
			var p := Geometry2D.get_closest_point_to_segment(at, points[i - 1], points[i])
			closest = minf(closest, at.distance_to(p))
	if closest == INF:
		closest = absf((at - Vector2(_chunk.seams[d].position)).dot(Vector2(-d.y, d.x)))
	return closest


func _replacement(at: Vector2, radius: float) -> int:
	# Preserve a deep branch, the authored profile, registration order and
	# the reserved original position for the event planner's safety fallback.
	var interior := 0
	for site: Dictionary in _chunk.sites:
		interior += int(_distance[_index(site.position)] == 0)
	var best := -1
	var score := INF
	for i in _chunk.sites.size():
		var old: Dictionary = _chunk.sites[i]
		if interior == 1 and _distance[_index(old.position)] == 0:
			continue
		if radius < minf(288.0, float(old.radius)):
			continue
		var free := true
		for j in _chunk.sites.size():
			if i != j and at.distance_to(_chunk.sites[j].position) < 400.0:
				free = false
				break
		var cost := at.distance_squared_to(old.position)
		if free and cost < score:
			score = cost
			best = i
	return best

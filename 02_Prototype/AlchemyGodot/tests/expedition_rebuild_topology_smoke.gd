extends SceneTree
## Geometry, real-layout connectivity, and gate reachability (no render deps).
const T := preload("res://scripts/expedition_rebuild/topology_v3.gd")
const DIRS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var _checks := 0
var _errors := 0
var _variants := {}
var _fingerprints := {}


func _initialize() -> void:
	var seeds: Array[int] = []
	for seed in range(-6,24):
		seeds.append(seed)
	for seed in [26, 27, 28, 171, 9021, 20261206, 4294967297]:
		seeds.append(seed)
	for seed: int in seeds:
		_run_seed(seed)
	_check(_variants.size() == 3 and _fingerprints.size() == seeds.size(), 0,
		"three different connector graphs and a different physical mask for every sampled seed")
	print("expedition_rebuild_topology_smoke: %d/%d checks, %d seeds" % [_checks - _errors, _checks, seeds.size()])
	quit(0 if _errors == 0 else 1)


func _run_seed(seed: int) -> void:
	var m := T.generate(seed)
	_fingerprints[hash(m.grid.open)] = true
	var graph := PackedStringArray()
	for path: Dictionary in m.paths:
		graph.append("%s/%s" % [path.a,path.b])
	var signature := ";".join(graph)
	if _variants.has(m.variant):
		_check(_variants[m.variant] == signature, seed, "same reportable recipe retains semantic edge IDs")
	_variants[m.variant] = signature
	if seed in [-6, 0, 1, 2, 9021, 20261206, 4294967297]:
		_check(m == T.generate(seed), seed, "same seed reproduces the entire manifest")
	var grid: Dictionary = m.grid
	var area_index := {}
	var gate_index := {}
	var sections := {}
	for section: Dictionary in m.sections:
		sections[section.id] = section
	for a: Dictionary in m.areas:
		area_index[a.id] = a
		_check((sections[a.section].bounds as Rect2).encloses(a.rect) and a.rect.has_point(a.center) 				and T.point_walkable(m,a.center,11.0), seed,"valid authored landmark: " + a.id)
		if a.section == "surface":
			var area_coverage: float = float(a.cells.size()) * pow(grid.cell_size,2.0) / a.rect.get_area()
			_check(area_coverage < 0.91 and a.cells.size() > 350,
				seed, "surface POI is large and genuinely nonrectangular: " + a.id)
	_check(m.paths.size() >= 32, seed, "meaningful routes were generated, including every authored branch")
	_check(sections.surface.areas.size() == 6 and sections.dungeon_mill.areas.size() >= 7 		and sections.dungeon_crypt.areas.size() >= 7 and sections.dungeon_hall.areas.size() >= 4
		and m.elites.size() >= 6, seed, "6 major POIs, 2 large dungeons, short dungeon, 6 elite anchors")
	var report := _label_components(grid)
	_check(report.count == sections.size(),seed,"exactly seven physical components, no orphan floor islands")
	var seen_components := {}
	for section: Dictionary in m.sections:
		var first: Dictionary = area_index[section.areas[0]]
		var component := _component_at(report.ids,grid,first.center)
		_check(component > 0 and not seen_components.has(component),seed,"section not physically mixed: " + section.id)
		seen_components[component] = true
		var curves := 0
		for path: Dictionary in m.paths:
			if path.section != section.id:
				continue
			var points: PackedVector2Array = path.points
			var widths: PackedFloat32Array = path.widths
			var bend_count := 0
			for i in points.size():
				if i > 1 and not (points[i]-points[i-1]).is_equal_approx(points[i-1]-points[i-2]):
					bend_count += 1
			if bend_count >= 3:
				curves += 1
			var all_legal := points.size() == widths.size() and points.size() > 0 and widths[0] > 0
			for point: Vector2 in points:
				all_legal = all_legal and _component_at(report.ids,grid,point) == component
			_check(all_legal,seed,"every planned centerline point is part of its physical section: %s/%s" % [path.a,path.b])
		if section.kind == "surface":
			_check(curves >= 4,seed,"most surface routes bend in response to terrain and layout")
		for id: String in section.areas:
			var a: Dictionary = area_index[id]
			_check(_component_at(report.ids,grid,a.center) == component,seed,"section connects all its authored areas: " + id)
	for gate: Dictionary in m.gates:
		gate_index[gate.id] = gate
	var boss_count := 0
	var sections_linked := {}
	for gate: Dictionary in m.gates:
		var from: Dictionary = area_index[gate.area]
		var to: Dictionary = area_index[gate.target]
		var reverse: Dictionary = gate_index[gate.pair_id]
		_check(reverse.target == gate.area and reverse.area == gate.target and reverse.pair_id == gate.id 			and gate.position != reverse.arrival and gate.arrival.distance_to(reverse.position) >= 88.0,
			seed, "portal pairing and safe arrival: " + gate.id)
		_check(from.section != to.section and from.rect.has_point(gate.position) and to.rect.has_point(gate.arrival) 			and T.point_walkable(m,gate.position,10.0) and T.point_walkable(m,gate.arrival,10.0),
			seed, "legal cross-component endpoints: " + gate.id)
		if not sections_linked.has(from.section):
			sections_linked[from.section] = []
		sections_linked[from.section].append(to.section)
		if gate.kind == "boss":
			boss_count += 1
			_check(to.kind == "arena" and gate.arrival.distance_to(to.center) >= 110.0,seed,"boss is not on the arrival anchor")
	_check(boss_count == 3, seed, "three boss encounters")
	var logical := _reachable_sections(sections_linked)
	_check(logical.size() == sections.size(),seed,"all seven physical components reachable through authored gates")
	_check(gate_index.dungeon_mill_entry.area != gate_index.dungeon_mill_exit.target 		and gate_index.dungeon_mill_entry.target != gate_index.dungeon_mill_exit.area,
		seed, "mill route connects two different surface POIs through distinct entrances")
	for elite: Dictionary in m.elites:
		var a: Dictionary = area_index[elite.area]
		_check(T.point_walkable(m,elite.position,16.0) and a.rect.has_point(elite.position),
			seed, "elite marker is inside terrain: " + elite.id)
	var nav := T.build_navigation(m)
	if seed in [26,27,28]:
		_check_mill_bank_choices(seed,m,area_index,nav)
	for section: Dictionary in m.sections:
		var first: Dictionary = area_index[section.areas[0]]
		for id: String in section.areas:
			var a: Dictionary = area_index[id]
			var route := T.find_path(nav, first.center, a.center)
			_check(_circle_can_follow(m, route), seed,
				"real 14 px foot circle fits all along the route from section entry: " + id)
	for gate: Dictionary in m.gates:
		var from: Dictionary = area_index[gate.area]
		var to: Dictionary = area_index[gate.target]
		var path := T.find_path(nav,from.center,gate.position)
		_check(_circle_can_follow(m, path) and T.find_path(nav,from.center,to.center).is_empty(),
			seed,"A* walks to portal but never through it: " + gate.id)
	_check_floor_rects(seed,m)


func _check_mill_bank_choices(seed: int, m: Dictionary, areas: Dictionary, nav: AStarGrid2D) -> void:
	var first: Vector2 = areas.mill_entry.center
	var last: Vector2 = areas.mill_foundry.center
	var slice_y := 47
	var high: Array[Vector2i] = []
	var low: Array[Vector2i] = []
	for x in range(168,241):
		var id := Vector2i(x,slice_y)
		if nav.is_point_solid(id):
			continue
		if x < 206:
			high.append(id)
		else:
			low.append(id)
	_check(not high.is_empty() and low.size() > high.size() + 1
		and not T.point_walkable(m,Vector2(206.5,47.5)*m.grid.cell_size),
		seed,"real solid caisson splits narrower high bank from wider low bank")
	for id: Vector2i in high:
		nav.set_point_solid(id,true)
	_check(_circle_can_follow(m,T.find_path(nav,first,last)),seed,"low bank alone still reaches the downstream landing")
	for id: Vector2i in high:
		nav.set_point_solid(id,false)
	for id: Vector2i in low:
		nav.set_point_solid(id,true)
	_check(_circle_can_follow(m,T.find_path(nav,first,last)),seed,"high bank alone still reaches the downstream landing")
	for id: Vector2i in high:
		nav.set_point_solid(id,true)
	_check(T.find_path(nav,first,last).is_empty(),seed,"blocking both banks stops traversal; there is no hidden crossing through the wheel caisson")
	for id: Vector2i in high + low:
		nav.set_point_solid(id,false)


func _circle_can_follow(m: Dictionary, route: PackedVector2Array) -> bool:
	if route.is_empty():
		return false
	for i in route.size():
		if not T.point_walkable(m, route[i], 16.0):
			return false
		if i == 0:
			continue
		for t in [0.25, 0.5, 0.75]:
			if not T.point_walkable(m, route[i - 1].lerp(route[i], t), 16.0):
				return false
	return true


func _check_floor_rects(seed: int, m: Dictionary) -> void:
	var size: Vector2i = m.grid.size
	var count := PackedByteArray()
	count.resize(size.x * size.y)
	var cell := float(m.grid.cell_size)
	for rect: Rect2 in m.walkable:
		var start := Vector2i(rect.position / cell)
		var finish := Vector2i(rect.end / cell)
		for y in range(start.y,finish.y):
			for x in range(start.x,finish.x):
				count[y*size.x+x] += 1
	_check(count == m.grid.open,seed,"floor rectangles are exactly the mask, with no overlaps or holes")


func _reachable_sections(edges: Dictionary) -> Dictionary:
	var queue := ["surface"]
	var seen := {"surface":true}
	while not queue.is_empty():
		var at: String = queue.pop_back()
		for new_section: String in edges.get(at,[]):
			if seen.has(new_section):
				continue
			seen[new_section] = true
			queue.append(new_section)
	return seen


func _component_at(ids: PackedInt32Array, grid: Dictionary, p: Vector2) -> int:
	var at := Vector2i((p / float(grid.cell_size)).floor())
	return ids[at.y * grid.size.x + at.x]


func _label_components(grid: Dictionary) -> Dictionary:
	var size: Vector2i = grid.size
	var mask: PackedByteArray = grid.open
	var report := PackedInt32Array()
	report.resize(mask.size())
	var mark := 0
	for i in mask.size():
		if mask[i] == 0 or report[i] != 0:
			continue
		mark += 1
		var queue: Array[int] = [i]
		report[i] = mark
		while not queue.is_empty():
			var index: int = queue.pop_back()
			var at := Vector2i(index % size.x, floori(float(index)/float(size.x)))
			for d: Vector2i in DIRS:
				var p := at + d
				if p.x < 0 or p.y < 0 or p.x >= size.x or p.y >= size.y:
					continue
				var other := p.y*size.x+p.x
				if mask[other] != 0 and report[other] == 0:
					report[other] = mark
					queue.append(other)
	return {"ids":report,"count":mark}


func _check(passed: bool, seed: int, explanation: String) -> void:
	_checks += 1
	if passed:
		return
	_errors += 1
	push_error("Seed %d: %s" % [seed,explanation])

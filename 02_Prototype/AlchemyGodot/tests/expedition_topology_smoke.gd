extends SceneTree
## Standalone geometry / determinism tests for the expedition lab.
const TOPOLOGY := preload("res://scripts/expedition_lab/topology.gd")

var errors := 0
var checks := 0


func _initialize() -> void:
	var seeds: Array[int] = []
	for seed in range(-15, 48):
		seeds.append(seed)
	seeds.append(20261206)
	seeds.append(4294967297)
	var variants := {}
	for seed: int in seeds:
		var map := TOPOLOGY.generate(seed)
		_check(map == TOPOLOGY.generate(seed), seed, "same seed produces exactly the same topology")
		_check(map.bounds == TOPOLOGY.BOUNDS and seed == map.seed, seed, "public bounds and seed metadata")
		var road_keys: Array[String] = []
		for road: Dictionary in map.roads:
			road_keys.append("%s:%s" % [road.a, road.b])
		variants[map.variant] = ";".join(road_keys)
		_check_map(seed, map)
	var signatures: Array = variants.values()
	_check(variants.size() == 3 and signatures[0] != signatures[1] and signatures[1] != signatures[2] 		and signatures[0] != signatures[2], 0, "all three topology variants have different road graphs")
	print("expedition_topology_smoke: %d/%d checks, %d seeds, %d variants" % [checks - errors, checks, seeds.size(), variants.size()])
	quit(0 if errors == 0 else 1)


func _check_map(seed: int, map: Dictionary) -> void:
	var areas := {}
	var gates := {}
	var arena_ids: Array[String] = []
	var main_count := 0
	for area: Dictionary in map.areas:
		_check(not areas.has(area.id) and map.bounds.encloses(area.rect) and area.rect.has_point(area.center), seed, "valid area " + area.id)
		areas[area.id] = area
		if area.kind == "arena":
			arena_ids.append(area.id)
		else:
			main_count += 1
	_check(main_count >= 6 and arena_ids.size() == 3 and map.elites.size() == 3, seed, "area and elite counts")
	_check(map.roads.size() >= main_count, seed, "every variant contains at least one loop")
	for road: Dictionary in map.roads:
		var rect: Rect2 = road.rect
		_check(map.bounds.encloses(rect) and rect.get_area() > 0.0 			and rect.intersection(areas[road.a].rect).get_area() > 0.0 			and rect.intersection(areas[road.b].rect).get_area() > 0.0 			and not arena_ids.has(road.a) and not arena_ids.has(road.b),
			seed, "road physically joins two main regions: %s/%s" % [road.a, road.b])
	for obstacle: Rect2 in map.obstacles:
		_check(map.bounds.encloses(obstacle) and not TOPOLOGY.point_walkable(map, obstacle.get_center()),
			seed, "solid obstacles exclude navigation")
	for gate: Dictionary in map.gates:
		gates[gate.id] = gate
		_check(TOPOLOGY.point_walkable(map, gate.position, 14.0) 			and TOPOLOGY.point_walkable(map, gate.arrival, 14.0) 			and areas[gate.area].rect.has_point(gate.position) 			and areas[gate.target].rect.has_point(gate.arrival),
			seed, "legal source/arrival: " + gate.id)
	_check(gates.size() == 6, seed, "three unique Boss gates plus paired return doors")
	var nav := TOPOLOGY.build_navigation(map)
	for area: Dictionary in map.areas:
		if area.kind == "arena":
			_check(TOPOLOGY.find_path(nav, map.start, area.center).is_empty(),
				seed, "arena must not be physically connected to world: " + area.id)
		else:
			var path := TOPOLOGY.find_path(nav, map.start, area.center)
			_check(_path_on_floor(map, path) and path.size() <= 150, seed, "world area reachable on a short legal path: " + area.id)
	for gate: Dictionary in map.gates:
		var pair: Dictionary = gates[gate.pair_id]
		_check(pair.pair_id == gate.id and pair.area == gate.target and pair.target == gate.area 			and gate.arrival.distance_to(pair.position) >= 108.0 and pair.kind != gate.kind,
			seed, "two-way logical gate, away from retrigger: " + gate.id)
		var path := TOPOLOGY.find_path(nav, areas[gate.area].center, gate.position)
		_check(_path_on_floor(map, path), seed, "gate reachable from own component: " + gate.id)
		if gate.kind == "boss":
			_check(gate.arrival.distance_to(areas[gate.target].center) >= 135.0,
				seed, "arrival is not on top of the Boss spawn: " + gate.id)
			_check(_path_on_floor(map, TOPOLOGY.find_path(nav, map.start, gate.position)),
				seed, "gate reachable from world start: " + gate.id)
	for i in arena_ids.size():
		for j in range(i + 1, arena_ids.size()):
			_check(TOPOLOGY.find_path(nav, areas[arena_ids[i]].center, areas[arena_ids[j]].center).is_empty(),
				seed, "arenas also are physically disconnected from each other")
	for elite: Dictionary in map.elites:
		_check(areas[elite.area].rect.has_point(elite.position) 			and TOPOLOGY.point_walkable(map, elite.position, 28.0) 			and _path_on_floor(map, TOPOLOGY.find_path(nav, map.start, elite.position)),
			seed, "elite reachable and spawn footprint clear: " + elite.id)


func _path_on_floor(map: Dictionary, path: PackedVector2Array) -> bool:
	if path.is_empty():
		return false
	for i in path.size():
		if not TOPOLOGY.point_walkable(map, path[i], 9.0):
			return false
		if i == 0:
			continue
		for alpha in [0.25, 0.50, 0.75]:
			if not TOPOLOGY.point_walkable(map, path[i - 1].lerp(path[i], alpha), 9.0):
				return false
	return true


func _check(result: bool, seed: int, description: String) -> void:
	checks += 1
	if not result:
		errors += 1
		push_error("Seed %d: %s" % [seed, description])

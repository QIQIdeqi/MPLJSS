extends RefCounted
## Reads the same navigation as ordinary pursuit. No chunk requests, gate
## discovery, terrain generation or secondary route grid in the spawn path.
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const REPLAN := 120.0
const LOOK_AHEAD := 12
const GATE_BUFFER := 200.0
var axis := Vector2.ZERO
var next_key := Vector2i.ZERO
var gate := Vector2.INF
var _from := Vector2.INF
var _home := Vector2i.ZERO


func update(field: Node, key: Vector2i, hero: Vector2, heading: Vector2) -> void:
	var target := Vector2.INF
	for mark: Dictionary in field.seen_bosses.values():
		var point: Vector2 = mark.position
		if point.distance_squared_to(hero) < target.distance_squared_to(hero):
			target = point
	if gate == target and key == _home and _from.distance_squared_to(hero) < REPLAN ** 2:
		return
	gate = target
	axis = Vector2.ZERO
	next_key = key
	_home = key
	var grid: AStarGrid2D = field._chunk_nav.get(key, {}).get(8.0)
	if not grid:
		_from = Vector2.INF
		return
	_from = hero
	var space: SPACE = field._chunk_space[key]
	var start := space.point_cell(hero)
	if not grid.is_in_boundsv(start):
		return
	if gate.is_finite() and field.chunk_at(gate) == key:
		axis = _approach(grid, start, space.point_cell(gate), hero)
		return
	# Rank the four shared openings. For a remote gate only use a step
	# that reduces chunk distance. Without a gate, prefer an unexplored
	# neighbour in the direction of travel, then the outward frontier.
	var choices: Array[Vector3] = []
	var seams: Dictionary = field.chunks[key].get("seams", {})
	for direction: Vector2i in seams:
		var adjacent := key + direction
		var exit: Vector2 = seams[direction].position
		var score := hero.distance_to(exit) - heading.dot(hero.direction_to(exit)) * 700.0
		if gate.is_finite():
			var destination: Vector2i = field.chunk_at(gate)
			if adjacent.distance_squared_to(destination) >= key.distance_squared_to(destination):
				continue
			score += exit.distance_to(gate)
		else:
			if field.encounter.flow.has_visited(adjacent):
				score += 6000.0
			if adjacent.length_squared() > key.length_squared():
				score -= 450.0
		choices.append(Vector3(score, direction.x, direction.y))
	choices.sort()
	for choice in choices:
		var dir := Vector2i(int(choice.y), int(choice.z))
		var seam: Dictionary = seams[dir]
		var neighbor: SPACE = field._chunk_space.get(key + dir)
		if neighbor and not neighbor.contains(seam.position + Vector2(dir) * space.cell * .5):
			continue
		axis = _approach(grid, start, seam.cell, hero)
		if not axis.is_zero_approx():
			next_key = key + dir
			return
		if start == seam.cell:
			axis = Vector2(dir)
			next_key = key + dir
			return


func _approach(grid: AStarGrid2D, start: Vector2i, goal: Vector2i, hero: Vector2) -> Vector2:
	if not grid.is_in_boundsv(goal):
		return Vector2.ZERO
	var path := grid.get_point_path(start, goal)
	if path.size() < 2:
		return Vector2.ZERO
	return hero.direction_to(path[mini(LOOK_AHEAD, path.size() - 1)])

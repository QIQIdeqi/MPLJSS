extends RefCounted

const U := preload("res://data/skills/skill_data.gd").UNIT
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const MIRROR := &"combo_polarizer"
const ROLLERS := &"combo_crystal_rollers"
const CAGE_RADIUS := U
const CAGE_CLOSE := 0.20
const COLLAPSE := 0.80
const CORE_WINDUP := 0.16
const CORE_SPEED := 5.5 * U
const CORE_RANGE := 5.0 * U
const CORE_RADII := [0.25 * U, 0.39 * U, 0.53 * U]

var _rules
var _cage: Dictionary = {}
var _core: Dictionary = {}
var _context: Dictionary = {}
var _generation := 0


func setup(rules) -> void:
	_rules = rules


func clear() -> void:
	_generation += 1
	for state in [_cage, _core]:
		if not state.is_empty():
			state.finished = true
	_cage = {}
	_core = {}
	_context = {}


func tick(delta: float, player_pos: Vector2, enemies: Array, context: Dictionary) -> void:
	var generation := _generation
	_context = context
	if _cage.is_empty() or _cage.finished:
		if _rules.ready(MIRROR):
			_start_cage(player_pos, enemies)
	else:
		_advance_cage(delta, enemies)
	if generation != _generation:
		return
	if _core.is_empty() or _core.finished:
		if _rules.ready(ROLLERS):
			_start_core(player_pos, enemies)
	else:
		_advance_core(delta, enemies)


func _living(entry: Dictionary) -> bool:
	var body: Variant = entry.get("body")
	return is_instance_valid(body) and not body.is_queued_for_deletion() and float(entry.get("hp", 0.0)) > 0.0


func _select(origin: Vector2, reach: float, enemies: Array, ranked: bool) -> Dictionary:
	var nearest: Dictionary = {}
	var best_rank := -1
	var best_dist := INF
	for target: Dictionary in enemies:
		if not _living(target):
			continue
		var point: Vector2 = target.body.position
		var dist := origin.distance_squared_to(point)
		var rank := 0
		if ranked:
			rank = 2 if target.get("boss", false) else int(bool(target.get("elite", false)))
		if dist > reach * reach or rank < best_rank or (rank == best_rank and dist >= best_dist):
			continue
		if _rules.clear_path(_context, origin, point):
			nearest = target
			best_dist = dist
			best_rank = rank
	return nearest


func _start_cage(origin: Vector2, enemies: Array) -> void:
	var target := _select(origin, 4.0 * U, enemies, true)
	if target.is_empty():
		return
	var multiplier: float = _rules.commit(MIRROR)
	if multiplier <= 0.0:
		return
	var center: Vector2 = target.body.position
	var dir := origin.direction_to(center)
	if dir.is_zero_approx():
		dir = Vector2.UP
	var triangle := PackedVector2Array()
	for side in 3:
		triangle.append(center + dir.rotated(TAU * side / 3.0) * CAGE_RADIUS)
	# Physical walls occlude the facets. Keep one unbroken mica face per visible
	# section of a triangle side, even when cover bisects that side.
	var faces: Array[PackedVector2Array] = []
	var outline := PackedVector2Array()
	for side in 3:
		var tail := Vector2.INF
		var last := Vector2.ZERO
		for sample in 13:
			var edge := triangle[side].lerp(triangle[(side + 1) % 3], sample / 12.0)
			var clipped: Vector2 = _rules.clip(_context, center, edge)
			if sample < 12:
				outline.append(clipped)
			if clipped.distance_squared_to(edge) < 0.04:
				if not tail.is_finite():
					tail = edge
				last = edge
			if tail.is_finite() and (sample == 12 or clipped.distance_squared_to(edge) >= 0.04):
				if tail.distance_squared_to(last) > 1.0:
					faces.append(PackedVector2Array([tail, last]))
				tail = Vector2.INF
	_cage = {"age":0.0, "finished":false, "origin":origin, "center":center, "triangle":triangle,
		"faces":faces, "outline":outline, "collapsed":false, "power":multiplier}
	_rules.emit(MIRROR, {"event":"cast", "from":origin, "target":center, "state":_cage})


func _inside_cage(entry: Dictionary) -> bool:
	if not _living(entry):
		return false
	var foot: Vector2 = entry.body.position
	return Geometry2D.is_point_in_polygon(foot, _cage.triangle) and _rules.clear_path(_context, _cage.center, foot)


## This source of immobilization is local to the live prison. Expiry, forced
## movement out of the footprint and encounter cleanup release it immediately.
func holds(entry: Dictionary) -> bool:
	return not _cage.is_empty() and not _cage.finished and not _cage.collapsed and _cage.age >= CAGE_CLOSE \
			and not bool(entry.get("boss", false)) and _inside_cage(entry)


func _advance_cage(delta: float, enemies: Array) -> void:
	var s := _cage
	s.age = float(s.age) + delta
	if not s.collapsed and s.age + 0.000001 >= COLLAPSE:
		s.collapsed = true
		var apply: Callable = _context.get("combo_damage", Callable())
		if apply.is_valid():
			var contacts: Array[Dictionary] = []
			for entry: Dictionary in enemies.duplicate():
				if _inside_cage(entry):
					var accepted: Variant = apply.call(MIRROR, entry, 36.0 * s.power)
					if s.finished:
						return
					if accepted == true:
						_rules.direct_hit(MIRROR, entry)
						contacts.append(entry)
			_rules.mark_nearest(MIRROR, s.center, contacts)
	s.finished = s.age >= COLLAPSE + 0.24


func _start_core(origin: Vector2, enemies: Array) -> void:
	var target := _select(origin, 4.5 * U, enemies, false)
	if target.is_empty():
		return
	var multiplier: float = _rules.commit(ROLLERS)
	if multiplier <= 0.0:
		return
	var aim: Vector2 = target.body.position
	var axis := origin.direction_to(aim)
	if axis.is_zero_approx():
		axis = Vector2.DOWN
	_core = {"age":0.0, "finished":false, "origin":origin, "pos":origin, "axis":axis,
		"distance":0.0, "tier":0, "radius":CORE_RADII[0], "spin":0.0, "growth_at":-1.0,
		"ended_at":-1.0, "hit_ids":{}, "power":multiplier, "range":CORE_RANGE,
		"reverse":_rules.rune(ROLLERS, &"reversal"), "returning":false}
	_rules.emit(ROLLERS, {"event":"cast", "from":origin, "target":aim, "state":_core})


func _advance_core(delta: float, enemies: Array) -> void:
	var s := _core
	var old_age: float = s.age
	s.age = float(s.age) + delta
	if s.ended_at >= 0.0:
		s.finished = s.age >= s.ended_at + 0.17
		return
	if s.age < CORE_WINDUP:
		return
	var budget := (float(s.age) - maxf(old_age, CORE_WINDUP)) * CORE_SPEED
	var start: float = s.distance
	if not _roll_leg(s, minf(s.range, start + budget), enemies) or s.finished:
		return
	budget -= float(s.distance) - start
	if s.reverse and not s.returning and s.distance > 0.001:
		s.returning = true
		s.range = s.distance
		s.origin = s.pos
		s.axis = -Vector2(s.axis)
		s.distance = 0.0
		s.hit_ids.clear()
		if budget <= 0.001 or not _roll_leg(s, minf(s.range, budget), enemies) or s.finished:
			return
	s.ended_at = s.age


func _roll_leg(s: Dictionary, destination: float, enemies: Array) -> bool:
	var apply: Callable = _context.get("combo_damage", Callable())
	# A bite changes the width on the remainder of THIS segment, including on a long frame.
	# Only the first two bites require another pass over the enemy list.
	while s.distance <= destination:
		var clear_to := _clear_distance(s, destination)
		var contacts := _contacts(s, clear_to, enemies)
		var grew := false
		for contact: Dictionary in contacts:
			var entry: Dictionary = contact.entry
			if not _living(entry):
				continue
			_move_core(s, contact.distance)
			s.hit_ids[entry.body.get_instance_id()] = true
			if not s.returning and int(s.tier) < CORE_RADII.size() - 1:
				s.tier = int(s.tier) + 1
				s.radius = CORE_RADII[s.tier]
				s.growth_at = s.age
				grew = true
			if apply.is_valid():
				var ratio := ABILITIES.REVERSAL_DAMAGE_RATIO if s.returning else 1.0
				var accepted: Variant = apply.call(ROLLERS, entry, 24.0 * s.power * ratio)
				if s.finished:
					return false
				if accepted == true and not s.returning:
					_rules.direct_hit(ROLLERS, entry)
			if grew:
				break
		if grew:
			continue
		_move_core(s, clear_to)
		return clear_to + 0.001 < destination or destination >= float(s.range)
	return false


func _clear_distance(s: Dictionary, destination: float) -> float:
	var axis: Vector2 = s.axis
	var radius: float = s.radius
	var nose_goal: Vector2 = s.origin + axis * (destination + radius)
	var clip_width: Callable = _context.get("clip_skill_width", Callable())
	var nose: Vector2
	if clip_width.is_valid():
		nose = clip_width.call(s.pos, nose_goal, radius * 2.0)
	else:
		nose = _rules.clip(_context, s.pos, nose_goal)
	return clampf((nose - Vector2(s.origin)).dot(axis) - radius, s.distance, destination)


func _contacts(s: Dictionary, end: float, enemies: Array) -> Array[Dictionary]:
	var hits: Array[Dictionary] = []
	var radius: float = s.radius
	var axis: Vector2 = s.axis
	for index in enemies.size():
		var entry: Dictionary = enemies[index]
		if not _living(entry) or s.hit_ids.has(entry.body.get_instance_id()):
			continue
		var foot: Vector2 = entry.body.position
		var rel := foot - Vector2(s.origin)
		var along := rel.dot(axis)
		var side := absf(rel.cross(axis))
		if along < float(s.distance) - 0.001 or side > radius:
			continue
		var touch := maxf(s.distance, along - sqrt(maxf(0.0, radius * radius - side * side)))
		if touch > end + 0.0001:
			continue
		var center: Vector2 = s.origin + axis * touch
		if _rules.clear_path(_context, center, foot):
			hits.append({"entry":entry, "distance":minf(touch, end), "index":index})
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.index < b.index if a.distance == b.distance else a.distance < b.distance)
	return hits


func _move_core(s: Dictionary, distance: float) -> void:
	s.spin = float(s.spin) + (distance - float(s.distance)) / float(s.radius)
	s.distance = distance
	s.pos = Vector2(s.origin) + Vector2(s.axis) * distance

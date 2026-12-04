extends RefCounted

const U := preload("res://data/skills/skill_data.gd").UNIT
const FUSE := &"combo_moth_lamp"
const CAST_STAR := &"combo_hot_rivet"
const IGNITION := 0.22
const FUSE_SPEED := 5.5 * U
const FUSE_RADIUS := 0.16 * U
const SPIN_UP := 0.42
const STAR_SPEED := 8.5 * U
const STAR_RADIUS := 0.16 * U
const CHILD_RADIUS := 0.13 * U
const CHILD_ANGLE := PI * 24.0 / 180.0

var _rules
var _fuse: Dictionary = {}
var _star: Dictionary = {}
var _generation := 0


func setup(rules) -> void:
	_rules = rules


func clear() -> void:
	_generation += 1
	for state in [_fuse, _star]:
		if not state.is_empty():
			state.finished = true
	_fuse = {}
	_star = {}


func tick(delta: float, at: Vector2, enemies: Array, context: Dictionary) -> void:
	var generation := _generation
	if _fuse.is_empty() or _fuse.finished:
		if _rules.ready(FUSE):
			_start_fuse(at, enemies, context)
	else:
		_burn(delta, enemies, context)
	if generation != _generation:
		return
	if _star.is_empty() or _star.finished:
		if _rules.ready(CAST_STAR):
			_start_star(at, enemies, context)
	else:
		_fly(delta, enemies, context)


func _living(entry: Dictionary) -> bool:
	var body: Variant = entry.get("body")
	return is_instance_valid(body) and not body.is_queued_for_deletion() and float(entry.get("hp", 0.0)) > 0.0


func _nearest(origin: Vector2, start: Vector2, sight: float, step: float, enemies: Array, context: Dictionary, used: Dictionary) -> Dictionary:
	var closest: Dictionary = {}
	var best := INF
	for entry: Dictionary in enemies:
		if not _living(entry) or used.has(entry.body.get_instance_id()):
			continue
		var pos: Vector2 = entry.body.position
		var d := start.distance_squared_to(pos)
		if d >= best or d > step * step or origin.distance_squared_to(pos) > sight * sight:
			continue
		if _rules.clear_path(context, origin, pos) and (origin == start or _rules.clear_path(context, start, pos)):
			best = d
			closest = entry
	return closest


func _start_fuse(at: Vector2, enemies: Array, context: Dictionary) -> void:
	var points := PackedVector2Array([at])
	var used := {}
	for i in 3:
		var candidate := _nearest(at, points[-1], 5.0 * U, (5.0 if i == 0 else 2.6) * U, enemies, context, used)
		if candidate.is_empty():
			break
		used[candidate.body.get_instance_id()] = true
		if not points[-1].is_equal_approx(candidate.body.position):
			points.append(candidate.body.position)
	if used.is_empty():
		return
	# A target exactly on the caster's feet still receives the passing ignition.
	if points.size() == 1:
		points.append(at)
	var power: float = _rules.commit(FUSE)
	if power <= 0.0:
		return
	_fuse = {"points":points, "pos":at, "segment":1, "age":0.0, "burned":0.0,
		"power":power, "hit":{}, "done_at":INF, "finished":false}
	_rules.emit(FUSE, {"event":"cast", "from":at, "target":points[-1], "state":_fuse})


func _burn(delta: float, enemies: Array, context: Dictionary) -> void:
	var s := _fuse
	var old: float = s.age
	s.age += delta
	if float(s.done_at) < INF:
		s.finished = float(s.age) >= float(s.done_at) + 0.20
		return
	var travel := maxf(0.0, float(s.age) - maxf(IGNITION, old)) * FUSE_SPEED
	while travel > 0.0 and int(s.segment) < s.points.size():
		var start: Vector2 = s.pos
		var end: Vector2 = s.points[s.segment]
		var desired := start.move_toward(end, travel)
		var next: Vector2 = _rules.clip(context, start, desired)
		var moved := start.distance_to(next)
		s.pos = next
		s.burned += moved
		for entry: Dictionary in enemies.duplicate():
			if not _living(entry) or s.hit.has(entry.body.get_instance_id()):
				continue
			var foot: Vector2 = entry.body.position
			var nearest := start if start.is_equal_approx(next) else Geometry2D.get_closest_point_to_segment(foot, start, next)
			if nearest.distance_squared_to(foot) <= FUSE_RADIUS ** 2 and _rules.clear_path(context, nearest, foot):
				_hit(FUSE, s, entry, 28.0, context)
				if s.finished:
					return
		travel -= moved
		if not next.is_equal_approx(desired):
			var points: PackedVector2Array = s.points
			points.resize(int(s.segment) + 1)
			points[s.segment] = next
			s.points = points
			s.segment = points.size()
		elif next.is_equal_approx(end):
			s.segment += 1
		else:
			break
	if int(s.segment) >= s.points.size():
		s.done_at = s.age


func _start_star(at: Vector2, enemies: Array, context: Dictionary) -> void:
	var target := _nearest(at, at, 4.5 * U, 4.5 * U, enemies, context, {})
	if target.is_empty():
		return
	var power: float = _rules.commit(CAST_STAR)
	if power <= 0.0:
		return
	var aim := at.direction_to(target.body.position)
	if aim.is_zero_approx():
		aim = Vector2.RIGHT
	_star = {"origin":at, "dir":aim, "age":0.0, "power":power, "parent":_projectile(at, aim, 6.0 * U),
		"children":[], "hit":{}, "burst":at, "burst_at":-INF, "done_at":INF, "finished":false}
	_rules.emit(CAST_STAR, {"event":"cast", "from":at, "target":target.body.position, "state":_star})


func _projectile(pos: Vector2, dir: Vector2, reach: float) -> Dictionary:
	return {"pos":pos, "origin":pos, "dir":dir, "left":reach, "live":true}


func _fly(delta: float, enemies: Array, context: Dictionary) -> void:
	var s := _star
	var old: float = s.age
	s.age += delta
	if float(s.done_at) < INF:
		s.finished = float(s.age) >= float(s.done_at) + 0.18
		return
	var travel := maxf(0.0, float(s.age) - maxf(SPIN_UP, old)) * STAR_SPEED
	if travel <= 0.0:
		return
	var parent: Dictionary = s.parent
	if parent.live:
		var start: Vector2 = parent.pos
		var first := _sweep_star(parent, travel, STAR_RADIUS, s.hit, enemies, context)
		if not first.is_empty():
			s.burst = parent.pos
			travel -= start.distance_to(parent.pos)
			s.burst_at = float(s.age) - travel / STAR_SPEED
			for angle: float in [-CHILD_ANGLE, 0.0, CHILD_ANGLE]:
				s.children.append(_projectile(parent.pos, Vector2(parent.dir).rotated(angle), 3.0 * U))
			_hit(CAST_STAR, s, first, 28.0, context)
			if s.finished:
				return
	var flying: bool = parent.live
	for child: Dictionary in s.children:
		if child.live and travel > 0.0:
			var victim := _sweep_star(child, travel, CHILD_RADIUS, s.hit, enemies, context)
			if not victim.is_empty():
				_hit(CAST_STAR, s, victim, 20.0, context)
				if s.finished:
					return
		flying = flying or bool(child.live)
	if not flying:
		s.done_at = s.age


## Project each enemy onto the actual traveled segment. The first contact is resolved
## by distance along flight, independent of spawn order and physics frame length.
func _sweep_star(shot: Dictionary, distance: float, radius: float, used: Dictionary, enemies: Array, context: Dictionary) -> Dictionary:
	var start: Vector2 = shot.pos
	var dir: Vector2 = shot.dir
	var desired := start + dir * minf(distance, float(shot.left))
	var end: Vector2 = _rules.clip(context, start, desired)
	var length := start.distance_to(end)
	var best := INF
	var target: Dictionary = {}
	for entry: Dictionary in enemies:
		if not _living(entry) or used.has(entry.body.get_instance_id()):
			continue
		var foot: Vector2 = entry.body.position
		var offset := foot - start
		var along := offset.dot(dir)
		if along < -0.001 or along > length + 0.001 or along >= best or absf(offset.cross(dir)) > radius:
			continue
		if _rules.clear_path(context, start + dir * along, foot):
			target = entry
			best = along
	if target.is_empty():
		shot.pos = end
		shot.left = maxf(0.0, float(shot.left) - length)
		shot.live = end.is_equal_approx(desired) and float(shot.left) > 0.001
	else:
		shot.pos = start + dir * best
		shot.live = false
	return target


func _hit(id: StringName, state: Dictionary, entry: Dictionary, amount: float, context: Dictionary) -> void:
	state.hit[entry.body.get_instance_id()] = true
	var apply: Callable = context.get("combo_damage", Callable())
	if apply.is_valid():
		apply.call(id, entry, amount * float(state.power))

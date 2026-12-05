extends RefCounted

const FILM := &"combo_copy_film"
const SCALES := &"combo_distilling_scales"
const U := preload("res://data/skills/skill_data.gd").UNIT
const THREAD_AT := 0.15
const PINCH_AT := 0.65
const PINCH_RADIUS := 0.38 * U
const FILL_TIME := 0.35
const GUARD_TIME := 2.5
const JET_REACH := 4.0 * U
const JET_HALF_WIDTH := 0.28 * U
const JET_HIT_AT := 0.24

var _rules
var _zipper: Dictionary = {}
var _scales: Dictionary = {}
var _generation := 0


func setup(rules) -> void:
	_rules = rules


func clear() -> void:
	_generation += 1
	if not _zipper.is_empty():
		_zipper.finished = true
	if not _scales.is_empty():
		_scales.finished = true
	_zipper = {}
	_scales = {}


func tick(delta: float, at: Vector2, enemies: Array, context: Dictionary) -> void:
	if _zipper.is_empty() and _rules.ready(FILM):
		_start_zipper(at, enemies, context)
	if not _zipper.is_empty():
		var generation := _generation
		_advance_zipper(_zipper, delta, enemies, context)
		if generation != _generation:
			return # A damage callback ended this room.
	if _scales.is_empty() and _rules.ready(SCALES):
		var target := _nearest(at, enemies, context)
		if not target.is_empty():
			_start_scales(at, target)
	if not _scales.is_empty():
		_advance_scales(_scales, delta, at, enemies, context)


func _alive(entry: Dictionary) -> bool:
	return is_instance_valid(entry.get("body")) and not entry.body.is_queued_for_deletion() and float(entry.get("hp", 0.0)) > 0.0


func _nearest(at: Vector2, enemies: Array, context: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var limit := JET_REACH * JET_REACH
	for entry: Dictionary in enemies:
		if not _alive(entry):
			continue
		var pos: Vector2 = entry.body.position
		var distance := at.distance_squared_to(pos)
		if distance <= JET_REACH * JET_REACH and (best.is_empty() or distance < limit) and _rules.clear_path(context, at, pos):
			best = entry
			limit = distance
	return best


func _start_zipper(at: Vector2, enemies: Array, context: Dictionary) -> void:
	var visible: Array[Dictionary] = []
	for entry: Dictionary in enemies:
		if _alive(entry) and at.distance_squared_to(entry.body.position) <= 25.0 * U * U and _rules.clear_path(context, at, entry.body.position):
			visible.append(entry)
	var nearest := INF
	var first: Dictionary = {}
	var second: Dictionary = {}
	for candidate in visible:
		var a: Vector2 = candidate.body.position
		var distance := at.distance_squared_to(a)
		if distance >= nearest:
			continue
		var gap := INF
		var partner: Dictionary = {}
		for other in visible:
			if is_same(candidate, other):
				continue
			var b: Vector2 = other.body.position
			var d := a.distance_squared_to(b)
			if d <= 4.0 * U * U and d < gap and _rules.clear_path(context, a, b):
				partner = other
				gap = d
		if not partner.is_empty():
			nearest = distance
			first = candidate
			second = partner
	if first.is_empty():
		return
	var power: float = _rules.commit(FILM)
	if power <= 0.0:
		return
	var left: Vector2 = first.body.position
	var right: Vector2 = second.body.position
	_zipper = {"age":0.0, "finished":false, "power":power, "first":first, "second":second,
		"a":left, "b":right, "center":(left + right) * 0.5, "travel":left.distance_to(right) * 0.5,
		"closure":0.0, "pinched":false, "contacts":[]}
	_show(FILM, _zipper, left, right)


func _advance_zipper(s: Dictionary, delta: float, enemies: Array, context: Dictionary) -> void:
	s.age = float(s.age) + delta
	if not s.pinched:
		var closure := smoothstep(THREAD_AT, PINCH_AT, float(s.age))
		var distance := (closure - float(s.closure)) * float(s.travel)
		s.closure = closure
		if distance > 0.0:
			_pull(s.first, s.center, distance, enemies, context)
			_pull(s.second, s.center, distance, enemies, context)
		if float(s.age) + 0.000001 >= PINCH_AT:
			s.pinched = true
			var hit: Callable = context.get("combo_damage", Callable())
			var struck: Array[Dictionary] = []
			for entry: Dictionary in enemies.duplicate():
				if not _alive(entry):
					continue
				var point: Vector2 = entry.body.position
				if point.distance_squared_to(s.center) <= PINCH_RADIUS * PINCH_RADIUS and _rules.clear_path(context, s.center, point):
					s.contacts.append(point)
					if hit.is_valid():
						var accepted: Variant = hit.call(FILM, entry, 32.0 * float(s.power))
						if s.finished:
							return
						if accepted == true:
							_rules.direct_hit(FILM, entry)
							struck.append(entry)
			_rules.mark_nearest(FILM, s.center, struck)
	if float(s.age) >= PINCH_AT + 0.26:
		s.finished = true
		_zipper = {}


func _pull(entry: Dictionary, center: Vector2, distance: float, enemies: Array, context: Dictionary) -> void:
	if not _alive(entry) or not enemies.has(entry) or entry.get("boss", false) or entry.get("anchored", false) or entry.get("rewinding", false):
		return
	var body: Node2D = entry.body
	var at := body.position
	var goal := at.move_toward(center, distance * (0.35 if entry.get("elite", false) else 1.0))
	var clipped: Vector2 = _rules.clip(context, at, goal)
	if body is CharacterBody2D and body.is_inside_tree():
		body.move_and_collide(clipped - at)
	else:
		body.position = clipped


func _start_scales(at: Vector2, target: Dictionary) -> void:
	var power: float = _rules.commit(SCALES)
	if power <= 0.0:
		return
	var facing := at.direction_to(target.body.position)
	_scales = {"age":0.0, "finished":false, "mode":"fill", "player_pos":at, "power":power,
		"pose_direction":facing, "release_at":INF, "vented":false, "absorbed":0.0, "target":{},
		"aim":at, "jet_end":at, "landed":false, "impact":at, "end_at":INF}
	_show(SCALES, _scales, at, target.body.position)


func is_guarding() -> bool:
	return not _scales.is_empty() and _scales.mode == "guard"


## Called after dodge, armour and other mitigation, immediately before the remaining HP loss.
func intercept_damage(amount: float, at: Vector2, enemies: Array, context: Dictionary) -> float:
	var s := _scales
	if amount <= 0.0 or not is_guarding():
		return amount
	s.absorbed = minf(amount, 12.0 * float(s.power))
	s.release_at = s.age
	s.end_at = float(s.age) + 0.56
	s.mode = "vent"
	s.player_pos = at
	s.target = _nearest(at, enemies, context)
	if not s.target.is_empty():
		s.aim = s.target.body.position
		s.jet_end = s.aim
	return amount - float(s.absorbed)


func _advance_scales(s: Dictionary, delta: float, at: Vector2, enemies: Array, context: Dictionary) -> void:
	s.age = float(s.age) + delta
	s.player_pos = at
	if s.mode == "fill" or s.mode == "guard":
		if float(s.age) + 0.000001 >= FILL_TIME + GUARD_TIME:
			s.mode = "empty"
			s.release_at = FILL_TIME + GUARD_TIME
			s.end_at = float(s.release_at) + 0.35
		elif float(s.age) + 0.000001 >= FILL_TIME:
			s.mode = "guard"
	if s.mode == "vent" and not s.target.is_empty() and not s.vented:
		var goal := at.move_toward(s.aim, JET_REACH)
		s.jet_end = _rules.clip(context, at, goal)
		if float(s.age) + 0.000001 >= float(s.release_at) + JET_HIT_AT:
			s.vented = true
			var entry: Dictionary = s.target
			if _alive(entry) and enemies.has(entry):
				_steam_hit(s, at, entry, enemies, context)
				if s.finished:
					return
	if float(s.age) >= float(s.end_at):
		s.finished = true
		_scales = {}


func _steam_hit(s: Dictionary, at: Vector2, entry: Dictionary, enemies: Array, context: Dictionary) -> void:
	var point: Vector2 = entry.body.position
	var end: Vector2 = s.jet_end
	var closest := at if at.is_equal_approx(end) else Geometry2D.get_closest_point_to_segment(point, at, end)
	if point.distance_squared_to(closest) > JET_HALF_WIDTH * JET_HALF_WIDTH or at.distance_squared_to(point) > JET_REACH * JET_REACH:
		return
	if not _rules.clear_path(context, at, point):
		return
	var hit: Callable = context.get("combo_damage", Callable())
	if hit.is_valid():
		s.landed = true
		s.impact = point
		var damage := float(s.absorbed) * 2.0
		var accepted: Variant = hit.call(SCALES, entry, damage)
		if s.finished or accepted != true:
			return
		_rules.direct_hit(SCALES, entry)
		if _rules.rune(SCALES, &"burst"):
			var radius: float = _rules.burst_radius()
			_rules.emit_rune_burst(point, radius)
			for neighbour: Dictionary in enemies.duplicate():
				if is_same(neighbour, entry) or not _alive(neighbour):
					continue
				var foot: Vector2 = neighbour.body.position
				if point.distance_squared_to(foot) <= radius * radius and _rules.clear_path(context, point, foot):
					hit.call(SCALES, neighbour, damage * 0.30)
					if s.finished:
						return


func _show(id: StringName, state: Dictionary, origin: Vector2, aim: Vector2) -> void:
	_rules.emit(id, {"event":"cast", "state":state, "from":origin, "target":aim})

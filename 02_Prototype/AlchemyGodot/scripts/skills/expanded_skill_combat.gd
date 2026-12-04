extends RefCounted
## The battle owns these dictionaries. Both views read the same clipped geometry and clock.

const U := 64.0
const RIBBON := &"sk_magnesium_ribbon"
const MOTHS := &"sk_cinder_moths"
const STAMP := &"sk_copper_stamp"
const FLAIL := &"sk_ember_flail"
const PRISM := &"sk_iceland_prism"
const JAWS := &"sk_geode_jaws"
const MICA := &"sk_mica_armor"
const DIE := &"sk_sandcrystal_die"
const SHUTTLE := &"sk_shadow_shuttle"
const DISTILLATE := &"sk_wraith_whale"
const SCALES := &"sk_vital_scales"
const FLAIL_START := 0.14
const FLAIL_END := 0.82
const LIFETIMES := {RIBBON:0.96, MOTHS:0.96, STAMP:0.78, FLAIL:1.06, PRISM:0.34,
	JAWS:1.18, MICA:INF, DIE:1.42,
	SHUTTLE:0.64, DISTILLATE:0.90, SCALES:0.82}

var _mica: Dictionary = {}
var _sequence := 0
var _ribbon_casts := 0

func clear() -> void:
	_mica = {}
	_ribbon_casts = 0

func mica_layers() -> int:
	return 0 if _mica.get("finished", true) else int(_mica.layers)

func absorb_mica(manager, amount: float, at: Vector2) -> float:
	if amount <= 0.0 or mica_layers() <= 0:
		return 0.0
	_mica.layers -= 1
	_mica.pos = at
	_mica.player_pos = at
	manager._emit_fx(_mica.runtime, "peel", at, at, _mica)
	return minf(amount, float(_mica.absorb))

func try_cast(manager, runtime: SkillRuntime, origin: Vector2, enemies: Array, context: Dictionary) -> bool:
	var id := runtime.skill_id
	if not LIFETIMES.has(id):
		return false
	if id == MICA and mica_layers() > 0:
		return true
	if id == SCALES and float(context.get("missing_health", 0.0)) <= 0.0:
		return true
	var visible: Array = []
	for entry: Dictionary in enemies:
		if manager._living(entry) and origin.distance_squared_to(entry.body.position) <= runtime.range_px() ** 2:
			if _clear_path(manager, origin, entry.body.position):
				visible.append(entry)
	if visible.is_empty():
		return true
	var target: Dictionary
	var partner: Dictionary
	if id == SHUTTLE:
		var pair := _nearest_pair(manager, origin, visible)
		if pair.is_empty():
			return true
		target = pair[0]
		partner = pair[1]
	elif id in [RIBBON, STAMP, DIE, DISTILLATE]:
		target = manager.densest_enemy(origin, runtime.range_px(), visible, 1.25 * U, enemies)
	else:
		target = manager.nearest_enemy(origin, runtime.range_px(), visible)
	var center: Vector2 = target.body.position
	var dir := origin.direction_to(center)
	if dir.is_zero_approx():
		dir = context.get("facing", Vector2.DOWN)
		dir = Vector2.DOWN if dir.is_zero_approx() else dir.normalized()
	var state := {"kind":"expanded", "id":id, "runtime":runtime, "origin":origin, "center":center,
		"dir":dir, "pos":center, "player_pos":origin, "victim":target, "partner":partner,
		"points":PackedVector2Array(), "age":0.0, "duration":LIFETIMES[id], "finished":false,
		"hits":{}, "damage":runtime.damage(), "event_bits":0}
	if not _prepare(manager, state, context):
		return true
	if not manager._begin_cast(runtime):
		return true
	_sequence += 1
	state.cast_id = _sequence
	if id == RIBBON:
		_ribbon_casts += 1
	if id == MICA:
		_mica = state
	manager.active.append(state)
	manager._emit_fx(runtime, "cast", origin, center, state)
	return true

func _nearest_pair(manager, origin: Vector2, visible: Array) -> Array:
	var pair := []
	var nearest := INF
	for first: Dictionary in visible:
		var distance := origin.distance_squared_to(first.body.position)
		if distance >= nearest:
			continue
		var best := INF
		var partner: Dictionary
		for other: Dictionary in visible:
			if other.body == first.body:
				continue
			var gap: float = first.body.position.distance_squared_to(other.body.position)
			if gap <= (2.0 * U) ** 2 and gap < best and _clear_path(manager, first.body.position, other.body.position):
				best = gap
				partner = other
		if not partner.is_empty():
			nearest = distance
			pair = [first, partner]
	return pair

func _clear_path(manager, start: Vector2, end: Vector2) -> bool:
	var clipped: Vector2 = manager._flight_clip(start, end)
	return clipped.distance_squared_to(end) < 0.04

func _ground_ok(context: Dictionary, at: Vector2) -> bool:
	var valid: Callable = context.get("valid_combo_ground", Callable())
	return not valid.is_valid() or bool(valid.call(at))

func _prepare(manager, s: Dictionary, context: Dictionary) -> bool:
	var dir: Vector2 = s.dir
	var normal := dir.rotated(-PI / 2.0)
	var c: Vector2 = s.center
	var p: Vector2 = s.origin
	match s.id:
		RIBBON:
			var start := c - 1.2 * U * dir
			if not _ground_ok(context, start) or not _clear_path(manager, p, start):
				return false
			var points := PackedVector2Array([start])
			var length := 0.0
			var side := 1.0 if _ribbon_casts % 2 == 0 else -1.0
			var width := (0.49 + 0.08 * (_ribbon_casts % 3)) * U
			for i in range(1, 17):
				var u := i / 16.0
				var bend := sin(u * TAU) * (0.88 + 0.22 * cos(u * TAU))
				var goal := c + dir * lerpf(-1.2, 1.2, u) * U + normal * bend * width * side
				var end: Vector2 = manager._flight_clip(start, goal)
				length += start.distance_to(end)
				points.append(end)
				if end.distance_squared_to(goal) >= 0.04:
					break
				start = end
			s.points = points
			s.length = length
			s.pos = points[0]
			return length >= 0.5 * U
		MOTHS:
			var positions := PackedVector2Array()
			for i in 3:
				positions.append(_moth_perch(manager, s, i))
			s.moths = positions
			s.moth_starts = positions.duplicate()
			s.moth_mask = 7
		STAMP:
			s.outline = _outline(manager, c, dir, 0.9 * U, 0.9 * U)
		FLAIL:
			s.pos = _flail_head(manager, s, 0.0)
		PRISM:
			s.pos = manager._flight_clip(p, p + dir * 0.45 * U)
			var points := PackedVector2Array()
			var can_fire := false
			for angle in [-16.0, 0.0, 16.0]:
				var end: Vector2 = manager._flight_clip(s.pos, s.pos + dir.rotated(deg_to_rad(angle)) * 5.0 * U)
				can_fire = can_fire or end.distance_squared_to(s.pos) > 0.04
				points.append(end)
			s.points = points
			return can_fire
		JAWS:
			s.outline = _outline(manager, c, dir, 0.6 * U, 0.35 * U)
		MICA:
			s.pos = p
			s.facing = context.get("facing", Vector2.DOWN)
			s.layers = 3
			s.absorb = s.runtime.value("absorb", 6.0)
		DIE:
			var steps := 0
			var sweep: Callable = context.get("clip_skill_width", Callable())
			for i in range(1, 4):
				var goal := p + dir * i * U
				var end: Vector2
				if sweep.is_valid():
					end = sweep.call(p, goal, 0.7 * U)
				else:
					end = manager._flight_clip(p, goal)
				if end.distance_squared_to(goal) >= 0.04:
					break
				steps = i
			s.pos = p
			s.steps = steps
			s.duration = 0.12 + steps * 0.2 + 0.70
			return steps > 0
		SHUTTLE:
			s.pos = p
			s.a = c
			s.b = s.partner.body.position
			s.first_at = 0.24
			s.second_at = 0.46
		DISTILLATE:
			var start := c - 0.9 * U * dir
			if not _ground_ok(context, start) or not _clear_path(manager, p, start):
				return false
			var end: Vector2 = manager._flight_clip(start, c + 0.9 * U * dir)
			if start.distance_to(end) < 0.45 * U:
				return false
			s.points = PackedVector2Array([start, end])
			var vents := PackedVector2Array()
			for i in 5:
				var base := start.lerp(end, i * 0.25)
				var offset := dir.orthogonal() * (8.0 if i % 2 == 0 else -8.0)
				vents.append(manager._flight_clip(base, base + offset))
			s.vents = vents
			s.pos = p
		SCALES:
			s.pos = p
			s.launch_pos = p
			s.launch_at = 0.28
			s.impact_at = 0.58
			s.healed = 0.0
			s.heal_amount = s.runtime.value("heal", 6.0)
	return true

func _outline(manager, c: Vector2, dir: Vector2, half_length: float, half_width: float) -> PackedVector2Array:
	var axis := dir * half_length
	var side := dir.orthogonal() * half_width
	var corners := PackedVector2Array([c - axis - side, c + axis - side, c + axis + side, c - axis + side])
	var points := PackedVector2Array()
	for edge in 4:
		for sample in 8:
			var at := corners[edge].lerp(corners[(edge + 1) % 4], sample / 8.0)
			points.append(manager._flight_clip(c, at))
	return points

func _moth_perch(manager, s: Dictionary, index: int) -> Vector2:
	var angle := deg_to_rad(60.0 + 120.0 * index)
	return manager._flight_clip(s.center, s.center + s.dir.rotated(angle) * 0.75 * U)

func _flail_head(manager, s: Dictionary, progress: float) -> Vector2:
	var angle := -PI * 0.5 + TAU * progress
	return manager._flight_clip(s.origin, s.origin + s.dir.rotated(angle) * 1.45 * U)

func advance(manager, s: Dictionary, delta: float, player_pos: Vector2, enemies: Array,
		apply_hit: Callable, context: Dictionary) -> bool:
	var old: float = s.age
	s.age = minf(old + delta, float(s.duration))
	s.player_pos = player_pos
	match s.id:
		RIBBON:
			_advance_ribbon(manager, s, old, enemies, apply_hit)
		MOTHS:
			if _advance_moths(manager, s, enemies, apply_hit):
				return true
		STAMP, JAWS:
			var jaws: bool = s.id == JAWS
			if _once(s, 0, 0.36 if jaws else 0.42):
				var half_size := Vector2(0.6, 0.35) * U if jaws else Vector2(0.9, 0.9) * U
				for entry: Dictionary in enemies.duplicate():
					if manager._living(entry) and _inside_box(s.center, s.dir, entry.body.position, half_size):
						if _clear_path(manager, s.center, entry.body.position):
							_hit_once(manager, s, entry, apply_hit)
							if s.finished:
								return true
							if jaws and manager._living(entry) and not entry.get("boss", false) and not entry.get("elite", false):
								entry.root_left = maxf(float(entry.get("root_left", 0.0)), 0.65)
		FLAIL:
			_advance_flail(manager, s, old, enemies, apply_hit)
		PRISM:
			if _once(s, 0, 0.18):
				for entry: Dictionary in enemies.duplicate():
					if not manager._living(entry):
						continue
					for end: Vector2 in s.points:
						if _inside_strip(s.pos, end, entry.body.position, 0.12 * U) and _clear_path(manager, s.pos, entry.body.position):
							_hit_once(manager, s, entry, apply_hit)
							break
					if s.finished:
						return true
		MICA:
			s.pos = player_pos
			s.facing = context.get("facing", s.facing)
			return int(s.layers) <= 0
		DIE:
			_advance_die(manager, s, enemies, apply_hit)
		SHUTTLE:
			if _advance_shuttle(manager, s, old, enemies, apply_hit):
				return true
		DISTILLATE:
			_advance_distillate(manager, s, old, enemies, apply_hit)
		SCALES:
			if _advance_scales(manager, s, old, enemies, apply_hit, context):
				return true
	return float(s.age) + 0.000001 >= float(s.duration)

func _fired(s: Dictionary, bit: int) -> bool:
	return (int(s.event_bits) & (1 << bit)) != 0

func _once(s: Dictionary, bit: int, at: float) -> bool:
	if _fired(s, bit) or float(s.age) + 0.000001 < at:
		return false
	s.event_bits = int(s.event_bits) | (1 << bit)
	return true

func _valid_target(manager, entry: Dictionary, enemies: Array) -> bool:
	return manager._living(entry) and enemies.has(entry)

# Each leg ends at the live target, even when a frame crosses a launch or impact boundary.
func _fly_to(manager, s: Dictionary, goal: Vector2, old: float, arrival: float) -> bool:
	var fraction := clampf((float(s.age) - old) / maxf(arrival - old, 0.000001), 0.0, 1.0)
	var start: Vector2 = s.pos
	var next := start.lerp(goal, fraction)
	s.pos = manager._flight_clip(start, next)
	if not start.is_equal_approx(s.pos):
		s.dir = start.direction_to(s.pos)
	return next.distance_squared_to(s.pos) < 0.04

func _advance_shuttle(manager, s: Dictionary, old: float, enemies: Array, apply_hit: Callable) -> bool:
	if not _fired(s, 0):
		if not _valid_target(manager, s.victim, enemies):
			return true
		s.a = s.victim.body.position
		if not _fly_to(manager, s, s.a, old, s.first_at):
			return true
		if not _once(s, 0, s.first_at):
			return false
		_hit_once(manager, s, s.victim, apply_hit)
		if s.finished:
			return true
	if not _fired(s, 1):
		if not _valid_target(manager, s.partner, enemies):
			return true
		s.b = s.partner.body.position
		if s.a.distance_to(s.b) > 3.0 * U or not _fly_to(manager, s, s.b, maxf(old, s.first_at), s.second_at):
			return true
		if _once(s, 1, s.second_at):
			_hit_once(manager, s, s.partner, apply_hit)
	return false

func _advance_scales(manager, s: Dictionary, old: float, enemies: Array, apply_hit: Callable, context: Dictionary) -> bool:
	if _fired(s, 1):
		return false
	if not _valid_target(manager, s.victim, enemies):
		return true
	s.center = s.victim.body.position
	if not _fired(s, 0):
		s.pos = s.player_pos
		s.launch_pos = s.pos
		if not _once(s, 0, s.launch_at):
			return false
	if s.launch_pos.distance_to(s.center) > 5.0 * U or not _fly_to(manager, s, s.center, maxf(old, s.launch_at), s.impact_at):
		return true
	if _once(s, 1, s.impact_at) and _hit_once(manager, s, s.victim, apply_hit) > 0.0 and not s.finished:
		var heal: Callable = context.get("heal", Callable())
		if heal.is_valid():
			s.healed = float(heal.call(s.heal_amount))
			var feedback: Callable = context.get("heal_feedback", Callable())
			if float(s.healed) > 0.0 and feedback.is_valid() and not s.finished:
				feedback.call(s.healed, s.player_pos)
	return false

func _hit_once(manager, s: Dictionary, entry: Dictionary, apply_hit: Callable, part := 0) -> float:
	if s.finished or not manager._living(entry):
		return 0.0
	var key: int = entry.body.get_instance_id()
	var flag := 1 << part
	var prior := int(s.hits.get(key, 0))
	if prior & flag:
		return 0.0
	s.hits[key] = prior | flag
	return manager._hit(s.runtime, entry, apply_hit, 1.0, 0.0, 0.0, true, float(s.damage))

func _inside_box(center: Vector2, dir: Vector2, at: Vector2, half_size: Vector2) -> bool:
	var offset := at - center
	return absf(offset.dot(dir)) <= half_size.x + 0.001 and absf(offset.cross(dir)) <= half_size.y + 0.001

func _inside_strip(start: Vector2, end: Vector2, at: Vector2, half_width: float) -> bool:
	var length := start.distance_to(end)
	if length < 0.001:
		return false
	return _inside_box((start + end) * 0.5, (end - start) / length, at, Vector2(length * 0.5, half_width))

func _sweep(manager, s: Dictionary, start: Vector2, end: Vector2, radius: float, enemies: Array, apply_hit: Callable) -> void:
	for entry: Dictionary in enemies.duplicate():
		if not manager._living(entry):
			continue
		var at: Vector2 = entry.body.position
		var nearest := start if start.is_equal_approx(end) else Geometry2D.get_closest_point_to_segment(at, start, end)
		if at.distance_squared_to(nearest) > radius * radius:
			continue
		if s.id == FLAIL and not _clear_path(manager, s.origin, at):
			continue
		if _clear_path(manager, nearest, at):
			_hit_once(manager, s, entry, apply_hit)
			if s.finished:
				return

func _advance_ribbon(manager, s: Dictionary, old: float, enemies: Array, apply_hit: Callable) -> void:
	if float(s.age) < 0.18 or old >= 0.78:
		return
	var first := clampf((old - 0.18) / 0.60, 0.0, 1.0) * float(s.length)
	var last := clampf((float(s.age) - 0.18) / 0.60, 0.0, 1.0) * float(s.length)
	var walked := 0.0
	for i in range(1, s.points.size()):
		var a: Vector2 = s.points[i - 1]
		var b: Vector2 = s.points[i]
		var length := a.distance_to(b)
		if walked + length >= first and walked <= last and length > 0.001:
			var start := a.move_toward(b, maxf(0.0, first - walked))
			s.pos = a.move_toward(b, maxf(0.0, last - walked))
			_sweep(manager, s, start, s.pos, 0.18 * U, enemies, apply_hit)
			if s.finished:
				return
		walked += length

func _advance_moths(manager, s: Dictionary, enemies: Array, apply_hit: Callable) -> bool:
	if not _valid_target(manager, s.victim, enemies):
		return true
	s.center = s.victim.body.position
	for i in 3:
		if not (int(s.moth_mask) & (1 << i)):
			continue
		var launch := 0.20 + 0.22 * i
		if not _fired(s, i):
			s.moths[i] = _moth_perch(manager, s, i)
			if not _once(s, i, launch):
				continue
			s.moth_starts[i] = s.moths[i]
		var previous: Vector2 = s.moths[i]
		var start: Vector2 = s.moth_starts[i]
		var next := start.lerp(s.center, clampf((float(s.age) - launch) / 0.20, 0.0, 1.0))
		s.moths[i] = manager._flight_clip(previous, next)
		if next.distance_squared_to(s.moths[i]) >= 0.04:
			s.moth_mask = int(s.moth_mask) & ~(1 << i)
		elif _once(s, 3 + i, launch + 0.20):
			s.moth_mask = int(s.moth_mask) & ~(1 << i)
			_hit_once(manager, s, s.victim, apply_hit, i)
			if s.finished or not manager._living(s.victim):
				return true
	return false

func _advance_flail(manager, s: Dictionary, old: float, enemies: Array, apply_hit: Callable) -> void:
	if float(s.age) < FLAIL_START or old >= FLAIL_END:
		return
	var first := clampf((old - FLAIL_START) / (FLAIL_END - FLAIL_START), 0.0, 1.0)
	var last := clampf((float(s.age) - FLAIL_START) / (FLAIL_END - FLAIL_START), 0.0, 1.0)
	# Resolve the full turn even when a single long frame spans the entire swing.
	var samples := maxi(1, ceili((last - first) * 72.0))
	var start: Vector2 = s.pos
	for i in range(1, samples + 1):
		s.pos = _flail_head(manager, s, lerpf(first, last, float(i) / samples))
		_sweep(manager, s, start, s.pos, 0.25 * U, enemies, apply_hit)
		if s.finished:
			return
		start = s.pos

func _advance_die(manager, s: Dictionary, enemies: Array, apply_hit: Callable) -> void:
	var distance := clampf((float(s.age) - 0.12) / 0.20, 0.0, float(s.steps))
	s.pos = s.origin + s.dir * U * distance
	for step in int(s.steps):
		if not _once(s, step, 0.12 + 0.20 * (step + 1)):
			continue
		var start: Vector2 = s.origin + s.dir * step * U
		var end: Vector2 = start + s.dir * U
		for entry: Dictionary in enemies.duplicate():
			if not manager._living(entry):
				continue
			var at: Vector2 = entry.body.position
			if step > 0 and (at - start).dot(s.dir) <= 0.001:
				continue
			if _inside_strip(start, end, at, 0.35 * U) and _clear_path(manager, start, at):
				_hit_once(manager, s, entry, apply_hit, step)
				if s.finished:
					return

func _advance_distillate(manager, s: Dictionary, old: float, enemies: Array, apply_hit: Callable) -> void:
	var a: Vector2 = s.points[0]
	var b: Vector2 = s.points[1]
	if float(s.age) < 0.40:
		s.pos = s.origin.lerp(a, float(s.age) / 0.4)
		return
	var start := a.lerp(b, clampf((old - 0.40) / 0.32, 0.0, 1.0))
	var end := a.lerp(b, clampf((float(s.age) - 0.40) / 0.32, 0.0, 1.0))
	s.pos = end
	if old >= 0.72:
		return
	var half_size := Vector2(start.distance_to(end) * 0.5, 0.45 * U)
	for entry: Dictionary in enemies.duplicate():
		if not manager._living(entry):
			continue
		var target: Vector2 = entry.body.position
		if not _inside_box((start + end) * 0.5, s.dir, target, half_size):
			continue
		# Exposure is measured sideways from the wave at the target, independent of frame length.
		var foot := Geometry2D.get_closest_point_to_segment(target, a, b)
		if _clear_path(manager, foot, target):
			_hit_once(manager, s, entry, apply_hit)
			if s.finished:
				return

extends RefCounted
## The battle owns these dictionaries. Both views read the same clipped geometry and clock.

const U := 64.0
const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const RETURN_HIT := 8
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
const MOTH_FIRST_DIVE := 0.20
const MOTH_TRAIL := [0.0, 16.0, 30.0]
const STAMP_DROP_START := 0.245
const STAMP_IMPACT := 0.42
const JAWS_IMPACT := 0.36
const DIE_START := 0.12
const DIE_BEAT := 0.20
const LIFETIMES := {RIBBON:0.96, MOTHS:0.96, STAMP:0.78, FLAIL:1.06, PRISM:0.34,
	JAWS:1.18, MICA:INF, DIE:1.42,
	SHUTTLE:0.64, DISTILLATE:0.90, SCALES:0.82}

var _mica: Dictionary = {}
var _mica_enemies: Array = []
var _sequence := 0
var _ribbon_casts := 0

func clear() -> void:
	_mica = {}
	_mica_enemies = []
	_ribbon_casts = 0

func mica_layers() -> int:
	return 0 if _mica.get("finished", true) else int(_mica.layers)

func absorb_mica(manager, amount: float, at: Vector2) -> float:
	if amount <= 0.0 or mica_layers() <= 0:
		return 0.0
	_mica.layers -= 1
	_mica.pos = at
	_mica.player_pos = at
	var absorbed := minf(amount, float(_mica.absorb))
	if manager.quality_mode:
		var rt: SkillRuntime = _mica.runtime
		var cast: Dictionary = _mica.family_cast
		var result: Dictionary = manager.quality_amount(rt, cast, float(_mica.absorb) * float(rt.value("power")), 2.0)
		absorbed = minf(amount, result.total)
		manager.quality_receipt(rt, cast, result, absorbed, 2.0, "absorb")
		if manager.quality_runes != null:
			var q = manager.quality_runes
			if _mica.layers == 0:
				var share: float = q.support.extra(q, MICA)
				if share > 0.0:
					_mica.layers = 1
					_mica.absorb = float(_mica.full_plate) * share
			if absorbed > 0.0:
				q.support.retort(q, MICA)
				if _mica.is_empty() or _mica.finished:
					return absorbed
	manager._emit_fx(_mica.runtime, "peel", at, at, _mica)
	if not _mica.is_empty() and not _mica.finished and _mica.reserve:
		_launch_reserve(manager, _mica, _mica_enemies, absorbed)
	return absorbed

func try_cast(manager, runtime: SkillRuntime, origin: Vector2, enemies: Array, context: Dictionary) -> bool:
	var id := runtime.skill_id
	if not LIFETIMES.has(id):
		return false
	if id == MICA and mica_layers() > 0:
		return true
	# Only natural casts need missing health. Kill repeats and their split copies
	# already earned their shot and cannot heal again.
	if id == SCALES and not manager._repeat_cast and float(context.get("missing_health", 0.0)) <= 0.0 and not manager.has_store_slot(id):
		return true
	var split_stamp: bool = id == STAMP and manager._supports_modifier(runtime, "split")
	var reach: float = runtime.range_px() * manager.stat_factor(runtime, "cast_range")
	var area: float = manager.stat_factor(runtime, "area_up")
	var visible: Array = []
	for entry: Dictionary in enemies:
		if manager._living(entry) and origin.distance_squared_to(entry.body.position) <= reach * reach:
			if _clear_path(manager, origin, entry.body.position) and (not split_stamp or _ground_ok(context, entry.body.position)):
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
		target = manager.densest_enemy(origin, reach, visible, 1.25 * U, enemies)
	else:
		target = manager.nearest_enemy(origin, reach, visible)
	var center: Vector2 = target.body.position
	var dir := origin.direction_to(center)
	if dir.is_zero_approx():
		dir = context.get("facing", Vector2.DOWN)
		dir = Vector2.DOWN if dir.is_zero_approx() else dir.normalized()
	var state := {"kind":"expanded", "id":id, "runtime":runtime, "origin":origin, "center":center,
		"dir":dir, "pos":center, "player_pos":origin, "victim":target, "partner":partner,
		"points":PackedVector2Array(), "age":0.0, "duration":LIFETIMES[id], "finished":false,
		"hits":{}, "damage":runtime.damage(), "event_bits":0, "reach":reach, "area_scale":area,
		"reversal":id in [RIBBON,DIE,DISTILLATE] and manager._supports_modifier(runtime, "reversal"),
		"echo_ready":manager._supports_modifier(runtime, "echo")}
	if not _prepare(manager, state, context):
		return true
	if not manager._begin_cast(runtime):
		return true
	if origin.distance_to(center) > runtime.range_px():
		manager.stat_trigger(runtime, "cast_range", manager._family_cast)
	_sequence += 1
	state.cast_id = _sequence
	if state.reversal:
		match id:
			RIBBON: state.turn_at = 0.78
			DIE: state.turn_at = DIE_START + int(state.steps) * DIE_BEAT
			DISTILLATE: state.turn_at = 0.72
		var leg_start := 0.18 if id == RIBBON else (DIE_START if id == DIE else 0.40)
		state.leg_duration = float(state.turn_at) - leg_start
		state.duration += state.leg_duration
	if id == RIBBON:
		_ribbon_casts += 1
	if id == MICA:
		state.absorb = float(state.absorb) * manager.resonance_factor(runtime,"absorb",manager._family_cast)
		state.full_plate = state.absorb
		if manager.quality_mode and manager.quality_runes != null:
			manager.quality_runes.support.extra(manager.quality_runes, MICA, true)
		_mica = state
		_mica_enemies = enemies
		manager.resonance_event(runtime, manager._family_cast,"guard",float(state.layers)*float(state.absorb))
	if split_stamp:
		_split_stamp(manager, state, visible)
		return true
	manager._add_active(state)
	manager._emit_fx(runtime, "cast", origin, center, state)
	return true

func _split_stamp(manager, state: Dictionary, visible: Array) -> void:
	var half := float(state.stamp_half) * ABILITIES.SPLIT_AREA_RATIO
	var targets: Array[Dictionary] = [state.victim]
	# Keep the original dense-group target, then cover the most separated enemies.
	while targets.size() < mini(manager.split_rays(), visible.size()):
		var furthest: Dictionary = {}
		var widest_gap := -1.0
		for candidate: Dictionary in visible:
			if targets.has(candidate):
				continue
			var gap := INF
			for chosen in targets:
				gap = minf(gap, chosen.body.position.distance_squared_to(candidate.body.position))
			if gap > widest_gap:
				widest_gap = gap
				furthest = candidate
		if furthest.is_empty():
			break
		targets.append(furthest)
	for i in targets.size():
		var target: Dictionary = targets[i]
		var at: Vector2 = target.body.position
		var branch := state.duplicate()
		branch.center = at
		branch.pos = at
		branch.victim = target
		branch.split_side = manager.split_side(i)
		branch.stamp_half = half
		branch.track_stamp = true
		branch.damage = float(state.damage) * manager.split_ratio()
		branch.outline = _outline(manager, at, state.dir, half, half)
		manager._add_active(branch)
		manager._emit_fx(branch.runtime, "cast", branch.origin, at, branch)
		if branch.finished:
			return

func _track_stamp(manager, s: Dictionary, enemies: Array, context: Dictionary) -> void:
	if not _valid_target(manager, s.victim, enemies):
		return
	var at: Vector2 = s.victim.body.position
	if at.is_equal_approx(s.center) or s.origin.distance_to(at) > s.reach:
		return
	if _ground_ok(context, at) and _clear_path(manager, s.origin, at) and _clear_path(manager, s.center, at):
		s.pos = at
		s.center = at
		s.outline = _outline(manager, at, s.dir, s.stamp_half, s.stamp_half)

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

func prepare_copper_stamp(manager, state: Dictionary, center: Vector2) -> void:
	state.center = center
	state.stamp_half = 0.9 * U * float(state.area_scale)
	state.outline = _outline(manager, center, state.dir, state.stamp_half, state.stamp_half)
	state.impact_at = 0.45 if manager.quality_mode else STAMP_IMPACT
	state.duration = LIFETIMES[STAMP]

func prepare_geode_jaws(manager, state: Dictionary, center: Vector2, impact_at := JAWS_IMPACT) -> void:
	var size := U * float(state.area_scale)
	state.center = center
	state.outline = _outline(manager, center, state.dir, 0.6 * size, 0.35 * size)
	state.impact_at = impact_at
	state.show_control = manager.quality_mode
	state.duration = impact_at + (float(LIFETIMES[JAWS]) - JAWS_IMPACT)

func bind_jaws(manager, state: Dictionary, entry: Dictionary) -> void:
	# Follow the duration of THIS control receipt, never an older freeze.
	var hold: float = manager.quality_freeze(state.runtime, state.family_cast, entry, 1.0)
	if hold > 0.0 and not state.finished and manager._living(entry):
		state.jaw_lock = {"body":weakref(entry.body), "until":state.age + hold}
		state.duration = maxf(state.duration, state.jaw_lock.until + 0.12)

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
			s.dive_time = 0.20 / manager.stat_factor(s.runtime, "shot_speed")
			var positions := PackedVector2Array()
			for i in 3:
				positions.append(_moth_perch(manager, s, i))
			s.moths = positions
			s.moth_starts = positions.duplicate()
			s.moth_mask = 7
		STAMP:
			prepare_copper_stamp(manager, s, c)
		FLAIL:
			s.pos = _flail_head(manager, s, 0.0)
		PRISM:
			s.pos = manager._flight_clip(p, p + dir * 0.45 * U)
			var points := PackedVector2Array()
			var can_fire := false
			var ray_reach: float = 5.0 * U * manager.stat_factor(s.runtime, "cast_range")
			for angle in [-16.0, 0.0, 16.0]:
				var end: Vector2 = manager._flight_clip(s.pos, s.pos + dir.rotated(deg_to_rad(angle)) * ray_reach)
				can_fire = can_fire or end.distance_squared_to(s.pos) > 0.04
				points.append(end)
			s.points = points
			return can_fire
		JAWS:
			prepare_geode_jaws(manager, s, c)
		MICA:
			s.pos = p
			s.facing = context.get("facing", Vector2.DOWN)
			s.layers = 3
			s.absorb = s.runtime.value("absorb", 6.0)
			s.reserve = manager._supports_modifier(s.runtime, "reserve")
		DIE:
			var steps := 0
			var sweep: Callable = context.get("clip_skill_width", Callable())
			for i in range(1, 4):
				var goal := p + dir * i * U
				var end: Vector2
				if sweep.is_valid():
					end = sweep.call(p, goal, 0.7 * U * float(s.area_scale))
				else:
					end = manager._flight_clip(p, goal)
				if end.distance_squared_to(goal) >= 0.04:
					break
				steps = i
			s.pos = p
			s.steps = steps
			s.duration = DIE_START + steps * DIE_BEAT + 0.70
			s.roll = {"landed":0, "last":p, "at":-1.0, "fraction":0.0, "stride":U}
			return steps > 0
		SHUTTLE:
			s.pos = p
			s.a = c
			s.b = s.partner.body.position
			var speed: float = manager.stat_factor(s.runtime, "shot_speed")
			s.first_at = 0.24 / speed
			s.second_at = 0.46 / speed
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
				var offset := dir.orthogonal() * (8.0 if i % 2 == 0 else -8.0) * float(s.area_scale)
				vents.append(manager._flight_clip(base, base + offset))
			s.vents = vents
			s.pos = p
		SCALES:
			s.pos = p
			s.launch_pos = p
			s.launch_at = 0.28
			s.impact_at = 0.28 + 0.30 / manager.stat_factor(s.runtime, "shot_speed")
			s.flight_limit = 5.0 * U * manager.stat_factor(s.runtime, "cast_range")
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
	if s.get("shard", false):
		return _advance_reserve(manager, s, delta, enemies, apply_hit)
	match s.id:
		RIBBON:
			_advance_ribbon(manager, s, old, enemies, apply_hit, false)
			if _returning(manager, s):
				_advance_ribbon(manager, s, old, enemies, apply_hit, true)
		MOTHS:
			if _advance_moths(manager, s, enemies, apply_hit):
				return true
		STAMP, JAWS:
			var jaws: bool = s.id == JAWS
			if s.get("track_stamp", false) and old < STAMP_DROP_START:
				_track_stamp(manager, s, enemies, context)
			if manager.quality_mode and s.age >= s.impact_at - 0.12 and old < s.impact_at:
				manager.try_pull(s.runtime, s.family_cast, s.center)
			if _once(s, 0, float(s.impact_at)):
				var half_size := Vector2(0.6, 0.35) * U * float(s.area_scale) if jaws else Vector2.ONE * float(s.stamp_half)
				for entry: Dictionary in enemies.duplicate():
					if manager._living(entry) and _inside_box(s.center, s.dir, entry.body.position, half_size):
						if _clear_path(manager, s.center, entry.body.position):
							var extra := not _inside_box(s.center, s.dir, entry.body.position, half_size / float(s.area_scale))
							_hit_once(manager, s, entry, apply_hit, 0, extra)
							if s.finished:
								return true
							if jaws and manager._living(entry) and (manager.quality_mode or (not entry.get("boss", false) and not entry.get("elite", false))):
								if manager.quality_mode:
									if not s.get("locked_one", false):
										bind_jaws(manager, s, entry)
										s.locked_one = true
								else:
									entry.root_left = maxf(float(entry.get("root_left", 0.0)), 0.65)
		FLAIL:
			_advance_flail(manager, s, old, enemies, apply_hit)
		PRISM:
			if _once(s, 0, 0.18):
				for entry: Dictionary in enemies.duplicate():
					if not manager._living(entry):
						continue
					for end: Vector2 in s.points:
						if _inside_strip(s.pos, end, entry.body.position, 0.12 * U * float(s.area_scale)) and _clear_path(manager, s.pos, entry.body.position):
							var extra: bool = s.area_scale > 1.0
							if extra:
								for ray_end: Vector2 in s.points:
									if _inside_strip(s.pos, ray_end, entry.body.position, 0.12 * U):
										extra = false
										break
							_hit_once(manager, s, entry, apply_hit, 0, extra)
							break
					if s.finished:
						return true
		MICA:
			_mica_enemies = enemies
			s.pos = player_pos
			s.facing = context.get("facing", s.facing)
			return int(s.layers) <= 0
		DIE:
			_advance_die(manager, s, enemies, apply_hit)
		SHUTTLE:
			if _advance_shuttle(manager, s, old, enemies, apply_hit):
				return true
		DISTILLATE:
			_advance_distillate(manager, s, old, enemies, apply_hit, false)
			if _returning(manager, s):
				_advance_distillate(manager, s, old, enemies, apply_hit, true)
		SCALES:
			if _advance_scales(manager, s, old, enemies, apply_hit, context):
				return true
	if not s.finished and s.has("echo_candidate"):
		if manager._living(s.echo_candidate):
			manager.echo_mark(s.id, s.echo_candidate)
			s.echo_ready = false
		s.erase("echo_candidate")
	return float(s.age) + 0.000001 >= float(s.duration)

func _returning(manager, s: Dictionary) -> bool:
	if s.finished or not s.reversal or float(s.age) + 0.000001 < float(s.turn_at):
		return false
	if _once(s, 14, s.turn_at):
		manager._emit_fx(s.runtime, "reversal", s.pos, s.origin, s)
	return not s.finished

func _launch_reserve(manager, armor: Dictionary, enemies: Array, absorbed: float) -> void:
	var target: Dictionary = {}
	var nearest_sq := (3.0 * U) ** 2
	for entry: Dictionary in enemies:
		if not manager._living(entry):
			continue
		var distance: float = armor.pos.distance_squared_to(entry.body.position)
		if distance <= nearest_sq and (target.is_empty() or distance < nearest_sq) and _clear_path(manager, armor.pos, entry.body.position):
			nearest_sq = distance
			target = entry
	if target.is_empty():
		return
	var shard := {"kind":"expanded", "id":MICA, "runtime":armor.runtime, "shard":true, "family_cast":armor.get("family_cast", {}),
		"victim":target, "damage":absorbed * 2.0, "pos":armor.pos,
		"dir":Vector2(armor.pos).direction_to(target.body.position), "remaining":3.0 * U,
		"age":0.0, "duration":0.5, "finished":false}
	manager._add_active(shard)
	manager._emit_fx(shard.runtime, "reserve_release", shard.pos, target.body.position, shard)

func _advance_reserve(manager, s: Dictionary, delta: float, enemies: Array, apply_hit: Callable) -> bool:
	if not _valid_target(manager, s.victim, enemies):
		return true
	var goal: Vector2 = s.victim.body.position
	var start: Vector2 = s.pos
	var intended := start.move_toward(goal, minf(delta * 520.0, s.remaining))
	s.dir = start.direction_to(goal)
	s.pos = manager._flight_clip(start, intended)
	s.remaining -= start.distance_to(s.pos)
	if not intended.is_equal_approx(s.pos):
		return true
	if goal.is_equal_approx(s.pos):
		manager._hit(s.runtime, s.victim, apply_hit, 1.0, 0.0, 0.0, false, s.damage)
		return true
	return float(s.remaining) <= 0.001 or float(s.age) >= float(s.duration)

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
			_hit_once(manager, s, s.partner, apply_hit, 1)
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
	if s.launch_pos.distance_to(s.center) > s.flight_limit or not _fly_to(manager, s, s.center, maxf(old, s.launch_at), s.impact_at):
		return true
	if _once(s, 1, s.impact_at) and _hit_once(manager, s, s.victim, apply_hit) > 0.0 and not s.finished:
		manager._apply_ability(s.runtime, s.center, enemies, apply_hit, s.victim, s)
		if s.finished:
			return true
		var heal: Callable = context.get("heal", Callable())
		if heal.is_valid():
			s.healed = manager.quality_heal(s.runtime, s.heal_amount, heal, s.family_cast)
	return false

func _quality_area_contacts(manager, s: Dictionary, part: int) -> int:
	var count := 0
	for enemy in manager.quality_enemies:
		if not manager._living(enemy):
			continue
		var p: Vector2 = enemy.body.position
		var hit := false
		match s.id:
			STAMP, JAWS:
				var half := Vector2(0.6,0.35) * U * float(s.area_scale) if s.id == JAWS else Vector2.ONE * float(s.stamp_half)
				hit = _inside_box(s.center,s.dir,p,half)
			PRISM:
				for end: Vector2 in s.points:
					if _inside_strip(s.pos,end,p,0.12 * U * float(s.area_scale)):
						hit = true
						break
			FLAIL:
				hit = absf(p.distance_to(s.origin) - 1.45*U) <= 0.25 * U * float(s.area_scale)
			RIBBON, DISTILLATE:
				var width := (0.18 if s.id == RIBBON else 0.45) * U * float(s.area_scale)
				for i in range(1,s.points.size()):
					var a: Vector2 = s.points[i-1]
					var b: Vector2 = s.points[i]
					var at := Geometry2D.get_closest_point_to_segment(p,a,b) if a != b else a
					if at.distance_to(p) <= width:
						hit = true
						break
			DIE:
				var start: Vector2 = s.origin + s.dir * part * U
				hit = _inside_strip(start,start+Vector2(s.dir)*U,p,0.35 * U * float(s.area_scale))
		if hit:
			count += 1
	return maxi(1,count)

func _hit_once(manager, s: Dictionary, entry: Dictionary, apply_hit: Callable, part := 0, expanded_only := false) -> float:
	if s.finished or not manager._living(entry):
		return 0.0
	var key: int = entry.body.get_instance_id()
	var flag := 1 << part
	var prior := int(s.hits.get(key, 0))
	if prior & flag:
		return 0.0
	s.hits[key] = prior | flag
	var returning := part == RETURN_HIT
	var ratio := ABILITIES.REVERSAL_DAMAGE_RATIO * float(manager.damage_scale) if returning else 1.0
	if manager.quality_mode:
		if returning:
			ratio = [0.0,0.60,0.75,0.90][manager.rune_rank(s.runtime.skill_id,"reversal",int(s.family_cast.serial))]
			if s.id == DIE and int(s.steps) == 3:
				ratio *= 10.0 / 9.0
		elif s.id in [MOTHS,DIE] and part == 2:
			ratio *= 10.0 / 9.0
		if s.id in [STAMP,JAWS,PRISM,FLAIL,RIBBON,DISTILLATE,DIE]:
			var groups: Dictionary = s.get("area_groups",{})
			if not groups.has(part):
				groups[part] = _quality_area_contacts(manager,s,part)
				s.area_groups = groups
			var size := int(groups[part])
			ratio /= mini(3,size)
			s.family_cast.share = float(mini(3,size)) / size
	if manager.quality_mode and returning and manager.quality_runes != null:
		return manager.quality_runes.paths.native_damage(manager.quality_runes,s,entry,ratio * float(s.damage))
	var received: float = manager._hit(s.runtime, entry, apply_hit, ratio, 0.0, 0.0, not returning, float(s.damage), part)
	if manager.quality_mode and received > 0.0:
		if expanded_only:
			manager.stat_trigger(s.runtime, "area_up", s.family_cast)
		if s.id in [MOTHS, SHUTTLE, SCALES]:
			manager.stat_trigger(s.runtime, "shot_speed", s.family_cast)
	if received > 0.0 and not s.finished and s.echo_ready and manager._living(entry):
		var candidate: Dictionary = s.get("echo_candidate", {})
		if not manager._living(candidate) or s.center.distance_squared_to(entry.body.position) < s.center.distance_squared_to(candidate.body.position):
			s.echo_candidate = entry
	return received

func _inside_box(center: Vector2, dir: Vector2, at: Vector2, half_size: Vector2) -> bool:
	var offset := at - center
	return absf(offset.dot(dir)) <= half_size.x + 0.001 and absf(offset.cross(dir)) <= half_size.y + 0.001

func _inside_strip(start: Vector2, end: Vector2, at: Vector2, half_width: float) -> bool:
	var length := start.distance_to(end)
	if length < 0.001:
		return false
	return _inside_box((start + end) * 0.5, (end - start) / length, at, Vector2(length * 0.5, half_width))

func _sweep(manager, s: Dictionary, start: Vector2, end: Vector2, radius: float, enemies: Array, apply_hit: Callable, part := 0) -> void:
	for entry: Dictionary in enemies.duplicate():
		if not manager._living(entry):
			continue
		if int(s.hits.get(entry.body.get_instance_id(), 0)) & (1 << part):
			continue
		var at: Vector2 = entry.body.position
		var nearest := start if start.is_equal_approx(end) else Geometry2D.get_closest_point_to_segment(at, start, end)
		if at.distance_squared_to(nearest) > radius * radius:
			continue
		if s.id == FLAIL and not _clear_path(manager, s.origin, at):
			continue
		if _clear_path(manager, nearest, at):
			var extra := false
			var base_radius := radius / float(s.area_scale)
			if s.area_scale > 1.0 and nearest.distance_to(at) > base_radius:
				extra = not _within_original_sweep(manager, s, at, base_radius)
			_hit_once(manager, s, entry, apply_hit, part, extra)
			if s.finished:
				return

# Check the full unmodified path. A wider head can touch an enemy earlier in
# the same sweep without adding it to the skill's original footprint.
func _within_original_sweep(manager, s: Dictionary, at: Vector2, radius: float) -> bool:
	var path: PackedVector2Array
	if s.id == FLAIL:
		if not s.has("arc_path"):
			var arc := PackedVector2Array()
			for i in 73:
				arc.append(_flail_head(manager, s, i / 72.0))
			s.arc_path = arc
		path = s.arc_path
	else:
		path = s.points
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var closest := a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(at, a, b)
		if closest.distance_to(at) <= radius and _clear_path(manager, closest, at):
			return true
	return false

func _advance_ribbon(manager, s: Dictionary, old: float, enemies: Array, apply_hit: Callable, returning: bool) -> void:
	var begin := 0.78 if returning else 0.18
	if float(s.age) < begin or old >= begin + 0.60:
		return
	var first := clampf((old - begin) / 0.60, 0.0, 1.0) * float(s.length)
	var last := clampf((float(s.age) - begin) / 0.60, 0.0, 1.0) * float(s.length)
	var walked := 0.0
	for i in range(1, s.points.size()):
		var a: Vector2 = s.points[-i] if returning else s.points[i - 1]
		var b: Vector2 = s.points[-i - 1] if returning else s.points[i]
		var length := a.distance_to(b)
		if walked + length >= first and walked <= last and length > 0.001:
			var start := a.move_toward(b, maxf(0.0, first - walked))
			s.pos = a.move_toward(b, maxf(0.0, last - walked))
			_sweep(manager, s, start, s.pos, 0.18 * U * float(s.area_scale), enemies, apply_hit, RETURN_HIT if returning else 0)
			if s.finished:
				return
		walked += length

func _waiting_moth(manager, s: Dictionary, i: int) -> Vector2:
	var perch := _moth_perch(manager, s, i)
	if not s.has("orbit_from") or float(s.age) >= MOTH_FIRST_DIVE:
		return perch
	# Leave the rim in formation, then brake at each live perch before the first dive.
	var tangent: Vector2 = s.orbit_tangent
	var rim: Vector2 = s.orbit_from - tangent * float(MOTH_TRAIL[i])
	var control := rim + tangent * minf(42.0, rim.distance_to(perch) * 0.45)
	var t := float(s.age) / MOTH_FIRST_DIVE
	if not s.has("moth_dirs"):
		s.moth_dirs = PackedVector2Array([tangent, tangent, tangent])
	s.moth_dirs[i] = rim.bezier_derivative(control, perch, perch, t).normalized()
	return rim.bezier_interpolate(control, perch, perch, t)

func _advance_moths(manager, s: Dictionary, enemies: Array, apply_hit: Callable) -> bool:
	if not _valid_target(manager, s.victim, enemies):
		return true
	s.center = s.victim.body.position
	for i in 3:
		if not (int(s.moth_mask) & (1 << i)):
			continue
		var launch := MOTH_FIRST_DIVE + 0.22 * i
		if not _fired(s, i):
			s.moths[i] = _waiting_moth(manager, s, i)
			if not _once(s, i, launch):
				continue
			s.moth_starts[i] = s.moths[i]
		var previous: Vector2 = s.moths[i]
		var start: Vector2 = s.moth_starts[i]
		var next := start.lerp(s.center, clampf((float(s.age) - launch) / float(s.dive_time), 0.0, 1.0))
		s.moths[i] = manager._flight_clip(previous, next)
		if next.distance_squared_to(s.moths[i]) >= 0.04:
			s.moth_mask = int(s.moth_mask) & ~(1 << i)
		elif _once(s, 3 + i, launch + float(s.dive_time)):
			s.moth_mask = int(s.moth_mask) & ~(1 << i)
			var impact: Vector2 = s.victim.body.position
			if _hit_once(manager, s, s.victim, apply_hit, i) > 0.0 and not s.finished:
				# Keep the contact independent of the target's next position or despawn.
				s.moth_contact = {"at":impact, "age":s.age, "index":i, "dir":start.direction_to(impact)}
				manager._apply_ability(s.runtime, impact, enemies, apply_hit, s.victim, s)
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
		_sweep(manager, s, start, s.pos, 0.25 * U * float(s.area_scale), enemies, apply_hit)
		if s.finished:
			return
		start = s.pos

func _advance_die(manager, s: Dictionary, enemies: Array, apply_hit: Callable) -> void:
	var turns := maxf(0.0, (float(s.age) - DIE_START) / DIE_BEAT)
	var distance := minf(turns, float(s.steps))
	s.pos = s.origin + s.dir * U * distance
	for step in int(s.steps):
		if not _once(s, step, DIE_START + DIE_BEAT * (step + 1)):
			continue
		_land_die(manager, s, step, false, enemies, apply_hit)
		if s.finished:
			return
	if _returning(manager, s):
		var retreat := clampf((float(s.age) - float(s.turn_at)) / DIE_BEAT, 0.0, float(s.steps))
		s.pos = s.origin + s.dir * U * (int(s.steps) - retreat)
		for step in int(s.steps):
			if _once(s, 3 + step, float(s.turn_at) + DIE_BEAT * (step + 1)):
				_land_die(manager, s, int(s.steps) - step, true, enemies, apply_hit)
				if s.finished:
					return
	s.roll.fraction = clampf(turns - int(s.roll.landed), 0.0, 1.0)

func _land_die(manager, s: Dictionary, step: int, returning: bool, enemies: Array, apply_hit: Callable) -> void:
	var start: Vector2 = s.origin + s.dir * step * U
	var end: Vector2 = start + s.dir * (-U if returning else U)
	# The entire strip lands on this tick. Its midpoint, not the far edge,
	# is the visual centre for both the regular and the returning face.
	s.roll.landed += 1
	s.roll.last = (start + end) * 0.5
	s.roll.at = s.age
	for entry: Dictionary in enemies.duplicate():
		if not manager._living(entry):
			continue
		var at: Vector2 = entry.body.position
		if not returning and step > 0 and (at - start).dot(s.dir) <= 0.001:
			continue
		if _inside_strip(start, end, at, 0.35 * U * float(s.area_scale)) and _clear_path(manager, start, at):
			var extra := not _inside_strip(start, end, at, 0.35 * U)
			_hit_once(manager, s, entry, apply_hit, RETURN_HIT if returning else step, extra)
			if s.finished:
				return

func _advance_distillate(manager, s: Dictionary, old: float, enemies: Array, apply_hit: Callable, returning: bool) -> void:
	var a: Vector2 = s.points[1] if returning else s.points[0]
	var b: Vector2 = s.points[0] if returning else s.points[1]
	if float(s.age) < 0.40:
		s.pos = s.origin.lerp(a, float(s.age) / 0.4)
		return
	var begin := 0.72 if returning else 0.40
	if old >= begin + 0.32:
		return
	var start := a.lerp(b, clampf((old - begin) / 0.32, 0.0, 1.0))
	var end := a.lerp(b, clampf((float(s.age) - begin) / 0.32, 0.0, 1.0))
	s.pos = end
	if returning and start.is_equal_approx(end):
		return
	var half_size := Vector2(start.distance_to(end) * 0.5, 0.45 * U * float(s.area_scale))
	for entry: Dictionary in enemies.duplicate():
		if not manager._living(entry):
			continue
		var target: Vector2 = entry.body.position
		if not _inside_box((start + end) * 0.5, s.dir, target, half_size):
			continue
		# Exposure is measured sideways from the wave at the target, independent of frame length.
		var foot := Geometry2D.get_closest_point_to_segment(target, a, b)
		if _clear_path(manager, foot, target):
			var extra := absf((target - start).cross(s.dir)) > 0.45 * U
			_hit_once(manager, s, entry, apply_hit, RETURN_HIT if returning else 0, extra)
			if s.finished:
				return

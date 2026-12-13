extends RefCounted

const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
const U := 64.0
const LAMP := "sk_sulfur_wick_lamp"
const SIEVE := "sk_roasting_sieve"
const WEIR := "sk_drip_weir"
const SIPHON := "sk_siphon_tube"
const REED := "sk_quartz_reed"
const ANVIL := "sk_calcite_anvil"
const BANDAGE := "sk_pulse_bandage"
const NEEDLE := "sk_dual_chamber_needle"
const MOBILITY := ["sk_wind_boots", "sk_return_wind_powder", "sk_feather_draught", "sk_dew_tonic"]


static func repeat_cast(m, s: Dictionary, origin: Vector2, enemies: Array, context: Dictionary) -> bool:
	var rt: SkillRuntime = s.runtime
	if not m.has_skill(rt.skill_id):
		return true
	if rt.skill_id == &"sk_mica_armor" and m.mica_layers() > 0:
		return false
	if String(rt.skill_id) in MOBILITY:
		rt.config["repeat_ready"] = true
		rt.config["repeat_source_cast"] = {
			"skill_id": String(rt.skill_id),
			"resonance_serial": int(s.family_cast.get("resonance_serial", s.family_cast.get("serial", 0))),
			"res_stat_kind": str(s.family_cast.get("res_stat_kind", "")),
			"res_size": int(s.family_cast.get("res_size", 0))
		}
		return true
	var before: int = m.quality_sequence
	m._repeat_cast = true
	if not m._cast_extension(rt, origin, enemies, context):
		var reach: float = rt.range_px() * m.stat_factor(rt, "cast_range")
		var target: Dictionary = m.densest_enemy(origin, reach, enemies) if rt.behavior() == &"bottle" else m.nearest_enemy(origin, reach, enemies)
		if not target.is_empty() and m._begin_cast(rt):
			if origin.distance_to(target.body.position) > rt.range_px():
				m.stat_trigger(rt, "cast_range", m._family_cast)
			m._cast(rt, origin, target, enemies)
	m._repeat_cast = false
	if m.quality_sequence > before and m.quality_runes != null:
		m.quality_runes.trigger(rt.skill_id, "split", int(s.family_cast.get("serial",0)))
	return true

static func _targets(m, at: Vector2, reach: float, enemies: Array) -> Array:
	var list: Array = []
	for e: Dictionary in enemies:
		if m._living(e) and at.distance_to(e.body.position) <= reach and m._flight_clip(at, e.body.position).distance_to(e.body.position) < 1.0:
			list.append(e)
	list.sort_custom(func(a, b): return at.distance_squared_to(a.body.position) < at.distance_squared_to(b.body.position))
	return list

static func _ground_allowed(context: Dictionary, at: Vector2, target: Vector2) -> bool:
	var covers: Callable = context.get("ground_effect_reaches",Callable())
	return not covers.is_valid() or bool(covers.call(at,target))


static func _ratio(e: Dictionary) -> float:
	return float(e.hp) / maxf(float(e.get("max_hp", e.hp)), 1.0)

static func try_cast(m, rt: SkillRuntime, origin: Vector2, enemies: Array, context: Dictionary) -> bool:
	var id := String(rt.skill_id)
	var trap: bool = m.rune_rank(id, "trap") > 0
	var focus: bool = m.rune_rank(id, "focus") > 0
	if not id in CAT.NEW_IDS and not trap and not focus:
		return false
	var targets := _targets(m, origin, rt.range_px() * m.stat_factor(rt, "cast_range"), enemies)
	if not focus and id in [WEIR,ANVIL,REED,"sk_blast_flask","sk_copper_stamp","sk_geode_jaws"]:
		targets = targets.filter(func(e): return _ground_allowed(context,origin,e.body.position))
	if targets.is_empty():
		return true
	if id == BANDAGE and float(context.get("missing_health", 0.0)) <= 0.0 and m.rune_rank(id, "store") == 0:
		return true
	if not m._begin_cast(rt):
		return true
	var cast: Dictionary = m._family_cast
	if trap:
		var weak_manager: WeakRef = weakref(m)
		m.quality_runes.place_trap(id, origin, func(victim: Dictionary):
			var manager: Variant = weak_manager.get_ref()
			if manager != null and manager.has_skill(rt.skill_id) and manager._living(victim):
				_start(manager, rt, origin, [victim], cast, true))
	else:
		_start(m, rt, origin, targets, cast, false)
	return true

static func _start(m, rt: SkillRuntime, origin: Vector2, targets: Array, cast: Dictionary, trapped: bool) -> void:
	var id := String(rt.skill_id)
	if id == LAMP:
		targets.sort_custom(func(a, b): return _ratio(a) < _ratio(b))
	elif id == SIEVE:
		targets.sort_custom(func(a, b): return not a.get("family_fire_mark", false) and b.get("family_fire_mark", false))
	var target: Dictionary = targets[0]
	var pos: Vector2 = target.body.position
	if not trapped and origin.distance_to(pos) > rt.range_px():
		m.stat_trigger(rt, "cast_range", cast)
	var area: float = m.stat_factor(rt, "area_up", cast)
	if id == BANDAGE:
		pos = origin
	var dir := origin.direction_to(pos)
	if dir.is_zero_approx():
		dir = Vector2(m.quality_context.get("facing", Vector2.RIGHT)).normalized()
		if dir.is_zero_approx():
			dir = Vector2.RIGHT
	if trapped and id in [m.SIMPLE_FAMILY.DROP, m.SIMPLE_FAMILY.SPRING, m.SIMPLE_FAMILY.FORK]:
		m.SIMPLE_FAMILY.start_trap(m, rt, origin, dir, target, cast, area)
		return
	var s := {"kind":"quality_weir" if id == WEIR else "quality_skill", "runtime":rt, "id":id,
		"family_cast":cast, "origin":origin, "pos":pos, "dir":dir, "age":0.0, "step":0,
		"victim":target, "targets":targets.slice(0, 4), "finished":false, "trapped":trapped,
		"radius":0.55 * U * area, "area_scale":area, "seen":{}, "missing":float(m.quality_context.get("missing_health", 0.0))}
	if id == WEIR:
		s.duration = 2.0 + m.zone_extension(rt, cast)
	if id == LAMP:
		s.impact_at = 0.25
	elif id == REED:
		s.impact_at = 0.60
	if id == NEEDLE:
		s.pos = origin
		s.speed = 475.0 * m.stat_factor(rt, "shot_speed", cast)
	if id == ANVIL:
		s.pos = pos - dir * (0.5 * U)
	if trapped:
		s.pos = origin
		if id == m.expanded.STAMP:
			m.expanded.prepare_copper_stamp(m, s, origin)
			s.radius = s.stamp_half
		elif id == m.expanded.JAWS:
			m.expanded.prepare_geode_jaws(m, s, origin, 0.18)
			s.radius = 0.65 * U * area
		elif id == m.BLAST_FLASK:
			s.radius = rt.radius_px() * area
			s.impact_at = 0.18
	s.direction = dir
	s.points = []
	for entry: Dictionary in s.targets:
		s.points.append(Vector2(entry.body.position))
	if id == SIEVE:
		var center := Vector2.ZERO
		for point: Vector2 in s.points:
			center += point
		s.sieve_center = center / s.points.size()
		s.impact_at = 0.15
	m._add_active(s)
	if m.rune_rank(id, "focus", int(cast.get("serial",0))) > 0:
		m._emit_fx(rt, "focus", origin, pos, {"fx_id":"quality_rune_fx", "host":id,
			"target_body":target.body, "duration":0.22})
	else:
		m._emit_fx(rt, "cast", origin, origin if trapped else pos, s)

static func _impact(m, s: Dictionary, at: Vector2, radius := 42.0, effect := "impact", direction := Vector2.ZERO) -> void:
	if direction.is_zero_approx():
		direction = s.direction
	var visual := {"radius":radius, "direction":direction, "points":s.points, "effect":effect, "area_scale":s.area_scale}
	if s.id == REED:
		visual.origin = s.pos
	m._emit_fx(s.runtime, "impact", at, at, visual)

static func _hit_list(m, s: Dictionary, enemies: Array, hit: Callable, fringe: Array = []) -> bool:
	var count := enemies.size()
	if count == 0:
		return false
	var norm := float(mini(3, count))
	var landed := false
	s.family_cast.share = norm / count
	for enemy: Dictionary in enemies:
		if m._hit(s.runtime, enemy, hit, 1.0 / norm) > 0.0:
			landed = true
			if fringe.has(enemy):
				m.stat_trigger(s.runtime, "area_up", s.family_cast)
		if s.finished:
			break
	s.family_cast.share = 1.0
	return landed

static func advance(m, s: Dictionary, dt: float, player: Vector2, enemies: Array, hit: Callable, context: Dictionary) -> bool:
	var rt: SkillRuntime = s.runtime
	var id: String = s.id
	s.age += dt
	var victim: Dictionary = s.victim
	if id == LAMP and m._living(victim):
		s.pos = victim.body.position
	elif id in [SIEVE, SIPHON]:
		s.points.clear()
		var ends: Array = s.targets.slice(0, 2) if id == SIPHON else s.targets
		for end: Dictionary in ends:
			if m._living(end):
				s.points.append(Vector2(end.body.position))
	var serial := int(s.family_cast.get("serial",0))
	var focus_level: int = m.rune_rank(id, "focus", serial)
	if focus_level > 0:
		if s.age < 0.22:
			return false
		if m._living(victim):
			var hit_at: Vector2 = victim.body.position
			var original := 10.0 if id == SIEVE else (30.0 if id == "sk_wash_bottle" else rt.damage() / float(rt.value("power")))
			var raw := original * float(rt.value("power")) * float([1.0,1.30,1.55,1.8][focus_level])
			if m._hit(rt, victim, hit, 1.0, 0.0, 0.0, true, raw) > 0.0:
				m._emit_fx(rt, "focus_hit", hit_at, hit_at, {"fx_id":"quality_rune_fx",
					"host":id, "duration":0.24, "direction":Vector2(s.origin).direction_to(hit_at)})
				m.quality_runes.trigger(id, "focus", serial)
		return true
	match id:
		LAMP:
			if s.age < s.impact_at:
				return false
			if m._living(victim):
				var contact: Vector2 = victim.body.position
				if m._hit(rt, victim, hit) > 0.0 and not s.finished:
					_impact(m, s, contact)
		SIEVE:
			if s.age < s.impact_at:
				return false
			for e: Dictionary in s.targets:
				if m._living(e):
					var contact: Vector2 = e.body.position
					var dealt: float = m._hit(rt, e, hit)
					if s.finished:
						break
					if dealt > 0.0:
						_impact(m, s, contact, 20.0)
		WEIR:
			var inside: Array = []
			var fringe: Array = []
			for e in enemies.duplicate():
				if not m._living(e):
					continue
				var offset: Vector2 = e.body.position - s.pos
				if not _ground_allowed(context,s.pos,e.body.position):
					continue
				if absf(offset.dot(s.dir)) <= 1.4 * U and absf(offset.cross(s.dir)) <= s.radius:
					inside.append(e)
					var extra_width := absf(offset.cross(s.dir)) > float(s.radius) / float(s.area_scale)
					if extra_width:
						fringe.append(e)
					var key: int = e.body.get_instance_id()
					if s.seen.size() < 2 and not s.seen.has(key):
						s.seen[key] = true
						var before := float(e.get("slow_left", 0.0))
						m.quality_slow(rt, s.family_cast, e, 0.4, 1.0)
						if e.get("slow_left", 0.0) > before:
							if extra_width:
								m.stat_trigger(rt, "area_up", s.family_cast)
							if s.age > 2.0 and s.duration > 2.0:
								m.stat_trigger(rt, "zone_time", s.family_cast)
			while int(s.step) + 1 <= minf(s.age + 0.0001, s.duration):
				s.step += 1
				if _hit_list(m, s, inside, hit, fringe):
					if s.step > 2:
						m.stat_trigger(rt, "zone_time", s.family_cast)
				_impact(m, s, s.pos, s.radius)
			return s.age >= s.duration
		SIPHON:
			if s.age < 0.22:
				return false
			var ends: Array = s.targets.slice(0, 2).filter(func(e): return m._living(e))
			var middle: Vector2 = ends[0].body.position.lerp(ends[1].body.position, 0.5) if ends.size() == 2 else Vector2.ZERO
			if ends.size() == 2:
				_impact(m, s, middle, 34.0)
			for e in ends:
				m._hit(rt, e, hit)
				if ends.size() == 2 and m._living(e):
					var to_middle := middle - Vector2(e.body.position)
					m.quality_move(rt, s.family_cast, e, to_middle.limit_length(1.5 * U), to_middle.length())
		REED, ANVIL:
			if s.age < (s.impact_at if id == REED else 0.32):
				return false
			var caught: Array = []
			var fringe: Array = []
			var scale: float = s.area_scale
			for e in _targets(m, s.pos, 1.5 * U * scale, enemies):
				if not _ground_allowed(context,s.pos,e.body.position):
					continue
				var offset: Vector2 = e.body.position - s.pos
				if offset.dot(s.dir) >= -16 * scale and absf(offset.cross(s.dir)) < 0.75 * U * scale:
					caught.append(e)
					if offset.length() > 1.5 * U or offset.dot(s.dir) < -16.0 or absf(offset.cross(s.dir)) >= 0.75 * U:
						fringe.append(e)
			if id == REED:
				for angle in [-0.40,0.0,0.40]:
					var ray := Vector2(s.dir).rotated(float(angle))
					var endpoint := Vector2(s.pos) + ray * U * scale
					_impact(m, s, endpoint, 22.0 * scale, "impact", ray)
			else:
				_impact(m,s,Vector2(s.pos) + Vector2(s.dir) * U * 0.5,60.0)
			_hit_list(m, s, caught, hit, fringe)
			if id == ANVIL:
				var pushed := 0
				for e in caught:
					if m.quality_move(rt, s.family_cast, e, Vector2(s.dir) * 2.0 * U) > 0.0:
						pushed += 1
					if pushed >= 2:
						break
		BANDAGE:
			s.pos = player
			if s.age < 2.0 and float(context.get("missing_health", 0.0)) <= s.missing and not s.get("injured", false):
				return false
			if m.quality_heal(rt, float(rt.value("heal")), context.get("heal", Callable()), s.family_cast) > 0.0:
				_impact(m, s, player, 42.0, "heal")
		NEEDLE:
			if s.step == 0:
				if not m._living(victim):
					return true
				var goal: Vector2 = victim.body.position
				s.direction = Vector2(s.pos).direction_to(goal)
				var intended := Vector2(s.pos).move_toward(goal, dt * float(s.speed))
				s.pos = m._flight_clip(s.pos, intended)
				if not Vector2(s.pos).is_equal_approx(intended):
					return true
				if Vector2(s.pos).distance_to(goal) > 1.0:
					return false
				if m._hit(rt, victim, hit) <= 0.0:
					return true
				m.stat_trigger(rt, "shot_speed", s.family_cast)
				s.step = 1
				s.age = 0.0
				s.pickup_duration = 3.0 * m.resonance_factor(rt, "duration", s.family_cast)
				_impact(m, s, goal)
				return false
			if player.distance_to(s.pos) <= 24.0:
				if m.quality_heal(rt, float(rt.value("heal")), context.get("heal", Callable()), s.family_cast) > 0.0:
					_impact(m, s, player, 32.0, "heal")
			else:
				return s.age >= s.pickup_duration
		"sk_blast_flask", "sk_copper_stamp", "sk_geode_jaws":
			if s.age < s.impact_at:
				return false
			if s.step == 0:
				s.step = 1
				var at: Vector2 = s.origin
				var caught := _targets(m, at, s.radius, enemies).filter(
					func(e): return _ground_allowed(context,at,e.body.position))
				var base_radius := float(s.radius) / float(s.area_scale)
				var fringe := caught.filter(func(e): return at.distance_to(e.body.position) > base_radius)
				if id == m.BLAST_FLASK:
					_impact(m, s, at, s.radius)
				_hit_list(m, s, caught, hit, fringe)
				if id == m.expanded.JAWS and not s.finished and not caught.is_empty() and m._living(caught[0]):
					m.expanded.bind_jaws(m, s, caught[0])
			return s.age >= float(s.get("duration", 0.0))
	return true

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
		return true
	var before: int = m.quality_sequence
	m._repeat_cast = true
	if not m._cast_extension(rt, origin, enemies, context):
		var target: Dictionary = m.densest_enemy(origin, rt.range_px(), enemies) if rt.behavior() == &"bottle" else m.nearest_enemy(origin, rt.range_px(), enemies)
		if not target.is_empty() and m._begin_cast(rt):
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

static func _ratio(e: Dictionary) -> float:
	return float(e.hp) / maxf(float(e.get("max_hp", e.hp)), 1.0)

static func try_cast(m, rt: SkillRuntime, origin: Vector2, enemies: Array, context: Dictionary) -> bool:
	var id := String(rt.skill_id)
	var trap: bool = m.rune_rank(id, "trap") > 0
	var focus: bool = m.rune_rank(id, "focus") > 0
	if not id in CAT.NEW_IDS and not trap and not focus:
		return false
	var targets := _targets(m, origin, rt.range_px(), enemies)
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
	if id == BANDAGE:
		pos = origin
	var dir := origin.direction_to(pos)
	if dir.is_zero_approx():
		dir = Vector2(m.quality_context.get("facing", Vector2.RIGHT)).normalized()
	var s := {"kind":"quality_weir" if id == WEIR else "quality_skill", "runtime":rt, "id":id,
		"family_cast":cast, "origin":origin, "pos":pos, "dir":dir, "age":0.0, "step":0,
		"victim":target, "targets":targets.slice(0, 4), "finished":false, "trapped":trapped,
		"radius":0.55 * U, "seen":{}, "missing":float(m.quality_context.get("missing_health", 0.0))}
	if id == NEEDLE:
		s.pos = origin
		s.speed = 475.0
	if id == ANVIL:
		s.pos = pos - dir * (0.5 * U)
	if trapped:
		s.pos = origin
	s.direction = dir
	s.points = []
	for entry: Dictionary in s.targets:
		s.points.append(Vector2(entry.body.position))
	m._add_active(s)
	if m.rune_rank(id, "focus", int(cast.get("serial",0))) > 0:
		m._emit_fx(rt, "focus", origin, pos, {"fx_id":"quality_rune_fx", "host":id,
			"target_body":target.body, "duration":0.22})
	elif id in CAT.NEW_IDS:
		m._emit_fx(rt, "cast", origin, pos, s)
	else:
		_impact(m, s, s.pos, 22.0)

static func _impact(m, s: Dictionary, at: Vector2, radius := 42.0, effect := "impact") -> void:
	var visual := {"radius":radius, "direction":s.dir, "points":s.points, "effect":effect}
	if String(s.id) not in CAT.NEW_IDS:
		visual.fx_id = "sk_crystal_growth"
	m._emit_fx(s.runtime, "impact", at, at, visual)

static func _hit_list(m, s: Dictionary, enemies: Array, hit: Callable, ratio := 1.0) -> void:
	var count := enemies.size()
	if count == 0:
		return
	var norm := float(mini(3, count))
	s.family_cast.share = norm / count
	for enemy: Dictionary in enemies:
		m._hit(s.runtime, enemy, hit, ratio / norm)
		if s.finished:
			break
	s.family_cast.share = 1.0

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
					"host":id, "duration":0.24})
				m.quality_runes.trigger(id, "focus", serial)
		return true
	match id:
		LAMP:
			if s.age < 0.25:
				return false
			if m._living(victim):
				_impact(m, s, victim.body.position)
				m._hit(rt, victim, hit)
		SIEVE:
			if s.age < 0.15:
				return false
			for e: Dictionary in s.targets:
				if m._living(e):
					_impact(m, s, e.body.position, 20.0)
					m._hit(rt, e, hit)
					if s.finished:
						break
		WEIR:
			var inside: Array = []
			for e in enemies.duplicate():
				if not m._living(e):
					continue
				var offset: Vector2 = e.body.position - s.pos
				if absf(offset.dot(s.dir)) <= 1.4 * U and absf(offset.cross(s.dir)) <= s.radius:
					inside.append(e)
					var key: int = e.body.get_instance_id()
					if s.seen.size() < 2 and not s.seen.has(key):
						s.seen[key] = true
						m.quality_slow(rt, s.family_cast, e, 0.4, 1.0)
			while s.step < 2 and s.age + 0.0001 >= (int(s.step) + 1) * 1.0:
				s.step += 1
				_hit_list(m, s, inside, hit)
				_impact(m, s, s.pos, s.radius)
			return s.age >= 2.0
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
					m.quality_move(rt, s.family_cast, e, (middle - Vector2(e.body.position)).limit_length(1.5 * U))
		REED, ANVIL:
			if s.age < (0.6 if id == REED else 0.32):
				return false
			var caught: Array = []
			for e in _targets(m, s.pos, 1.5 * U, enemies):
				var offset: Vector2 = e.body.position - s.pos
				if offset.dot(s.dir) >= -16 and absf(offset.cross(s.dir)) < 0.75 * U:
					caught.append(e)
			if id == REED:
				for angle in [-0.40,0.0,0.40]:
					var endpoint := Vector2(s.pos) + Vector2(s.dir).rotated(float(angle)) * U
					_impact(m,s,endpoint,22.0)
			else:
				_impact(m,s,Vector2(s.pos) + Vector2(s.dir) * U * 0.5,60.0)
			_hit_list(m, s, caught, hit)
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
				var intended := Vector2(s.pos).move_toward(goal, dt * 475.0)
				s.pos = m._flight_clip(s.pos, intended)
				if not Vector2(s.pos).is_equal_approx(intended):
					return true
				if Vector2(s.pos).distance_to(goal) > 1.0:
					return false
				if m._hit(rt, victim, hit) <= 0.0:
					return true
				s.step = 1
				s.age = 0.0
				_impact(m, s, goal)

				return false
			if player.distance_to(s.pos) <= 24.0:
				if m.quality_heal(rt, float(rt.value("heal")), context.get("heal", Callable()), s.family_cast) > 0.0:
					_impact(m, s, player, 32.0, "heal")
			else:
				return s.age >= 3.0
		_:
			# A planted skill releases its usual hit area at the planted position.
			if s.age < (0.45 if id == "sk_copper_stamp" else 0.18):
				return false
			var at: Vector2 = s.origin
			var radii := {"sk_blast_flask":1.9, "sk_geode_jaws":0.65, "sk_copper_stamp":0.9, "sk_condensing_tube":0.75,
				"sk_crystal_spring":0.7, "sk_tuning_fork":1.25}
			var caught := _targets(m, at, float(radii.get(id, 1.0)) * U, enemies)
			_impact(m, s, at, float(radii.get(id, 1.0)) * U)
			_hit_list(m, s, caught, hit)
			if id in ["sk_crystal_spring", "sk_geode_jaws"] and not caught.is_empty():
				m.quality_freeze(rt, s.family_cast, caught[0], 1.0 if id == "sk_geode_jaws" else 0.6)
	return true

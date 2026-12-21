extends RefCounted

const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
const U := 64.0
const SPARK := "sk_roasting_sieve" # Existing stock and rune bindings keep the recipe ID.
const SPARK_HITS := 4
const HOP_RANGE := 3.0 * U
const SIPHON := "sk_siphon_tube"
const REED := "sk_quartz_reed"
const ANVIL := "sk_calcite_anvil"
const BANDAGE := "sk_pulse_bandage"
const NEEDLE := "sk_dual_chamber_needle"
const NEEDLE_OPEN := 0.15


static func repeat_cast(m, s: Dictionary, origin: Vector2, enemies: Array, context: Dictionary) -> bool:
	var rt: SkillRuntime = s.runtime
	if not m.has_skill(rt.skill_id):
		return true
	m._repeat_cast = true
	m._repeat_chase = bool(s.get("kill_chain",false))
	m._repeat_branch = int(s.get("branch",0))
	m._family_cast = s.family_cast
	if not m._repeat_chase:
		var old: Dictionary = m.quality_runes.casts.get(s.family_cast.get("serial",0),{})
		if old.get("split",{}).get("uid","?")!=m.quality_runes._uid(rt.skill_id,"split"):
			m._repeat_cast = false
			m._repeat_branch = 0
			return true
		var choices := _targets(m,origin,rt.range_px()*m.stat_factor(rt,"cast_range"),enemies)
		var n := int(m._repeat_branch)
		if choices.size()>n and m.rune_rank(rt.skill_id,"trap")==0:
			enemies = choices.slice(n)
			if rt.skill_id==&"sk_shadow_shuttle" and enemies.size()==1:
				enemies.append(choices[0])
		if rt.skill_id in [&"sk_fire_oil",&"sk_ember_flail"]:
			var lateral := Vector2(context.get("facing",Vector2.DOWN)).orthogonal()
			origin+=lateral*36.0*(1.0 if n%2==1 else -1.0)*ceilf(n*.5)
	if not m._cast_extension(rt, origin, enemies, context):
		var reach: float = rt.range_px() * m.stat_factor(rt, "cast_range")
		var target: Dictionary = m.densest_enemy(origin, reach, enemies) if rt.behavior() == &"bottle" else m.nearest_enemy(origin, reach, enemies)
		if not target.is_empty() and m._begin_cast(rt):
			if origin.distance_to(target.body.position) > rt.range_px():
				m.stat_trigger(rt, "cast_range", m._family_cast)
			m._cast(rt, origin, target, enemies)
	m._repeat_cast = false
	m._repeat_chase = false
	m._repeat_branch = 0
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

static func _can_plant(m, context: Dictionary, origin: Vector2, at: Vector2) -> bool:
	var bounds: Rect2 = context.get("bounds", Rect2())
	if bounds.has_area() and not bounds.has_point(at):
		return false
	if not _ground_allowed(context, origin, at) or m._flight_clip(origin, at).distance_squared_to(at) > 0.04:
		return false
	var legal: Callable = context.get("gate_walk_clear", Callable())
	if legal.is_valid():
		return bool(legal.call(origin, at))
	var clear: Callable = context.get("valid_combo_ground", Callable())
	if clear.is_valid() and not clear.call(at):
		return false
	var walk: Callable = context.get("clip_walk", Callable())
	return not walk.is_valid() or Vector2(walk.call(origin, at)).distance_squared_to(at) <= 0.04

static func _trap_position(m, id: String, origin: Vector2, targets: Array, context: Dictionary) -> Vector2:
	var q = m.quality_runes
	var reach: float = q.trap_radius(m.rune_rank(id, "trap"), m.rune_rank(id, "shot_speed"))
	var limit: float = q.trap_placement_radius(m.rune_rank(id, "cast_range"))
	var rng: RandomNumberGenerator = q.trap_rng
	if m._repeat_chase or (targets.size() == 1 and targets[0].get("boss", false)):
		for target in targets:
			if _can_plant(m, context, origin, target.body.position):
				return target.body.position
		return Vector2.INF
	# Score a bounded sample first. Perform the expensive terrain casts only on promising points.
	var nearby := targets.slice(0, 12)
	var choices := []
	for i in 18:
		var angle := rng.randf_range(-PI, PI)
		var distance := rng.randf_range(0.6 * U, limit)
		var offset := Vector2.from_angle(angle) * distance
		if i < 12:
			var toward := Vector2(nearby[i % nearby.size()].body.position) - origin
			offset = toward + Vector2.from_angle(angle) * rng.randf_range(0.35 * U, reach * 0.92)
			if not offset.is_zero_approx():
				offset = offset.normalized() * clampf(offset.length(), 0.6 * U, limit)
		if offset.is_zero_approx():
			continue
		var at := origin + offset
		var closest := 2.0 * U
		for trap in q.traps:
			closest = minf(closest, at.distance_to(trap.pos))
		var score := rng.randf() * 1.5 + closest / U
		if closest < 0.8 * U:
			score -= 20.0
		var touching := []
		for target in nearby:
			if at.distance_squared_to(target.body.position) <= reach * reach:
				touching.append(target)
		choices.append({"point":at, "score":score + mini(5, touching.size()), "targets":touching})
	choices.sort_custom(func(a, b): return a.score > b.score)
	var fallback := Vector2.INF
	for option in choices:
		if not _can_plant(m, context, origin, option.point):
			continue
		if fallback == Vector2.INF:
			fallback = option.point
		for target in option.targets:
			if q.trap_path_clear(option.point, target.body.position) and option.score > -10.0:
				return option.point
	if fallback.is_finite():
		return fallback
	return origin if _can_plant(m, context, origin, origin) else Vector2.INF


static func try_cast(m, rt: SkillRuntime, origin: Vector2, enemies: Array, context: Dictionary) -> bool:
	var id := String(rt.skill_id)
	var trap: bool = m.rune_rank(id, "trap") > 0
	var focus: bool = m.rune_rank(id, "focus") > 0
	if not id in CAT.NEW_IDS and not trap and not focus:
		return false
	var targets := _targets(m, origin, rt.range_px() * m.stat_factor(rt, "cast_range"), enemies)
	if not focus and id in [ANVIL,REED,"sk_blast_flask","sk_copper_stamp","sk_geode_jaws"]:
		targets = targets.filter(func(e): return _ground_allowed(context,origin,e.body.position))
	if targets.is_empty():
		return true
	if id == BANDAGE and float(context.get("missing_health", 0.0)) <= 0.0 and not m.has_store_slot(id):
		return true
	if trap and not m.quality_runes.can_place_trap(id, m._repeat_cast):
		return true
	var seal := Vector2.INF
	if trap:
		if id == "sk_frost_powder" and not m.quality_runes.support.targets_immune(m.quality_runes, id):
			targets = targets.filter(func(e): return not m.quality_runes.support.immune(e))
			if targets.is_empty():
				return true
		seal = _trap_position(m, id, origin, targets, context)
		if not seal.is_finite():
			return true
	var launch := Vector2.ZERO
	if focus and not trap and m.rune_rank(id,"orbit")==0:
		launch = origin.direction_to(targets[0].body.position)
	if not m._begin_cast(rt,launch):
		return true
	var cast: Dictionary = m._family_cast
	if trap:
		var weak_manager: WeakRef = weakref(m)
		m.quality_runes.place_trap(id, seal, func(victim: Dictionary):
			var manager: Variant = weak_manager.get_ref()
			if manager==null or not manager.has_skill(rt.skill_id) or not manager._living(victim):
				return
			var pos: Vector2 = manager.quality_runes.trap_origin(id, cast.serial, seal, victim.body.position)
			var previous: Dictionary = manager._family_cast
			manager._family_cast = cast
			if id in ["sk_thunder_salt","sk_brittle_mark","sk_mist_flask","sk_gravity_stone","sk_corrosive_flask","sk_frost_powder","sk_rift_wedge"] and not focus:
				manager._trap_source = cast
				if not manager._cast_extension(rt,pos,[victim],manager.quality_context):
					manager._cast_branch(rt,pos,victim,{"landing":pos})
				manager._trap_source = {}
			else:
				_start(manager,rt,pos,[victim],cast,true)
			manager._family_cast = previous,cast.serial)
	else:
		_start(m, rt, origin, targets, cast, false)
	return true

static func _start(m, rt: SkillRuntime, origin: Vector2, targets: Array, cast: Dictionary, trapped: bool) -> void:
	var id := String(rt.skill_id)
	# Pick the far end of a lane so both chambers can sweep back through the pack.
	var target: Dictionary = targets.back() if id == NEEDLE else targets[0]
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
	var s := {"kind":"quality_skill", "runtime":rt, "id":id,
		"family_cast":cast, "origin":origin, "pos":pos, "dir":dir, "age":0.0, "step":0,
		"victim":target, "targets":targets.slice(0, 4), "finished":false, "trapped":trapped,
		"radius":0.55 * U * area, "area_scale":area, "seen":{}, "missing":float(m.quality_context.get("missing_health", 0.0))}
	if id == REED:
		s.impact_at = 0.60
	if id == NEEDLE:
		s.pos = origin
		s.speed_factor = m.stat_factor(rt, "shot_speed", cast)
		s.speed = float(rt.value("speed")) * s.speed_factor
		s.radius = rt.radius_px() * area
		s.open_time = NEEDLE_OPEN
		s.travel = 0.0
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
	if id == SPARK:
		s.pos = origin
		s.speed_factor = m.stat_factor(rt, "shot_speed", cast)
		_start_hop(s, target)
	var serial := int(cast.get("serial",0))
	if m.rune_rank(id, "focus", serial) > 0:
		s.focus_time = 0.22 / m.stat_factor(rt,"shot_speed",cast)
		if m.rune_rank(id,"area_up",serial)>0:
			s.gather_radius = U * area
			m.quality_runes.wave(serial).gather_radius = s.gather_radius
	m._add_active(s)
	if not s.has("focus_time"):
		m._emit_fx(rt, "cast", origin, origin if trapped else pos, s)
	elif not s.get("circling",false):
		_focus_start(m,s)

static func _focus_start(m, s: Dictionary) -> void:
	var focus_fx := {"fx_id":"quality_rune_fx", "host":s.id, "focus_cast":s,
		"duration":s.focus_time, "gather_radius":s.get("gather_radius",0.0)}
	if s.id in [m.SIMPLE_FAMILY.WASH, m.expanded.PRISM] and is_instance_valid(m.quality_context.get("player")):
		focus_fx.source_body = m.quality_context.player
	m._emit_fx(s.runtime, "focus", s.origin, s.victim.body.position, focus_fx)

static func _start_hop(s: Dictionary, target: Dictionary) -> void:
	s.victim = target
	s.leg_start = s.pos
	s.goal = target.body.position
	s.leg_age = 0.0
	s.phase = 0.0
	var distance: float = s.leg_start.distance_to(s.goal)
	var duration := clampf(0.09 + distance / 1250.0, 0.14, 0.28) if distance > 16.0 else 0.18
	s.leg_time = duration / float(s.speed_factor)
	if distance > 0.0:
		s.direction = s.leg_start.direction_to(s.goal)

static func _next_hop(m, s: Dictionary, enemies: Array) -> bool:
	# Re-evaluate from the actual impact, including enemies which moved into reach.
	var previous := {}
	var other := {}
	for entry: Dictionary in _targets(m, s.pos, HOP_RANGE, enemies):
		var body_id: int = entry.body.get_instance_id()
		if not s.seen.has(body_id):
			_start_hop(s, entry)
			return true
		if body_id == s.last_id:
			previous = entry
		elif other.is_empty():
			other = entry
	var target := previous if other.is_empty() else other
	if target.is_empty():
		return false
	_start_hop(s, target)
	return true

static func _advance_spark(m, s: Dictionary, dt: float, enemies: Array, hit: Callable) -> bool:
	var target: Dictionary = s.victim
	if not m._living(target):
		return not _next_hop(m, s, enemies)
	s.leg_age += dt
	s.phase = minf(1.0, float(s.leg_age) / float(s.leg_time))
	s.goal = target.body.position
	var intended: Vector2 = s.leg_start.lerp(s.goal, s.phase)
	if not Vector2(m._flight_clip(s.pos, intended)).is_equal_approx(intended):
		return true
	s.pos = intended
	if s.phase < 1.0:
		return false
	s.last_id = target.body.get_instance_id()
	s.seen[s.last_id] = true
	var dealt: float = m._hit(s.runtime, target, hit, 1.0, 0.0, 0.0, true, -1.0, s.step)
	if dealt <= 0.0 or s.finished:
		return true
	s.step += 1
	m.stat_trigger(s.runtime, "shot_speed", s.family_cast)
	_impact(m, s, s.pos, 20.0, "final" if s.step == SPARK_HITS else "spark")
	return s.step >= SPARK_HITS or not _next_hop(m, s, enemies)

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

static func _advance_needle(m, s: Dictionary, dt: float, player: Vector2, enemies: Array,
		hit: Callable, context: Dictionary) -> bool:
	var rt: SkillRuntime = s.runtime
	var start: Vector2 = s.pos
	var outbound := int(s.step) == 0
	# Stop a lost shot and bound the lifetime even if the target teleports.
	if s.age > 2.0 or (outbound and not m._living(s.victim)):
		return true
	var goal: Vector2 = s.victim.body.position if outbound else player
	if not start.is_equal_approx(goal):
		s.direction = start.direction_to(goal)
	if not outbound:
		s.remaining = start.distance_to(goal)
		dt = clampf(float(s.age) - NEEDLE_OPEN, 0.0, dt)
		if dt <= 0.0:
			return false
	var intended := start.move_toward(goal, dt * float(s.speed))
	var end: Vector2 = m._flight_clip(start, intended)
	s.travel += start.distance_to(end)
	s.pos = end
	if outbound and m.quality_runes!=null:
		m.quality_runes.paths.needle_outbound(m.quality_runes,s,start,end)
	if outbound:
		if not end.is_equal_approx(intended):
			return true
		if end.distance_to(goal) > 0.01:
			return false
		if m._hit(rt, s.victim, hit) <= 0.0 or s.finished:
			return true
		m.stat_trigger(rt, "shot_speed", s.family_cast)
		_impact(m, s, goal, s.radius, "open")
		# One cast owns both legs. A ricochet is only an extra outbound projectile.
		s.step = 1
		s.age = 0.0
		s.travel = 0.0
		s.remaining = goal.distance_to(player)
		s.direction = goal.direction_to(player) if s.remaining > 0.01 else -Vector2(s.direction)
		s.speed = float(rt.value("return_speed")) * s.speed_factor
		return false
	s.remaining = end.distance_to(player)
	_sweep_needle(m, s, start, end, enemies, hit)
	if s.finished or not end.is_equal_approx(intended):
		return true
	if s.remaining > 0.01:
		return false
	if m.quality_heal(rt, float(rt.value("heal")), context.get("heal", Callable()), s.family_cast) > 0.0:
		_impact(m, s, player, 32.0, "heal")
	return true


static func _sweep_needle(m, s: Dictionary, start: Vector2, end: Vector2, enemies: Array, hit: Callable) -> void:
	var rt: SkillRuntime = s.runtime
	var limit := int(rt.value("return_limit"))
	if s.seen.size() >= limit:
		return
	# Sweep the distance travelled this frame in path order. A wide hitbox
	# must not reach around walls or score a second hit while turning.
	var length := start.distance_to(end)
	var forward: Vector2 = s.direction
	var candidates: Array[Dictionary] = []
	for enemy: Dictionary in enemies:
		if not m._living(enemy) or s.seen.has(enemy.body.get_instance_id()):
			continue
		var pos: Vector2 = enemy.body.position
		var offset := pos - start
		var along := offset.dot(forward)
		if along < -6.0 or along > length + 6.0:
			continue
		var across := absf(offset.cross(forward))
		if across > s.radius:
			continue
		var foot := start + forward * clampf(along, 0.0, length)
		if m._flight_clip(foot, pos).is_equal_approx(pos):
			candidates.append({"enemy":enemy, "along":along, "across":across})
	candidates.sort_custom(func(a,b): return a.along < b.along)
	for candidate in candidates:
		var enemy: Dictionary = candidate.enemy
		if not m._living(enemy):
			continue
		s.seen[enemy.body.get_instance_id()] = true
		s.family_cast.fx_origin = start
		if m._hit(rt, enemy, hit, float(rt.value("return_ratio")), 0.0, 0.0, true, -1.0, s.step) > 0.0:
			m._area_receipt(rt, candidate.across, s.radius)
		if s.finished or s.seen.size() >= limit:
			break


static func advance(m, s: Dictionary, dt: float, player: Vector2, enemies: Array, hit: Callable, context: Dictionary) -> bool:
	var rt: SkillRuntime = s.runtime
	var id: String = s.id
	s.age += dt
	var victim: Dictionary = s.victim
	if id == SIPHON:
		s.points.clear()
		for end: Dictionary in s.targets.slice(0, 2):
			if m._living(end):
				s.points.append(Vector2(end.body.position))
	var serial := int(s.family_cast.get("serial",0))
	if s.has("focus_time"):
		if not m._living(victim):
			victim = m.nearest_enemy(player,rt.range_px()*m.stat_factor(rt,"cast_range",s.family_cast),enemies)
			if not m._living(victim):
				if s.has("orbit_trail"):
					s.orbit_trail.finished = true
				return true
			s.victim = victim
		s.pos = victim.body.position
		if s.has("orbit_trail"):
			m.quality_runes.paths.advance_focused_orbit(m.quality_runes,s)
	var pull_at := float(s.get("focus_time", s.get("impact_at", INF)))
	if s.age >= pull_at - 0.12:
		m.try_pull(rt, s.family_cast, s.pos)
	var focus_level: int = m.rune_rank(id, "focus", serial)
	if focus_level > 0:
		if s.age < s.focus_time:
			return false
		if m._living(victim):
			var hit_at: Vector2 = victim.body.position
			var bases := {"sk_wash_bottle":30.0,"sk_carbon_paper":30.0,"sk_crystal_growth":42.0,
				"sk_cinder_moths":28.0,"sk_quartz_reed":32.0,"sk_iceland_prism":38.0,
				"sk_rift_wedge":26.0,"sk_roasting_sieve":40.0,"sk_furnace_lens":38.0,
				"sk_thunder_salt":10.0,"sk_spirit_gel":16.0}
			var original := float(bases[id])*float(rt.value("power",1.0)) if bases.has(id) else float(s.family_cast.base_damage)
			var raw := original * float(m.quality_runes.focus_factor(id,serial))
			# The gel still delivers its status, including spread, shatter and duration.
			var gel := id == "sk_spirit_gel"
			var slow := float(rt.value("slow",.3)) if gel else 0.0
			var seconds := float(rt.value("slow_duration",2.0)) if gel else 0.0
			if m._hit(rt, victim, hit, 1.0, slow, seconds, true, raw) > 0.0:
				var hit_from := player if id in [m.SIMPLE_FAMILY.WASH, m.expanded.PRISM] else hit_at
				var incoming: Vector2 = s.orbit_trail.dir if s.has("orbit_trail") else Vector2(s.origin).direction_to(hit_at)
				m._emit_fx(rt, "focus_hit", hit_from, hit_at, {"fx_id":"quality_rune_fx",
					"host":id, "duration":0.24, "direction":incoming})
				m.quality_runes.trigger(id, "focus", serial)
				if m.rune_rank(id,"split",serial)>0:
					m.quality_runes.trigger(id,"split",serial)
				m.stat_trigger(rt, "shot_speed", s.family_cast)
		return true
	match id:
		SPARK:
			return _advance_spark(m, s, dt, enemies, hit)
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
			return _advance_needle(m, s, dt, player, enemies, hit, context)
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

extends RefCounted
## Projectile branches share a wave budget. Travel owns collision, never the FX renderer.
const U := 64.0
const CATALOG := preload("res://scripts/skills/quality_rune_catalog.gd")
const NATIVE_RETURN := ["sk_magnesium_ribbon", "sk_wash_bottle", "sk_sandcrystal_die", "sk_wraith_whale"]
var _timers: Array[Dictionary] = []
var _timer_buffer: Array[Dictionary] = []
var _flight_buffer: Array = []
var _etch: Dictionary = {}

func _start_flight(q, data: Dictionary) -> Dictionary:
	var pool = q.field.get("combat_pool") if is_instance_valid(q.field) else null
	var state: Dictionary = pool.acquire_shot() if pool else {}
	state.merge(data)
	q.flights.append(state)
	return state

func _end_flight(q, state: Dictionary) -> void:
	state.fx.finished = true
	if state.has("_pool_owner") and is_instance_valid(q.field):
		var pool = q.field.get("combat_pool")
		if pool:
			pool.release_shot(state)

func clear(q) -> void:
	for f in q.flights:
		_end_flight(q, f)
	q.flights.clear()
	_timers.clear()
	_etch.clear()

func detach(q, uid: String) -> void:
	# A shot can outlive a socket change. A replaced rune cannot start another branch.
	for cast: Dictionary in q.casts.values():
		if cast.has("_path"):
			for rune in cast._events.path:
				if cast.get(rune,{}).get("uid","") == uid:
					cast.erase(rune)
	for pool in [q.flights, _timers]:
		for i in range(pool.size() - 1, -1, -1):
			var f: Dictionary = pool[i]
			if f.uid == uid:
				if f.has("fx"):
					_end_flight(q, f)
				pool.remove_at(i)
	for id in _etch.keys():
		if _etch[id].uid == uid:
			_etch.erase(id)

func _uid(q, p: Dictionary, rune: String) -> String:
	if p.serial <= 0:
		return q._uid(p.host,rune)
	return q.casts.get(p.serial, CATALOG.EMPTY_INDEX).get(rune, CATALOG.EMPTY_INDEX).get("uid", "")

func _rank(q, p: Dictionary, rune: String) -> int:
	return q.rank(p.host, rune, p.serial)

func _clip(q, a: Vector2, b: Vector2) -> Vector2:
	var system = q.field.get("alchemy_system")
	if system != null and system.skills != null:
		return system.skills._flight_clip(a, b)
	return b if q.field._loot_path_clear(a, b) else a

func _can_reach(q, a: Vector2, b: Vector2) -> bool:
	return a.is_equal_approx(b) or q.field._loot_path_clear(a,b)

func _pos(e: Dictionary, fallback: Vector2) -> Vector2:
	return e.body.position if is_instance_valid(e.get("body")) else fallback

func _fx(q, p: Dictionary, rune: String, event: String, a: Vector2, b: Vector2, duration: float, data: Dictionary = {}) -> Dictionary:
	data.host = p.host
	data.rune = rune
	return q._show_fx("path_" + event, _uid(q, p, rune), a, b, duration, data)

func _later(q, p: Dictionary, rune: String, kind: String, delay: float, data: Dictionary) -> void:
	data.merge({"p":p, "kind":kind, "uid":_uid(q,p,rune), "due":q.clock + delay})
	_timers.append(data)

func on_cast(q, host: String, serial: int) -> void:
	var cast: Dictionary = q.casts.get(serial, {})
	if cast.is_empty() or cast.has("_path"):
		return
	if not cast._events.has("path"):
		return
	var w: Dictionary = q.wave(serial)
	if not w.has("routes"):
		w.routes = {"direct":{}, "side":{}, "graze":{}, "returns":{}, "pulls":{}, "pierced":{},
			"jumped":{}, "jump":0, "centers":[], "burst_steps":{}, "blast_hits":{}, "dye":{}, "orbits":0}
	cast._path = {"host":host, "serial":serial, "origin":q.hero, "last":q.hero, "dir":Vector2.RIGHT,
		"speed":760.0 * (1.0 + CATALOG.stat_bonus("shot_speed",q.rank(host,"shot_speed",serial))),
		"reach":8.0 * U * (1.0 + CATALOG.stat_bonus("cast_range",q.rank(host,"cast_range",serial))),
		"raw":0.0, "split":cast.get("_split",false), "seen":{}, "primary":0, "travel":0.0}
	if cast.has("orbit"):
		# Count the actual sockets at cast time, including stat runes. Wave
		# metadata and subsequent changes to the loadout don't change this shot.
		cast._path.solo_orbit = not cast.keys().any(func(key):return key != "orbit" and key in q.NAMES)

func _path(q, serial: int) -> Dictionary:
	return q.casts.get(serial, CATALOG.EMPTY_INDEX).get("_path", CATALOG.EMPTY_INDEX)

func _routes(q, p: Dictionary) -> Dictionary:
	if p.has("independent_routes"):
		return p.independent_routes
	return q.wave(p.serial).routes

func _serial(s: Dictionary) -> int:
	return int(s.get("family_cast", CATALOG.EMPTY_INDEX).get("serial", s.get("serial", 0)))

func arm(q, s: Dictionary, simultaneous_volley := false) -> void:
	# Soul needle queues a delay first. Only the launched state has a position.
	if s.get("kind","") == "delayed_projectile":
		return
	var serial := _serial(s)
	var p := _path(q, serial)
	if p.is_empty() or p.has("armed"):
		return
	p.armed = true
	if simultaneous_volley and p.split:
		# Independently launched shots get their own procs. Shallow copy keeps
		# collisions, per-victim splash and the wave's damage ceiling shared.
		var routes := _routes(q,p).duplicate()
		routes.merge({"jumped":{}, "jump":0, "centers":[], "burst_steps":{}, "dye":{}},true)
		p.independent_routes = routes
	s.rune_route = serial
	p.origin = s.get("pos",q.hero) if s.get("kind","") == "projectile" else s.get("origin", s.get("player_pos", q.hero))
	p.last = p.origin
	var target = s.get("victim", s.get("target", s.get("landing", {})))
	if not s.get("locked",[]).is_empty():
		target = s.locked[0]
	if target is Dictionary:
		p.primary = target.body.get_instance_id() if is_instance_valid(target.get("body")) else 0
		target = _pos(target, p.origin)
	if target is Vector2:
		p.dir = Vector2(p.origin).direction_to(target)
	p.dir = s.get("direction", s.get("dir", p.dir))
	if not p.dir is Vector2 or p.dir.is_zero_approx():
		p.dir = Vector2.RIGHT
	var rt = s.get("runtime")
	if rt != null:
		var m = q.field.alchemy_system.skills
		var family: Dictionary = s.get("family_cast", {})
		p.reach = rt.range_px() * m.stat_factor(rt, "cast_range", family)
		var base := float(family.get("base_damage",rt.damage()))
		p.raw = m.quality_amount(rt,family,base * m.damage_scale,1.0,1.0,"damage_up").base
	else:
		p.reach = float(s.get("reach", s.get("range", p.reach)))
		p.raw = float(s.get("damage", 0.0))
	var w: Dictionary = q.wave(serial)
	p.raw *= float(w.get("factor",1.0))
	w.base = maxf(float(w.get("base",0.0)),float(p.raw))
	if p.split:
		p.raw *= .35
	if s.has("length") and s.length > 0:
		p.reach = float(s.length)
	if p.host == "sk_mercury_ring":
		p.reach = float(s.radius)
		p.origin = s.pos
		p.last = s.pos
		p.ring_end = q.clock + float(s.delay) + p.reach / maxf(1.0,float(s.speed))
	if p.host == "sk_siphon_tube":
		if s.get("targets",[]).size() > 1:
			p.link_target = s.targets[1]
	if p.host in NATIVE_RETURN and _rank(q,p,"reversal") > 0:
		p.turn = s.get("target",p.origin) if s.get("target") is Vector2 else p.origin
		if s.has("points") and not s.points.is_empty():
			p.turn = s.points[-1]
		elif p.host == "sk_sandcrystal_die":
			p.turn = p.origin + p.dir * (int(s.steps)-.5) * U
		p.return_end = q.clock + float(s.get("turn_at",.5)) + float(s.get("leg_duration",.15))
	if _rank(q,p,"volley") > 0 and _rank(q,p,"focus")==0 and p.host in ["sk_magnesium_ribbon","sk_furnace_lens","sk_carbon_paper","sk_condensing_tube"]:
		p.fan_start = float(s.get("impact_at",.18))
		# A wide attack can hit a target off-axis first. Its side shots still
		# depart from the original edges, including any range of the wider jet.
		p.fan_axis = p.dir
		if s.has("lens_muzzle"):
			p.fan_muzzle = s.lens_muzzle
		if p.host == "sk_carbon_paper":
			p.fan_edge = .5 * float(s.angle)
	if _rank(q,p,"orbit") > 0:
		var projectile: bool = s.get("kind","") == "projectile"
		s.circling = true
		_start_orbit(q,p,false,projectile,s.get("focus_time",0.0))
		if projectile:
			s.pos = p.orbit.pos
			s.direction = p.orbit.fx.dir
			s.orbit_focus = p.orbit.fx.focus_level
	elif _rank(q,p,"volley") > 0 and not p.has("fan_start"):
		_volley(q,p)

func waiting(q, s: Dictionary) -> bool:
	if not s.has("rune_route"):
		return false
	var p := _path(q, int(s.rune_route))
	if p.is_empty():
		return false
	if p.has("orbit"):
		var circling := _orbit_tick(q,p)
		if p.orbit.projectile:
			s.pos = p.orbit.pos
			s.direction = p.orbit.fx.dir
		if circling:
			return true
		s.erase("circling")
		if p.solo_orbit:
			# The owner resolves exactly one native hit, or retires a miss.
			# Never arm the usual post-orbit projectile or a native return.
			s.orbit_contact = p.orbit.get("contact",{})
			p.orbit.fx.finished = true
			q.casts[p.serial].erase("_path")
			return false
		s.orbit_from = p.orbit.pos
		s.orbit_tangent = p.orbit.fx.dir
		p.orbit_exit = s.orbit_from
		p.last = s.orbit_from
		if not s.has("focus_time"):
			p.orbit.fx.carrier = s
		if p.orbit.projectile:
			# Aim the continuation downrange from the caster even when the
			# enemy steps inside the orbit. The sprite still flies from the rim.
			p.origin = q.hero
			var goal: Vector2 = _pos(s.get("target",{}),p.origin + p.dir)
			s.direction = Vector2(s.pos).direction_to(goal)
			if not goal.is_equal_approx(p.origin):
				p.dir = p.origin.direction_to(goal)
		elif s.has("focus_time"):
			# Keep the very same ribbon alive through contact. The real cast
			# advances its head, including when the victim has to be replaced.
			s.orbit_trail = p.orbit.fx
			s.family_cast.fx_origin = s.orbit_from
			p.origin = q.hero
		p.erase("orbit")
		if not p.has("fan_start"):
			_volley(q,p)
	if p.has("fan_start") and not p.has("fan") and float(s.get("age",0)) >= p.fan_start:
		p.dir = s.get("direction",p.dir)
		_volley(q,p)
	_track(q,p,s)
	return false

func orbit_back(q) -> Vector2:
	# Mirror the actual pose, including diagonal movement, idle and dodge.
	var player = q.field.player
	match player.facing:
		player.Facing.UP: return Vector2.DOWN
		player.Facing.LEFT: return Vector2.RIGHT
		player.Facing.RIGHT: return Vector2.LEFT
	return Vector2.UP

func orbit_radius(level: int, count: int) -> float:
	return (CATALOG.param("orbit","radius",level,1.5) + (0.25 if count > 1 else 0.0)) * U

func _start_orbit(q, p: Dictionary, returning: bool, projectile := false,
		focus_time := 0.0) -> void:
	var level := _rank(q,p,"orbit")
	var r: Dictionary = q.wave(p.serial).routes
	var count: int = 1 + q.split_count(p.host,p.serial)
	var radius := orbit_radius(level,count)
	var sweep := PI if returning or level == 1 else TAU
	var quick := _rank(q,p,"shot_speed") > 0
	var duration := .225 if returning else (.30 if quick else .45)
	# Split shots leave the same point in pairs, then separate in flight.
	# Even a new half-turn after a return starts behind the current pose.
	var angle := orbit_back(q).angle()
	if not returning and count > 1:
		var branch := int(r.orbits)
		r.orbits += 1
		if branch % 2 == 1:
			sweep = -sweep
		if branch >= 2:
			duration *= 1.20
	var at: Vector2 = _clip(q,q.hero,q.hero + Vector2.from_angle(angle) * radius)
	var tangent := Vector2.from_angle(angle + signf(sweep) * PI * .5)
	var focus_level := _rank(q,p,"focus")
	var fx := _fx(q,p,"orbit","orbit",at,at,duration + focus_time + .12,{"pos":at,"dir":tangent,
		"body_active":projectile,"samples":[at],"phase":0.0,"seconds":duration + focus_time,
		"focus_level":focus_level,"returning":returning,"flight":0.0 if focus_time > 0 else 1.0})
	p.orbit = {"start":q.clock,"duration":duration,"radius":radius,"sweep":sweep,"angle":angle,"pos":at,
		"fx":fx,"projectile":projectile,"returning":returning,"width":11.0 + (.25 * U if quick else 0.0)}
	if quick:
		q.trigger(p.host,"shot_speed",p.serial)
	q.trigger(p.host,"orbit",p.serial)
	if returning:
		_start_flight(q, {"p":p,"kind":"orbit","uid":_uid(q,p,"orbit"),"fx":p.orbit.fx})

func _orbit_contact(q, p: Dictionary, e: Dictionary) -> void:
	# A graze can launch a fan and a piercing shot, without ending the orbit
	# or consuming the main projectile's opening hit. Never relay a relay.
	if p.orbit.returning or p.orbit.has("released") or p.split:
		return
	var volley := _rank(q,p,"volley") > 0 and _rank(q,p,"focus") == 0
	var pierce := _rank(q,p,"pierce") > 0
	if not volley and not pierce:
		return
	p.orbit.released = true
	var branch := p.duplicate()
	branch.erase("orbit")
	branch.graze_lane = true
	var at: Vector2 = e.body.position
	branch.origin = at
	branch.last = at
	branch.primary = e.body.get_instance_id()
	branch.seen = {branch.primary:true}
	branch.seen[p.primary] = true
	branch.dir = Vector2(q.hero).direction_to(at) if not at.is_equal_approx(q.hero) else p.dir
	if volley:
		_volley(q,branch)
	if pierce:
		_continue_path(q,branch,at)

func _orbit_tick(q, p: Dictionary) -> bool:
	var o: Dictionary = p.orbit
	var elapsed := clampf((q.clock - o.start + 0.000001) / o.duration, 0.0, 1.0)
	# A long frame can cover most of a revolution. Sweep the arc instead of
	# testing just the chord (a full revolution would have no length at all).
	var start := float(o.get("phase",0.0))
	var steps := maxi(1,ceili((elapsed - start) * absf(o.sweep) / (PI / 8.0)))
	var r := _routes(q,p)
	var level := _rank(q,p,"orbit")
	if level == 0:
		return false
	var samples: Array = o.fx.get_or_add("samples",[])
	for i in range(1,steps+1):
		var phase := lerpf(start,elapsed,float(i)/steps)
		var at: Vector2 = _clip(q,q.hero,q.hero + Vector2.from_angle(o.angle + phase * o.sweep) * o.radius)
		if not o.returning:
			_take_dye(q,p,o.pos,at)
		for e in _crossings(q,o.pos,at,o.width,r.graze):
			if not _can_reach(q,q.hero,e.body.position):
				continue
			var tangent := Vector2.from_angle(o.angle + phase * o.sweep + signf(o.sweep) * PI * .5)
			if p.solo_orbit:
				o.contact = e
				o.pos = e.body.position
				o.fx.dir = tangent
				if p.host != "magic_bolt": # Basic hits already emit the same mana flash.
					_impact(q,p,"orbit",o.pos,tangent)
				return false
			r.graze[e.body.get_instance_id()] = true
			var graze: float = p.raw * CATALOG.param("orbit","ratio",level) * float(q.wave(p.serial).focus)
			if q.path_hit(p.host,p.serial,e,graze,"orbit") > 0:
				_impact(q,p,"orbit",e.body.position,tangent)
				_orbit_contact(q,p,e)
		if at.distance_squared_to(o.pos) > 2.0:
			samples.append(at)
			if samples.size() > 24:
				samples.pop_front()
		o.pos = at
	o.fx.dir = Vector2.from_angle(o.angle + elapsed * o.sweep + signf(o.sweep) * PI * .5)
	o.phase = elapsed
	o.fx.phase = elapsed
	o.fx.pos = o.pos
	return elapsed < 1.0

func advance_focused_orbit(q, s: Dictionary) -> void:
	var trail: Dictionary = s.orbit_trail
	var from: Vector2 = s.orbit_from
	var progress := clampf(float(s.age) / float(s.focus_time),0.0,1.0)
	var bend := from + Vector2(s.orbit_tangent) * minf(52.0,from.distance_to(s.pos)*.5)
	var tip := from.bezier_interpolate(bend,s.pos,s.pos,progress)
	if tip.distance_squared_to(trail.pos) > .01:
		trail.dir = Vector2(trail.pos).direction_to(tip)
		trail.samples.append(tip)
	trail.pos = tip
	trail.flight = progress
	trail.goal = s.pos
	trail.gather_radius = s.get("gather_radius",0.0)
	var p := _path(q,_serial(s))
	if not p.is_empty() and _rank(q,p,"imbue") > 0:
		_advance_path(q,p,tip,progress >= 1.0)

func _track(q, p: Dictionary, s: Dictionary) -> void:
	if _rank(q,p,"imbue") == 0:
		return
	if s.has("focus_time") or (p.host == "sk_dual_chamber_needle" and s.step != 0):
		return
	var at: Vector2 = s.get("pos",p.last)
	var age := float(s.get("age",0))
	match p.host:
		"sk_wash_bottle":
			if age < s.impact_at or age > s.sweep_end:
				return
			var t := inverse_lerp(s.impact_at,s.sweep_end,age)
			at = s.origin + s.direction.rotated(s.sweep_side * (t - 0.5) * s.angle) * s.radius
		"sk_furnace_lens":
			if age + .02 < s.impact_at or p.has("beam"):
				return
			p.beam = true
			p.origin = s.origin
			p.last = s.origin
			p.dir = s.direction
			p.reach = s.length
			at = _clip(q,p.origin,p.origin + p.dir * p.reach)
	if age > float(s.get("turn_at",100.0)):
		return
	_advance_path(q,p,at)

func _advance_path(q, p: Dictionary, at: Vector2, force := false) -> void:
	var distance := at.distance_to(p.last)
	if distance < (0.5 if force else 0.35 * U):
		return
	_take_dye(q,p,p.last,at)
	p.last = at
	p.travel += distance

func _first_base(q, p: Dictionary, raw: float) -> float:
	var focus := float(q.wave(p.serial).get("focus",1.0))
	if focus <= 1.0:
		return raw
	return raw / focus * (9.0 / 28.0 if p.host == "sk_cinder_moths" else 1.0)

func on_hit(q, host: String, serial: int, e: Dictionary, raw: float, actual := -1.0, step := 0) -> void:
	if not is_instance_valid(e.get("body")) or raw <= 0:
		return
	var id: int = e.body.get_instance_id()
	var at: Vector2 = e.body.position
	if _etch.has(id) and not q.is_copy(serial):
		var scar: Dictionary = _etch[id]
		_etch.erase(id)
		if q.clock <= scar.end:
			q._derived(e,raw * scar.bonus,false,host)
			scar.fx.finished = true
	var p := _path(q,serial)
	if p.is_empty():
		return
	var r := _routes(q,p)
	r.direct[id] = true
	r.jumped[id] = true
	# Native attacks can revisit a victim. Only burst repeats, never the opening procs.
	# Outbound piercing collisions are not the skill's first direct hit.
	var first: bool = not p.has("opening")
	if not first and step > 0:
		_burst(q,p,e,at,raw,"strike",0,step)
	if not first and p.seen.has(id):
		return
	p.seen[id] = true
	if first:
		p.raw = _first_base(q,p,raw)
		p.opening = raw
		if at.distance_squared_to(p.origin) > 0.1:
			p.dir = Vector2(p.origin).direction_to(at)
		p.primary = id
		if not p.has("fan"):
			_volley(q,p)
		if not p.split and _rank(q,p,"focus") > 0 and _rank(q,p,"volley") > 0 and _rank(q,p,"split") > 0:
			var count := 0
			for neighbor in q._near(at,2.5 * U,[e]):
				if not _can_reach(q,at,neighbor.body.position):
					continue
				_fly(q,p,"volley",at,neighbor.body.position,p.raw * .3,{"target":neighbor})
				count += 1
				if count == 2:
					break
		_rapid(q,p,e)
	if host == "sk_shadow_shuttle" and not first:
		p.dir = Vector2(p.turn).direction_to(at)
	if host in ["sk_mercury_ring","sk_wash_bottle","sk_furnace_lens","sk_iceland_prism"] and _rank(q,p,"focus")==0:
		_take_dye(q,p,p.origin,at)
	elif first or host in ["sk_shadow_shuttle","sk_mithril_drop"]:
		_advance_path(q,p,at,true)
	_imbue(q,p,e,raw,actual if actual >= 0 else raw)
	if not p.has("return_end"):
		p.turn = at
	if _rank(q,p,"reversal") > 0 and _rank(q,p,"burst") > 0 and first:
		_fx(q,p,"burst","mark",at,at,.6)
	if first:
		var center := at
		if p.get("link_target") is Dictionary and q._living(p.link_target):
			center = at.lerp(p.link_target.body.position,.5)
		_burst(q,p,e,center,raw,"strike",0,step)
		_jump(q,p,at,p.raw,_rank(q,p,"pierce") > 0)
	if host == "sk_dual_chamber_needle":
		_finish_outbound(q,p,at)
		return
	if host == "sk_shadow_shuttle" and first:
		p.corner = at
		_later(q,p,"reversal" if _rank(q,p,"reversal")>0 else "pierce","shuttle",.35,{})
		return
	if host == "sk_mithril_drop":
		p.get_or_add("corners",[]).append(at)
		p.last_drop = q.clock
		_later(q,p,"reversal","drop",.2,{})
		return
	if first or host == "sk_shadow_shuttle":
		_continue_path(q,p,at)

func _impact(q,p: Dictionary,rune: String,at: Vector2,arrival := Vector2.ZERO) -> void:
	_fx(q,p,rune,"impact",at,at,.12 if rune in ["rapid","volley"] else .18,
			{"dir":p.dir if arrival.is_zero_approx() else arrival})

func _crossings(q,a: Vector2,b: Vector2,width: float,skip: Dictionary) -> Array:
	var hits := []
	var system = q.field.get("alchemy_system")
	var lo := Vector2(minf(a.x,b.x),minf(a.y,b.y))
	var hi := Vector2(maxf(a.x,b.x),maxf(a.y,b.y))
	var bounds := Rect2(lo,hi - lo).grow(width + U)
	for e: Dictionary in q.enemies:
		if not q._living(e) or skip.has(e.body.get_instance_id()):
			continue
		var pos: Vector2 = e.body.position
		if not bounds.has_point(pos):
			continue
		var radius: float = system.skills._contact_radius(e.body) if system != null and system.skills != null else 9.0
		var nearest := Geometry2D.get_closest_point_to_segment(pos,a,b) if a != b else a
		if nearest.distance_squared_to(pos) <= (radius + width) ** 2 and _can_reach(q,nearest,pos):
			hits.append(e)
	hits.sort_custom(func(x,y):return a.distance_squared_to(x.body.position) < a.distance_squared_to(y.body.position))
	return hits

func _fly(q,p: Dictionary,rune: String,start: Vector2,goal: Vector2,damage: float,extra: Dictionary = {}) -> void:
	var dir := start.direction_to(goal)
	var speed: float = p.speed
	if rune == "bounce":
		speed *= .83
	if p.host == "sk_furnace_lens":
		speed *= 2.0
	var fx := _fx(q,p,rune,"flight",start,goal,3.0,{"pos":start,"dir":dir,"width":extra.get("width",7.0),
		"rapid_fan":(rune=="rapid" and _rank(q,p,"volley")>0) or (rune=="volley" and _rank(q,p,"rapid")>0),
		"targeted":extra.has("target"),"length_left":start.distance_to(goal),"phase_index":extra.get("index",0),
		"finisher":rune=="rapid" and extra.get("final",false)})
	if rune=="volley" and p.has("fan_muzzle"):
		fx.fan_muzzle = p.fan_muzzle
	var flight := _start_flight(q, extra)
	flight.kind = rune
	flight.uid = _uid(q,p,rune)
	flight.p = p
	flight.pos = start
	flight.start = start
	flight.goal = goal
	flight.speed = speed
	flight.end = q.clock + 2.9
	flight.damage = damage
	flight.fx = fx

func _rapid(q,p: Dictionary,e: Dictionary) -> void:
	var level := _rank(q,p,"rapid")
	if level == 0 or p.split:
		return
	var quick := _rank(q,p,"quick") > 0
	var total := level + int(quick)
	for i in range(1,total+1):
		_later(q,p,"rapid","rapid",(.08 if quick else .12) * i,{"target":e,"index":i,
			"at":e.body.position,"level":level,"bonus":quick and i==level,"final":i==total})

func _rapid_cancel(q,p: Dictionary) -> void:
	var w: Dictionary = q.wave(p.serial)
	var saved := float(w.get("rapid_reserve",0))
	var uid := _uid(q,p,"reserve_damage")
	if saved > 0.0 and not uid.is_empty():
		q.stored_damage[uid] = saved
		q.counts["retry" + uid] = true
		w.rapid_reserve = 0.0

func _rapid_fire(q,t: Dictionary) -> void:
	var p: Dictionary = t.p
	var e: Dictionary = t.target
	var final: bool = t.final
	if not q._living(e):
		# Only shots still in the chamber can switch. Never restart the cast,
		# refund an earlier hit, or acquire a target through a wall.
		var center: Vector2 = p.origin if t.level == 3 else _pos(e,t.at)
		var radius: float = p.reach if t.level == 3 else 2.5 * U
		for next in q._near(center,radius):
			if Vector2(p.origin).distance_to(next.body.position)<=p.reach and _can_reach(q,p.origin,next.body.position):
				e = next
				break
	if not q._living(e) or not _can_reach(q,p.origin,e.body.position):
		if final:
			_rapid_cancel(q,p)
		return
	var amount: float = p.raw * (.25 if t.bonus else CATALOG.param("rapid","ratio",t.level))
	if t.bonus:
		q.trigger(p.host,"quick",p.serial)
	if _rank(q,p,"volley") > 0:
		# Each repeat gets its own axis and side-hit ledger. The serial and
		# per-victim damage cap remain shared by the entire wave.
		var shot := p.duplicate()
		shot.dir = Vector2(p.origin).direction_to(e.body.position)
		if shot.dir.is_zero_approx():
			shot.dir = p.dir
		shot.primary = e.body.get_instance_id()
		shot.raw = amount
		shot.repeat_side = {}
		shot.erase("orbit_exit")
		shot.erase("fan_axis")
		_emit_fan(q,shot)
		if _rank(q,p,"focus") > 0:
			amount *= 1.0 + q.volley_focus_bonus(p.host,p.serial)
	if final and _rank(q,p,"focus") > 0 and e.body.get_instance_id() == p.primary:
		amount += p.raw * .2
	_fly(q,p,"rapid",p.origin,e.body.position,amount,{"target":e,"final":final,"index":t.index,"width":5.0 + t.index})
	q.trigger(p.host,"rapid",p.serial)

func _volley(q,p: Dictionary) -> void:
	if p.split or _rank(q,p,"volley") == 0 or p.has("fan"):
		return
	p.fan = true
	_emit_fan(q,p)

func _emit_fan(q,p: Dictionary) -> void:
	var level := _rank(q,p,"volley")
	q.trigger(p.host,"volley",p.serial)
	var wide: bool = p.host in ["sk_carbon_paper","sk_magnesium_ribbon"]
	var half_angle := deg_to_rad(CATALOG.param("volley","angle",level))
	var offset := float(p.get("fan_edge",deg_to_rad(32.0))) if wide else 0.0
	half_angle = minf(half_angle,PI*.5-offset)
	var axis: Vector2 = p.get("fan_axis",p.dir)
	if _rank(q,p,"focus") > 0:
		if p.has("orbit_exit"):
			return # The enhanced orbit is already the converged shot.
		for side in [-1,1]:
			var wing: Vector2 = p.origin + p.dir.rotated(half_angle * side) * U
			_fx(q,p,"volley","jet",wing,p.origin + p.dir * U,.18)
		return
	# Process the boosted outer rays first when several touch on the same tick.
	var launch: Vector2 = p.get("orbit_exit",p.origin)
	for i in range(level,0,-1):
		for side in [-1,1]:
			var dir := axis.rotated((offset + half_angle * i / level) * side)
			var distance: float = p.reach
			if p.has("orbit_exit"):
				# Fan out from the travelling head, stopping at the caster's range.
				var offset_from_hero: Vector2 = launch - p.origin
				var along := offset_from_hero.dot(dir)
				var across := offset_from_hero.cross(dir)
				distance = maxf(0.0,sqrt(maxf(0.0,distance*distance-across*across))-along)
			var end := _clip(q,launch,launch + dir * distance)
			var width := (.13 * U if not wide else .38 * U) * (1.5 if i == 3 else 1.0)
			var lane := p.duplicate()
			lane.axis = axis
			lane.fan_edge = offset
			lane.dir = dir
			lane.seen = {}
			var outer := i == level and _rank(q,p,"cast_range") > 0
			lane.raw = p.raw * (.80 if outer else CATALOG.param("volley","ratio",level))
			if outer:
				q.trigger(p.host,"cast_range",p.serial)
			lane.last = launch
			lane.erase("dyed")
			_fly(q,lane,"volley",launch,end,lane.raw,{"width":width,"wide":wide,"index":i*side})

func _side(q,f: Dictionary,a: Vector2,b: Vector2) -> bool:
	var p: Dictionary = f.p
	var r := _routes(q,p)
	var side: Dictionary = p.get("repeat_side",r.side)
	var relay := not p.has("graze_lane") and not p.has("repeat_side")
	for e in _crossings(q,a,b,f.width,p.seen):
		var id: int = e.body.get_instance_id()
		if id == p.primary or (not p.has("repeat_side") and r.direct.has(id)):
			continue
		var pos: Vector2 = e.body.position
		var angle := absf(Vector2(p.origin).direction_to(pos).angle_to(Vector2(p.get("axis",p.dir))))
		if f.wide and (angle < p.fan_edge or angle > PI*.5+.0001):
			continue
		var prior := float(side.get(id,0.0))
		if prior>=f.damage or is_equal_approx(prior,f.damage):
			continue
		var extras: Dictionary = q.wave(p.serial).extras
		var used := float(extras.get(id,0.0))
		var actual: float = q.path_hit(p.host,p.serial,e,f.damage-prior,"volley")
		if actual <= 0:
			continue
		# direct_amount later subtracts unmodified side damage, including any
		# cap on this wave. Never subtract damage that was not actually paid.
		side[id] = prior + float(extras.get(id,0.0))-used
		p.seen[id] = true
		var stop: bool = not f.wide and p.host not in ["sk_furnace_lens","sk_dual_chamber_needle"]
		if prior>0.0:
			if stop:
				return true
			continue
		_impact(q,p,"volley",pos)
		if relay:
			r.jumped[id] = true
			_imbue(q,p,e,f.damage,actual)
			_burst(q,p,e,pos,f.damage,"strike")
			_jump(q,p,pos,f.damage,_rank(q,p,"pierce") > 0)
		if stop:
			if relay:
				_continue_path(q,p,pos)
			return true
	return false

func _continue_path(q,p: Dictionary,at: Vector2) -> void:
	if p.has("continued"):
		return
	p.continued = true
	var level := _rank(q,p,"pierce")
	# Turning around the player does not spend the rear targets' range.
	var spent := Vector2(p.origin).distance_to(at)
	if not p.has("orbit_exit"):
		spent = maxf(spent,float(p.travel))
	var remaining := maxf(0.0,float(p.reach) - spent)
	if level > 0 and remaining > 1.0 and not q.wave(p.serial).get("solo",false):
		var end := _clip(q,at,at + p.dir * remaining)
		if at.distance_squared_to(end) > 1.0:
			_fly(q,p,"pierce",at,end,p.raw)
			return
	_finish_outbound(q,p,at)

func _pierce(q,p: Dictionary,a: Vector2,b: Vector2,exclude := 0) -> bool:
	var level := _rank(q,p,"pierce")
	var limit := int(CATALOG.param("pierce","count",level))
	var r := _routes(q,p)
	for e in _crossings(q,a,b,8.0,p.seen):
		if int(p.get("through",0)) >= limit:
			return true
		var id: int = e.body.get_instance_id()
		if id == exclude or r.pierced.has(id):
			continue
		var at: Vector2 = e.body.position
		var amount: float = p.raw * CATALOG.param("pierce","ratio",level)
		var actual: float = q.path_hit(p.host,p.serial,e,amount,"pierce")
		if actual <= 0:
			continue
		p.seen[id] = true
		r.pierced[id] = true
		r.jumped[id] = true
		p.through = int(p.get("through",0)) + 1
		q.trigger(p.host,"pierce",p.serial)
		_impact(q,p,"pierce",at)
		if not p.has("graze_lane"):
			_imbue(q,p,e,amount,actual)
			_burst(q,p,e,at,amount,"pierce")
			_jump(q,p,at,amount,true)
	return int(p.get("through",0)) >= limit

func needle_outbound(q,s: Dictionary,start: Vector2,end: Vector2) -> void:
	var p := _path(q,_serial(s))
	if p.is_empty() or _rank(q,p,"pierce") == 0:
		return
	_pierce(q,p,start,end,p.primary)

func _jump(q,p: Dictionary,at: Vector2,raw: float,branch: bool) -> bool:
	var level := _rank(q,p,"bounce")
	var r := _routes(q,p)
	if level == 0 or r.jump >= int(CATALOG.param("bounce","count",level)) or q.wave(p.serial).get("solo",false):
		return false
	if not branch and r.jump > 0 and not p.get("chaining",false):
		return false
	var next := []
	var last: bool = r.jump + 1 == int(CATALOG.param("bounce","count",level))
	for e in q._near(at,4.0 * U):
		var id: int = e.body.get_instance_id()
		if r.jumped.has(id) or not _can_reach(q,at,e.body.position):
			continue
		next.append(e)
		r.jumped[id] = true
		if not (last and level == 3) or next.size() == 2:
			break
	if next.is_empty():
		return false
	r.jump += 1
	var amount: float = raw * CATALOG.param("bounce","ratio",level) / next.size()
	for i in next.size():
		var e: Dictionary = next[i]
		_fly(q,p,"bounce",at,e.body.position,amount,{"target":e,"branch":branch,"base":raw,
			"hop":r.jump,"final":last,"fork":i > 0})
	q.trigger(p.host,"bounce",p.serial)
	return true

func _target_hit(q,f: Dictionary) -> void:
	var p: Dictionary = f.p
	var e: Dictionary = f.target
	var w: Dictionary = q.wave(p.serial)
	var last: bool = f.kind == "rapid" and f.final
	var reserve := float(w.get("rapid_reserve",0)) if last else 0.0
	var hit: float = q.path_hit(p.host,p.serial,e,f.damage + reserve,f.kind)
	if hit <= 0:
		if last:
			_rapid_cancel(q,p)
		return
	if last and reserve > 0:
		w.rapid_reserve = 0.0
		q.trigger(p.host,"reserve_damage",p.serial)
	_impact(q,p,f.kind,f.pos,f.fx.get("dir",Vector2.ZERO))
	if f.kind != "bounce" or f.fork:
		return
	var stop := bool(f.final)
	if not stop and (not f.branch or p.get("ended",false)):
		p.chaining = true
		stop = not _jump(q,p,f.pos,f.base,false)
		p.chaining = false
	else:
		p.relay = f.pos
		p.relay_raw = f.base
	_burst(q,p,e,f.pos,f.damage,"last" if stop else "middle",f.hop)

func _finish_outbound(q,p: Dictionary,at: Vector2) -> void:
	if p.has("graze_lane"):
		return
	p.ended = true
	if _rank(q,p,"pierce") > 0 and p.host != "magic_bolt" and _routes(q,p).pierced.is_empty():
		var runtime = q._runtime(p.host)
		if runtime != null and q.field.alchemy_system.skills.quality_state != null:
			runtime.config.empty_rear_beat = int(q.field.alchemy_system.skills.quality_state.get("beat"))
	if p.has("relay"):
		p.chaining = true
		_jump(q,p,p.relay,p.relay_raw,false)
		p.chaining = false
	if _rank(q,p,"reversal") == 0:
		return
	if p.host in NATIVE_RETURN and _rank(q,p,"focus") == 0:
		_later(q,p,"reversal","unpaid",maxf(.05,float(p.get("return_end",q.clock + 1.0)) - q.clock + .04),{})
		return
	if p.host == "sk_mercury_ring":
		_later(q,p,"reversal","ring",maxf(0.0,float(p.get("ring_end",q.clock + .4)) - q.clock),{})
		return
	if p.host == "sk_furnace_lens":
		at = _clip(q,p.origin,p.origin + p.dir * p.reach)
	p.turn = at
	var points: Array = p.get("corners",[]).duplicate()
	if not points.is_empty():
		points.pop_back()
	if p.has("corner"):
		points.append(p.corner)
	points.push_front(p.origin)
	_return_leg(q,p,at,points)

func _return_leg(q,p: Dictionary,at: Vector2,points: Array) -> void:
	var level := _rank(q,p,"reversal")
	if level == 0:
		return
	var goal: Vector2 = points.pop_back()
	# Correct a single untouched side target. The projectile must actually take
	# the detour, and both legs must fit on the walkable surface.
	if level == 3 and not p.has("steered") and at.distance_to(goal) > U:
		var r := _routes(q,p)
		var skip: Dictionary = r.direct.duplicate()
		skip.merge(r.pierced)
		skip.merge(r.side)
		skip.merge(r.returns)
		for target in _crossings(q,at,goal,.75 * U,skip):
			var point: Vector2 = target.body.position
			var foot := Geometry2D.get_closest_point_to_segment(point,at,goal)
			var offset := foot.distance_to(point)
			if offset <= 12 or offset > .75 * U or foot == at or foot == goal:
				continue
			if not _can_reach(q,at,point) or not _can_reach(q,point,goal):
				continue
			p.steered = true
			points.append(goal)
			goal = point
			break
	var base: float = p.raw * (.6 if p.host == "sk_wash_bottle" else 1.0)
	_fly(q,p,"reversal",at,_clip(q,at,goal),base * CATALOG.param("reversal","ratio",level),{"points":points})
	q.trigger(p.host,"reversal",p.serial)

func _return_sweep(q,p: Dictionary,a: Vector2,b: Vector2,amount: float) -> void:
	var r := _routes(q,p)
	for e in _crossings(q,a,b,8.0,r.returns):
		if q.path_hit(p.host,p.serial,e,amount,"reversal") > 0:
			on_native_return(q,p.host,p.serial,e,amount,a.direction_to(b))

func native_damage(q,s: Dictionary,e: Dictionary,base: float) -> float:
	var serial := _serial(s)
	var p := _path(q,serial)
	if p.is_empty() or _routes(q,p).returns.has(e.body.get_instance_id()):
		return 0.0
	var m = q.field.alchemy_system.skills
	var raw: float = m.quality_amount(s.runtime,s.family_cast,base * m.damage_scale,1.0,1.0,"damage_up").base
	raw *= float(q.wave(serial).factor) * (.35 if p.split else 1.0)
	var actual: float = q.path_hit(p.host,serial,e,raw,"reversal")
	if actual > 0.0:
		on_native_return(q,p.host,serial,e,raw,Vector2(e.body.position).direction_to(p.origin))
		q.trigger(p.host,"reversal",serial)
	return actual

func on_native_return(q,_host: String,serial: int,e: Dictionary,raw: float,arrival: Vector2) -> void:
	var p := _path(q,serial)
	if p.is_empty() or not is_instance_valid(e.get("body")):
		return
	var r := _routes(q,p)
	var id: int = e.body.get_instance_id()
	if r.returns.has(id):
		return
	r.returns[id] = true
	var at: Vector2 = e.body.position
	_impact(q,p,"reversal",at,arrival)
	_burst(q,p,e,at,raw,"return")
	if _rank(q,p,"pierce") == 0 or r.pulls.size() >= 3 or not _movable(e) or not q._living(e):
		return
	var dist := minf(.6 * U,at.distance_to(q.hero) - 1.5 * U)
	if dist > 0:
		e.body.position = _clip(q,at,at.move_toward(q.hero,dist))
		r.pulls[id] = true

func _unpaid(q,p: Dictionary) -> void:
	if _rank(q,p,"burst") > 0 and _routes(q,p).returns.is_empty():
		_burst(q,p,{},p.turn,p.raw,"return")

func _burst(q,p: Dictionary,e: Dictionary,at: Vector2,raw: float,source: String,hop := 0,step := 0) -> void:
	var level := _rank(q,p,"burst")
	if level == 0:
		return
	var r := _routes(q,p)
	var reverse := _rank(q,p,"reversal") > 0
	var chained := _rank(q,p,"bounce") + _rank(q,p,"pierce") > 0
	var count: int = r.centers.size()
	if reverse != (source == "return"):
		return
	var limit := 3 if chained else (1 if reverse else 4)
	# A projectile may pass through the front row before its main impact.
	# Keep one explosion and one splash on each bystander for that impact.
	var before_main: bool = source == "pierce" and not p.has("opening") and not r.burst_steps.has(0)
	if count >= limit - int(before_main) or (source == "middle" and count >= 2):
		return
	if source == "last":
		r.last_bounce = true
	var reserved_main: bool = source == "strike" and step == 0 and r.get("early_pierce",false)
	if not reserved_main and count == 2 and source in ["strike","pierce"] and r.jump > 0 and not r.get("last_bounce",false):
		return
	var id: int = e.body.get_instance_id() if is_instance_valid(e.get("body")) else -1
	# Native steps share their slot across all victims and split copies. Rune paths
	# use distinct new targets, including when a native step already hit that foe.
	if source == "strike":
		if r.burst_steps.has(step):
			return
		r.burst_steps[step] = true
	elif r.centers.has(id):
		return
	r.centers.append(id)
	var radius: float = U * CATALOG.param("burst","radius",level) * (1.0 + .1 * mini(4,hop))
	# The first blast moves to the return. Its original damage does not inherit the return penalty.
	if count == 0 and reverse:
		raw = float(p.get("opening",raw))
	var opening := (count == 0 and not before_main) or reserved_main
	if before_main:
		r.early_pierce = true
	var damage: float = raw * CATALOG.param("burst","ratio",level) * (1.0 if opening else .5)
	if opening:
		if reverse:
			damage *= 1.4
		if not p.split and q.wave(p.serial).get("opening_crit",false):
			damage *= 1.35
		if q.wave(p.serial).get("pulled",0) >= 2:
			damage *= 1.25
	_blast(q,p,at,radius,damage,{id:true},false,1 if before_main else 2)
	q.trigger(p.host,"burst",p.serial)

func _blast(q,p: Dictionary,at: Vector2,radius: float,damage: float,skip: Dictionary,rim: bool,hit_limit := 2) -> void:
	_fx(q,p,"burst","burst",at,at,.24 if rim else .45,{"radius":radius,"rim":rim})
	var hits: Dictionary = _routes(q,p).blast_hits
	for target in q._near(at,radius):
		var id: int = target.body.get_instance_id()
		if skip.has(id) or hits.get(id,0) >= hit_limit or not _can_reach(q,at,target.body.position):
			continue
		if rim and at.distance_to(target.body.position) <= radius * .8:
			continue
		if q.path_hit(p.host,p.serial,target,damage,"burst") > 0:
			hits[id] = int(hits.get(id,0)) + 1
			skip[id] = true
	if not rim and _rank(q,p,"burst") == 3:
		_later(q,p,"burst","rim",.12,{"at":at,"radius":radius * 1.25,"damage":damage * .5,"skip":skip,"limit":hit_limit})

func _movable(e: Dictionary) -> bool:
	return not (e.get("boss",false) or e.get("elite",false) or e.get("anchored",false))

func _slow(e: Dictionary,strength: float,duration: float) -> void:
	if not _movable(e):
		return
	var previous := float(e.get("slow_left",0))
	e.slow_factor = minf(float(e.get("slow_factor",1)) if previous > 0 else 1.0,1.0 - strength)
	e.slow_left = maxf(previous,duration)

func _take_dye(q,p: Dictionary,a: Vector2,b: Vector2) -> void:
	if _rank(q,p,"imbue") == 0 or p.has("dye") or p.has("dyed"):
		return
	var first := INF
	var axis := a.direction_to(b)
	for area in q.support.areas(q):
		var off: Vector2 = area.pos - a
		var along := off.dot(axis)
		var across := off.cross(axis)
		var d2: float = area.radius * area.radius - across * across
		if d2 < 0.0:
			continue
		# On a stationary hit there is no segment to project a distant pool onto.
		if axis.is_zero_approx() and off.length_squared() > area.radius * area.radius:
			continue
		var entry := 0.0 if off.length() <= area.radius else along - sqrt(d2)
		if entry < 0 or entry > a.distance_to(b) or entry >= first:
			continue
		first = entry
		p.dye = area.host
	if p.has("dye"):
		_fx(q,p,"imbue","mark",a + axis * first,b,.23,{"dye":p.dye})

func _imbue(q,p: Dictionary,e: Dictionary,raw: float,actual: float) -> void:
	var level := _rank(q,p,"imbue")
	if level == 0 or p.has("dyed"):
		return
	var id: int = e.body.get_instance_id()
	var r := _routes(q,p)
	if r.dye.size() >= (2 if level == 3 else 1) or r.dye.has(id):
		return
	r.dye[id] = true
	if not p.has("dye"):
		_take_dye(q,p,e.body.position,e.body.position)
	p.dyed = true
	var at: Vector2 = e.body.position
	var bonus: float = CATALOG.param("imbue","power",level)
	var dye := String(p.get("dye",""))
	_fx(q,p,"imbue","impact",at,at,.22,{"dye":dye})
	q.trigger(p.host,"imbue",p.serial)
	if _rank(q,p,"concentrate") > 0:
		q._derived(e,raw * .15,false,p.host)
		q.trigger(p.host,"concentrate",p.serial)
	match dye:
		"sk_fire_oil":
			var end := _clip(q,at,at + p.dir * 2.0 * U)
			_fx(q,p,"imbue","jet",at,end,.26,{"dye":dye})
			for target in _crossings(q,at,end,12.0,{}):
				q._derived(target,raw * .3 * bonus,false,p.host)
		"sk_mist_flask":
			var targets := []
			for neighbor in q._near(at,2.5 * U,[e]):
				if not r.direct.has(neighbor.body.get_instance_id()) and _can_reach(q,at,neighbor.body.position):
					targets.append(neighbor)
				if targets.size() == 2:
					break
			if targets.is_empty():
				targets.append(e)
			for target in targets:
				_fly(q,p,"imbue",at,target.body.position,raw * .25 * bonus,{"target":target,"width":4.0})
		"sk_corrosive_flask":
			if q._living(e):
				if _etch.has(id):
					_etch[id].fx.finished = true
				_etch[id] = {"bonus":.25 * bonus,"end":q.clock + 3.0,"uid":_uid(q,p,"imbue"),
					"fx":_fx(q,p,"imbue","mark",at,at,3.0,{"dye":dye,"target_body":e.body})}
		"sk_renewal_flask":
			_fx(q,p,"imbue","heal",at,q.hero,.3,{"dye":dye})
			q.field.heal_player(minf(float(q.field.max_health()) * .03,actual * .15 * bonus))
		"sk_gravity_stone":
			for target in q._near(at,1.5 * U):
				if _movable(target):
					var start: Vector2 = target.body.position
					target.body.position = _clip(q,start,start.move_toward(at,.5 * U))
					_slow(target,.30,bonus)
				else:
					q._derived(target,raw * .15 * bonus,false,p.host)
		_:
			q._derived(e,raw * .15 * bonus,false,p.host)

func _ring(q,p: Dictionary) -> void:
	var life: float = maxf(.22,p.reach / p.speed)
	var fx := _fx(q,p,"reversal","ring",p.origin,p.origin,life,{"radius":p.reach})
	_start_flight(q, {"kind":"ring","p":p,"uid":_uid(q,p,"reversal"),"fx":fx,"radius":p.reach,"end":q.clock + life,"life":life})
	q.trigger(p.host,"reversal",p.serial)

func _ring_tick(q,f: Dictionary) -> bool:
	var p: Dictionary = f.p
	var radius: float = p.reach * maxf(0.0,(f.end - q.clock) / f.life)
	var amount: float = p.raw * CATALOG.param("reversal","ratio",_rank(q,p,"reversal"))
	for e in q._near(p.origin,f.radius + 8.0):
		var pos: Vector2 = e.body.position
		if pos.distance_to(p.origin) < radius or _routes(q,p).returns.has(e.body.get_instance_id()):
			continue
		if _can_reach(q,p.origin,pos) and q.path_hit(p.host,p.serial,e,amount,"reversal") > 0:
			on_native_return(q,p.host,p.serial,e,amount,pos.direction_to(p.origin))
	f.radius = radius
	if radius <= 0:
		_unpaid(q,p)
	return radius > 0

func _flight_tick(q,f: Dictionary,dt: float) -> bool:
	var p: Dictionary = f.p
	if f.kind == "orbit":
		return _orbit_tick(q,p)
	if f.kind == "ring":
		return _ring_tick(q,f)
	if q.clock >= f.end or (f.has("target") and not q._living(f.target)):
		if f.kind == "rapid" and f.final:
			_rapid_cancel(q,p)
		return false
	if f.has("target"):
		f.goal = f.target.body.position
	var a: Vector2 = f.pos
	var desired := a.move_toward(f.goal,dt * f.speed)
	var b := _clip(q,a,desired)
	if desired.distance_squared_to(b) > .01:
		if f.kind == "rapid" and f.final:
			_rapid_cancel(q,p)
		return false
	var done := b.distance_squared_to(f.goal) < .01
	f.pos = b
	f.fx.pos = b
	f.fx.dir = a.direction_to(b)
	f.fx.length_left = b.distance_to(f.goal)
	match f.kind:
		"volley":
			if f.has("target"):
				if done:
					if q.path_hit(p.host,p.serial,f.target,f.damage,"volley")>0.0:
						_impact(q,p,"volley",b,f.fx.dir)
				return not done
			_advance_path(q,p,b,done)
			if _side(q,f,a,b):
				return false
		"pierce":
			_advance_path(q,p,b,done)
			if _pierce(q,p,a,b) or done:
				if _rank(q,p,"pierce") == 3:
					_impact(q,p,"pierce",b)
				_finish_outbound(q,p,b)
				return false
		"reversal":
			_return_sweep(q,p,a,b,f.damage)
			if done:
				if not f.points.is_empty():
					_return_leg(q,p,b,f.points)
				else:
					_unpaid(q,p)
					if _rank(q,p,"orbit") > 0:
						_start_orbit(q,p,true)
		"imbue":
			if done:
				q._derived(f.target,f.damage,false,p.host)
				_impact(q,p,"imbue",b)
		"rapid","bounce":
			if done:
				_target_hit(q,f)
	return not done

func tick(q,dt: float) -> void:
	if not _etch.is_empty():
		for id in _etch.keys():
			if _etch[id].end <= q.clock:
				_etch.erase(id)
	if _timers.is_empty() and q.flights.is_empty():
		return
	# Swap queues before dispatch. New timers wait a tick, but a shot
	# produced by a due timer still participates in this frame's flight pass.
	var pending := _timers
	_timers = _timer_buffer
	_timer_buffer = pending
	for t in pending:
		var p: Dictionary = t.p
		if not q.casts.has(p.serial):
			continue
		if t.due > q.clock + .0001:
			_timers.append(t)
			continue
		match t.kind:
			"rapid":
				_rapid_fire(q,t)
			"rim":
				_blast(q,p,t.at,t.radius,t.damage,t.skip,true,t.limit)
			"shuttle":
				if not p.has("continued"):
					_continue_path(q,p,p.turn)
			"unpaid":
				_unpaid(q,p)
			"ring":
				_ring(q,p)
			"drop":
				if p.last_drop <= q.clock - .199 and not p.has("continued"):
					_continue_path(q,p,p.turn)
	pending.clear()
	var moving: Array = q.flights
	q.flights = _flight_buffer
	_flight_buffer = moving
	for f in moving:
		if q.casts.has(f.p.serial) and _flight_tick(q,f,dt):
			q.flights.append(f)
		else:
			_end_flight(q, f)
	moving.clear()

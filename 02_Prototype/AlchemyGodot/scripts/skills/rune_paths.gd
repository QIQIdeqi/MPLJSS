extends RefCounted
## Projectile branches share a wave budget. Travel owns collision, never the FX renderer.
const U := 64.0
const CATALOG := preload("res://scripts/skills/quality_rune_catalog.gd")
const CROSS := "sk_fireball_v3"
const DRILL := "sk_fireball_v6"
const FIREBALL := "sk_fireball"
const RAYS := ["sk_furnace_lens", "sk_iceland_prism"]
var _timers: Array[Dictionary] = []
var _timer_buffer: Array[Dictionary] = []
var _flight_buffer: Array = []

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

func _uid(q, p: Dictionary, rune: String) -> String:
	if p.serial <= 0:
		return q._uid(p.host,rune)
	return q.casts.get(p.serial, CATALOG.EMPTY_INDEX).get(rune, CATALOG.EMPTY_INDEX).get("uid", "")

func _rank(q, p: Dictionary, rune: String) -> int:
	return q.rank(p.host, rune, p.serial)

# x scales the attack footprint, y its motion. Aiming previews have no cast serial.
func projectile_factors(q,host: String,serial: int) -> Vector2:
	var big := CATALOG.stat_bonus("enlarge",q.rank(host,"enlarge",serial))
	var small := CATALOG.stat_bonus("shrink",q.rank(host,"shrink",serial))
	if serial>0 and big>0: q.trigger(host,"enlarge",serial)
	if serial>0 and small>0: q.trigger(host,"shrink",serial)
	return Vector2((1.0+big)*(1.0-small),(1.0-big)*(1.0+small))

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
	data.body_scale = p.get("body_scale",1.0)
	if p.has("rail_offset"): data.rail_offset = p.rail_offset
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
		w.routes = {"direct":{}, "side":{}, "returns":{}, "pulls":{}, "pierced":{},
			"jumped":{}, "jump":0, "centers":[], "burst_steps":{}, "blast_hits":{}, "orbits":0}
	cast._path = {"host":host, "serial":serial, "origin":q.hero, "last":q.hero, "dir":Vector2.RIGHT,
		"speed":760.0 * (1.0 + CATALOG.stat_bonus("shot_speed",q.rank(host,"shot_speed",serial))),
		"reach":8.0 * U * (1.0 + CATALOG.stat_bonus("cast_range",q.rank(host,"cast_range",serial))),
		"raw":0.0, "split":cast.get("_split",false), "seen":{}, "primary":0, "travel":0.0}

func _path(q, serial: int) -> Dictionary:
	return q.casts.get(serial, CATALOG.EMPTY_INDEX).get("_path", CATALOG.EMPTY_INDEX)

func _routes(q, p: Dictionary) -> Dictionary:
	if p.has("independent_routes"):
		return p.independent_routes
	return q.wave(p.serial).routes

func _serial(s: Dictionary) -> int:
	return int(s.get("family_cast", CATALOG.EMPTY_INDEX).get("serial", s.get("serial", 0)))

func arm(q, s: Dictionary, simultaneous_volley := false) -> void:
	var serial := _serial(s)
	var p := _path(q, serial)
	if p.is_empty() or p.has("armed"):
		return
	p.armed = true
	p.body_scale = s.get("body_scale",1.0)
	p.velocity_scale = s.get("velocity_scale",1.0)
	p.extent = float(s.get("extent",0.0))
	if s.get("kind","")=="projectile" and s.get("speed",0)>1:
		p.speed = s.speed
	else:
		p.speed *= p.velocity_scale
	if s.has("rail_offset"): p.rail_offset = s.rail_offset
	if simultaneous_volley and p.split:
		# Independently launched shots get their own procs. Shallow copy keeps
		# collisions, per-victim splash and the wave's damage ceiling shared.
		var routes := _routes(q,p).duplicate()
		routes.merge({"jumped":{}, "jump":0, "centers":[], "burst_steps":{}},true)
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
	if _rank(q,p,"orbit") > 0:
		var projectile: bool = s.get("kind","") == "projectile"
		s.circling = true
		if _rank(q,p,"tracking")>0: p.orbit_lock = s.get("target",{})
		_start_orbit(q,p,projectile)
		if projectile:
			s.pos = p.orbit.pos
			s.direction = p.orbit.fx.dir
	elif _rank(q,p,"volley") > 0:
		_volley(q,p)

func waiting(q, s: Dictionary) -> bool:
	if not s.has("rune_route"):
		return false
	var p := _path(q, int(s.rune_route))
	if not s.get("circling", false):
		return false
	# The arc owns the projectile. A cancelled cast cannot fall back to the
	# native homing/straight flight, even if its socket was just removed.
	if not p.has("orbit"):
		s.erase("circling")
		s.orbit_contact = {}
		return false
	var o: Dictionary = p.orbit
	var circling := _orbit_tick(q,p)
	s.pos = o.pos
	s.direction = o.fx.dir
	s.dir = s.direction
	s.orbit_progress = o.phase
	if circling:
		return true
	s.erase("circling")
	var contact: Dictionary = o.get("contact",{})
	if contact.is_empty() or _rank(q,p,"orbit")==0:
		o.fx.finished = true
		s.orbit_contact = {}
		if _rank(q,p,"orbit")>0:
			_rewind_arc(q,p)
		return false
	# The native hit pays main damage once. Piercing continues on the very
	# same arc, with a rune carrier taking over the head from the owner.
	p.dir = o.fx.dir
	p.last = o.pos
	p.orbit_exit = o.pos
	if CATALOG.CHART.action_id(p.host)==DRILL:
		s.orbit_from = s.pos
		s.target = contact
		s.bit = true
		o.fx.finished = true
		return false
	s.orbit_contact = contact
	if _rank(q,p,"pierce")>0:
		o.passing = true
		# Persistent contact effects share the pierced bodies with the moving head.
		s.orbit_seen = p.seen
		o.fx.body_active = false
		_start_flight(q,{"p":p,"kind":"orbit","uid":_uid(q,p,"orbit"),"fx":o.fx})
	else:
		o.fx.finished = true
	return false

func orbit_back(q) -> Vector2:
	# Mirror the actual pose, including diagonal movement, idle and dodge.
	var player = q.field.player
	match player.facing:
		player.Facing.UP: return Vector2.DOWN
		player.Facing.LEFT: return Vector2.RIGHT
		player.Facing.RIGHT: return Vector2.LEFT
	return Vector2.UP

func orbit_radius(level: int, count: int, range_rank := 0) -> float:
	var base := (CATALOG.param("orbit","radius",level,1.5) + (0.25 if count > 1 else 0.0)) * U
	return base * (1.0 + CATALOG.stat_bonus("cast_range",range_rank))

func _start_orbit(q, p: Dictionary, projectile: bool) -> void:
	var level := _rank(q,p,"orbit")
	var r: Dictionary = q.wave(p.serial).routes
	var count: int = 1 + q.split_count(p.host,p.serial)
	var radius := orbit_radius(level,count,_rank(q,p,"cast_range"))
	var sweep := PI if level == 1 else TAU
	var quick := _rank(q,p,"shot_speed")
	var duration: float = [.45,.30,.26,.225][quick] / float(p.get("velocity_scale",1.0))
	var angle := orbit_back(q).angle()
	if count > 1:
		var branch := int(r.orbits)
		r.orbits += 1
		if branch % 2 == 1:
			sweep = -sweep
		if branch >= 2:
			duration *= 1.20
	if quick: q.trigger(p.host,"shot_speed",p.serial)
	q.trigger(p.host,"orbit",p.serial)
	_arc(q,p,angle,sweep,radius,duration,projectile,false)

func _arc(q,p: Dictionary,angle: float,sweep: float,radius: float,duration: float,projectile: bool,returning: bool) -> void:
	var at: Vector2 = _clip(q,q.hero,q.hero + Vector2.from_angle(angle) * radius)
	var tangent := Vector2.from_angle(angle + signf(sweep) * PI * .5)
	var fx := _fx(q,p,"orbit","orbit",at,at,duration + .12,{"pos":at,"dir":tangent,
		"body_active":projectile,"samples":[at],"phase":0.0,"seconds":duration,
		"returning":returning,"flight":1.0,"extent":p.get("extent",0.0)})
	var width := 11.0 * float(p.get("body_scale",1.0)) + (.25 * U if _rank(q,p,"shot_speed")>0 else 0.0)
	p.orbit = {"start":q.clock,"duration":duration,"radius":radius,"sweep":sweep,"angle":angle,"pos":at,
		"fx":fx,"returning":returning,"width":width,"phase":0.0}
	if returning or p.has("repeat_shot"):
		_start_flight(q,{"p":p,"kind":"orbit","uid":_uid(q,p,"reversal" if returning else "orbit"),"fx":fx})

func _rewind_arc(q,p: Dictionary) -> void:
	var o: Dictionary = p.orbit
	var level := _rank(q,p,"reversal")
	if o.returning or _rank(q,p,"orbit")==0:
		return
	_end_relays(q,p)
	if level==0: return
	# Even an immediate contact gets a short return sweep across the hit.
	var back := p.duplicate()
	back.raw = p.raw*CATALOG.param("reversal","ratio",level)
	back.seen = {}
	var fraction := maxf(.08,o.phase)
	_arc(q,back,o.angle+o.sweep*o.phase,-o.sweep*fraction,o.radius,maxf(.09,o.duration*fraction),false,true)
	q.trigger(p.host,"reversal",p.serial)

func _orbit_tick(q, p: Dictionary) -> bool:
	var o: Dictionary = p.orbit
	if _rank(q,p,"orbit")==0:
		return false
	var elapsed := clampf((q.clock - o.start + 0.000001) / o.duration, 0.0, 1.0)
	# Resolve a long frame in angular steps so even a full turn sweeps the rim.
	var start := float(o.phase)
	var steps := maxi(1,ceili((elapsed - start) * absf(o.sweep) / (PI / 8.0)))
	var samples: Array = o.fx.samples
	if not o.returning and p.has("orbit_lock") and q._living(p.orbit_lock):
		# Tracking can adjust the radius, never leave the orbit to fire a second shot.
		var wanted: float = q.hero.distance_to(p.orbit_lock.body.position)
		o.radius = move_toward(o.radius,clampf(wanted,32.0,p.reach),p.speed*o.duration*(elapsed-start))
		q.trigger(p.host,"tracking",p.serial)
	for i in range(1,steps+1):
		var phase := lerpf(start,elapsed,float(i)/steps)
		var theta: float = o.angle + phase * o.sweep
		var at: Vector2 = _clip(q,q.hero,q.hero + Vector2.from_angle(theta)*o.radius)
		var tangent := Vector2.from_angle(theta + signf(o.sweep)*PI*.5)
		var prev: Vector2 = o.pos
		o.phase = phase
		o.fx.phase = phase
		o.fx.dir = tangent
		o.pos = at
		o.fx.pos = at
		if at.distance_squared_to(prev)>2.0:
			samples.append(at)
			if samples.size()>24: samples.pop_front()
		if o.returning:
			_return_sweep(q,p,prev,at,p.raw)
		elif o.has("passing"):
			if _pierce(q,p,prev,at,0,o.width): return false
		else:
			for e in _crossings(q,prev,at,o.width,p.seen):
				if not _can_reach(q,q.hero,e.body.position):
					continue
				o.contact = e
				if p.has("repeat_shot"):
					_target_hit(q,{"p":p,"kind":"rapid","final":p.repeat_shot,"damage":p.raw,
						"target":e,"pos":e.body.position,"fx":o.fx})
					if _rank(q,p,"pierce")>0:
						o.passing = true
						break
				elif CATALOG.CHART.action_id(p.host) not in ["magic_bolt",DRILL]:
					_impact(q,p,"orbit",e.body.position,tangent)
				return false
	return elapsed < 1.0

func _advance_path(p: Dictionary, at: Vector2, force := false) -> void:
	var distance := at.distance_to(p.last)
	if distance < (0.5 if force else 0.35 * U):
		return
	p.last = at
	p.travel += distance

# The rotating star can touch with an arm before its centre arrives.
# A continuation starts at that centre, not on the struck enemy.
func cross_exit(q,s: Dictionary) -> void:
	var p := _path(q,_serial(s))
	if p.is_empty(): return
	p.cross_head = s.pos
	p.dir = s.axis
	p.spin = Vector2(s.axis).angle()+float(s.age)*9.0

func on_hit(q, host: String, serial: int, e: Dictionary, raw: float, _actual := -1.0, step := 0) -> void:
	if not is_instance_valid(e.get("body")) or raw <= 0:
		return
	var id: int = e.body.get_instance_id()
	var at: Vector2 = e.body.position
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
		p.raw = raw
		p.opening = raw
		if not p.has("cross_head") and not p.has("rail_offset") and at.distance_squared_to(p.origin) > 0.1:
			p.dir = Vector2(p.origin).direction_to(at)
		p.primary = id
		if not p.has("fan"):
			_volley(q,p)
		_rapid(q,p,e)
		_advance_path(p,p.get("cross_head",at),true)
	p.turn = at
	if _rank(q,p,"reversal") > 0 and _rank(q,p,"burst") > 0 and first:
		_fx(q,p,"burst","mark",at,at,.6)
	if first:
		_burst(q,p,e,at,raw,"strike",0,step)
		_jump(q,p,at,p.raw,_rank(q,p,"pierce") > 0)
		if p.has("orbit"):
			if not p.orbit.has("passing"): _rewind_arc(q,p)
		elif p.has("guided_pierce"):
			_finish_outbound(q,p,at)
		else:
			_continue_path(q,p,p.get("cross_head",at))


func _impact(q,p: Dictionary,rune: String,at: Vector2,arrival := Vector2.ZERO) -> void:
	_fx(q,p,rune,"impact",at,at,.12 if rune in ["rapid","volley"] else .18,
			{"dir":p.dir if arrival.is_zero_approx() else arrival})

func _crossings(q,a: Vector2,b: Vector2,width: float,skip: Dictionary) -> Array:
	var hits := []
	var lo := Vector2(minf(a.x,b.x),minf(a.y,b.y))
	var hi := Vector2(maxf(a.x,b.x),maxf(a.y,b.y))
	var bounds := Rect2(lo,hi - lo).grow(width + U)
	for e: Dictionary in q.enemies:
		if not q._living(e) or skip.has(e.body.get_instance_id()):
			continue
		var pos: Vector2 = e.body.position
		if not bounds.has_point(pos):
			continue
		var radius := float(e.get("contact_radius",9.0))
		var nearest := Geometry2D.get_closest_point_to_segment(pos,a,b) if a != b else a
		if nearest.distance_squared_to(pos) <= (radius + width) ** 2 and _can_reach(q,nearest,pos):
			hits.append(e)
	hits.sort_custom(func(x,y):return a.distance_squared_to(x.body.position) < a.distance_squared_to(y.body.position))
	return hits

func _fly(q,p: Dictionary,rune: String,start: Vector2,goal: Vector2,damage: float,extra: Dictionary = {}) -> void:
	var dir := start.direction_to(goal)
	if dir.is_zero_approx(): dir = p.dir
	var speed: float = p.speed
	if CATALOG.CHART.action_id(p.host)==DRILL and rune in ["rapid","volley"]:
		# Each wing is a real drill. Share its existing damage allowance over
		# three teeth without multiplying rune strength or launching new fans.
		extra.erase("target")
		if rune=="rapid": goal = _clip(q,start,start+dir*p.reach)
		extra.teeth = 3
		extra.next_tooth = 0.0
		damage /= 3.0
	if CATALOG.CHART.action_id(p.host)==FIREBALL and rune in ["rapid","volley"]:
		var track := _rank(q,p,"tracking")
		if rune=="rapid":
			if track>0:
				extra.locked = extra.target
				extra.chosen = is_same(q.fire_lock,extra.target) or _rank(q,p,"pierce")>0
			extra.erase("target")
			goal = _clip(q,start,start+dir*p.reach)
		if extra.has("locked"):
			extra.budget = p.reach * CATALOG.param("tracking","distance",track,1.0)
			extra.heading = dir
			q.trigger(p.host,"tracking",p.serial)
	elif rune=="rapid" and extra.has("target") and p.host!="magic_bolt" and (CATALOG.CHART.base_id(p.host)!="sk_soul_orb" or CATALOG.CHART.action_id(p.host)=="sk_soul_orb_v4"):
		# Aimed follow-ups choose a direction at release, not on every tick.
		extra.fixed_aim = true
		goal = _clip(q,start,start+dir*p.reach)
	if rune == "bounce":
		speed *= .83
	var beam: bool = CATALOG.CHART.base_id(p.host) in RAYS
	if beam: speed *= 2.0
	if rune in ["volley","rapid"]:
		# Rocks and cutting passes already pierce, even without the rune.
		var number := CATALOG.CHART.number(p.host)
		if number in [111,112,113,114,115,116,117,118,125,126,157]:
			extra.sweep = true
			if rune=="rapid":
				extra.width = maxf(float(extra.width),float(p.get("extent",0.0))*.54)
	if extra.has("width"): extra.width *= float(p.get("body_scale",1.0))
	var lifetime := maxf(2.9,float(extra.get("budget",start.distance_to(goal)))/maxf(speed,1.0)+.45)
	var fx := _fx(q,p,rune,"flight",start,goal,lifetime+.1,{"pos":start,"dir":dir,"width":extra.get("width",7.0),
		"extent":p.get("extent",0.0),"rapid_fan":(rune=="rapid" and _rank(q,p,"volley")>0) or (rune=="volley" and _rank(q,p,"rapid")>0),
		"targeted":extra.has("target") or extra.has("locked"),"length_left":start.distance_to(goal),"phase_index":extra.get("index",0),
		"finisher":rune=="rapid" and extra.get("final",false)})
	var flight := _start_flight(q, extra)
	flight.kind = rune
	flight.uid = _uid(q,p,rune)
	flight.p = p
	flight.pos = start
	flight.start = start
	flight.goal = goal
	flight.speed = speed
	flight.end = q.clock + lifetime
	flight.damage = damage
	flight.fx = fx
	if CATALOG.CHART.action_id(p.host)==CROSS and rune=="pierce": fx.cross_spin = p.get("spin",dir.angle())

func _rapid(q,p: Dictionary,e: Dictionary) -> void:
	var level := _rank(q,p,"rapid")
	if level == 0 or p.split:
		return
	var quick := _rank(q,p,"quick") > 0
	var total := level + int(quick)
	for i in range(1,total+1):
		_later(q,p,"rapid","rapid",(.08 if quick else .12) * i,{"target":e,"index":i,
			"at":e.body.position,"level":level,"bonus":quick and i==level,"final":i==total})

func _rapid_fire(q,t: Dictionary) -> void:
	var p: Dictionary = t.p
	var origin: Vector2 = q.hero
	var e: Dictionary = t.target
	var final: bool = t.final
	var amount: float = p.raw * (.25 if t.bonus else CATALOG.param("rapid","ratio",t.level))
	if p.has("orbit"):
		# Extra shots are arcs too. A dead first victim cannot cancel them.
		if _rank(q,p,"orbit")==0:
			return
		var arc := _repeat_lane(q,p,amount)
		arc.repeat_shot = final
		_start_orbit(q,arc,false)
		if t.bonus: q.trigger(p.host,"quick",p.serial)
		q.trigger(p.host,"rapid",p.serial)
		return
	if CATALOG.CHART.action_id(p.host)==FIREBALL and _rank(q,p,"tracking")>0:
		var lock: Dictionary = q.fire_lock
		if q._living(lock) and origin.distance_to(lock.body.position)<=p.reach and _can_reach(q,origin,lock.body.position):
			e = lock
		elif _rank(q,p,"pierce")>0 or not q._living(e) or origin.distance_to(e.body.position)>p.reach or not _can_reach(q,origin,e.body.position):
			e = {}
			var choices: Array = q._near(origin,p.reach)
			if _rank(q,p,"pierce")>0: choices.reverse()
			for next in choices:
				if _can_reach(q,origin,next.body.position):
					e = next
					break
	elif CATALOG.CHART.base_id(p.host)=="sk_soul_orb" and CATALOG.CHART.action_id(p.host)!="sk_soul_orb_v4" and _rank(q,p,"pierce")>0:
		var options: Array = q._near(origin,p.reach)
		options.reverse()
		e = {}
		for next in options:
			if _can_reach(q,origin,next.body.position):
				e = next
				break
	elif CATALOG.CHART.action_id(p.host)==DRILL:
		e = {}
		for next in q._near(origin,p.reach):
			if _can_reach(q,origin,next.body.position):
				e = next
				break
	elif not q._living(e) or origin.distance_to(e.body.position)>p.reach or not _can_reach(q,origin,e.body.position):
		# Only shots still in the chamber can switch. Never restart the cast,
		# refund an earlier hit, or acquire a target through a wall.
		var center: Vector2 = origin if t.level == 3 else _pos(e,t.at)
		var radius: float = p.reach if t.level == 3 else 2.5 * U
		for next in q._near(center,radius):
			if origin.distance_to(next.body.position)<=p.reach and _can_reach(q,origin,next.body.position):
				e = next
				break
	if not q._living(e) or origin.distance_to(e.body.position)>p.reach or not _can_reach(q,origin,e.body.position):
		return
	if t.bonus:
		q.trigger(p.host,"quick",p.serial)
	var shot := _repeat_lane(q,p,amount)
	shot.dir = origin.direction_to(e.body.position)
	if shot.dir.is_zero_approx(): shot.dir = p.dir
	shot.primary = e.body.get_instance_id()
	if _rank(q,p,"volley") > 0:
		_emit_fan(q,shot)
	_fly(q,shot,"rapid",origin,e.body.position,amount,{"target":e,"final":final,"index":t.index,"width":5.0 + t.index})
	q.trigger(p.host,"rapid",p.serial)

func _repeat_lane(q,p: Dictionary,amount: float) -> Dictionary:
	# Keep the wave's global damage budget, but never reuse a previous
	# projectile's consumed distance, bounce sequence or hit list.
	var shot := {"host":p.host,"serial":p.serial,"origin":q.hero,"last":q.hero,
		"body_scale":p.get("body_scale",1.0),"velocity_scale":p.get("velocity_scale",1.0),
		"reach":p.reach,"speed":p.speed,"dir":p.dir,"extent":p.get("extent",0.0),
		"raw":amount,"split":false,"primary":p.primary,"seen":{},"travel":0.0,"repeat_side":{}}
	var routes := _routes(q,p).duplicate()
	routes.merge({"pierced":{},"returns":{},"jumped":{},"jump":0,"centers":[],"burst_steps":{}},true)
	shot.independent_routes = routes
	if p.has("orbit_lock"): shot.orbit_lock = p.orbit_lock
	return shot

func _volley(q,p: Dictionary) -> void:
	if p.split or _rank(q,p,"volley") == 0 or p.has("fan"):
		return
	p.fan = true
	_emit_fan(q,p)

func _emit_fan(q,p: Dictionary) -> void:
	var level := _rank(q,p,"volley")
	q.trigger(p.host,"volley",p.serial)
	var half_angle := deg_to_rad(CATALOG.param("volley","angle",level))
	var axis: Vector2 = p.dir
	var tracking: bool = CATALOG.CHART.action_id(p.host)==FIREBALL and _rank(q,p,"tracking")>0
	var assigned := {p.primary:true}
	# Process the boosted outer rays first when several touch on the same tick.
	var launch: Vector2 = p.get("orbit_exit",p.origin)
	for i in range(level,0,-1):
		for side in [-1,1]:
			var dir := axis.rotated(half_angle * i / level * side)
			var distance: float = p.reach
			if p.has("orbit_exit"):
				# Fan out from the travelling head, stopping at the caster's range.
				var offset_from_hero: Vector2 = launch - p.origin
				var along := offset_from_hero.dot(dir)
				var across := offset_from_hero.cross(dir)
				distance = maxf(0.0,sqrt(maxf(0.0,distance*distance-across*across))-along)
			var end := _clip(q,launch,launch + dir * distance)
			var width := (.13 * U) * (1.5 if i == 3 else 1.0)
			var lane := p.duplicate()
			# A wing leaves the contact point on its own bearing. It inherits
			# the projectile and modifiers, not the carrier's circular clock.
			lane.erase("orbit")
			lane.erase("repeat_shot")
			lane.erase("guided_pierce")
			lane.erase("continued")
			lane.erase("through")
			lane.travel = 0.0
			lane.dir = dir
			lane.seen = {}
			var outer := i == level and _rank(q,p,"cast_range") > 0
			lane.raw = p.raw * (.80 if outer else CATALOG.param("volley","ratio",level))
			if outer:
				q.trigger(p.host,"cast_range",p.serial)
			lane.last = launch
			var extra := {"width":width,"index":i*side}
			if tracking:
				# Each wing locks once on the enemy nearest its bearing. Leave
				# the centre to the caster and unused lanes on their normal ray.
				var best := .0
				for enemy in q.enemies:
					if not q._living(enemy) or assigned.has(enemy.body.get_instance_id()): continue
					var at: Vector2 = enemy.body.position
					if launch.distance_squared_to(at)>p.reach*p.reach: continue
					var dot := dir.dot(launch.direction_to(at))
					if dot>0.0 and _rank(q,p,"pierce")>0:
						dot *= launch.distance_to(at)
					if dot<=best or not _can_reach(q,launch,at): continue
					extra.locked = enemy
					best = dot
				if extra.has("locked"):
					assigned[extra.locked.body.get_instance_id()] = true
			_fly(q,lane,"volley",launch,end,lane.raw,extra)

func _side(q,f: Dictionary,a: Vector2,b: Vector2) -> bool:
	var p: Dictionary = f.p
	var r := _routes(q,p)
	var side: Dictionary = p.get("repeat_side",r.side)
	for e in _crossings(q,a,b,f.width,p.seen):
		var id: int = e.body.get_instance_id()
		if id == p.primary or (not p.has("repeat_side") and r.direct.has(id)):
			continue
		var pos: Vector2 = e.body.position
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
		var stop: bool = not f.has("sweep")
		if prior>0.0:
			if stop:
				return true
			continue
		_impact(q,p,"volley",pos)
		r.jumped[id] = true
		_burst(q,p,e,pos,f.damage,"wing")
		_jump(q,p,pos,f.damage,_rank(q,p,"pierce") > 0)
		if stop:
			if p.has("guided_pierce"):
				_finish_outbound(q,p,pos)
			else:
				_continue_path(q,p,pos)
			return true
	return false

func _continue_path(q,p: Dictionary,at: Vector2) -> void:
	# Wheels, skipping stones and fuses have their own return path and hit schedule.
	if CATALOG.CHART.action_id(p.host) in ["sk_fireball_v1","sk_fireball_v4","sk_fireball_v5"]: return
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

func _cross_touches(p: Dictionary, a: Vector2, b: Vector2, enemy: Dictionary) -> bool:
	var scale := float(p.get("body_scale",1.0))
	var point: Vector2 = enemy.body.position
	var radius := float(enemy.get("contact_radius",9.0))
	if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,a,b)) <= (radius+8.0*scale)**2:
		return true
	var arm := Vector2.from_angle(p.spin)*32.0*scale
	for i in 4:
		var nearest := Geometry2D.get_closest_point_to_segment(point,b,b+arm)
		if nearest.distance_squared_to(point)<=(radius+6.0*scale)**2: return true
		arm = arm.orthogonal()
	return false

func _pierce(q,p: Dictionary,a: Vector2,b: Vector2,exclude := 0,width := -1.0) -> bool:
	var scale := float(p.get("body_scale",1.0))
	if width < 0.0: width = 8.0 * scale
	var level := _rank(q,p,"pierce")
	var limit := int(CATALOG.param("pierce","count",level))
	var r := _routes(q,p)
	var cross: bool = CATALOG.CHART.action_id(p.host)==CROSS and p.has("spin")
	for e in _crossings(q,a,b,38.0*scale if cross else width,p.seen):
		if cross and not _cross_touches(p,a,b,e): continue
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
		_burst(q,p,e,at,amount,"pierce")
		_jump(q,p,at,amount,true)
	return int(p.get("through",0)) >= limit

# Homing shots keep one terminal hit. Crossed bodies are not substitute targets.
func guided_outbound(q,s: Dictionary,start: Vector2,end: Vector2) -> void:
	var p := _path(q,_serial(s))
	if p.is_empty() or _rank(q,p,"pierce") == 0:
		return
	var target: Dictionary = s.get("target",{})
	var main: int = target.body.get_instance_id() if is_instance_valid(target.get("body")) else p.primary
	_guided_segment(q,p,start,end,main)

func _guided_segment(q,p: Dictionary,a: Vector2,b: Vector2,main: int) -> void:
	p.guided_pierce = true
	_routes(q,p).jumped[main] = true
	_pierce(q,p,a,b,main)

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
	var hit: float = q.path_hit(p.host,p.serial,e,f.damage,f.kind)
	if hit <= 0: return
	_impact(q,p,f.kind,f.pos,f.fx.get("dir",Vector2.ZERO))
	if f.kind=="rapid" and not f.has("teeth"):
		var id: int = e.body.get_instance_id()
		p.seen[id] = true
		p.primary = id
		p.opening = f.damage
		_routes(q,p).jumped[id] = true
		_burst(q,p,e,f.pos,f.damage,"strike")
		_jump(q,p,f.pos,f.damage,_rank(q,p,"pierce")>0)
		if p.has("orbit"):
			p.orbit_exit = f.pos
			p.dir = Vector2(q.hero).direction_to(f.pos)
			_volley(q,p)
		elif f.has("sweep"):
			# All contacts on one pass share one finisher. Turn at the tip.
			return
		elif p.has("guided_pierce"):
			_finish_outbound(q,p,f.pos)
		else:
			_continue_path(q,p,f.pos)
		return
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

func _end_relays(q,p: Dictionary) -> void:
	if p.get("ended",false): return
	p.ended = true
	if p.has("relay"):
		p.chaining = true
		_jump(q,p,p.relay,p.relay_raw,false)
		p.chaining = false

func _finish_outbound(q,p: Dictionary,at: Vector2) -> void:
	_end_relays(q,p)
	if _rank(q,p,"reversal") == 0:
		return
	if CATALOG.CHART.base_id(p.host) in RAYS:
		at = _clip(q,p.origin,p.origin + p.dir * p.reach)
	p.turn = at
	_return_leg(q,p,at,[p.origin])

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
	var base: float = p.raw
	_fly(q,p,"reversal",at,_clip(q,at,goal),base * CATALOG.param("reversal","ratio",level),{"points":points})
	q.trigger(p.host,"reversal",p.serial)

func _return_sweep(q,p: Dictionary,a: Vector2,b: Vector2,amount: float) -> void:
	var r := _routes(q,p)
	var width := float(p.orbit.width) if p.has("orbit") else 8.0 * float(p.get("body_scale",1.0))
	if p.has("rail_offset"):
		# Retrace both parallel beams with one shared hit list. The gap
		# remains empty even with both an area modifier and a size rune.
		width = float(p.extent)*.36*.55
		var offset: Vector2 = p.rail_offset
		for e in _crossings(q,a+offset,b+offset,width,r.returns):
			if q.path_hit(p.host,p.serial,e,amount,"reversal") > 0:
				_return_contact(q,p,e,amount,a.direction_to(b))
	for e in _crossings(q,a,b,width,r.returns):
		if q.path_hit(p.host,p.serial,e,amount,"reversal") > 0:
			_return_contact(q,p,e,amount,a.direction_to(b))

func on_native_return(q,_host: String,serial: int,e: Dictionary,raw: float,arrival: Vector2) -> void:
	var p := _path(q,serial)
	_return_contact(q,p,e,raw,arrival)

func _return_contact(q,p: Dictionary,e: Dictionary,raw: float,arrival: Vector2) -> void:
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

func _repeat_drill(q,f: Dictionary,dt: float) -> bool:
	var p: Dictionary = f.p
	var routes := _routes(q,p)
	var side: Dictionary = p.get("repeat_side",routes.side)
	var wing: bool = f.kind=="volley"
	var start: Vector2 = f.pos
	if f.has("held") and (not q._living(f.held) or start.distance_squared_to(f.held.body.position)>(9.0+17.0*float(p.get("body_scale",1.0)))**2):
		f.erase("held")
		f.fx.biting = false
	if not f.has("held"):
		var end := _clip(q,start,start.move_toward(f.goal,dt*f.speed))
		for foe in _crossings(q,start,end,11.0*float(p.get("body_scale",1.0)),{}):
			var id: int = foe.body.get_instance_id()
			if wing and (id==p.primary or side.has(id) or (not p.has("repeat_side") and routes.direct.has(id))): continue
			f.held = foe
			f.fx.biting = true
			end = _clip(q,start,Geometry2D.get_closest_point_to_segment(foe.body.position,start,f.goal))
			break
		f.pos = end
		f.fx.pos = end
		f.fx.length_left = end.distance_to(f.goal)
		if not f.has("held"):
			if end.distance_squared_to(f.goal)<.01 or end.is_equal_approx(start):
				return false
			return true
	if q.clock+.00001<f.next_tooth: return true
	f.teeth -= 1
	f.next_tooth = q.clock+.105
	var victim: Dictionary = f.held
	if wing:
		var uid: int = victim.body.get_instance_id()
		var extras: Dictionary = q.wave(p.serial).extras
		var used := float(extras.get(uid,0.0))
		if q.path_hit(p.host,p.serial,victim,f.damage,"volley")>0:
			side[uid] = float(side.get(uid,0.0))+float(extras.get(uid,0.0))-used
			_impact(q,p,"volley",f.pos,f.fx.get("dir",p.dir))
			if not p.has("repeat_side"):
				_burst(q,p,victim,f.pos,f.damage,"strike",0,3-f.teeth)
	else:
		f.target = victim
		_target_hit(q,f)
		f.erase("target")
	return f.teeth>0

func _flight_tick(q,f: Dictionary,dt: float) -> bool:
	var p: Dictionary = f.p
	if f.kind == "orbit":
		if _orbit_tick(q,p):
			return true
		if p.orbit.returning and p.has("opening") and p.has("turn"): _unpaid(q,p)
		_rewind_arc(q,p)
		return false
	if q.clock >= f.end or (f.has("target") and not f.has("fixed_aim") and not q._living(f.target)):
		return false
	if f.has("teeth"): return _repeat_drill(q,f,dt)
	if f.has("target") and not f.has("fixed_aim"):
		f.goal = f.target.body.position
	var a: Vector2 = f.pos
	var stride: float = dt*f.speed
	if f.has("locked"):
		# A dead target never transfers the lock. Expend the route left
		# along the last tangent. Terrain still stops the projectile.
		var distance := float(f.budget)
		if q._living(f.locked):
			var point: Vector2 = f.locked.body.position
			var aim := a.direction_to(point)
			if not aim.is_zero_approx(): f.heading = aim
			distance = minf(distance,a.distance_to(point))
		else:
			f.locked = {}
		f.goal = a+f.heading*distance
		stride = minf(stride,distance)
		f.budget -= stride
	var desired := a.move_toward(f.goal,stride)
	var b := _clip(q,a,desired)
	if desired.distance_squared_to(b) > .01:
		return false
	var done := b.distance_squared_to(f.goal) < .01
	f.pos = b
	f.fx.pos = b
	f.fx.dir = a.direction_to(b)
	f.fx.length_left = b.distance_to(f.goal)
	if _rank(q,p,"pierce")>0 and (f.has("locked") or (f.kind=="rapid" and f.has("target") and not f.has("fixed_aim"))):
		var lock: Dictionary = f.get("locked",f.get("target",{}))
		if q._living(lock):
			_guided_segment(q,p,a,b,lock.body.get_instance_id())
			if f.kind=="volley" and not done:
				return true
	match f.kind:
		"volley":
			if f.has("target"):
				if done:
					if q.path_hit(p.host,p.serial,f.target,f.damage,"volley")>0.0:
						_impact(q,p,"volley",b,f.fx.dir)
				return not done
			_advance_path(p,b,done)
			if _side(q,f,a,b):
				return false
			if done and f.has("sweep") and not p.seen.is_empty(): _finish_outbound(q,p,b)
		"pierce":
			if CATALOG.CHART.action_id(p.host)==CROSS: p.spin = float(p.get("spin",p.dir.angle()))+dt*9.0
			_advance_path(p,b,done)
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
		"rapid","bounce":
			if f.kind=="rapid" and f.has("sweep"):
				for enemy in _crossings(q,a,b,f.width,p.seen):
					f.target = enemy
					_target_hit(q,f)
				if done:
					if p.has("opening"): _finish_outbound(q,p,b)
				return not done
			if f.kind=="rapid" and (CATALOG.CHART.action_id(p.host)==FIREBALL or f.has("fixed_aim")):
				var contact: Dictionary = {}
				if f.get("chosen",false) and not f.locked.is_empty():
					# A marked enemy can stand behind a crowd. Match the native
					# shot until it dies, even if the user changes the mark.
					var mark: Vector2 = f.locked.body.position
					if b.distance_squared_to(mark)<=(9.0+14.0*float(p.get("body_scale",1.0)))**2 and _can_reach(q,b,mark):
						contact = f.locked
				else:
					var victims := _crossings(q,a,b,f.width,{})
					if not victims.is_empty(): contact = victims[0]
				if not contact.is_empty():
					f.target = contact
					_target_hit(q,f)
					return false
			elif done:
				_target_hit(q,f)
	return not done

func tick(q,dt: float) -> void:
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

extends RefCounted
## The line owns its endpoints, tension and beat clock. Rendering samples these
## values, including the moving knot, without advancing any damage timers.
const BEAT := .305
const RETURN_TIME := .10
const KNOT_MIN_PATH := 64.0

static func _attach(c, start: Vector2) -> void:
	var s: Dictionary = c.s
	s.links = []
	s.beat_at = -1.0
	s.tension = 0.0
	s.trip = 0.0
	s.heavy = false
	if not c._valid(c.target): return
	s.links.append(_link(start,c.target,0))
	if c.n!=174: return
	# Choose a second visible target once and let each end break independently.
	var next := {}
	var closest: float = c.reach*c.reach
	for e in c.enemies:
		if not c._valid(e) or e.body==c.target.body: continue
		var at: Vector2 = e.body.position
		var gap := at.distance_squared_to(start)
		if gap>closest or c.m._flight_clip(start,at).distance_squared_to(at)>1.0: continue
		closest = gap
		next = e
	s.braided = next.is_empty()
	if not s.braided:
		s.links[0].wing = -1
		s.links.append(_link(start,next,1))

static func _link(start: Vector2, e: Dictionary, wing: int) -> Dictionary:
	return {"a":start,"b":e.body.position,"enemy":e,"bend":0.0,"rate":0.0,"wing":wing}

static func _spring(link: Dictionary, a: Vector2, b: Vector2, dt: float) -> void:
	# A sideways movement of either end displaces the middle of the string.
	# Integrate the damped spring in closed form to avoid low-FPS oscillation.
	var axis := a.direction_to(b)
	var motion: Vector2 = (a-link.a)+(b-link.b)
	var offset := clampf(float(link.bend)-motion.dot(axis.orthogonal())*.62,-20,20)
	var speed: float = link.rate
	var phase := 21.0*dt
	var decay := exp(-10.0*dt)
	var cross := (speed+10.0*offset)/21.0
	link.bend = decay*(offset*cos(phase)+cross*sin(phase))
	link.rate = decay*(speed*cos(phase)-(21.0*offset+10.0*cross)*sin(phase))
	link.a = a
	link.b = b

static func _snap(c, link: Dictionary, charged := false) -> void:
	if c.s.generation!=c.m._battle_generation: return
	# Only copy values. Neither endpoint should keep a pooled enemy alive.
	c.m._emit_fx(c.rt,"distill_hit",link.a,link.b,{"thread_snap":true,"number":c.n,
		"start":link.a,"end":link.b,"bend":link.bend,"charged":charged,"wing":link.wing,
		"body_scale":c.s.body_scale,"velocity_scale":c.s.velocity_scale})

static func _finish(c) -> void:
	for link in c.s.links: _snap(c,link)
	c.s.links.clear()
	c.s.finished = true

static func _pluck(c, share: float, heavy := false) -> void:
	var s: Dictionary = c.s
	s.phase += 1
	s.beat_at = c.t
	s.heavy = heavy
	if c.n==180 and heavy:
		s.sweep_scale = c.m.stat_factor(c.rt,"area_up",s.family_cast)
		c._sweep(10.0*s.sweep_scale*s.body_scale,.33,s.phase)
		return
	for link in s.links:
		s.pos = link.b
		c._strike(link.enemy,share,s.phase)

static func _rebound(c) -> void:
	var s: Dictionary = c.s
	if c.t<s.recoil_at+RETURN_TIME: return
	if c._valid(c.target):
		var end: Vector2 = c.target.body.position
		if c.m._flight_clip(s.recoil_start,end).distance_squared_to(end)<=1.0:
			c._strike(c.target,1.23,2)
	s.finished = true

static func advance(c) -> void:
	var s: Dictionary = c.s
	# The cast clock scales with silk velocity, but the spring follows real motion.
	var real_dt: float = c.dt / s.velocity_scale
	var a: Vector2 = c.o if c.n==175 else c.h
	if not s.has("links"): _attach(c,a)
	if s.has("recoil_at"):
		_rebound(c)
		return
	for i in range(s.links.size()-1,-1,-1):
		var link: Dictionary = s.links[i]
		if not c._valid(link.enemy):
			_snap(c,link)
			s.links.remove_at(i)
			continue
		var b: Vector2 = link.enemy.body.position
		var clipped: Vector2 = c.m._flight_clip(a,b)
		var obstructed := clipped.distance_squared_to(b)>1.0
		var dist := a.distance_to(b)
		_spring(link,a,clipped,real_dt)
		if obstructed or (dist>c.reach and c.n!=178):
			_snap(c,link)
			s.links.remove_at(i)
			continue
		if c.n==178:
			s.tension = clampf(maxf(c.t/s.duration,dist/c.reach),0,1)
			if dist>c.reach or s.left<=RETURN_TIME:
				_snap(c,link,true)
				s.recoil_start = a
				s.recoil_at = c.t
				s.left = RETURN_TIME+.06
				s.links.clear()
				return
		elif c.n==176:
			s.tension = clampf(dist/c.reach,0,1)
		s.points.append(a)
		s.points.append(b)
		s.pos = b
	if s.links.is_empty():
		s.finished = true
		return
	var span: float = a.distance_to(s.pos)
	s.width = (21.0 if c.n==172 else 5.0) * s.body_scale
	match c.n:
		173:
			s.trip = clampf(c.t/s.duration,0,1)*3.0+.18
			while s.phase<3 and s.trip>=s.phase+1: _pluck(c,.38)
		177:
			# A hit is an odd crossing, not a half-second timer. Accumulate
			# travelled lengths so getting closer cannot teleport a knot.
			# The shared motion clock already converts speed into local units.
			var dt := minf(c.dt,maxf(0.0,s.duration-c.t+c.dt))
			s.trip += dt*c.speed/maxf(KNOT_MIN_PATH,span)
			while s.trip>=2*s.phase+1: _pluck(c,.22)
		178:
			if s.phase==0: _pluck(c,.10)
		_:
			if c.n==179 and c.turned and not s.has("turned"):
				s.turned = true
				s.next = c.t
			var interval := .19 if c.n==172 and span<c.reach*.46 else BEAT
			while s.next<=minf(c.t,s.duration) and (c.n!=179 or s.phase<6):
				var share := .18
				if c.n==174: share = .20 if s.braided else .125
				if c.n==176: share *= .58+s.tension
				var heavy: bool = (c.n==180 and s.phase%3==2) or (c.n==176 and s.tension>=.78)
				_pluck(c,share,heavy)
				s.next = maxf(s.next,.0)+interval
	if s.left<=.00001: _finish(c)

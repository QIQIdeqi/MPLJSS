extends RefCounted
## The cast owns its geometry, hit ledger and clocks, even after losing a target.
const RAIN_FIRST := .26
const RAIN_STEP := .30
const RAIN_COUNT := 4
const BACKWASH_TIME := .22
const ECLIPSE_TIME := .48

static func advance(c) -> void:
	var s: Dictionary = c.s
	match c.n:
		165:
			_grow(c)
			return
		166:
			if s.has("spray"):
				_backwash(c)
				return
		168:
			_rain(c)
			return
		169:
			if s.has("mark"):
				_implode(c)
				return
	if not c._valid(c.target):
		s.finished = true
		return
	if c.n==167 and s.has("eclipse"):
		_eclipse(c)
		return
	var dest: Vector2 = c.target.body.position
	var prev: Vector2 = s.pos
	var axis := prev.direction_to(dest)
	if not axis.is_zero_approx(): s.dir = axis
	var next := prev.move_toward(dest,c.speed*c.dt)
	s.pos = c.m._flight_clip(prev,next)
	if c.q != null and c.m.rune_rank(c.rt.skill_id,"pierce",c.serial)>0:
		c.q.paths.guided_outbound(c.q,s,prev,s.pos)
	if next.distance_squared_to(s.pos)>1.0:
		s.finished = true
		return
	s.radius = 15.0
	var remaining := dest.distance_to(s.pos)
	match c.n:
		162:
			# Grow from a small rim, so very close targets touch the rim too.
			s.radius = lerpf(5.0,c.r,smoothstep(.0,.13,c.t))
		163:
			var gap := maxf(remaining/90.0,1.0-c.t/.26)
			s.apart = smoothstep(0,1,gap)
			if remaining>3 or c.t<.26: return
		164:
			if remaining>5: return
			if not s.has("pierced"): s.pierced = c.t
			s.press = smoothstep(0,.16,c.t-s.pierced)
			if s.press<1: return
	if remaining>s.radius*c.body_scale+6: return
	if not _clear(c,s.pos,dest): return
	_contact(c,dest,false)

static func orbit_contact(c, first: bool) -> void:
	var s: Dictionary = c.s
	if not first:
		match c.n:
			166: _backwash(c)
			167: _eclipse(c)
			169: _implode(c)
		return
	if c.n == 165:
		_detonate(c, s.orbit_landing, s.orbit_progress)
		return
	s.radius = c.r if c.n == 162 else 15.0
	_contact(c,s.orbit_landing,true)

static func _contact(c, dest: Vector2, orbit: bool) -> void:
	var s: Dictionary = c.s
	match c.n:
		166:
			s.spray = c.t
			s.pos = dest
			s.axis = s.dir
			c._strike(c.target)
			_backwash(c)
		167:
			s.eclipse = c.t
			s.axis = s.dir
			if orbit: c._strike(c.target)
			_eclipse(c)
		169:
			s.mark = c.t
			s.pos = dest
			s.radius = c.r*1.55
			if orbit:
				# The orbit's victim is already known. Explode in place, then pull
				# from that fixed point even if the original target has died.
				c._strike(c.target,1.05)
				_implode(c)
		170:
			if orbit:
				c._strike(c.target)
				s.finished = true
			else:
				_pursue(c,dest)
		_:
			if c.n==162:
				_tail(c,s.pos,s.radius,.36)
			elif c.n==163 or c.n==164:
				_tail(c,dest,26,.29)
			c._strike(c.target,1.18 if c.n==164 else 1.0)
			s.finished = true

static func _clear(c, a: Vector2, b: Vector2) -> bool:
	return c._ground_allowed(c.m.quality_context,a,b) and c.m._flight_clip(a,b).distance_squared_to(b)<=1.0

static func _tail(c, point: Vector2, radius: float, seconds: float) -> void:
	if c.s.generation != c.m._battle_generation: return
	c.m._emit_fx(c.rt,"distill_hit",point,point,{"number":c.n,"ether_tail":seconds,
		"pos":point,"dir":c.s.dir,"radius":radius})

static func _grow(c) -> void:
	var s: Dictionary = c.s
	var portion := minf(1.0,c.t*c.speed/c.reach)
	var end: Vector2 = c.o+c.d*portion*c.reach
	s.radius = c.r*(.29+.62*portion)
	var hit: Dictionary = c._fly(end,s.radius)
	if not hit.is_empty() and _clear(c,s.pos,hit.body.position):
		# Anchor the burst on the enemy, independent of how far a single
		# frame advanced past the instant of contact.
		s.pos = hit.body.position
		portion = minf(1.0,Vector2(c.o).distance_to(s.pos)/c.reach)
		_detonate(c,s.pos,portion)
	elif portion>=1.0:
		s.finished = true

static func _detonate(c, center: Vector2, portion: float) -> void:
	var blast: float = c.r*(1.02+1.58*portion)
	_tail(c,center,blast,.32)
	if c.s.has("orbit_landing"): c._strike(c.target)
	c._disk(center,blast)
	c.s.finished = true

static func _backwash(c) -> void:
	# A short, fixed fan flies out of the contact point. All branches share
	# the first contact's ledger, so no bonus damage to a point-blank victim.
	var s: Dictionary = c.s
	var age: float = c.t-s.spray
	var span: float = c.r*3.55
	var lead := span*clampf(age/BACKWASH_TIME,0,1)
	var last := span*clampf((age-c.dt)/BACKWASH_TIME,0,1)
	for angle in [-.4*PI,0.0,.4*PI]:
		var ray: Vector2 = -s.axis.rotated(angle)
		var a: Vector2 = c.m._flight_clip(s.pos,s.pos+ray*last)
		var b: Vector2 = c.m._flight_clip(s.pos,s.pos+ray*lead)
		s.points.append(b)
		for e in c.enemies.duplicate():
			if not c._valid(e): continue
			var pt: Vector2 = e.body.position
			var closest := Geometry2D.get_closest_point_to_segment(pt,a,b)
			if pt.distance_squared_to(closest)<=(c.r*.40*c.body_scale+9.0)**2 and _clear(c,closest,pt):
				c._strike(e,.55)
	s.finished = age>=BACKWASH_TIME

static func _eclipse(c) -> void:
	var s: Dictionary = c.s
	var center: Vector2 = s.orbit_landing if s.has("orbit_landing") else c.target.body.position
	var u := clampf((c.t-s.eclipse)/ECLIPSE_TIME,0,1)
	var radius: float = c.r*1.61*smoothstep(0,.16,u)*(1.0-smoothstep(.76,1.0,u))
	var axis: Vector2 = -s.axis.rotated(TAU*u)
	var prev: Vector2 = s.pos
	s.pos = c.m._flight_clip(center,center+axis*radius)
	s.pivot = center
	s.dir = prev.direction_to(s.pos)
	c._path(s.pos,.13)
	for e in c.enemies.duplicate():
		if not c._valid(e) or s.touched.has(e.body.get_instance_id()) or e.body==c.target.body: continue
		var point: Vector2 = e.body.position
		var near := Geometry2D.get_closest_point_to_segment(point,prev,s.pos)
		if point.distance_squared_to(near)<=(9.0+14.0*c.body_scale)**2 and _clear(c,near,point):
			c._strike(e,.57)
	if u>=1.0:
		_tail(c,center,c.r,.24)
		if not s.has("orbit_landing"): c._strike(c.target)
		s.finished = true

static func _rain(c) -> void:
	var s: Dictionary = c.s
	s.pos = c.o
	while s.phase<RAIN_COUNT and c.t+.00001>=RAIN_FIRST+s.phase*RAIN_STEP:
		c._disk(s.pos,s.radius,.32,s.phase)
		s.phase += 1
	s.finished = c.t>=RAIN_FIRST+RAIN_STEP*(RAIN_COUNT-1)+.21

static func _implode(c) -> void:
	var s: Dictionary = c.s
	var t: float = c.t-s.mark
	var fuse := 0.0 if s.has("orbit_landing") else .27
	if not s.has("burst_at"):
		# Commit the last valid mark even if the victim dies during the fuse.
		if not s.has("orbit_landing") and c._valid(c.target): s.pos = c.target.body.position
		if t<fuse: return
		s.burst_at = s.pos
		_tail(c,s.pos,s.radius,.39)
		c._disk(s.pos,s.radius,1.05)
	if t<fuse+.10: return
	# A single displacement after damage, not a rune proc. Respect the same
	# immovable states and walkable path as the field's other displacement.
	var center: Vector2 = s.burst_at
	var clip: Callable = c.m.quality_context.get("clip_walk",Callable())
	for e in c.enemies:
		if not c._valid(e) or e.get("elite",false) or e.get("expedition_elite",false) or e.get("boss",false): continue
		if e.get("control_immune",false) or e.get("anchored",false) or e.get("rewinding",false): continue
		var body: Node2D = e.body
		var start := body.position
		var dist := start.distance_to(center)
		if dist<=18 or dist>c.r*3.35 or not _clear(c,center,start): continue
		var end := start.move_toward(center,minf(dist-18,53))
		if clip.is_valid(): end = clip.call(start,end)
		if body is CharacterBody2D and body.is_inside_tree():
			body.move_and_collide(end-start)
		else:
			body.position = end
	s.finished = true

static func _pursue(c, dest: Vector2) -> void:
	var s: Dictionary = c.s
	s.pos = dest
	var hit: bool = c._strike(c.target,.8**s.phase)
	s.finished = true
	if not hit or c._valid(c.target) or s.phase>=2 or s.generation!=c.m._battle_generation: return
	var next := {}
	var best: float = (c.reach*.5)**2
	for e in c.enemies:
		if not c._valid(e) or s.touched.has(e.body.get_instance_id()): continue
		var point: Vector2 = e.body.position
		var distance := dest.distance_squared_to(point)
		if distance>=best or not _clear(c,dest,point): continue
		next = e
		best = distance
	if next.is_empty(): return
	_tail(c,dest,26,.23)
	s.target = next
	s.dir = dest.direction_to(next.body.position)
	s.phase += 1
	s.finished = false

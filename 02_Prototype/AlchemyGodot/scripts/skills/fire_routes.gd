extends RefCounted
## Native fireball routes own their whole journey. Read ranks once per cast
## so moving a rune to a different socket cannot steer a shot already in flight.
const HOP_TIME := .32
const HOPS := [0.0,.25,.585,.92,.585,.25,0.0]

static func prepare(s: Dictionary, q, host: String, serial: int) -> void:
	match s.number:
		1:
			var level: int = q.rank(host,"tracking",serial)
			if level==0: return
			s.track_left = s.reach*q.param("tracking","distance",level)
			s.guided_pierce = q.rank(host,"pierce",serial)>0
			s.chosen = not s.target.is_empty() and is_same(s.target,q.fire_lock)
			s.duration = maxf(s.duration,s.track_left/s.speed+.1)
		2:
			var level: int = q.rank(host,"collision",serial)
			var reverse: int = q.rank(host,"reversal",serial)
			if level==0 and reverse==0: return
			s.path_left = s.reach
			s.bonus_path = 0.0
			if level>0:
				s.contacts = {}
				s.bonus_path = s.reach*q.param("collision","bonus",level)
			if reverse>0:
				s.return_ratio = q.param("reversal","ratio",reverse)
				s.corners = [s.origin]
			s.duration = (s.reach+s.bonus_path)/(s.speed*.56)*(2 if reverse>0 else 1)+.1
		5,6:
			var level: int = q.rank(host,"reversal",serial)
			if level>0:
				s.return_ratio = q.param("reversal","ratio",level)
				if s.number==5: s.duration = 6.0*HOP_TIME/s.speed_ratio+.1
			if s.number==6:
				var pierce: int = q.rank(host,"pierce",serial)
				if pierce>0: s.wire_ratio = q.param("pierce","wire_ratio",pierce)
	s.left = s.duration

static func track(c) -> void:
	var s: Dictionary = c.s
	var a: Vector2 = s.pos
	var dist := minf(s.track_left,c.speed*c.dt)
	var locked: bool = c._valid(c.target)
	if locked:
		var dest: Vector2 = c.target.body.position
		if not s.has("steered"):
			s.steered = true
			c.q.trigger(c.rt.skill_id,"tracking",c.serial)
		if a!=dest: s.axis = a.direction_to(dest)
		dist = minf(dist,a.distance_to(dest))
	var b: Vector2 = a+s.axis*dist
	var foe: Dictionary = c._fly(b,14.0)
	# Piercing sweeps the real curved segment, not a shortcut to the lock.
	# Retain the terminal hit for that lock even if a nearer body overlaps it.
	if s.guided_pierce:
		c.q.paths.guided_outbound(c.q,s,a,s.pos)
		if not locked: foe = {}
	if locked and (s.chosen or s.guided_pierce):
		foe = c.target if Vector2(s.pos).distance_squared_to(c.target.body.position)<=(9.0+14.0*c.body_scale)**2 else {}
	s.track_left -= dist
	if not foe.is_empty() and c._ground_allowed(c.m.quality_context,s.pos,foe.body.position):
		c._strike(foe)
		s.finished = true
	elif s.track_left<=.001:
		s.finished = true

static func wheel(c) -> void:
	var s: Dictionary = c.s
	s.form = "ring"
	s.radius = c.r*.39
	var size: float = s.radius*c.body_scale
	var speed: float = c.speed*.56
	if not s.has("path_left"):
		s.pos = c.o+c.d*speed*c.t
		c._disk(s.pos,size,.82,0,size*.65)
		s.finished = speed*c.t>=c.reach
		return
	if s.has("returning"):
		_rewind_wheel(c,s,speed*c.dt)
		return
	# Substeps shorter than the contact band prevent skipping an edge on a
	# slow frame. Separate first, then allow the same body to deflect us again.
	var budget := minf(s.path_left,speed*c.dt)
	var inner: float = size*.65
	while budget>.001 and not s.finished:
		var step := minf(8.0,budget)
		var next: Vector2 = s.pos+s.axis*step
		s.pos = c.m._flight_clip(s.pos,next)
		if s.pos.distance_squared_to(next)>1.0:
			s.path_left = 0.0
			break
		budget -= step
		s.path_left -= step
		if not s.has("contacts"):
			c._disk(s.pos,size,.82,0,inner)
			continue
		var contact := _new_contact(c,s,size)
		if contact.is_empty(): continue
		var surface: Vector2 = contact.body.position
		var normal := surface.direction_to(s.pos)
		s.contacts[contact.body.get_instance_id()] = true
		s.axis = Vector2(s.axis).bounce(normal).normalized()
		s.dir = s.axis
		s.rebound_at = c.t
		s.rebound_point = s.pos-normal*size
		if s.has("corners"): s.corners.append(s.pos)
		if not s.has("extended"):
			s.extended = true
			s.path_left += s.bonus_path
		c.q.trigger(c.rt.skill_id,"collision",c.serial)
		s.touched.erase(contact.body.get_instance_id())
		c._strike(contact,.82)
		if s.generation!=c.m._battle_generation: return
	var total: float = c.reach+(s.bonus_path if s.has("extended") else 0.0)
	s.progress = 1.0-s.path_left/total
	if s.path_left>.001: return
	if not s.has("corners"):
		s.finished = true
		return
	s.returning = true
	c.q.trigger(c.rt.skill_id,"reversal",c.serial)

# A contact lasts until the rim has cleared the body, even at the turn.
static func _new_contact(c,s: Dictionary,size: float) -> Dictionary:
	var outer := size+9.0
	var inner := size*.65
	var contact := {}
	var depth := INF
	for e in c.enemies:
		if not c._valid(e): continue
		var id: int = e.body.get_instance_id()
		var pos: Vector2 = e.body.position
		var gap: float = s.pos.distance_squared_to(pos)
		if gap>(outer+3)**2 or gap<(inner-3)**2:
			s.contacts.erase(id)
		elif gap<=outer*outer and gap>=inner*inner and gap<depth and not s.contacts.has(id):
			if not c._ground_allowed(c.m.quality_context,s.pos,pos): continue
			if c.m._flight_clip(s.pos,pos).distance_squared_to(pos)>1: continue
			depth = gap
			contact = e
	return contact

# A reflected wheel rewinds its own bends. A fresh reflection on the way
# back would send it away from the caster instead of completing the return.
static func _rewind_wheel(c, s: Dictionary, budget: float) -> void:
	var size: float = s.radius*c.body_scale
	while budget>.001 and not s.corners.is_empty():
		var goal: Vector2 = s.corners.back()
		var dist: float = s.pos.distance_to(goal)
		if dist<=.001:
			s.corners.pop_back()
			continue
		var step := minf(minf(budget,8.),dist)
		s.dir = s.pos.direction_to(goal)
		var to: Vector2 = s.pos.move_toward(goal,step)
		s.pos = c.m._flight_clip(s.pos,to)
		if s.pos.distance_squared_to(to)>1.0:
			s.finished = true
			return
		if not s.has("contacts"):
			c._disk(s.pos,size,.82*s.return_ratio,1,size*.65)
		else:
			var contact := _new_contact(c,s,size)
			if not contact.is_empty():
				var id: int = contact.body.get_instance_id()
				s.contacts[id] = true
				s.touched.erase(id)
				s.rebound_at = c.t
				s.rebound_point = s.pos+s.pos.direction_to(contact.body.position)*size
				c._strike(contact,.82*s.return_ratio,1)
				if s.generation!=c.m._battle_generation: return
		budget -= step
	s.finished = s.corners.is_empty()

static func hop(c) -> void:
	var s: Dictionary = c.s
	var last := 6 if s.has("return_ratio") else 3
	var beat := minf(last,c.t*s.speed_ratio/HOP_TIME)
	var i := mini(floori(beat),last-1)
	var k := beat-i
	var span: float = lerpf(HOPS[i],HOPS[i+1],k)*c.reach
	s.pos = c.m._flight_clip(c.o,c.o+c.d*span)
	if s.pos.distance_to(c.o)+1.0<span:
		s.finished = true
		return
	s.dir = -c.d if i>=3 else c.d
	s.progress = k
	s.height = (78.0-14.0*(i%3))*4.0*k*(1.0-k)
	while s.phase<floori(beat):
		s.phase += 1
		var at: Vector2 = c.o+c.d*c.reach*HOPS[s.phase]
		if s.phase==3 and last==6: c.q.trigger(c.rt.skill_id,"reversal",c.serial)
		c._burst(at,c.r*.36)
		c._disk(at,c.r*.43,.47*(float(s.return_ratio) if s.phase>3 else 1.0),s.phase)
	s.finished = s.phase>=last

static func wire(c) -> void:
	var s: Dictionary = c.s
	var back := s.has("turned_at")
	if not back and not c._valid(c.target):
		s.finished = true
		return
	var a: Vector2 = s.turn if back else c.h
	var b: Vector2 = c.h if back else c._tip()
	c._segment(a,b)
	if Vector2(s.points[1]).distance_squared_to(b)>1.0:
		s.finished = true
		return
	s.form = "fuse"
	var elapsed: float = c.t-s.turned_at if back else c.t-.08
	s.progress = clampf(elapsed*s.speed_ratio/.39,0,1)
	var prev: Vector2 = s.pos
	s.pos = a.lerp(b,s.progress)
	if not back and s.has("wire_ratio") and elapsed>0:
		# Sweep only the moving spark. The inert string deals no damage.
		for e in c.enemies.duplicate():
			if not c._valid(e) or is_same(e,c.target): continue
			var p: Vector2 = e.body.position
			if Geometry2D.get_closest_point_to_segment(p,prev,s.pos).distance_squared_to(p)>(9.0+7.0*c.body_scale)**2: continue
			if not c._ground_allowed(c.m.quality_context,a,p): continue
			if c._strike(e,s.wire_ratio): c.q.trigger(c.rt.skill_id,"pierce",c.serial)
	if s.progress<1.0: return
	c._burst(b,c.r*.52)
	c._disk(b,c.r*.52,float(s.return_ratio) if back else 1.0,1 if back else 0)
	if not back and s.has("return_ratio"):
		s.turned_at = c.t
		s.turn = b
		s.form = "fuse"
		c.q.trigger(c.rt.skill_id,"reversal",c.serial)
	else:
		s.finished = true

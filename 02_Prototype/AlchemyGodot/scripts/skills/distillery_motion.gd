extends RefCounted
## One scratch context per SkillManager. A live cast owns its clocks, geometry
## and receipts. The renderer consumes this same geometry without simulating hits.
# A trigger potion is not always a proximity trap. Marks and detonators
# still attach to a victim, while these seven spells occupy a fixed spot.
const TRAITS := preload("res://scripts/family_hit_traits.gd")
const SETUPS := [28,29,58,88,98,108,128]
const ARM_TIME := .20
const FIRE_ROUTES := preload("res://scripts/skills/fire_routes.gd")

const FIXED_PATHS := [5,44,63,65,105,125,135,137,140,155,156,165]

var m
var q
var s: Dictionary
var rt: SkillRuntime
var apply: Callable
var enemies: Array
var n: int
var dt: float
var t: float
var u: float
var o: Vector2
var h: Vector2
var g: Vector2
var d: Vector2
var side: Vector2
var face: Vector2
var moving: bool
var turned: bool
var reach: float
var r: float
var body_scale: float = 1.0
var area_scale: float = 1.0
var speed: float
var target: Dictionary
var serial: int

# Flying bodies are scaled at contact. Fields, beams and ground patterns
# instead share a scaled extent with their renderer and placement code.
static func scales_extent(number: int, group: int) -> bool:
	return group in [1,2,3,4,5,6,8,10,13,17] or number in [8,74,80,168]

func advance(manager, state: Dictionary, delta: float, hit: Callable) -> void:
	m = manager
	q = manager.quality_runes
	s = state
	rt = state.runtime
	serial = int(s.family_cast.get("serial",0))
	apply = hit
	enemies = manager.quality_enemies
	n = s.number
	dt = delta
	var size: float = state.get("body_scale",1.0)
	var area := scales_extent(n,s.group)
	body_scale = 1.0 if area else size
	area_scale = size if area else 1.0
	h = manager.quality_origin
	target = state.target
	_tick()
	# Do not keep the scene, a pooled monster or the manager alive.
	m = null
	q = null
	rt = null
	apply = Callable()
	enemies = []
	s = {}
	target = {}

func _tick() -> void:
	if s.has("afterglow"):
		s.afterglow -= dt
		s.elapsed += dt
		s.progress = 1.0 - maxf(0,s.afterglow/.16)
		s.finished = s.afterglow<=0
		return
	if q != null:
		if q.paths.waiting(q,s):
			s.dir = s.direction
			return
		if s.has("orbit_from") and not s.has("exited"):
			s.exited = true
			s.origin = s.orbit_from
			s.axis = s.direction
			if s.number in FIXED_PATHS:
				s.goal = s.origin+s.axis*s.reach
			elif s.number in SETUPS: s.goal = m._flight_clip(s.origin,s.origin+s.axis*64.0)
			elif m._living(target): s.goal = target.body.position
	o = s.origin
	g = s.goal
	d = s.axis
	side = d.orthogonal()
	speed = s.speed
	r = s.extent
	reach = s.reach
	if s.has("orbit_contact"):
		_orbit_contact()
		return
	face = m.quality_context.get("facing",d)
	if face.is_zero_approx(): face = d
	moving = m.quality_context.get("moving",false)
	turned = moving and face.dot(s.facing) < .55
	if moving: s.facing = face
	s.still = 0.0 if moving else s.still+dt
	s.elapsed += dt
	s.height = 0.0
	s.points.clear()
	s.dim = false
	if n==87 and not s.has("landed") and _valid(target):
		# The vial breaks on this enemy. Already shed droplets never home.
		g = m._flight_clip(o,_tip())
		s.goal = g
	if s.elapsed < s.travel:
		var a := float(s.elapsed)/float(s.travel)
		s.form = "bottle"
		s.pos = o.lerp(g,a)
		if n in [15,16,18]:
			s.height = (46.0 if n==15 else 68.0)*4.0*a*(1.0-a)
		else:
			s.height = 70.0*sin(a*PI*(.5 if n==19 else 1.0))
		if n==87: s.height += 32.0*a
		s.progress = a
		return
	if not s.has("landed"):
		s.landed = true
		if s.travel > 0: s.pos = g
		# Compare the two radii at the actual landing point, after any flight.
		if s.has("area_preview"): s.area_preview.call(s)
		if s.group in [8,9]: s.form = "field"
		if s.group in [1,5,6,8,9,10,13] and n not in SETUPS and n not in [55,69,109,139]:
			m.try_pull(rt,s.family_cast,h if n==96 else g)
	if s.area and s.age>=s.native_life and not s.has("extra_time"):
		s.extra_time = true
		m.stat_trigger(rt,"zone_time",s.family_cast)
	if s.has("follow_offset") and q != null:
		q.support.move_area(q,s,h + s.follow_offset)
		g = s.pos
	# Timed attacks advance on a local clock. Flight, recast cooldowns
	# and persistent terrain keep their own clocks.
	if s.group in [3,4,5,10,13,17] or n==168:
		var rate: float = s.get("velocity_scale",1.0)
		dt *= rate
		speed /= rate
	s.age += dt
	s.left -= dt
	t = s.age
	u = clampf(t / s.duration,0,1)
	s.progress = u
	match s.group:
		0: _fireball()
		1: _flask()
		2: _wall()
		3: _hammer()
		4: _beam()
		5: _water()
		6: _wave()
		7: _bubble()
		8,9: _ground()
		10: _spikes()
		11: _stone()
		12: _quartz()
		13: _mirror()
		14: _guard()
		15: _needle()
		16: _orb()
		17: _thread()
		18: _potion()
		19: _wind()
	if s.left <= .00001: s.finished = true
	if s.finished and s.group != 7 and s.form in ["line","hammer","spike","drop","shard"] and t<=.32:
		s.afterglow = .16
		s.finished = false
	if s.finished:
		for trace in s.get("traces",[]): trace.fx.finished = true

# Orbit owns the flight. After it stops only the local contact effect may run,
# never the native launch, target acquisition or automatic return. All local
# splashes share the initial victim's receipt (step zero).
func _orbit_contact() -> void:
	var first := not s.has("orbit_landing")
	if first:
		target = s.orbit_contact
		if not _valid(target):
			s.finished = true
			return
		s.orbit_landing = target.body.position
		s.target = target
		s.axis = s.dir
		s.origin = s.pos
		s.goal = s.orbit_landing
	else:
		s.age += dt
		s.elapsed += dt
		s.left -= dt
	s.points.clear()
	o = s.origin
	g = s.goal
	d = s.axis
	side = d.orthogonal()
	t = s.age
	s.progress = s.orbit_progress
	if n in [9,129]:
		_orbit_mark(first)
		return
	match s.group:
		15:
			preload("res://scripts/skills/ether_needle.gd").orbit_contact(self, first)
		16:
			preload("res://scripts/skills/ether_orb.gd").orbit_contact(self, first)
		7:
			_orbit_bubble(first)
		11:
			_orbit_stone(first)
		12:
			if n in [124,127]:
				s.pos = g
				if first: _strike(target)
				_quartz_cut(0.0)
			else:
				var share := 1.32 if n == 123 else (1.25 if n == 130 else 1.0)
				_strike(target, share)
				if n in [122,130]: _disk(g, r * (.96 if n == 122 else .66) * 1.36, share)
				s.finished = true
		_:
			_strike(target)
			s.finished = true

func _orbit_mark(first: bool) -> void:
	if first:
		s.form = "mark"
		s.pos = g
		s.marked_at = t
		s.left = .45
		_strike(target)
		_attack_changed(target)
		return
	if s.has("cut_at"):
		s.finished = s.left <= 0.0
		return
	var triggered := _attack_changed(target)
	if not triggered and s.left > 0.0: return
	if n == 9:
		_burst(g, r * .6)
		_disk(g, r * .6, 1.05 if triggered else .35)
		s.finished = true
	else:
		s.cut_at = t
		s.left = .18

func _orbit_bubble(first: bool) -> void:
	if first:
		s.radius = r * .57
		match n:
			72: _bar(s.pos, side, r * 1.2)
			73: s.radius = r * .44
			75: s.radius = r * lerpf(.34, 1.15, s.orbit_progress)
			77: s.radius = r * .93
			78,79: s.pos = g
		_strike(target, .64 if n == 79 else 1.0)
	if n == 78:
		s.wake = .28
		if t < s.wake: return
		_disk(g, r * 1.25)
	elif n == 79:
		if first:
			_pop_bubble(g, g, s.radius)
			s.phase = 1
			s.radius *= .76
		s.reform_elapsed = t
		s.reform = smoothstep(.12, .52, t)
		if t < .62: return
		_disk(g, s.radius, .64)
	_pop_bubble(s.pos, g, s.radius, s.phase)
	s.finished = true

func _orbit_stone(first: bool) -> void:
	match n:
		120: _stone_crack(target, true)
		119:
			if first:
				s.radius = r * .8
				s.launch = s.pos
				s.distance = reach # No horizontal travel left after contact.
				s.rise = minf(565.0, speed)
				s.carry = 0.0
				s.contact_roll = TAU * s.orbit_progress
				s.wake = t
				_strike(target, .67)
			_stone_rebound()
		113:
			_strike(target, 1.24)
			_disk(g, r * .88, 1.24)
			m._emit_fx(rt, "distill_hit", g, g, {"number":n, "pos":g, "radius":r * .88})
			s.finished = true
		_:
			_strike(target, .91 if n == 112 else (.9 if n == 114 else 1.0))
			s.finished = true

func _valid(e: Dictionary) -> bool:
	return s.generation == m._battle_generation and m._living(e)

func _strike(e: Dictionary, share := 1.0, step := 0) -> bool:
	if not _valid(e): return false
	var uid: int = e.body.get_instance_id()
	if s.touched.get(uid,-1) == step: return false
	# A piercing arc can reach bystanders while the initial splash is still winding up.
	if s.has("orbit_seen") and s.orbit_seen.has(uid): return false
	s.touched[uid] = step
	s.count += 1
	var base_radius: float = rt.radius_px()*area_scale
	if s.extent > base_radius+.1:
		if m.rune_rank(rt.skill_id,"area_up",serial)>0 or Vector2(s.pos).distance_to(e.body.position)>base_radius:
			m.stat_trigger(rt,"area_up",s.family_cast)
	if s.speed > float(rt.value("speed"))*float(s.get("velocity_scale",1.0))+.1: m.stat_trigger(rt,"shot_speed",s.family_cast)
	m._family_cast = s.family_cast
	m._hit(rt,e,apply,share*s.power,0.0,0.0,true,-1.0,step)
	return true

func _near(at: Vector2, radius: float) -> Dictionary:
	return m.nearest_enemy(at,radius,enemies)

func _tip() -> Vector2:
	return target.body.position if _valid(target) else g

func _first(a: Vector2,b: Vector2,w: float) -> Dictionary:
	var best := INF
	var result := {}
	for e in enemies:
		if not _valid(e): continue
		var p: Vector2 = e.body.position
		var dist := a.distance_squared_to(p)
		if dist < best and Geometry2D.get_closest_point_to_segment(p,a,b).distance_squared_to(p) <= (w*body_scale+9.0)**2:
			best = dist
			result = e
	return result

func _disk(at: Vector2, radius: float, share := 1.0, step := 0, hole := 0.0) -> void:
	for e: Dictionary in enemies.duplicate():
		var body: Variant = e.get("body")
		if not is_instance_valid(body): continue
		var point: Vector2 = body.position
		var distance := at.distance_to(point)
		if distance <= radius+9.0 and distance >= hole and _valid(e) and _ground_allowed(m.quality_context,at,point):
			_strike(e,share,step)

func _on_lines(p: Vector2,w: float) -> bool:
	var points: Array = s.points
	var radius_sq := (w+9.0)**2
	for i in range(1,points.size(),2):
		if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p,points[i-1],points[i])) <= radius_sq:
			return true
	return false

func _line_bounds(points: Array, w: float) -> Rect2:
	# Pad the half-open box so grazing hits still reach the exact segment test.
	var bounds := Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		bounds = bounds.expand(point)
	return bounds.grow(absf(w+9.0)+1.0)

func _sweep(w: float,share := 1.0,step := 0) -> void:
	s.width = maxf(4,w*2.0*sqrt(s.power))
	var points: Array = s.points
	if points.size() < 2:
		return
	var bounds := _line_bounds(points,w)
	for e: Dictionary in enemies.duplicate():
		var body: Variant = e.get("body")
		if not is_instance_valid(body): continue
		var at: Vector2 = body.position
		if not bounds.has_point(at) or not _valid(e) or not _on_lines(at,w): continue
		if n in SETUPS or s.group in [10,13]:
			var source: Vector2 = g if n in SETUPS or n in [104,107,136] else o
			if not _ground_allowed(m.quality_context,source,at): continue
		_strike(e,share,step)

func _segment(a: Vector2,b: Vector2) -> void:
	s.points.append(a)
	s.points.append(m._flight_clip(a,b))

func _bar(at: Vector2, axis: Vector2, half: float) -> void:
	_segment(at-axis*half,at+axis*half)

func _next(interval: float) -> bool:
	if t+.00001 < s.next: return false
	s.next = t+interval
	s.phase += 1
	return true

func _burst(at: Vector2,radius: float,slam := false) -> void:
	if s.form not in ["line","hammer","field","drop","spike","ball","grit"]:
		s.pos = at
		s.form = "impact"
		s.radius = radius
	if s.generation == m._battle_generation:
		m._emit_fx(rt,"distill_hit",at,at,{"pos":at,"number":n,"form":"impact","radius":radius,"body_scale":area_scale,"slam":slam})

func _fly(to: Vector2,w: float) -> Dictionary:
	var prev: Vector2 = s.pos
	s.pos = m._flight_clip(prev,to)
	s.dir = prev.direction_to(s.pos)
	if Vector2(s.pos).distance_squared_to(to) > 1.0: s.finished = true
	return _first(prev,s.pos,w)

func _attack_changed(e: Dictionary) -> bool:
	if not _valid(e): return false
	var key: int = e.body.get_instance_id()
	var ledger: Dictionary = s.get_or_add("observed",{})
	var old = ledger.get(key)
	ledger[key] = [e.get("_hit_counter",0),e.hp]
	return old != null and (old[0] != ledger[key][0] or float(old[1]) > float(e.hp))

func _path(at: Vector2,seconds: float) -> Array:
	var trail: Array = s.get_or_add("trail",[])
	if trail.is_empty() or Vector2(trail[-1].at).distance_squared_to(at)>144.0:
		trail.append({"at":at,"time":t})
	while trail.size()>1 and t-trail[0].time > seconds: trail.pop_front()
	return trail

static func _ground_allowed(context: Dictionary, at: Vector2, target: Vector2) -> bool:
	var covers: Callable = context.get("ground_effect_reaches",Callable())
	return not covers.is_valid() or bool(covers.call(at,target))

func _fireball() -> void:
	var a := clampf(t*speed/reach,0,1)
	s.radius = 16.0
	if n == 10 and s.nova:
		_burst(o,r*body_scale)
		_disk(o,r*body_scale)
		s.finished = true
		return
	if n == 8:
		s.pos = g
		s.radius = r*.54
		var fall := t*float(s.speed_ratio)
		s.progress = clampf(fall/.34,0,1)
		s.height = 160.0*(1.0-smoothstep(.15,.34,fall))
		s.dim = fall<.15
		if fall>=.34:
			_burst(g,r*.54)
			_disk(g,r*.54)
			s.finished = true
		return
	if n==1 and s.has("track_left"):
		FIRE_ROUTES.track(self)
		return
	if n==5:
		FIRE_ROUTES.hop(self)
		return
	if n==6:
		FIRE_ROUTES.wire(self)
		return
	if n == 9 and s.phase>0:
		s.form = "mark"
		s.pos = _tip()
		if not _valid(target): s.finished = true
		elif _attack_changed(target) or t>=s.wake:
			_burst(s.pos,r*.6)
			_disk(s.pos,r*.6,.35 if t>=s.wake else 1.05,1)
			s.finished = true
		return
	if n == 7:
		_drill()
		return
	if n==2:
		FIRE_ROUTES.wheel(self)
		return
	var at := Vector2(s.pos)+d*dt*speed
	var e := _fly(at,8.0 if n in [3,4] else 14.0)
	if n in [3,4]:
		for i in (2 if n==3 else 4):
			var v := side*sin(21*t)*23 if n==3 else d.rotated(t*9)*32
			var end := at+v.rotated(TAU*i/(2 if n==3 else 4))*body_scale
			s.points.append(end)
			if e.is_empty(): e = _first(at,end,6.0)
	if not e.is_empty():
		if n == 9:
			s.target = e
			s.phase = 1
			s.wake = t+1.15
			_strike(e,.22)
			_attack_changed(e)
		else:
			if n==4 and q!=null: q.paths.cross_exit(q,s)
			_strike(e)
			s.finished = true
	elif a>=1:
		s.finished = true

# Hold on contact. Once the victim dies or escapes, keep the remaining
# teeth on the original ray (the tangent at contact for an orbit).
func _drill() -> void:
	var tip: Vector2 = s.pos
	if s.has("bit"):
		var held: Dictionary = s.target
		if _valid(held) and tip.distance_squared_to(held.body.position)<=(9.0+17.0*body_scale)**2:
			if _next(.105): _strike(held,.45,s.phase)
			s.finished = s.phase>=3
			return
		s.erase("bit")
	var step := minf(dt*speed,reach-o.distance_to(tip))
	if step<=.001:
		s.finished = true
		return
	var foe := _fly(tip+d*step,14.0)
	if not foe.is_empty():
		s.target = foe
		s.bit = true
		s.pos = m._flight_clip(tip,Geometry2D.get_closest_point_to_segment(foe.body.position,tip,o+d*reach))
		if _next(.105): _strike(foe,.45,s.phase)
		s.finished = s.phase>=3
	elif o.distance_squared_to(s.pos)>=reach*reach:
		s.finished = true

func _flask() -> void:
	var at := g
	var a := minf(1,t/(.92 if n==17 else .42))
	if n == 18:
		s.pos = at
		if s.phase == 1:
			s.progress = clampf((t-s.wake)/.16,0,1)
			s.finished = s.progress>=1.0
			return
		s.form = "fuse_ring"
		s.progress = minf(1.0,t/.88)
		if t>=.88 or s.get("lit",false):
			s.lit = true
			s.phase = 1
			s.wake = t
			_disk(at,r)
			_burst(at,r)
			s.form = "fuse_blast"
			s.progress = 0.0
		return
	s.form = "field"
	match n:
		12,17:
			s.form = "ring"
			s.progress = a
			s.radius = r*(a if n==12 else 1-a)
			_disk(at,s.radius+6,.88 if n==12 else .68+.66*a,0,maxf(0 if n==17 else .27*r,s.radius-14))
			s.finished = a>=1
			return
		13:
			s.form = "line"
			_bar(g,side,r*1.42)
			_sweep(30.0*area_scale)
		14:
			for signum in [-1,1]:
				at = g+side*signum*r*.61
				_disk(at,r*.65)
				_burst(at,r*.65)
		15:
			# Each blast can light one new fuse. A spark flies to a fixed
			# landing spot and shares the bottle's hit list across all three.
			var hop := .17 / float(s.speed_ratio)
			if t>=s.next:
				var before: int = s.count
				s.pos = g
				_disk(g,r*.57)
				_burst(g,r*.57)
				s.phase += 1
				if s.phase>=3 or s.count==before:
					s.finished = true
					return
				var next_spot := Vector2.INF
				var best := (r*1.5)**2
				for e in enemies:
					if not _valid(e) or s.touched.has(e.body.get_instance_id()): continue
					var spot: Vector2 = e.body.position
					var distance := g.distance_squared_to(spot)
					if distance>best or not _ground_allowed(m.quality_context,g,spot): continue
					if m._flight_clip(g,spot).distance_squared_to(spot)>1.0: continue
					best = distance
					next_spot = spot
				if not next_spot.is_finite():
					s.finished = true
					return
				s.launch = g
				s.goal = next_spot
				s.arc_height = 40.0
				s.next = t+hop
			s.form = "cracker"
			s.progress = clampf(1.0-(s.next-t)/hop,0,1)
			s.pos = Vector2(s.launch).lerp(s.goal,s.progress)
			s.height = s.arc_height*4.0*s.progress*(1.0-s.progress)
			return
		16:
			# Let the glass and sparks burst on the ground before the flame
			# moves back. This flash adds no second damage receipt.
			if s.phase==0:
				_burst(g,r*.54)
				s.phase = 1
			var launch := .066
			a = clampf((t-launch)/(.42-launch),0,1)
			at = g.lerp(o,a)
			s.pos = at
			s.form = "grit"
			s.progress = a
			s.radius = r*.32
			# Sweep only the advancing fire. The trailing embers cool in place.
			if t>launch and t-dt<.42:
				var prev := g.lerp(o,maxf(0.0,(t-dt-launch)/(.42-launch)))
				for e in enemies.duplicate():
					if not _valid(e): continue
					var spot: Vector2 = e.body.position
					var edge := Geometry2D.get_closest_point_to_segment(spot,prev,at)
					if edge.distance_squared_to(spot)<=(s.radius+9.0)**2 and _ground_allowed(m.quality_context,edge,spot):
						_strike(e,.92)
			s.finished = t>=.51
			return
		19:
			s.form = "rain"
			s.radius = r*1.15
			s.progress = minf(1,t/.62)
			if s.phase==0 and t>=.43:
				_disk(g,s.radius)
				s.phase = 1
			s.finished = s.progress>=1.0
			return
		20:
			# Keep the palm burst close. Only extend it for targets outside base range.
			at = o+d*minf(o.distance_to(g),maxf(64.0,o.distance_to(g)-r*.74))
			s.pos = at
			s.radius = r*.74
			# Landing victims and enemies stepping into the residue share one
			# guaranteed ignition. Later entries don't replay the palm hit.
			for e in enemies:
				if not _valid(e): continue
				var point: Vector2 = e.body.position
				if at.distance_squared_to(point)>(s.radius+9.0)**2: continue
				if _ground_allowed(m.quality_context,at,point):
					TRAITS.ignite_once(m.field,e,s.family_cast)
			if s.phase==0:
				_burst(at,s.radius)
				_disk(at,s.radius)
				s.phase = 1
			s.form = "spill"
			# The spill opens at cast speed but keeps its ignition window.
			s.progress = minf(1,t/.82)
			s.progress *= lerpf(float(s.velocity_scale),1.0,smoothstep(.12,.50,s.progress))
			s.finished = t>=.82
			return
		_:
			_disk(at,r)
	_burst(at,r)
	s.finished = true

func _entrant(at: Vector2, radius: float) -> Dictionary:
	var best := {}
	var limit := radius*radius
	for e in enemies:
		if not _valid(e): continue
		var p: Vector2 = e.body.position
		var dist := p.distance_squared_to(at)
		if dist <= limit and _ground_allowed(m.quality_context,at,p):
			best = e
			limit = dist
	return best

# In a dense pack the legal footprint may already contain a body. Only
# a fresh crossing can wake it. A rune seal has already observed an entry.
func _crossed(at: Vector2, radius: float, line := false) -> bool:
	var first: bool = not s.has("occupied")
	var occupied: Dictionary = s.get_or_add("occupied",{})
	for e in enemies:
		if not _valid(e): continue
		var point: Vector2 = e.body.position
		var inside := _on_lines(point,radius) if line else at.distance_squared_to(point)<=radius*radius
		if not inside or not _ground_allowed(m.quality_context,at,point):
			if not occupied.is_empty(): occupied.erase(e.body.get_instance_id())
		elif first:
			occupied[e.body.get_instance_id()] = true
		elif not occupied.has(e.body.get_instance_id()):
			return true
	return false

func _fissure(half: float, width: float) -> bool:
	var a: Vector2 = m._flight_clip(g,g-side*half)
	var b: Vector2 = m._flight_clip(g,g+side*half)
	if n == 29:
		if not s.get("reverse",false): a = g
		else: b = g
	s.points.append(a)
	s.points.append(b)
	s.width = width*2
	if s.has("wake"): return true
	s.dim = n!=29 or t<ARM_TIME
	var contact := _crossed(g,width,true)
	if t<ARM_TIME or (not contact and (n!=108 or t<1.15)): return false
	s.dim = false
	s.wake = t
	m.try_pull(rt,s.family_cast,g)
	return true

# Both ends grow out from clear ground. A blocked rail cannot start
# on the far side of a wall and then burn back towards the player.
func _clipped_bar(center: Vector2, axis: Vector2, half: float) -> void:
	if center != g:
		center = m._flight_clip(g,center)
	s.points.append(m._flight_clip(center,center-axis*half))
	s.points.append(m._flight_clip(center,center+axis*half))

func _wall() -> void:
	var motion := t*float(s.velocity_scale)
	var width := 19.0
	var clock := t
	var first := 1.0
	var repeat := .34
	var pulse := floori(t/.50)
	if n==26 and not s.has("follow_offset"):
		g = h
		if s.family_cast.get("_split",false):
			g = m._flight_clip(h,h+d*r*.72)
	s.pos = g
	if n not in SETUPS and t<=dt:
		m.try_pull(rt,s.family_cast,g)
	match n:
		21:
			_clipped_bar(g,side,r*(.38+.94*smoothstep(0,.16,motion)))
		22:
			# The tips curl back around the flanks, then sweep forward.
			var bow := .69+.36*cos(motion*TAU/1.25)
			for signum in [-1,1]:
				var prev := g
				for i in range(1,5):
					var k := i*.25
					var point: Vector2 = g+side*signum*r*1.18*k-d*r*bow*k*k
					var end: Vector2 = m._flight_clip(prev,point)
					s.points.append(prev)
					s.points.append(end)
					if end.distance_squared_to(point)>1.0: break
					prev = end
		23:
			# Pillars erupt in pairs. Stagger the front and back ranks.
			for i in range(-2,3):
				if motion<abs(i)*.085: continue
				var shift := 0.0 if i==0 else (.22 if abs(i)==1 else -.22)
				_clipped_bar(g+side*r*i*.68+d*r*shift,d,r*.18)
			width = 23.0
		24:
			# A moving crossbar burns down the lane between the two jambs.
			var span := r*.69
			first = .88
			repeat = .29
			for signum in [-1,1]: _clipped_bar(g+side*span*signum,d,r*.82)
			_clipped_bar(g+d*r*.82*sin(motion*TAU/1.5),side,span)
			width = 16.0
		25:
			# A single revolving arm. It also works with a stationary caster.
			_segment(g,g+side.rotated(motion*TAU/1.65)*r*1.55)
			first = 1.13
		26:
			var trail := _path(g,1.05+maxf(0,s.duration-s.native_life)*.40)
			var across := side
			if s.has("follow_offset") and trail.size()>1:
				# Turn the short leading wall with the path as it follows the caster.
				var heading := Vector2(trail[-2].at).direction_to(g)
				if not heading.is_zero_approx(): across = heading.orthogonal()
			_clipped_bar(g,across,r*.27)
			for i in range(1,trail.size()): _segment(trail[i-1].at,trail[i].at)
			# The trail stays where the player walked. Only its opening
			# speed changes, without extending the lifetime or moving the player.
			width = 14.0*lerpf(.58,1.0,smoothstep(0.0,.14,motion))
		27:
			var gap := r*1.10*pow(cos(motion*PI/1.25),2)
			for signum in [-1,1]: _clipped_bar(g+side*signum*gap,d,r*.84)
			first = .98
			repeat = .30
		28,29:
			if not _fissure(r*1.22,14.0*area_scale): return
			clock = t-s.wake
			pulse = floori(clock/.50)
			if n==28:
				# The trigger owns a full eruption even late in the armed window.
				if clock==0.0: s.left = 1.18+maxf(0,s.duration-s.native_life)
				var gap := r*.72*smoothstep(.04,.38,clock*float(s.velocity_scale))
				if gap>4.0:
					for signum in [-1,1]: _clipped_bar(g+d*signum*gap,side,r*.92)
				first = 1.24
			else:
				if clock==0.0: s.left = 1.75+maxf(0,s.duration-s.native_life)
				first = 1.16
		30:
			var added := maxf(0,s.duration-s.native_life)*.5
			var second := .66/float(s.velocity_scale)+added
			s.dim = t>.15+added and t<second
			pulse = 0 if t<second else 1
			clock = t if pulse==0 else t-second
			_clipped_bar(g,side,r*(1.08 if pulse==0 else 1.54))
			if s.dim: return
			width = 17.0 if pulse==0 else 34.0
			first = .68 if pulse==0 else 1.14
			repeat = first

	# Traces are short, weak fire lines. Never bridge a trap's remote
	# location to the player's feet or create a fresh strike per segment.
	var active_ends: int = s.points.size()
	for trace in s.get("traces",[]):
		var pos: Vector2 = trace.pos
		s.points.append(m._flight_clip(pos,pos-side*r*.32))
		s.points.append(m._flight_clip(pos,pos+side*r*.32))
	s.active_ends = active_ends
	width *= area_scale
	s.width = 2.0*width*sqrt(s.power)
	s.heat = 1.0-smoothstep(.0,.23,fmod(clock,.50) if n!=30 else clock)
	_burn_lines(width,first,repeat,pulse)
	if n==29 and s.get("pending_flip",false) and t>=s.next:
		s.pending_flip = false
		s.reverse = not s.get("reverse",false)
		s.next = t+.24/float(s.velocity_scale)

func _burn_lines(width: float,first: float,repeat: float,pulse: int) -> void:
	var cooldown: Dictionary = s.get_or_add("wall_next",{})
	var points: Array = s.points
	if points.size() < 2: return
	var bounds := _line_bounds(points,width)
	for e: Dictionary in enemies.duplicate():
		var body: Variant = e.get("body")
		if not is_instance_valid(body): continue
		var point: Vector2 = body.position
		if not bounds.has_point(point) or not _valid(e): continue
		var uid: int = body.get_instance_id()
		var seen: bool = s.touched.has(uid)
		if seen and (s.touched[uid]==pulse or (n!=30 and t+.0001<cooldown[uid])): continue
		for i in range(0,points.size(),2):
			var trace: bool = i>=s.active_ends
			var edge := Geometry2D.get_closest_point_to_segment(point,points[i],points[i+1])
			if point.distance_squared_to(edge)>((width*.65 if trace else width)+9.0)**2: continue
			if not _ground_allowed(m.quality_context,edge,point): continue
			if _strike(e,repeat if trace or seen else first,pulse):
				cooldown[uid] = t+.50
				if n==29 and not trace: s.pending_flip = true
			break

func _hammer() -> void:
	var at := g
	s.pos = g
	s.height = 84.0*(1.0-smoothstep(.08,.24,t))
	if n == 36: at = h+(g-o)
	if n in [35,37] and t>=.24:
		if s.phase==0:
			_burst(g,r*.64 if n==35 else r)
			if n==35:
				_disk(g,r*.42)
			else:
				for e in enemies.duplicate():
					if not _valid(e) or g.distance_to(e.body.position)>r+9.0: continue
					if not _ground_allowed(m.quality_context,g,e.body.position): continue
					if not _strike(e,.86) or not _valid(e): continue
					if e.get("expedition_elite",false) or e.get("elite",false) or e.get("boss",false) or e.get("control_immune",false): continue
					if e.get("anchored",false) or e.get("rewinding",false): continue
					var before := float(e.get("root_left",0))
					TRAITS.apply_duration(e,"root",.7*m.stat_factor(rt,"control_time",s.family_cast))
					if e.root_left>maxf(.7,before): m.stat_trigger(rt,"control_time",s.family_cast)
			s.phase = 1
		s.form = "ink"
		s.progress = clampf((t-.24)/(.36 if n==35 else .7),0,1)
		if n==35:
			var span := r*1.6*(1.0-pow(1.0-s.progress,3))
			for j in 4:
				_segment(g,g+d.rotated(j*PI*.5)*span)
			_sweep(11.0*area_scale,.83)
		s.finished = s.progress>=1.0
		return
	if n == 38:
		if not s.has("wake"):
			s.pos = h
			s.height = 90.0
			if t<ARM_TIME: return
			var e := _entrant(h,82 if t<.68 else reach)
			if e.is_empty(): return
			s.wake = t
			s.launch = h
			s.goal = e.body.position
			s.left = .2
		at = s.goal
		var drop := smoothstep(0,.13,t-s.wake)
		s.pos = Vector2(s.launch).lerp(at,drop)
		s.height = 90.0*(1.0-drop*drop)
		if drop<1.0: return
	elif n == 39 and s.phase==1:
		var distance := h.distance_to(g)
		if distance>s.radius:
			s.outside = true
			return
		# A close drop may already enclose the caster. Step towards its
		# centre or cross the rim, never earn the second strike by idling.
		if not s.outside and (s.start_distance<1.0 or distance>maxf(s.start_distance*.45,s.start_distance-21.0)): return
		if not _ground_allowed(m.quality_context,g,h): return
		_disk(at,s.radius,.58,1)
		_burst(at,s.radius)
		s.finished = true
		return
	elif n == 40:
		while s.phase<3:
			var beat: float = [.14,.31,.79][s.phase]
			var heavy: bool = s.phase==2
			if heavy:
				s.height = 142.0*smoothstep(.31,.60,t)*(1.0-smoothstep(.68,beat,t))
			else:
				s.height = 76.0*(1.0-smoothstep(.04,beat,t)) if s.phase==0 else 62.0*sin(PI*clampf((t-.14)/.17,0,1))
			if t<beat: return
			var span := r*1.24 if heavy else r
			_disk(at,span,1.0 if heavy else .25,s.phase)
			_burst(at,span,heavy)
			s.phase += 1
		s.finished = true
		return
	elif t<.24:
		s.pos = at
		return
	if n in [32,33]:
		s.form = "line"
		_bar(at,side if n==32 else d,r*(1.42 if n==32 else 1.65))
		_sweep((29.0 if n==32 else 13.0)*area_scale)
	elif n==34:
		for e in enemies.duplicate():
			if not _valid(e): continue
			var rel := Vector2(e.body.position)-at
			if absf(rel.dot(d))<r*.65 and absf(rel.dot(side))<r*1.18:
				_strike(e,1.25 if absf(rel.dot(side))<r*.25 else .72)
		for signum in [-1,1]: _burst(at+side*signum*r*.48,r*.61)
	else:
		_disk(at,r*.43,1.22 if n==31 else (.72 if n==39 else 1.0))
		_disk(at,r,.77 if n==31 else (.72 if n==39 else 1.0))
	_burst(at,r)
	s.phase = 1
	s.finished = n!=39
	if n==39:
		s.form = "mark"
		s.radius = r*1.4
		s.start_distance = h.distance_to(g)
		s.outside = s.start_distance>s.radius

func _hotspot_target() -> Dictionary:
	var options := []
	for e in enemies:
		if not _valid(e): continue
		if h.distance_squared_to(e.body.position) <= reach*reach:
			options.append(e)
	# Draw independently for each pulse. Only check terrain until a clear shot is found.
	while not options.is_empty():
		var foe: Dictionary = options.pop_at(randi_range(0,options.size()-1))
		var point: Vector2 = foe.body.position
		if m._flight_clip(h,point).distance_squared_to(point) <= 1.0:
			return foe
	return {}

func _hotspot() -> void:
	s.pos = h
	s.height = 80.0 + 10.0*smoothstep(0,.14,t) + 2.0*sin(t*12.0)
	# Keep all three pulses on the cast clock, even across a slow frame.
	while s.phase < 3 and t+.00001 >= s.next:
		s.phase += 1
		s.next += .24
		var foe := _hotspot_target()
		if foe.is_empty(): continue
		s.goal = foe.body.position
		s.dir = h.direction_to(s.goal)
		s.flash = t+.13
		_strike(foe,.46,s.phase)
	if t < s.get("flash",0.0):
		_segment(h,s.goal)

func _beam() -> void:
	if n == 47:
		_hotspot()
		return
	var start := h
	var axis := d
	var size := r*.36
	s.pos = start
	if n == 45: axis = d.rotated(lerpf(-.84,.84,u))
	if n==42: size *= 2.9
	if n==43: size *= .28
	if n==44:
		# Sight down the first rail. The other rail stays parallel, leaving
		# a clear gap independent of target distance and later movement.
		_segment(start,start+axis*reach)
		var offset: Vector2 = s.rail_offset
		_segment(start+offset,start+offset+axis*reach)
		size *= .55
	elif n==46:
		var first := _first(start,m._flight_clip(start,start+axis*reach),size)
		var joint: Vector2 = first.body.position if not first.is_empty() else start+axis*reach
		_segment(start,joint)
		if not first.is_empty():
			for i in range(-3,4): _segment(joint,joint+axis.rotated(i*.16)*minf(reach*.5,reach-start.distance_to(joint)))
	else: _segment(start,start+axis*reach)
	if n==48 and not s.get("lit",false):
		var e := _first(start,s.points[1],size)
		if e.is_empty() or s.get("locked_body")!=e.body:
			s.lock_time = 0
			s.locked_body = e.get("body")
		s.lock_time = float(s.get("lock_time",0))+dt
		if e.is_empty() or s.lock_time<.21:
			s.dim = true
			return
		s.lit = true
		s.next = t
		s.left = .66
	if n==49:
		if s.phase==0 or (s.phase==1 and (turned or t>.46)):
			s.phase += 1
			s.flash = t+.11
			_sweep(size,.63,s.phase)
		s.dim = t>s.flash
	elif n==50:
		s.dim = s.left>.10
		if not s.dim: _sweep(size*2.1,1.18)
	elif t+.00001>=s.next:
		# Anchor subsequent pulses to the cast, not to the frame which
		# happened to cross the threshold. Fast beams must keep the last hit.
		s.next += .19
		s.phase += 1
		_sweep(size,.25,s.phase)

func _water() -> void:
	var at := g
	if n == 55:
		_spring()
		return
	s.pos = at
	if n == 52:
		# The leading edge must reach the ground before the first pulse.
		s.height = 104.0 * (1.0 - smoothstep(.02,.18,t))
		if s.phase < 4 and t >= .18 + s.phase*.15:
			s.phase += 1
			_disk(at,r*.86,.26,s.phase)
		s.finished = t >= .82
		return
	if n == 53 or n == 54:
		_shower()
		return
	if n == 57:
		# The funnels start apart, without a preliminary drop at the goal.
		var gap := r*2.05*(1.0-smoothstep(.045,.53,t))
		for signum in [-1,1]:
			s.points.append(m._flight_clip(g,g+Vector2.RIGHT*signum*gap))
		if t < .53: return
		_disk(at,r,1.2)
		_burst(at,r)
		s.finished = true
		return
	if n == 58:
		if not s.has("wake"):
			s.height = 84.0+sin(t*6.0)*3.0
			s.dim = true
			if not _crossed(g,r) or t<ARM_TIME: return
			s.wake = t
			s.left = .2
			s.dim = false
			m.try_pull(rt,s.family_cast,g)
		var fall := minf(1.0,(t-s.wake)/.13)
		s.height = 84.0*(1.0-fall*fall)
		if fall<1.0: return
	elif n == 60:
		var triple := int(s.cycle)%3 == 0
		s.height = 88*(1.0-fmod(t,.155)/.155)
		if t>=.155*(s.phase+1):
			# Rain falls on the fixed spot. Once a drop connects, all
			# remaining drops are reserved for that one victim.
			var foe: Dictionary = target if s.count>0 else _entrant(at,r+9.0)
			if _valid(foe) and at.distance_squared_to(foe.body.position)<=(r+9.0)**2 and _ground_allowed(m.quality_context,at,foe.body.position):
				s.target = foe
				_strike(foe,.55 if triple else .78,s.phase)
			_burst(at,minf(25.0,r))
			s.phase += 1
			s.finished = s.phase >= (3 if triple else 1)
			# The independent splash owns the final frame. Do not hold a
			# phantom next drop above it during the usual drop afterglow.
			s.form = "impact" if s.finished else "drop"
			if s.finished: s.height = 0.0
		return
	elif t<.18:
		s.height = 92*(1-(t/.18)**2)
		return
	match n:
		56:
			s.form = "field"
			s.pos = at.lerp(h,smoothstep(.18,.72,t))
			_disk(s.pos,r*.82)
			s.finished = t>=.72
			return
		59:
			s.form = "ring"
			s.radius = r*1.45
			if s.phase==0:
				_disk(at,r,.69)
				s.phase = 1
			if t<.67: return
			_disk(at,s.radius,.54,1)
		_: _disk(at,r)
	_burst(at,s.radius)
	s.finished = true

func _shower() -> void:
	var fall := .36 if n == 53 else .42
	s.progress = minf(1.0,t/fall)
	s.height = 104.0*(1.0-s.progress*s.progress)
	var count := 3 if n == 53 else 12
	for i in count:
		var offset := side*(i-1)*r*1.28 if n == 53 else Vector2.from_angle(i*TAU/count)*r*1.42
		s.points.append(g+offset)
	if t < fall: return
	if s.phase == 0:
		s.phase = 1
		if n == 53:
			for point: Vector2 in s.points:
				_disk(point,r*.48)
		else:
			_disk(g,r*1.62,1.0,0,r*1.12)
	s.splash = clampf((t-fall)/.24,0,1)
	s.finished = t >= fall+.24

func _spring() -> void:
	# Capture the cast origin, then chase the living target from below ground.
	if s.phase == 0:
		s.pos = m._flight_clip(o,o+d*18.0)
		s.height = 94.0*(1.0-minf(1.0,(t/.21)**2))
		if t < .21: return
		s.phase = 1
		s.spring_start = s.pos
		s.spring_length = 0.0
		return
	if not _valid(target):
		s.target = _near(s.pos,maxf(0.0,reach-s.spring_length))
		target = s.target
	var here: Vector2 = s.pos
	var goal: Vector2 = target.body.position if _valid(target) else here
	var next := here.move_toward(goal,minf(speed*dt,maxf(0.0,reach-s.spring_length)))
	s.pos = m._flight_clip(here,next)
	s.spring_length += here.distance_to(s.pos)
	for point in _path(s.pos,.15):
		s.points.append(point.at)
	if not Vector2(s.pos).is_equal_approx(goal) and Vector2(s.pos).is_equal_approx(next) and s.spring_length < reach-.01 and s.left > dt:
		return
	m.try_pull(rt,s.family_cast,s.pos)
	_disk(s.pos,r*1.28)
	_burst(s.pos,r*1.28)
	s.finished = true

func _wave() -> void:
	if n==69 and not s.has("wake"):
		s.pos = h
		s.dim = true
		if t<ARM_TIME: return
		var foe := _entrant(h,124)
		if foe.is_empty(): return
		m.try_pull(rt,s.family_cast,h)
		s.wake = t
		s.origin = h
		s.axis = h.direction_to(foe.body.position)
		if s.axis.is_zero_approx(): s.axis = d
		s.dir = s.axis
		s.left = maxf(1.0,reach/speed+.05)
		return
	var a := minf((t-float(s.get("wake",0)))*speed*(1.35 if n==64 else 1.0)/reach,1.0)
	if n==68: a = 1-absf(2*u-1)
	var at := o+d*reach*a
	if n==67:
		if moving: s.dir = Vector2(s.dir).slerp(face,minf(dt*4.8,1))
		at = s.pos+s.dir*dt*speed
		side = Vector2(s.dir).orthogonal()
	var prev: Vector2 = s.pos
	s.pos = at
	match n:
		62:
			for i in range(-4,4): _segment(at+side*r*i*.25+d*(i*i*3),at+side*r*(i+1)*.25+d*((i+1)**2*3))
		63,66:
			for signum in [-1,1]:
				if n==63: _bar(at+side*signum*r*.74,side,r*.38)
				else: _bar(g+side*signum*r*1.46*(1-a),d,r*.63)
		64:
			for signum in [-1,1]: _segment(at,at-d*r*.72+side*r*.6*signum)
		65:
			var dest := at+side*(reach*.31)*sin(a*PI)
			s.pos = m._flight_clip(prev,dest)
			if not Vector2(s.pos).is_equal_approx(dest):
				s.finished = true
				return
			s.dir = (d+side*.31*PI*cos(a*PI)).normalized()
			_bar(s.pos,Vector2(s.dir).orthogonal(),r*.77)
		_: _bar(at,side,r)
	if n==68 and u<.5:
		s.dim = true
		return
	_sweep(12.0*area_scale,.7 if n==70 else 1.0)
	if n==70 and s.count>0:
		if not s.has("second"):
			s.second = h
			s.wake2 = t
		var b := minf(1,(t-float(s.wake2))*speed*1.45/reach)
		s.points.clear()
		_bar(s.second+d*reach*b,side,r*.63)
		_sweep(14.0*area_scale,.51,1)
		s.points.append(at-side*r)
		s.points.append(at+side*r)
		s.finished = b>=1
	elif n!=68: s.finished = a>=1

# Detached snapshots let each bead finish bursting after its projectile slot is reused.
func _pop_bubble(center: Vector2, contact: Vector2, radius: float, phase := 0) -> void:
	if s.generation != m._battle_generation: return
	m._emit_fx(rt,"distill_hit",center,center,{"pos":center,"number":n,"bubble_pop":true,"body_scale":body_scale,
		"dir":s.dir,"points":s.points.duplicate() if n==72 else [],"phase":phase,
		"contact":contact,"radius":radius*body_scale,"roll":s.get("roll",0.0),"age":s.age,"extent":s.extent*body_scale})

func _bubble() -> void:
	if n == 74:
		s.pos = o
		s.radius = r*1.45
		s.inflate = smoothstep(0.0,.11,t*s.speed_ratio)
		if s.inflate < 1.0: return
		var half := Vector2(s.radius+9.0,r*.5+9.0)
		var contact := o
		for e in enemies.duplicate():
			if not _valid(e): continue
			var rel := Vector2(e.body.position)-o
			var unit := Vector2(rel.dot(d),rel.dot(side))/half
			if unit.length_squared() <= 1.0 and _ground_allowed(m.quality_context,o,e.body.position):
				if s.count == 0: contact = o+rel
				_strike(e)
		if s.count>0:
			_pop_bubble(o,contact,s.radius)
			s.finished = true
		return
	var at := o.lerp(g,.68)
	var flight := t*float(s.speed_ratio)
	var previous: Vector2 = s.pos
	var old_radius := float(s.radius) if t>dt else r*.34
	s.radius = r*.57
	if n==80:
		if not s.has("pop_at") and not _valid(target):
			s.finished = true
			return
		s.pos = s.get("pop_at",_tip())
		s.radius *= .36+.64*smoothstep(0.0,.12,flight)
		s.dim = true
		if s.has("pop_at") or _attack_changed(target):
			s.radius = r*.57
			_disk(s.pos,r*1.15,1.2)
			_pop_bubble(s.pos,s.pos,s.radius)
			s.finished = true
		return
	if n==75:
		at = m._flight_clip(o,o+d*minf(t*speed,reach))
		s.radius = r*lerpf(.34,1.15,minf(t,.99))
		s.roll = float(s.get("roll",0.0))+previous.distance_to(at)*2.0/((old_radius+s.radius)*body_scale)
	elif n==76: at += side*sin(flight*7)*r
	elif n==77:
		if flight<.48:
			for signum in [-1,1]: s.points.append(at+side*signum*r*(1-flight/.48))
			s.pos = at
			return
		s.radius = r*.93
	if n==79 and s.phase>0:
		s.radius *= .76
		s.reform_elapsed = t-s.wake
		s.reform = smoothstep(.12,.52,s.reform_elapsed)
		if s.reform_elapsed < .62: return
	else:
		s.pos = o.lerp(at,smoothstep(0,.18,flight)) if n!=75 else at
	if n==73:
		s.radius = r*.44
		for i in range(-1,2):
			if s.has(i): continue
			var p := Vector2(s.pos)+side*i*r
			var enemy := _first(previous+side*i*r,p,s.radius) if previous!=s.pos else _entrant(p,s.radius*body_scale+7)
			if not enemy.is_empty():
				var contact: Vector2 = enemy.body.position
				if _strike(enemy,.52,i+2):
					s[i] = true
					_pop_bubble(p,contact,s.radius)
					continue
			s.points.append(p)
		s.finished = s.points.is_empty()
		return
	if n==72:
		s.form = "line"
		s.width = 24.0
		_bar(s.pos,side,r*1.2*body_scale)
		for foe in enemies:
			if not _valid(foe): continue
			var contact: Vector2 = foe.body.position
			# Test the whole swept membrane, even if a small fast one crossed
			# the dummy between two physics ticks.
			var center := Geometry2D.get_closest_point_to_segment(contact,previous,s.pos) if previous!=s.pos else previous
			var edge := center+side*clampf((contact-center).dot(side),-r*1.2*body_scale,r*1.2*body_scale)
			if edge.distance_squared_to(contact)<=(12.0*body_scale+9.0)**2 and _ground_allowed(m.quality_context,edge,contact) and _strike(foe):
				_pop_bubble(s.pos,contact,s.radius)
				s.finished = true
				break
		return
	var e := _first(previous,s.pos,s.radius) if previous!=s.pos and n!=77 else _entrant(s.pos,s.radius*body_scale+9)
	if n==78:
		if not s.has("wake"):
			if e.is_empty(): return
			s.target = e
			target = e
			s.wake = t+.28
			s.left = maxf(s.left,.28+dt)
		if _valid(target): s.pos = target.body.position
		else: s.pos = previous
		if t>=s.wake:
			_disk(s.pos,r*1.25)
			_pop_bubble(s.pos,s.pos,s.radius)
			s.finished = true
	elif not e.is_empty() and _ground_allowed(m.quality_context,s.pos,e.body.position):
		var point: Vector2 = e.body.position
		if n==79 and s.phase==0:
			# Reform where the first skin touched, even on a glancing hit.
			s.pos = Vector2(s.pos).lerp(point,.32)
		if not _strike(e,.64 if n==79 else 1.0,s.phase): return
		_pop_bubble(s.pos,point,s.radius,s.phase)
		s.phase += 1
		s.finished = n!=79 or s.phase==2
		if not s.finished:
			s.wake = t
			s.reform = 0.0
			s.reform_elapsed = 0.0
			s.left = maxf(s.left,1.1)

func _dripping_acid() -> void:
	# The renderer and hit test use the same frozen positions and landing times.
	var drops: Array = s.get_or_add("drops",[])
	while not drops.is_empty() and t>=drops[0].end: drops.pop_front()
	var attached := _valid(target) and _ground_allowed(m.quality_context,g,_tip())
	if not attached: s.detached = true
	if t>=s.get("drip_at",0.0) and (not s.has("detached") or not s.has("drip_at")):
		var source := _tip() if attached else g
		var side_sign := -1.0 if int(t/.32)%2==0 else 1.0
		var offset := Vector2(side_sign*.24,.12+.06*sin(t*13.0))*r
		var at: Vector2 = m._flight_clip(source,source+offset)
		drops.append({"source":source, "at":at, "start":t, "land":t+.18, "end":t+1.1})
		s.drip_at = t+.32
	for drop in drops:
		if t>=drop.land: s.points.append(drop.at)
	if drops.is_empty(): s.finished = true

func _ground() -> void:
	s.pos = g
	s.radius = r
	s.width = r
	if n in [88,98]:
		if not s.has("wake"):
			s.dim = true
			if not _crossed(g,r) or t<ARM_TIME: return
			m.try_pull(rt,s.family_cast,g)
			s.dim = false
			s.wake = t
			s.left = (.96 if n==88 else 2.6)+maxf(0,s.duration-s.native_life)
	if n >= 91:
		_mist_shape()
		if s.dim: return
	else:
		_acid_shape()
		if n==87 and s.points.is_empty(): return

	# The ring and the erupting pool move much faster than ordinary corrosion.
	var interval := .125 if n>=91 or n==88 else (.26 if n==84 else .42)
	var finish: bool = n==89 and s.left<=.00001
	if finish:
		s.phase += 1
		_burst(s.pos,s.radius)
	elif not _next(interval): return
	for foe in enemies.duplicate():
		if not _valid(foe): continue
		var point: Vector2 = foe.body.position
		if not _in_pool(point): continue
		if n>=91:
			var linger := .24
			if n==94: linger = 1.45
			if n==99: linger = .94
			m.quality_slow(rt,s.family_cast,foe,.6,linger)
			var contacts: Dictionary = s.get("shared_hits",s.touched)
			var uid: int = foe.body.get_instance_id()
			if not contacts.has(uid) and not m._slow_immune(foe):
				contacts[uid] = true
				m.mist_contact.emit(foe)
		else:
			var ratio := .2
			if n==84: ratio = .17
			if n==85: ratio *= 1.45-u
			if n==88: ratio = .16
			if n==89: ratio = .41 if finish else .16
			_strike(foe,ratio,s.phase)

func _in_pool(point: Vector2) -> bool:
	if s.form == "line":
		if _on_lines(point,s.width*.5) and _ground_allowed(m.quality_context,s.pos,point): return true
	elif n in [83,87,96]:
		for spot: Vector2 in s.points:
			if point.distance_squared_to(spot)<=s.radius*s.radius and _ground_allowed(m.quality_context,spot,point): return true
	else:
		var distance := point.distance_to(s.pos)
		if not s.has("bank_gone") and distance<=s.radius+6 and (n!=84 or distance>=s.inner) and _ground_allowed(m.quality_context,s.pos,point): return true
		if n==99:
			for spot: Vector2 in s.points:
				if point.distance_squared_to(spot)<=s.wisp_radius*s.wisp_radius and _ground_allowed(m.quality_context,spot,point): return true
	for trace in s.get("traces",[]):
		if point.distance_to(trace.pos)<s.radius*.63 and _ground_allowed(m.quality_context,trace.pos,point): return true
	return false

func _acid_shape() -> void:
	match n:
		82:
			s.form = "line"
			s.width = r*.48
			_clipped_bar(g,d,r*1.35)
		83:
			s.radius = r*.5
			for spot in s.spots: s.points.append(spot+(g-s.goal))
		84:
			s.form = "ring"
			s.radius = r*(1.10+.50*smoothstep(0,.43,u)-1.12*smoothstep(.45,.96,u))
			s.inner = maxf(0.0,s.radius-r*.70)
		85: s.radius = r*(.4+u*1.13)
		86:
			var drift: Vector2 = s.drift
			s.pos = m._flight_clip(g,g+drift*u*r*1.74)
		87:
			s.radius = r*.48
			_dripping_acid()
			if not s.points.is_empty(): s.pos = s.points[-1]
		89: s.radius = r*(1.0-.7*smoothstep(.7,1,u))
		90:
			if not s.has("splash_at"):
				_watch_acid_exit()
			else:
				s.splash_age += dt
				s.radius = r*(1.0-.32*smoothstep(.0,.22,s.splash_age))
				if s.splash_age>=.22 and not s.has("splashed"):
					s.splashed = true
					_disk(s.splash_at,s.splash_radius,.58,1000)

# Check movement every frame, between the slower damage pulses. A dead,
# despawned or stationary enemy cannot trigger an exit on its own.
func _watch_acid_exit() -> void:
	var inside: Dictionary = s.get_or_add("acid_inside",{})
	var edge := (r+6.0)**2
	for e in enemies:
		if not _valid(e): continue
		var point: Vector2 = e.body.position
		var id: int = e.body.get_instance_id()
		if g.distance_squared_to(point)<=edge and _ground_allowed(m.quality_context,g,point):
			if not inside.has(id): inside[id] = {}
			inside[id].point = point
			if "life_id" in e.body: inside[id].life = e.body.life_id
		elif inside.has(id):
			var visit: Dictionary = inside[id]
			inside.erase(id)
			if visit.has("life") and visit.life!=e.body.life_id: continue
			var last: Vector2 = visit.point
			if point==last or g.distance_squared_to(point)<=edge: continue
			if not _ground_allowed(m.quality_context,last,point): continue
			# Leave the jet on the rim, even when an enemy dashes far away.
			m.try_acid_splash(s,g+g.direction_to(point)*(r-.01))
			if s.has("splash_at"): return

func _mist_shape() -> void:
	if n in [92,93,97]: s.form = "line"
	match n:
		92:
			# Intercept a wide approach and sweep back across the gap.
			s.pos = m._flight_clip(g,g-d*minf(r*1.6,g.distance_to(h))*smoothstep(.04,.85,u))
			s.width = r*.88
			_clipped_bar(s.pos,side,r*1.95)
		93:
			var gap := r*(.54+.43*sin(u*TAU))
			s.width = r*.81
			for signum in [-1,1]: _clipped_bar(g+side*signum*gap,d,r*1.58)
		94: s.radius = r*.80
		95:
			var offset := (side*sin(u*TAU)*1.22-d*sin(u*PI)*.86)*r
			s.pos = m._flight_clip(g,g+offset)
		96:
			s.radius = r*.73
			var tail := g if s.has("follow_offset") else h
			var trace := _path(tail,1.74)
			for sample in trace: s.points.append(sample.at)
			s.pos = tail
		97:
			# Keep the original heading, even after walking past the landing point.
			var near_end := h
			if s.has("follow_offset"): near_end = g
			var length := maxf(2.5*r,minf(reach,o.distance_to(s.goal)))
			s.width = r*1.02
			_segment(near_end,near_end+d*length)
			s.pos = s.points[0]
		98: s.radius = r*lerpf(1.0,1.54,smoothstep(0,.24,t-s.wake))
		99: _carry_mist()
		100:
			s.dim = u>.37 and u<.6
			s.radius = r*(1.18 if u<.60 else 1.67)

# Only enemies that crossed the original bank can carry a wisp. The wisps
# follow living carriers but do not produce further generations of mist.
func _carry_mist() -> void:
	var inside: Dictionary = s.get_or_add("in_fog",{})
	var carried: Dictionary = s.get_or_add("carried",{})
	s.wisp_radius = r*.68
	if s.left<=.00001 and not s.has("bank_gone"):
		# Enemies still inside when the bank clears get the same departure.
		s.bank_gone = true
		s.left = 1.1
	for e in enemies:
		if not _valid(e) or m._slow_immune(e): continue
		var uid: int = e.body.get_instance_id()
		var p: Vector2 = e.body.position
		if carried.has(uid):
			if t < carried[uid]: s.points.append(p)
		elif not s.has("bank_gone") and p.distance_to(g)<=r+6 and _ground_allowed(m.quality_context,g,p):
			inside[uid] = true
		elif inside.has(uid) and carried.size()<3:
			carried[uid] = t+1.1
			s.points.append(p)
	if s.has("bank_gone") and s.points.is_empty(): s.finished = true

func _spikes() -> void:
	s.pos = g
	var size := r*.31
	match n:
		102:
			# Three distinct wedges with a common root, one receipt per enemy.
			for i in range(-1,2): _segment(o,o+d.rotated(i*.32)*reach)
			size = r*.55
		103:
			s.radius = r*.8
			if t>=.09 and t-dt<.21: _disk(g,s.radius,1.21)
			s.finished = t>=.48
			return
		104:
			_clipped_bar(g,side,r*2.2)
		105:
			# Sweep the whole distance travelled this tick, even at low FPS.
			var last: Vector2 = s.get("plough",o)
			var point: Vector2 = m._flight_clip(o,o+d*reach*minf(1,t/.37))
			s.plough = point
			s.pos = point
			_segment(last,point)
			s.width = r*1.65
			if t-dt<.37:
				for e in enemies.duplicate():
					if not _valid(e) or not _on_lines(e.body.position,r*.825): continue
					if not _ground_allowed(m.quality_context,o,e.body.position): continue
					if not _strike(e,.95) or not _valid(e): continue
					if e.get("boss",false) or e.get("elite",false) or e.get("expedition_elite",false) or e.get("control_immune",false): continue
					if not e.get("anchored",false) and not e.get("rewinding",false):
						var before := float(e.get("root_left",0))
						TRAITS.apply_duration(e,"root",.42*m.stat_factor(rt,"control_time",s.family_cast))
						if e.root_left>maxf(.42,before): m.stat_trigger(rt,"control_time",s.family_cast)
			s.finished = t>=.57
			return
		106:
			# Process each due eruption once, even if a hitch skips a beat.
			while s.phase<s.sites.size() and t>=s.phase*.13:
				s.pos = s.sites[s.phase]
				_disk(s.pos,s.radius,1.0 if s.phase==0 else .86)
				s.phase += 1
			s.finished = t>=(s.sites.size()-1)*.13+.36
			return
		107:
			# Only the moving head of the spiral can deal damage.
			for i in range(clampi(floori((t-dt)/.025),0,20),clampi(ceili(t/.025),1,20)):
				var a := i*.05
				var b := (i+1)*.05
				_segment(m._flight_clip(g,g+d.rotated(a*TAU*1.45)*r*2*(1-a)),
						m._flight_clip(g,g+d.rotated(b*TAU*1.45)*r*2*(1-b)))
			var chain: Array = s.get_or_add("crest",[])
			for i in range(1,s.points.size(),2):
				if chain.is_empty() or Vector2(chain[-1]).distance_squared_to(s.points[i])>160:
					chain.append(s.points[i])
					if chain.size()>4: chain.pop_front()
			_sweep(r*.48)
			s.finished = t>=.78
			return
		108:
			if not _fissure(r*1.8,size): return
			s.left = minf(.36,s.left)
			if t-s.wake<=.15: _sweep(size)
			return
		109:
			if not s.has("wake"):
				if h.distance_to(o)<18 and t<.59:
					s.dim = true
					s.pos = h
					return
				s.wake = t
				s.foot = h
				m.try_pull(rt,s.family_cast,s.foot)
			s.pos = s.foot
			if t-s.wake<=.14:
				var edge := smoothstep(0,.14,t-s.wake)
				_disk(s.foot,s.radius*(.22+.78*edge))
			elif t-dt-s.wake<.14:
				_disk(s.foot,s.radius)
			s.finished = t-s.wake>=.42
			return
		_: _segment(o,o+d*reach)
	if n in [101,110] and t-dt<=.15:
		# The spires rise along the seam over .09 local seconds. Preserve the
		# full render line and limit only the damage front to that distance.
		var end: Vector2 = s.points[1]
		s.points[1] = o.lerp(end,minf(1.0,t/.09))
		_sweep(size,.78 if n==110 else 1.0)
		s.points[1] = end
	if n==110:
		# The second beat is a widening shock front, never another spike.
		if t>=.34 and t-dt<.56 and s.count>0:
			_sweep(r*lerpf(.31,1.16,smoothstep(.34,.52,t)),.54,1)
		s.finished = t>=.68 or (t>.2 and s.count==0)
	else:
		if n!=101 and t-dt<=.15: _sweep(size)
		s.finished = t>=.42

func _stone() -> void:
	if n==118 and not s.has("go"):
		if moving and t<.65:
			s.pos = m._flight_clip(h,h+face*21)
			s.radius = r*.78
			s.dim = true
			return
		# The carrier may have crossed the original target before stopping.
		# Choose the launch direction only once, as the stone leaves the foot.
		s.go = true
		var victim := _near(s.pos,reach)
		if not victim.is_empty() and not Vector2(s.pos).is_equal_approx(victim.body.position):
			d = Vector2(s.pos).direction_to(victim.body.position)
			s.axis = d
	if n==119 and s.phase>0:
		_stone_rebound()
		return
	if n==115 and s.has("fork"):
		_stone_fork(speed*dt)
		return
	var distance := float(s.get("distance",0.0))
	var v := speed
	var size := r*.80
	match n:
		112: size = r*1.15
		113: size = r*.88
		114: size = r*.44
		117:
			size *= 1.30-.82*distance/reach
			v *= .85+distance/reach
	var prev: Vector2 = s.pos
	s.dir = d
	var step := minf(v*dt,reach-distance)
	if n==115: step = minf(step,reach*.4-distance)
	var to: Vector2 = prev+s.dir*step
	s.pos = m._flight_clip(prev,to)
	var travel := prev.distance_to(s.pos)
	s.distance = distance+travel
	s.finished = to.distance_squared_to(s.pos)>.01 or s.distance>=reach-.001
	if n==116:
		s.crest = .5-.5*cos(s.distance*TAU/132.0)
		size = r*(.77+.46*s.crest)
		s.height = 10.0*s.crest
	s.radius = size
	s.roll = float(s.get("roll",0.0))+travel/(size*body_scale)
	if n==113:
		_stone_tumble()
	elif n==114:
		for i in range(-1,2):
			var offset := side*r*i
			var at: Vector2 = m._flight_clip(s.pos,s.pos+offset)
			s.points.append(at)
			_stone_sweep(m._flight_clip(prev,prev+offset),at,size,.90)
	else:
		_stone_sweep(prev,s.pos,size,.91 if n==112 else 1.0)
		if n==115 and not s.finished and s.distance>=reach*.4-.001:
			s.fork = s.pos
			s.branches = []
			# Visit the core first in the reverse sweep. All three paths share
			# the original cast's hit ledger, even at the point of separation.
			for i in [-1,1,0]:
				s.branches.append({"dir":d.rotated(i*PI/6.0),"pos":s.pos,
					"radius":r*(.56 if i==0 else .42),"core":i==0})
			_stone_fork(maxf(0.0,speed*dt-step))

func _stone_fork(step: float) -> void:
	step = minf(step,reach-s.distance)
	s.distance += step
	for i in range(s.branches.size()-1,-1,-1):
		var branch: Dictionary = s.branches[i]
		var start: Vector2 = branch.pos
		var end: Vector2 = start+branch.dir*step
		branch.pos = m._flight_clip(start,end)
		if branch.core:
			s.pos = branch.pos
			s.radius = branch.radius
		_stone_sweep(start,branch.pos,branch.radius,1.0 if branch.core else .8)
		if branch.pos.distance_squared_to(end)>.01: s.branches.remove_at(i)
	s.finished = s.branches.is_empty() or s.distance>=reach-.001

# Solve the first circle entry along the frame segment. Distance to a monster's
# centre can pick the wrong one for an oblique impact or a fast shot.
func _stone_sweep(a: Vector2,b: Vector2,size: float,share: float) -> void:
	var span := a.distance_to(b)
	var axis := a.direction_to(b)
	var best := INF
	var first := {}
	var width_sq := (size*body_scale+9.0)**2
	for e in enemies.duplicate():
		if not _valid(e): continue
		var point: Vector2 = e.body.position
		var along := (point-a).dot(axis)
		var nearest := a+axis*clampf(along,0,span)
		if nearest.distance_squared_to(point)>width_sq or not _ground_allowed(m.quality_context,nearest,point): continue
		# A wall may be closer than the front rim even before the centre stops.
		if m._flight_clip(nearest,point).distance_squared_to(point)>1.0: continue
		if n not in [119,120]:
			_strike(e,share)
			continue
		var lateral_sq := (point-a).length_squared()-along*along
		var entry := maxf(0.0,along-sqrt(maxf(0.0,width_sq-lateral_sq)))
		if entry<best:
			best = entry
			first = e
	if first.is_empty(): return
	s.pos = a+axis*best
	s.distance -= span-best
	s.roll -= (span-best)/(size*body_scale)
	if n==120:
		_stone_crack(first)
		return
	# Resolve impact time within the tick. A glancing blow converts less
	# of the approach speed into lift and retains more forward velocity.
	var normal := Vector2(s.pos).direction_to(first.body.position)
	var direct := 1.0 if normal.is_zero_approx() else clampf(d.dot(normal),0,1)
	s.phase = 1
	s.wake = t-dt+best/speed
	s.launch = s.pos
	s.contact_roll = s.roll
	s.rise = minf(565.0,speed*lerpf(.56,1.04,direct))
	s.carry = speed*lerpf(.48,.35,direct)
	s.finished = false
	_strike(first,.67)
	if s.generation==m._battle_generation: _stone_rebound()

func _stone_rebound() -> void:
	const LOAD := .055
	const GRAVITY := 4400.0
	var elapsed := maxf(0,t-s.wake)
	var press := minf(elapsed,LOAD)
	var airtime := 2.0*float(s.rise)/GRAVITY
	var flight := clampf(elapsed-LOAD,0.0,airtime)
	# Brake continuously into the jump. Once airborne the stone carries
	# its momentum past the impact, even if the victim has moved or died.
	var slide := press*lerpf(speed,s.carry,.5*press/LOAD)
	var distance := minf(reach-s.distance,slide+flight*s.carry)
	s.pos = m._flight_clip(s.launch,s.launch+d*distance)
	s.sink = smoothstep(0,.038,elapsed)*(1.0-smoothstep(.038,.074,elapsed))
	s.roll = s.contact_roll+(slide+flight*speed*.63)/(s.radius*body_scale)
	s.height = flight*(s.rise-.5*GRAVITY*flight)
	if flight<airtime: return
	s.finished = true
	var blast := r*1.42
	m._emit_fx(rt,"distill_hit",s.pos,s.pos,{"number":n,"stone_crack":true,"dir":s.dir,
		"pos":s.pos,"radius":blast,"core":s.radius*body_scale,"roll":s.roll})
	_disk(s.pos,blast,.65,0 if s.has("orbit_landing") else 1)

func _stone_crack(victim: Dictionary,solo_orbit := false) -> void:
	var center: Vector2 = s.pos
	var blast := float(s.extent)*1.95
	s.finished = true
	m._emit_fx(rt,"distill_hit",center,center,{"number":n,"stone_crack":true,"dir":s.dir,
		"pos":center,"radius":blast,"core":s.extent*.80*body_scale,"roll":s.get("roll",0.0)})
	# An orbit splash reaches nearby enemies but never hits the first one twice.
	if solo_orbit:
		_strike(victim,1.25)
		_disk(center,blast,1.25)
		return
	_strike(victim)
	_disk(center,blast,1.25,1)

func _stone_tumble() -> void:
	if not s.has("stride"):
		# Fit a landing to the initial aim. Subsequent flips keep the same
		# spacing even when the original target leaves the lane.
		var aim := clampf((g-o).dot(d),36.0,reach)
		s.stride = clampf(aim/maxf(1.0,roundf(aim/104.0)),80.0,124.0)
		s.next = minf(aim,s.stride)
		s.last_step = 0.0
	if s.finished: s.next = minf(s.next,s.distance)
	while s.distance>=s.next:
		var foot: Vector2 = o+d*s.next
		_disk(foot,s.radius*body_scale,1.24)
		if s.generation!=m._battle_generation: return
		m._emit_fx(rt,"distill_hit",foot,foot,{"number":n,"pos":foot,"radius":s.radius*body_scale})
		s.phase += 1
		s.last_step = s.next
		s.next += s.stride
		if s.finished and s.distance>s.last_step: s.next = minf(s.next,s.distance)
	var flip: float = (s.distance-s.last_step)/(s.next-s.last_step)
	s.height = 22.0*4.0*flip*(1.0-flip)
	s.roll = (s.phase+smoothstep(.03,.94,flip))*PI*.5

func _quartz() -> void:
	var travel_time := maxf(.09,o.distance_to(g)/speed)
	var a := minf(t/travel_time,1)
	var at := o.lerp(g,a)
	if n==128:
		s.pos = at
		s.height = 55*a
		if a<1: return
		if not s.has("wake"):
			var contact := _crossed(at,r)
			if t<travel_time+ARM_TIME or (not contact and t<travel_time+1.15): return
			s.wake = t
		var drop := minf(1,(t-s.wake)/.1)
		s.height = 55.0*(1.0-drop*drop)
		if drop<1.0: return
		_disk(at,r,1.19)
		_burst(at,r)
		s.finished = true
		return
	if n==129 and s.has("marked_at"):
		if s.has("cut_at"): return
		if not _valid(target) or target.body != s.mark_body or (s.has("mark_life") and target.body.life_id != s.mark_life):
			s.finished = true
			return
		s.pos = target.body.position
		if _attack_changed(target):
			s.cut_at = t
			s.left = .18
			_strike(target,.57,1)
		return
	if n==124 or n==127:
		_quartz_cross(maxf(.16/s.speed_ratio,travel_time))
		return
	if n==125 or n==126:
		_quartz_pass()
		return
	var distance := speed*t
	if n==122: distance *= .80
	if n==123: distance *= 1.35
	at = o+d*minf(reach,distance)
	if n==130:
		const CHARGE := .34
		const ARM := 36.0
		# End the wind-up tangent to the cast axis. A planted or orbiting
		# copy must throw from its own anchor, never jump back to the hero.
		var anchor := o if s.has("orbit_from") else h
		if t<CHARGE:
			var k := t/CHARGE
			var turn := TAU*(.24*k+.76*k*k)
			s.pos = anchor+side.rotated(turn)*ARM*smoothstep(0,.14,k)
			s.dir = d.rotated(turn)
			s.charge = k
			s.spin = TAU*k*k
			_path(s.pos,.12)
			return
		if not s.has("release"):
			s.charge = 1.0
			s.release = m._flight_clip(anchor,anchor+side*ARM)
			s.pos = s.release
			s.offset = Vector2(s.release)-anchor
		s.throw_age = t-CHARGE
		s.spin = TAU*(1.0+2.0*s.throw_age/CHARGE)
		distance = s.throw_age*speed*1.60
		at = s.release+d*minf(distance,reach)-s.offset*smoothstep(0,86,distance)
	var w := 5.0 if n==123 else r*(.96 if n==122 else .66)
	var e := _fly(at,w)
	s.radius = w
	if n==130: _path(s.pos,.12)
	if not e.is_empty():
		s.pos = e.body.position
		if n==123: _strike(e,1.32)
		elif n==129:
			s.form = "mark"
			s.marked_at = t
			s.mark_body = e.body
			if "life_id" in e.body: s.mark_life = e.body.life_id
			_strike(e,.74)
			s.target = e
			_attack_changed(e)
			return
		else:
			_disk(e.body.position,w*1.36,1.25 if n==130 else 1.0)
		s.cut_at = t
		s.finished = true
	elif distance>=reach: s.finished = true

# Both blades share one hit receipt. Clip each arm outwards from the fixed
# landing point so a blade cannot start on the wrong side of a wall.
func _quartz_cross(flight: float) -> void:
	var a := minf(1,t/flight)
	s.progress = a
	s.pos = o.lerp(g,a)
	if a<1:
		if n==124:
			var offset := side*r*.84*sin(a*TAU)
			s.points.append(s.pos+offset)
			s.points.append(s.pos-offset)
		return
	_quartz_cut(flight)

func _quartz_cut(flight: float) -> void:
	var elapsed := t-flight
	s.cut_at = flight
	s.form = "line"
	for i in 2:
		var delay := i*.065 if n==124 else 0.0
		if elapsed<delay: continue
		var axis := d.rotated(i*PI*.5-(PI*.25 if n==124 else 0.0))
		var length := r*(1.65 if n==124 else 2.18*smoothstep(0,.17,elapsed))
		var start: Vector2 = m._flight_clip(g,g-axis*length)
		var end: Vector2 = m._flight_clip(g,g+axis*length)
		if n==124: end = start.lerp(end,smoothstep(0,.07,elapsed-delay))
		s.points.append(start)
		s.points.append(end)
	if elapsed-dt<.18:
		var half := 14.0 if n==124 else 12.0
		s.width = half*2.0*sqrt(s.power)
		for enemy in enemies.duplicate():
			if not _valid(enemy) or s.touched.has(enemy.body.get_instance_id()): continue
			var point: Vector2 = enemy.body.position
			# The rounded collision cap may extend past a clipped tip.
			if _on_lines(point,half) and m._flight_clip(g,point).distance_squared_to(point)<=1.0:
				_strike(enemy)
	s.finished = elapsed>=.31

# The tether swings on a fixed path. The polarised edge opens once at the
# preselected distance. Clip the swept segment to that window even at low FPS.
func _quartz_pass() -> void:
	var v := speed*.79
	var distance := minf(t*v,reach)
	var to := o+d*distance
	if n==125:
		# A smaller blade also swings closer to its fixed aim line. Otherwise
		# a long reach can leave the whole centre lane between the two swipes.
		to += side*minf(reach*.18,r*1.08)*minf(1.0,body_scale)*sin(TAU*distance/reach)
	var prev: Vector2 = s.pos
	s.pos = m._flight_clip(prev,to)
	s.dir = prev.direction_to(s.pos)
	s.finished = to.distance_to(s.pos)>1.0 or distance>=reach
	s.radius = r
	var end: Vector2 = s.pos
	if n==125:
		_path(s.pos,.19)
	else:
		var aim := o.distance_to(g)
		var start := aim*.68
		var stop := aim+r*2.24
		var opening := smoothstep(maxf(0,start-48.0),start,distance) if start>0 else 1.0
		s.unfold = opening*(1.0-smoothstep(stop,stop+44.0,distance))
		s.flat = distance>=start and distance<=stop
		if o.distance_to(end)<start or o.distance_to(prev)>stop: return
		prev = o+d*maxf(start,o.distance_to(prev))
		end = o+d*minf(stop,o.distance_to(end))
	var half := r*(.97 if n==125 else 1.20)
	s.width = half*2.0*sqrt(s.power)
	for enemy in enemies.duplicate():
		if not _valid(enemy) or s.touched.has(enemy.body.get_instance_id()): continue
		var point: Vector2 = enemy.body.position
		var contact := Geometry2D.get_closest_point_to_segment(point,prev,end)
		var gap := point-contact
		# A round end cap would hit enemies already passed while edge-on.
		if n==126:
			if absf(gap.dot(d))>9.0+3.0*body_scale or absf(gap.dot(side))>half*body_scale+9.0: continue
		elif gap.length_squared()>(half*body_scale+9.0)**2: continue
		if m._flight_clip(contact,point).distance_squared_to(point)<=1.0: _strike(enemy)

func _mirror() -> void:
	var start := o
	var size := r*.36
	s.pos = g
	match n:
		132:
			for i in range(-1,2): _segment(o,o+d.rotated(i*.34)*reach)
			size = r*.66
		133:
			s.form = "ring"
			s.radius = r*2.8
			_disk(g,s.radius,1.1,0,r*1.95)
			return
		134:
			for i in range(-1,2):
				var source: Vector2 = m._flight_clip(o,o+side*r*1.8*i)
				_segment(source,source+d*reach)
			size *= .7
		135:
			var pivot := o.lerp(g,.5)+side*minf(reach*.095,r*.87)
			size = r*.60
			_segment(o,pivot)
			if Vector2(s.points[1]).is_equal_approx(pivot): _segment(pivot,g)
		136: _clipped_bar(g,side,minf(reach*.5,128)*area_scale)
		137:
			start = m._flight_clip(o,o+side*smoothstep(0,.14,t)*minf(reach*.10,r*1.02))
			size = r*.78
			_segment(start,g)
			if t<.14:
				s.dim = true
				return
		139:
			if not s.has("wake"):
				s.charge = minf(1.0,maxf(h.distance_to(o)/42.0,t/.72))
			if not s.has("path_dir") and s.charge<1.0:
				s.dim = true
				s.pos = o
				return
			if not s.has("wake"):
				s.wake = t
				m.try_pull(rt,s.family_cast,o)
			s.left = minf(s.left,.28)
			_segment(o,o+s.get_or_add("path_dir",o.direction_to(h) if h.distance_to(o)>=42 else d)*reach)
		140:
			if t<.36:
				s.dim = true
				for signum in [-1,1]: _segment(m._flight_clip(o,o+side*signum*72*(1-t/.36)),g)
				return
			_segment(o,o+d*reach)
		_: _segment(o,o+d*reach)
	if n==138:
		s.dim = t>.14 and t<.51
		if t-dt<.14: _sweep(size,.62)
		if t>=.51: _sweep(size,.62,1)
	else:
		var start_time := float(s.get("wake",.36 if n==140 else (.14 if n==137 else 0.0)))
		if t-dt<start_time+.18: _sweep(size,1.28 if n in [139,140] else (.86 if n==134 else 1.0))

func _guard() -> void:
	s.pos = h
	if n != 146 or moving:
		s.dir = face
	preload("res://scripts/skills/crystal_armor.gd").advance(m,s,apply)

func _needle() -> void:
	preload("res://scripts/skills/ether_needle.gd").advance(self)

func _orb() -> void:
	preload("res://scripts/skills/ether_orb.gd").advance(self)

func _thread() -> void:
	preload("res://scripts/skills/ether_thread.gd").advance(self)

func _heal(amount: float) -> float:
	return m.quality_heal(rt,amount,m.quality_context.get("heal",Callable()),s.family_cast)

func _potion() -> void:
	preload("res://scripts/skills/ether_support.gd").potion(self)

func _wind() -> void:
	preload("res://scripts/skills/ether_support.gd").wind(self)

extends RefCounted
## A cast snapshots its bearing. Only an embedded needle moves with its victim.
const TRAITS := preload("res://scripts/family_hit_traits.gd")
const SNARE_TIME := .58
const CROSS_DELAY := .12
const PULL_DELAY := .20
const FAN_STEP := .096

static func wounded(enemy: Dictionary) -> bool:
	var hp := float(enemy.get("hp",0.0))
	return hp>0.0 and hp<=float(enemy.get("max_hp",hp))*.5

static func advance(c) -> void:
	var s: Dictionary = c.s
	var n: int = c.n
	if s.phase==1:
		if not c._valid(c.target):
			s.finished = true
			return
		s.pos = c.target.body.position
		if c.t>=s.wake:
			if n==160: _tail(c,s.pos,"cross",.24)
			c._strike(c.target,.72 if n==160 else .63,1)
			s.finished = true
		return
	var speed: float = c.speed*(.69 if n==152 else 1.0)
	var dist: float = minf(c.reach,c.t*speed)
	if n==153 or (n==159 and s.radial):
		_fan(c,n==159)
		return
	if n==157:
		_shuttle(c,dist)
		return
	var at: Vector2 = c.o+c.d*dist
	var width: float = c.r*1.66 if n==154 else 6.0
	if n==155:
		var k: float = dist/c.reach
		at = c.o.lerp(c.g,k)+c.side*c.reach*.17*sin(k*PI)
	s.width = width*sqrt(s.power)
	var foe: Dictionary = c._fly(at,width)
	if foe.is_empty():
		s.finished = s.finished or dist>=c.reach
		return
	_contact(c,foe,false)

static func orbit_contact(c, first: bool) -> void:
	if first:
		_contact(c,c.target,true)
	elif c.t >= c.s.wake:
		if c.n == 160: _tail(c,c.s.pos,"cross",.24)
		c.s.finished = true

static func _contact(c, foe: Dictionary, orbit: bool) -> void:
	var s: Dictionary = c.s
	var n: int = c.n
	var follow_up := n==158 or (n==160 and wounded(foe))
	var hp_scale := 1.38 if n==152 else (.55 if n==158 else 1.0)
	if orbit and follow_up:
		# Keep the embedded/retract animation, but pay only one contact.
		hp_scale += .72 if n == 160 else .63
	var hit: bool = c._strike(foe,hp_scale)
	s.finished = true
	if not hit or not c._valid(foe): return
	if follow_up:
		s.target = foe
		s.pos = foe.body.position
		s.phase = 1
		s.wake = c.t+(PULL_DELAY if n==158 else CROSS_DELAY)
		s.finished = false
	elif n==156:
		if foe.get("boss",false) or foe.get("elite",false) or foe.get("expedition_elite",false): return
		if foe.get("control_immune",false) or foe.get("anchored",false) or foe.get("rewinding",false): return
		var before := float(foe.get("root_left",0.0))
		var duration: float = SNARE_TIME*c.m.stat_factor(c.rt,"control_time",s.family_cast)
		TRAITS.apply_duration(foe,"root",duration)
		if foe.root_left>maxf(before,SNARE_TIME): c.m.stat_trigger(c.rt,"control_time",s.family_cast)
		_tail(c,foe.body.position,"pin",duration)

static func _tail(c, at: Vector2, mark: String, duration: float) -> void:
	c.m._emit_fx(c.rt,"distill_hit",c.o,at,{"number":c.n,"ether_tail":duration,
		"radius":18.0,"dir":c.s.dir,"mark":mark})

# Each tip stops independently at a wall or a target. The close-range star
# shares one receipt across all spokes, unlike the five pellet fan.
static func _fan(c, radial: bool) -> void:
	var s: Dictionary = c.s
	var count := 8 if radial else 5
	var reach: float = c.reach*(.46 if radial else 1.0)
	var prev := clampf((c.t-c.dt)*c.speed,0.0,reach)
	var next := minf(c.t*c.speed,reach)
	for i in count:
		if s.has(i): continue
		var axis: Vector2 = c.d.rotated(i*TAU/count if radial else (i-2)*FAN_STEP)
		var a: Vector2 = c.o+axis*prev
		var b: Vector2 = c.o+axis*next
		var end: Vector2 = c.m._flight_clip(a,b)
		var foe: Dictionary = c._first(a,end,6.0 if radial else 4.0)
		if not foe.is_empty() and c._ground_allowed(c.m.quality_context,a,foe.body.position):
			s[i] = true
			c._strike(foe,.88 if radial else .31,0 if radial else i+1)
		elif end.distance_squared_to(b)>1.0:
			s[i] = true
		else:
			s.points.append(end)
	s.pos = c.o+c.d*next
	s.finished = next>=reach or s.points.is_empty()

# Sweep the narrow cross-section over the whole frame, including frame hitches.
static func _shuttle(c, dist: float) -> void:
	var s: Dictionary = c.s
	var last: Vector2 = s.pos
	var end: Vector2 = c.o+c.d*dist
	var head: Vector2 = c.m._flight_clip(last,end)
	var span: float = c.r*2.55
	s.pos = head
	s.points.append(c.m._flight_clip(head,head-c.side*span))
	s.points.append(c.m._flight_clip(head,head+c.side*span))
	for e in c.enemies.duplicate():
		if not c._valid(e): continue
		var p: Vector2 = e.body.position
		var anchor := Geometry2D.get_closest_point_to_segment(p,last,head)
		if anchor.distance_squared_to(p)>(span+9.0+3.0*c.body_scale)**2: continue
		var closest := anchor+Vector2(c.side)*clampf((p-anchor).dot(c.side),-span,span)
		if closest.distance_squared_to(p)>(9.0+3.0*c.body_scale)**2: continue
		if not c._ground_allowed(c.m.quality_context,anchor,p): continue
		if c.m._flight_clip(anchor,p).distance_squared_to(p)>1.0: continue
		c._strike(e,.81)
	s.finished = head.distance_squared_to(end)>1.0 or dist>=c.reach

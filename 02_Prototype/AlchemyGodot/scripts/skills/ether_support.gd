extends RefCounted
## Self-cast medicines share the manager's normal heal and movement receipts.
## A pool pulse is secondary, like a shard from the crystal guard.
const TRAITS := preload("res://scripts/family_hit_traits.gd")
const GUARD := preload("res://scripts/skills/crystal_armor.gd")


static func _pulse(c, amount: float) -> void:
	var s: Dictionary = c.s
	c._heal(amount)
	if s.generation != c.m._battle_generation:
		return
	s.pulse = c.t
	# Short doses may finish on this tick. Copy just the visual values.
	c.m._emit_fx(c.rt, "distill_hit", c.h, c.h, {
		"number":c.n, "dose":s.phase, "radius":c.r, "ether_tail":.42,
	})


static func _nearby(c, point: Vector2) -> void:
	var s: Dictionary = c.s
	if c.n == 186 and c.m.quality_runes == null:
		s.guard_hit = c.apply
	for e in c.enemies.duplicate():
		if not c._valid(e):
			continue
		var at: Vector2 = e.body.position
		if point.distance_squared_to(at) > c.r*c.r or not c._ground_allowed(c.m.quality_context, point, at):
			continue
		if c.n == 186:
			GUARD._damage(c.m, s, e, 2.0, point)
			continue
		if e.get("boss",false) or e.get("elite",false) or e.get("expedition_elite",false) or e.get("control_immune",false):
			continue
		if c.n == 184:
			c.m.quality_slow(c.rt, s.family_cast, e, .28, .47)
		elif not e.get("anchored",false) and not e.get("rewinding",false):
			if c.n == 183:
				var dir := point.direction_to(at)
				if dir.is_zero_approx(): dir = c.face.normalized()
				c.m.quality_move(c.rt, s.family_cast, e, dir*57, 57)
			else:
				var duration: float = .65*c.m.stat_factor(c.rt,"control_time",s.family_cast)
				if duration>maxf(.65,float(e.get("root_left",0))):
					c.m.stat_trigger(c.rt,"control_time",s.family_cast)
				TRAITS.apply_duration(e,"root",duration)


static func potion(c) -> void:
	var s: Dictionary = c.s
	var amount := float(c.rt.value("heal"))
	var t: float = c.t
	if c.n != 186:
		s.pos = c.h
	match c.n:
		182:
			s.height = 99.0*(1.0-smoothstep(.10,.52,t))
			if t < .52: return
			_pulse(c,amount*1.32)
		183,184:
			var count := 2 if c.n==183 else 5
			if c._next(.32 if c.n==183 else .14):
				_pulse(c,amount/count)
				if c.n == 184 or s.phase == 2:
					_nearby(c,c.h)
			if s.phase < count: return
		185:
			if s.phase == 0:
				s.phase = 1
				s.drop = c.o
				_pulse(c,amount*.5)
			if t >= .38:
				var speed := lerpf(370.0,900.0,smoothstep(.38,1.25,t))
				s.drop = Vector2(s.drop).move_toward(c.h,c.dt*speed)
			s.pos = s.drop
			if t < .38 or (c.h.distance_to(s.pos)>8 and s.left>0):
				c.m.offer_walk_bonus(.24,s)
				return
			s.phase = 2
			_pulse(c,amount*.59)
		186:
			# The pool's clock advances even when its owner steps out.
			var count := maxi(6,ceili(s.duration/.37))
			while s.phase < count and t >= s.phase*.36:
				s.phase += 1
				if c.h.distance_squared_to(s.pos) <= c.r*c.r and c._ground_allowed(c.m.quality_context,s.pos,c.h):
					_pulse(c,amount*1.28/6)
				if s.phase%2 == 1:
					s.thorns = t
					_nearby(c,s.pos)
				if s.generation != c.m._battle_generation: return
			return
		187:
			var missing := float(c.m.quality_context.get("missing_health",0))
			var stock := float(s.get("stock",amount))
			if missing <= 0: return
			var used := minf(stock,missing)
			_pulse(c,used)
			s.stock = stock-used
			if s.stock > .01: return
		188,189,190:
			var dose := amount/(3.0 if c.n==189 else 2.0)
			if s.phase==0:
				s.phase = 1
				_pulse(c,dose)
				return
			if c.n==188:
				if s.phase==2 or c.m.injury_count<=s.injury: return
				# A hit has already been paid. Extend normal hit protection
				# (0.55 s) without shortening stronger immunity from another cast.
				var field = c.m.quality_runes.field if c.m.quality_runes!=null else c.m.field
				if is_instance_valid(field) and "hurt_cooldown" in field:
					field.hurt_cooldown = maxf(field.hurt_cooldown,1.0)
				s.left = 1.0
				s.phase = 2
				_pulse(c,dose)
				return
			if c.n==189:
				if c.m.bolt_count<=s.bolts: return
				s.bolts += 1
				s.bolt_at = c.m.last_bolt
			else:
				if s.still < .34: return
				_nearby(c,c.h)
			s.phase += 1
			_pulse(c,dose)
			if c.n==189 and s.phase<3: return
		_: _pulse(c,amount)
	s.finished = true


static func wind(c) -> void:
	var s: Dictionary = c.s
	var gain := .28
	s.pos = c.h
	s.dir = c.face
	s.running = c.moving
	match c.n:
		192: gain = .56-.19*c.u
		193: gain = .42 if c.u<.36 or c.u>.6 else 0.0
		194: gain = .18
		195,198:
			if not c.moving and (c.n==195 or not s.has("started")):
				s.left += c.dt
				s.age -= c.dt
				s.dim = true
				s.thrust = 0.0
				return
			s.started = true
			if c.n==198: gain = .48-.36*c.u
		196:
			s.run = 0.0 if not c.moving or c.turned else float(s.get("run",0))+c.dt
			gain = .13+.32*minf(1.0,s.run/1.05)
		197:
			s.pos = c.o
			s.form = "field"
			gain = .42 if c.h.distance_to(c.o)<c.r else 0.0
		199,200:
			if s.phase==0 and ((c.n==199 and c.turned) or (c.n==200 and c.m.injury_count>s.injury)):
				s.phase = 1
				s.left = .88 if c.n==199 else 1.22
				s.gust_duration = s.left
			gain = .58 if s.phase>0 else (.13 if c.n==199 else 0.0)
	if gain > float(s.get("thrust",0.0))+.1:
		s.gust = s.elapsed
	s.thrust = gain
	s.dim = gain==0.0
	var result: Dictionary = c.m.quality_amount(c.rt,s.family_cast,gain*s.gain,1,1,"speed")
	c.m.offer_walk_bonus(result.total,s)
	if c.moving and result.total>0.0 and not s.get("paid",false):
		s.paid = true
		c.m.quality_receipt(c.rt,s.family_cast,result,result.total,1,"movement")
		c.m.resonance_event(c.rt,s.family_cast,"move",result.total)

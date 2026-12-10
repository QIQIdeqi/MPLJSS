extends RefCounted
## Both render paths read the live cast and sample the project's licensed PixelFX sheets.
## Impact plumes have their own short tail after combat releases the cast state.
const LAMP := "sk_sulfur_wick_lamp"
const SIEVE := "sk_roasting_sieve"
const WEIR := "sk_drip_weir"
const SIPHON := "sk_siphon_tube"
const REED := "sk_quartz_reed"
const ANVIL := "sk_calcite_anvil"
const BANDAGE := "sk_pulse_bandage"
const NEEDLE := "sk_dual_chamber_needle"
const SIEVE_RIM := [Vector2(-0.29, -0.50), Vector2(0.29, -0.50),
		Vector2(0.50, -0.22), Vector2(0.50, 0.20), Vector2(0.29, 0.50),
		Vector2(-0.29, 0.50), Vector2(-0.50, 0.20), Vector2(-0.50, -0.22)]

static func render(p, delta: float) -> bool:
	var s: Dictionary = p.state
	if p.id == NEEDLE and p.event_name == "flight" and s.get("rune_flight") == "bounce":
		if s.get("finished", false):
			return false
		_needle_flight(p, s.pos, s.direction)
		return true
	if p.event_name == "impact":
		p.peel_elapsed += delta
		var duration := 0.23 if p.id == SIEVE else 0.46
		var tail := clampf(float(p.peel_elapsed) / duration, 0.0, 1.0)
		if tail >= 1.0:
			return false
		_impact(p,tail)
		return true
	if p.event_name != "cast" or s.get("finished", false):
		return false
	var age := float(s.age)
	var at: Vector2 = s.pos
	var f: Vector2 = s.dir
	var side := f.orthogonal()
	match String(p.id):
		LAMP:
			var fall := clampf(age / 0.25, 0.0, 1.0)
			var lamp := Vector2(s.origin).lerp(at,fall)
			var lift := 18.0 + sin(PI * fall) * 41.0
			var flare := smoothstep(0.52, 0.84, fall)
			p.billboard("recipe_lamp_bowl", 0.36, lamp, lift, 32, 15, Color.WHITE, -0.27 * flare * signf(f.x))
			p.billboard("star_wick", 0.15 + fall * 0.57, lamp, lift + 13.0, 27.0 - 10.0 * flare, 26.0 + 13.0 * flare)
			p.billboard("star_coal", 0.38, lamp, lift + 7.0, 7.0 + 9.0 * flare, 10.0 + 7.0 * flare)
		SIEVE:
			draw_sieve(p, s.sieve_center, s.points, clampf(age / float(s.impact_at), 0.0, 1.0), false)
		WEIR:
			var beat := fposmod(age, 1.0)
			var breadth := 2.0 * float(s.radius)
			p.ground("water_jet", 0.25 + 0.30 * beat, at, 3.0, f * 178.0, side * breadth, Color(0.27,0.64,0.70,0.70))
			# Low opposing currents draw toward the middle before the crest breaks.
			for end: float in [-1.0,1.0]:
				var mouth := at + f * (83.0 * end)
				p.billboard("water_glass", 0.43, mouth, 7, 16, 18, Color(0.69,0.87,0.92,0.88))
				var converge := smoothstep(0.52, 1.0, beat)
				var flow := mouth.lerp(at, 0.12 + 0.69 * converge)
				p.ground("water_crest", 0.13 + 0.38 * beat, flow, 4.0, -f * end * 34, side * breadth * 0.83,
						Color(0.67,0.93,1.0,0.38 + 0.54 * converge))
		SIPHON:
			_tubes(p, s.points, clampf(age / 0.22, 0.0, 1.0))
		REED:
			var charge := clampf(age / 0.6, 0.0, 1.0)
			var tension := smoothstep(0.0, 0.88, charge)
			var hinge := at - f * 9.0
			var leaf: Vector3 = p._ground(f * 28.0) + Vector3.UP * lerpf(21.0, 4.0, tension)
			var middle: Vector3 = p._point(hinge, 3.0) + leaf * 0.5
			p.quad("crystal_mica", 0.40, middle, leaf, p._ground(side * 25.0), Color(0.72,0.81,0.93))
			p.quad("crystal_ray", 0.40, middle + Vector3.UP, leaf * 0.8, p._ground(side * 5.0), Color(0.91,0.95,1.0,0.43 + 0.57 * tension))
		ANVIL:
			var windup := smoothstep(0.0, 0.19, age)
			var swing := smoothstep(0.19, 0.32, age)
			var center := at + f * lerpf(-7.0 * windup, 32.0, swing)
			var scale := float(s.area_scale)
			var base := 3.0 + (1.0 - swing) * 4.0 * windup
			_crystal_block(p, center, f, base, 31 * scale, 24 * scale, 7.0)
			_crystal_block(p, center - f * 4.0, f, base + 7.0, 18 * scale, 15 * scale, 12.0)
			_crystal_block(p, center + f * 2.0, f, base + 19.0, 46 * scale, 26 * scale, 11.0)
			p.ground("crystal_ray", 0.48, center + f * 19 * scale, base + 30.0,
					side * 23 * scale, f * 4 * scale, Color(0.79,0.91,1.0,0.36 + 0.64 * windup))
		BANDAGE:
			var tighten := smoothstep(0.0, 1.82, age)
			for layer in 2:
				var height := 13.0 + 8.0 * layer
				var wrap := lerpf(31.0, 23.0, tighten)
				p.ground("aether_filament", 0.42, at, height, Vector2.RIGHT * wrap, Vector2.DOWN * 13,
						Color(0.82,0.68,0.95,0.8))
			var knot := at + Vector2(7,-1)
			p.billboard("aether_knot", 0.20 + 0.42 * tighten, knot, 17, 11 + 8 * tighten, 12 + 7 * tighten)
		NEEDLE:
			if int(s.step) == 0:
				_needle_flight(p, at, s.direction)
			else:
				var drop := ease(clampf(age / 0.16, 0.0, 1.0), 2.0)
				var flicker := 1.0 - smoothstep(2.74, 3.0, age)
				var bob := sin(age * 5.5) * 2.0
				p.ground("aether_dose", 0.32, at, 3, Vector2.RIGHT * 25, Vector2.DOWN * 18, Color(0.49,0.36,0.67,0.60 * flicker))
				p.billboard("distill_dew", 0.40, at, lerpf(24.0, 11.0 + bob, drop), 23, 29, Color(0.97,0.90,1.0,flicker))
	return true

static func _needle_flight(p, at: Vector2, direction: Vector2) -> void:
	if direction.is_zero_approx():
		direction = p.forward
	var side := direction.orthogonal()
	p.ground("aether_shuttle", 0.42, at + direction * 4.0, 18, direction * 44, side * 11)
	for offset: float in [-1.0, 1.0]:
		var chamber := at - direction * 10.0 + side * offset * 4.2
		p.ground("aether_shuttle", 0.37, chamber, 18, direction * 28, side * 8,
				Color(0.81,0.66,0.97) if offset < 0.0 else Color.WHITE)
		p.billboard("distill_dew", 0.42, chamber, 19, 9, 9)

# Tile the existing shatter frame on the anvil top and two visible faces.
static func _crystal_block(p, center: Vector2, f: Vector2, base: float, length: float, breadth: float, height: float) -> void:
	var along: Vector3 = p._ground(f * length)
	var across: Vector3 = p._ground(f.orthogonal() * breadth)
	var toward_camera: Vector3 = p._down().cross(p._axis())
	var mid: Vector3 = p._point(center, base + height * 0.5)
	var down := Vector3.DOWN * height
	p.quad("crystal_cube", 0.30, mid + along * 0.5 * signf(along.dot(toward_camera)), across, down, Color(0.52,0.66,0.84))
	p.quad("crystal_cube", 0.20, mid + across * 0.5 * signf(across.dot(toward_camera)), along, down, Color(0.55,0.63,0.74))
	p.quad("crystal_cube", 0.38, mid - down * 0.5, along, across, Color(0.84,0.90,0.98))

# A hand sieve assembled from the copper and metal PixelFX sheets. The empty
# apertures let the grains read against the ground as they leave the rim.
static func draw_sieve(p, center: Vector2, targets: Array, t: float, focused: bool) -> void:
	var kick := sin(PI * smoothstep(0.02, 0.62, t))
	var tilt := -0.17 + 0.39 * kick
	var right: Vector3 = p._axis()
	var down: Vector3 = p._down()
	var across := (right * cos(tilt) + down * sin(tilt)) * 46.0
	var depth := (down * cos(tilt) - right * sin(tilt)) * (25.0 - 11.0 * kick) + across * 0.10
	var pan: Vector3 = p._point(center, 85.0 + 5.0 * kick) + right * (8.0 * kick - 3.0)
	var opacity := 1.0 - smoothstep(0.65, 1.0, t)
	var brass := Color(0.89, 0.71, 0.53, opacity)
	var wire := Color(0.53, 0.47, 0.40, opacity)
	var shadow := Color(0.37, 0.30, 0.25, opacity)
	var facing := right.cross(down)
	var handle := across * 0.40 + depth * 0.15
	p.quad("star_copper", 0.25, pan - across * 0.48 - handle * 0.5 + down, handle, down * 5.5, shadow)
	p.quad("star_copper", 0.32, pan - across * 0.48 - handle * 0.5, handle, down * 3.0, brass)
	for i in range(-2, 3):
		p.quad("star_ribbon", 0.4, pan + across * i * 0.15, depth * 0.94, right * 1.6, wire)
	for i in range(-1, 2):
		p.quad("star_ribbon", 0.4, pan + depth * i * 0.24, across * 0.94, down * 1.5, wire)
	for i in SIEVE_RIM.size():
		var a: Vector2 = SIEVE_RIM[i]
		var b: Vector2 = SIEVE_RIM[(i + 1) % SIEVE_RIM.size()]
		var mid := (a + b) * 0.5
		var segment := across * (b.x - a.x) + depth * (b.y - a.y)
		var at := pan + across * mid.x + depth * mid.y
		if mid.y >= 0.0:
			p.quad("star_copper", 0.25, at + down * 2.7, segment, down * 5.4, shadow)
		var lip := Color(1.0, 0.86, 0.62, opacity) if mid.y > 0.25 else brass
		p.quad("star_copper", 0.36, at, segment + segment.normalized(), facing.cross(segment).normalized() * 2.8, lip)

	var flight := clampf((t - 0.24) / 0.76, 0.0, 1.0)
	for i in targets.size():
		var end: Vector2 = targets[i]
		var outlet := 0.0 if targets.size() == 1 else float(i) / (targets.size() - 1) - 0.5
		var mouth := pan + across * (outlet * 0.65) + depth * 0.28
		var contact: Vector3 = p._point(end, 18.0)
		var centerline := mouth.lerp(contact, flight)
		var grain := centerline + Vector3.UP * (flight * (1.0 - flight) * 42.0)
		var tangent := (contact - mouth + Vector3.UP * ((1.0 - 2.0 * flight) * 42.0)).normalized()
		var tail := tangent * (minf(30.0, mouth.distance_to(contact) * 0.38) * smoothstep(0.0, 0.45, flight))
		var normal := facing.cross(tangent)
		if flight > 0.0 and normal.length_squared() > 0.0001:
			normal = normal.normalized()
			p.quad("star_trace", 0.36 + flight * 0.35, grain - tail * 0.5, tail,
					normal * (6.5 if focused else 4.7), Color(1.0, 0.84, 0.46))
			var flame_axis := normal.cross(facing)
			var flame_length := 22.0 if focused else 15.0
			p.quad("star_coal", 0.33, grain - flame_axis * flame_length * 0.28,
					flame_axis * flame_length, normal * flame_length * 0.75)
		var size := 16.0 if focused else 11.0
		p.quad("roller_garnet", 0.28 + t * 0.42, grain, right * size, down * size)
		if flight > 0.0:
			p.quad("star_burn", 0.40, grain, right * size * 0.78, down * size * 0.64)

static func sieve_hit(p, at: Vector2, t: float, focused: bool) -> void:
	var size := 52.0 if focused else 36.0
	var tint := Color(1.0, 0.88, 0.62, 1.0 - smoothstep(0.42, 1.0, t))
	if t < 0.34:
		var hot := (1.0 - t / 0.34) * (13.0 if focused else 9.0)
		p.billboard("roller_garnet", 0.5, at, 18.0, hot, hot)
	p.billboard("star_spark", 0.06 + t * 0.8, at, 18.0 + 3.0 * t, size, size * 0.78, tint)

static func _tubes(p, points: Array, progress: float) -> void:
	if points.is_empty():
		return
	var left: Vector2 = points[0]
	if points.size() == 1:
		p.billboard("water_glass", 0.44, left, 16, 27, 33)
		p.billboard("water_bead", 0.38, left, 17 + 8 * progress, 16, 17)
		return
	var right: Vector2 = points[1]
	var middle := left.lerp(right, 0.5)
	for end: Vector2 in [left, right]:
		var half := middle - end
		p.quad("water_jet", 0.42, p._point(end + half * 0.5, 19), p._ground(half), Vector3.DOWN * 12 + p._ground(half.normalized().orthogonal() * 8), Color(0.32,0.67,0.73,0.77))
		p.billboard("water_glass", 0.44, end, 17, 18, 24)
		var flow := smoothstep(0.0, 1.0, progress)
		p.billboard("water_bead", 0.42, end.lerp(middle, flow), 20 + sin(flow * PI) * 4.0, 16, 18)

static func _impact(p, t: float) -> void:
	var at: Vector2 = p.aim
	var f: Vector2 = p.forward
	var side := f.orthogonal()
	var ink := Color(1,1,1,1.0 - smoothstep(0.67,1.0,t))
	var area := float(p.state.get("area_scale", 1.0))
	var frame := 0.16 + 0.70 * t
	match String(p.id):
		LAMP:
			p.billboard("star_spark", frame, at, 20, 36, 35, ink)
			p.billboard("star_impact", frame, at, 17 + 9 * t, 44.0 - 12.0 * t, 53, ink)
		SIEVE:
			sieve_hit(p, at, t, false)
		WEIR:
			var breadth := float(p.radius) * 2.0
			var sweep := ease(t, 0.43)
			for outward: float in [-1.0,1.0]:
				var offset := lerpf(18.0, 71.0, sweep)
				var crest := at + f * outward * offset
				p.ground("water_crest", 0.27 + sweep * 0.64, crest, 4.0, f * outward * 35.0, side * breadth, ink)
				# Upright foam keeps the moving edge readable even looking along its width.
				for lane: float in [-0.24,0.24]:
					var foam := crest + side * breadth * lane
					p.billboard("water_crown", 0.13 + 0.76 * sweep, foam, 8.0 + 5.0 * sin(PI * sweep),
							0.48 * breadth, 26.0 - 11.0 * sweep, ink)
		SIPHON:
			p.billboard("water_crown", frame, at, 13 + 9 * t, 48, 43, ink)
		REED:
			var shot := smoothstep(0.0, 0.22, t)
			var endpoint := at - f * (1.0 - shot) * 23.0 * area
			p.ground("crystal_splinter",frame,endpoint,10,f * 43 * area,side * 24 * area,ink)
			if t < 0.25:
				p.ground("crystal_ray", 0.42, endpoint - f * 14.0 * area, 10.0, f * 28.0 * area,
						side * 5.0 * area, Color(0.87,0.93,1.0,1.0 - t * 4.0))
		ANVIL:
			var front := at + f * ease(t, 0.4) * 32 * area
			p.ground("stone_fault", frame, front, 3, f * 62 * area, side * 48 * area, ink)
			for sign_value: float in [-1.0,1.0]:
				var shoulder := front + side * sign_value * area * (11.0 + 12.0 * t)
				p.billboard("crystal_settling_grit", frame, shoulder, 8.0 + 7.0 * sin(t * PI), 35 * area, 23 * area, ink)
		BANDAGE, NEEDLE:
			if p.state.get("effect") == "heal":
				p.billboard("distill_dew", 0.4, at, 8.0 + 26.0 * ease(t, 0.55), 12, 18, ink)
				p.billboard("aether_life", frame, at, 24 + t * 16, 28, 32, ink)
			else:
				p.ground("aether_filament", frame, at, 17, f * (43.0 - 26.0 * t), side * (8.0 - 4.0 * t), ink)
				p.billboard("aether_knot", frame, at, 18, 29, 27, ink)

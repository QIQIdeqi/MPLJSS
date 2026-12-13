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
			_wick_lamp(p, s.origin, at, clampf(age / float(s.impact_at), 0.0, 1.0))
		SIEVE:
			draw_sieve(p, s.sieve_center, s.points, clampf(age / float(s.impact_at), 0.0, 1.0), false)
		WEIR:
			var beat := fposmod(age, 1.0)
			var breadth := 2.0 * float(s.radius)
			# Shallow counter-currents span the whole 2.8-unit channel. Both
			# glass sluices draw inward before the combat clock sends a crest.
			var pressure := smoothstep(0.47, 1.0, beat)
			var edge := breadth * 0.5
			for end: float in [-1.0,1.0]:
				var mouth := at + f * (84.0 * end)
				p.ground("water_jet", beat, at + side * end * edge * 0.44, 2.0,
						-f * end * 179.2, side * breadth * 0.96, Color(0.24, 0.71, 0.74, 0.58))
				p.ground("water_jet", 0.30 + beat * 0.38, at + side * end * (edge - 4.0),
						3.0, f * end * 179.2, side * 12.0, Color(0.61, 0.94, 0.91, 0.42 + pressure * 0.3))
				p.quad("water_shutter", 0.2 + 0.36 * pressure, p._point(mouth, 6.0),
						p._ground(side * breadth), p._ground(f * 8.0) + Vector3.DOWN * 12,
						Color(0.47, 0.72, 0.79, 0.88))
				var flow := mouth.lerp(at, 0.07 + 0.78 * pressure)
				var bead := mouth.lerp(at, 0.07 + 0.87 * beat) + side * end * edge * 0.37
				p.billboard("mercury_bead", beat, bead, 7.0 + 4.5 * sin(beat * PI), 21, 20,
						Color(0.92, 1.0, 0.98, 0.94 * sin(beat * PI)))
				p.ground("water_crest", 0.13 + 0.38 * beat, flow, 4.0, -f * end * 32, side * breadth * 0.86,
						Color(0.67,0.93,1.0,0.38 + 0.54 * pressure))
				p.billboard("water_bead", 0.25 + 0.68 * beat, mouth, 12.0 + 11.0 * pressure,
						14.0 + pressure * 7.0, 19.0 + 5.0 * pressure)
		SIPHON:
			_tubes(p, s.points, clampf(age / 0.22, 0.0, 1.0))
		REED:
			_reed(p, at, f, clampf(age / float(s.impact_at), 0.0, 1.0), float(s.get("area_scale", 1.0)))
		ANVIL:
			var windup := smoothstep(0.0, 0.19, age)
			var swing := ease(clampf((age - 0.19) / 0.13, 0.0, 1.0), 1.85)
			var center := at + f * lerpf(-7.0 * windup, 32.0, swing)
			var scale := float(s.area_scale)
			var base := 3.0 + (1.0 - swing) * 8.0 * windup
			var raise := 0.12 + 0.88 * ease(windup, 0.52)
			_crystal_block(p, center, f, base, 35 * scale, 32 * scale, 8.0 * raise)
			_crystal_block(p, center - f * 4.0, f, base + 8.0 * raise, 18 * scale, 19 * scale, 14.0 * raise)
			_crystal_block(p, center + f * 2.0, f, base + 22.0 * raise, 51 * scale, 32 * scale, 13.0 * raise)
			var lip := center + f * 27.0 * scale
			p.ground("crystal_ray", 0.48, lip, base + 35.0 * raise,
					side * 34 * scale, f * 6 * scale, Color(0.79,0.91,1.0,0.36 + 0.64 * windup))
			for edge: float in [-1.0, 1.0]:
				var jet := center + side * edge * 13 * scale
				p.ground("crystal_ray", 0.16 + swing * 0.58, jet - f * (26.0 + 14.0 * swing),
						base + 26.0 * raise, f * (10.0 + 45.0 * swing), side * 9.0, Color(0.83,0.96,1,swing))
				p.billboard("crystal_settling_grit", windup * 0.32, jet, 9.0, 35.0, 28.0,
						Color(0.82,0.91,1.0,1.0 - swing))
		BANDAGE:
			_wrap(p, at, age)
		NEEDLE:
			if int(s.step) == 0:
				_needle_flight(p, at, s.direction)
			else:
				var drop := ease(clampf(age / 0.16, 0.0, 1.0), 2.0)
				var expiry := float(s.pickup_duration)
				var flicker := 1.0 - smoothstep(expiry - 0.26, expiry, age)
				var bob := sin(age * 5.5) * 2.5
				var height := lerpf(25.0, 12.0 + bob, drop) + sin(PI * drop) * 7.0
				var wink := fposmod(age, 0.91) / 0.91
				# A quiet vertical marker belongs to the pickup alone, never to a hit in flight.
				p.billboard("dew_halo", wink, at, 30, 22, 61, Color(0.94, 0.83, 1, 0.77 * drop * flicker))
				p.ground("aether_dose", 0.32 + bob * 0.07, at, 3, Vector2.RIGHT * 36, Vector2.DOWN * 24,
						Color(0.43,0.32,0.63,0.75 * flicker))
				p.billboard("distill_dew", 0.70 + 0.20 * drop, at, height, 30, 36, Color(0.32,0.20,0.48,flicker))
				p.billboard("distill_dew", 0.70 + 0.20 * drop, at, height, 24, 30, Color(0.97,0.90,1.0,flicker))
				if wink < 0.34:
					p.billboard("cast_glint", wink * 2.7, at, height + 4.0, 21.0, 21.0,
							Color(1.0, 0.93, 1.0, flicker * drop * (1.0 - wink / 0.34)))
	return true

static func _wrap(p, at: Vector2, age: float) -> void:
	# Lay a ribbon up the torso; compress it in two beats and bring the
	# travelling knot to the front. Only a heal receipt opens it.
	var lay := ease(clampf(age / 0.68, 0.0, 1.0), 0.61)
	var pulse := pow(0.5 - 0.5 * cos(age * TAU), 4.0)
	var radius := 22.0 - 8.0 * smoothstep(0.0, 1.88, age) + pulse
	var end := Vector3.ZERO
	for i in 12:
		var t := float(i) / 12.0
		var start := t * 1.52 * TAU + 3.68 + 0.31 * lay
		var u := minf((i + 1) / 12.0, lay)
		var stop := u * 1.52 * TAU + 3.68 + 0.31 * lay
		var a: Vector3 = p._point(at + Vector2(cos(start), sin(start) * 0.45) * radius, 9.0 + 15.0 * t)
		end = p._point(at + Vector2(cos(stop), sin(stop) * 0.45) * radius, 9.0 + 15.0 * u)
		var tint := Color(0.59, 0.42, 0.80, 0.57) if sin(start) < 0.0 else Color(0.91, 0.80, 1.0, 0.92)
		p.quad("aether_filament", fposmod(age + t, 1.0), (a + end) * 0.5,
				(end - a) * 1.06, Vector3.DOWN * (6.0 + 2.0 * pulse), tint)
		if u >= lay:
			break
	p.quad("aether_fulcrum", 0.19 + 0.43 * pulse, end, p._axis() * (19.0 + 4.0 * pulse), p._down() * 23.0)

static func _reed(p, at: Vector2, f: Vector2, t: float, scale: float) -> void:
	# One low quartz splint. Its leading edge stays pointed at the three
	# discharge paths as it compresses and lifts, without pivoting overhead.
	var plant := smoothstep(0.0, 0.20, t)
	var tension := smoothstep(0.12, 0.84, t)
	var lift := smoothstep(0.81, 1.0, t)
	var height := 5.0 + 7.0 * lift
	var side := f.orthogonal()
	var length := (26 + 26 * plant + 8 * tension) * scale
	var breadth := (36.0 + 10.0 * plant - 8.0 * tension) * scale
	var tint := Color(0.42, 0.59, 0.83).lerp(Color.WHITE, tension)
	tint.a = plant
	p.ground("stone_fault", 0.05 + t * 0.69, at, 1.0, side * 64.0 * scale, f * 55.0 * scale,
			Color(0.66, 0.82, 0.98, 1.0 - lift))
	p.ground("crystal_prism", 0.36, at, 1.5, side * (breadth + 5), -f * length,
			Color(0.21, 0.35, 0.57, plant * (1.0 - 0.7 * lift)))
	p.ground("crystal_prism", 0.18 + t * 0.39, at, height, side * breadth, -f * length, tint)
	var glint := at + f * length * lerpf(-0.27, 0.24, tension)
	p.billboard("cast_glint", 0.22 * (1.0 - tension), glint, height + 2, 36, 30,
			Color(0.86, 0.96, 1, tension))

static func _wick_lamp(p, origin: Vector2, target: Vector2, t: float) -> void:
	# At the apex the flame contracts into a single coal. Only the coal dives.
	var toss := ease(minf(t / 0.58, 1.0), 0.69)
	var gather := smoothstep(0.36, 0.65, t)
	var dive := ease(clampf((t - 0.58) / 0.42, 0.0, 1.0), 1.65)
	var lamp := origin.lerp(target, toss * 0.82)
	var height := 18.0 + 47.0 * sin(0.5 * PI * toss)
	var fade := Color(1, 1, 1, 1.0 - smoothstep(0.49, 0.76, t))
	var pitch := (0.33 - 0.68 * gather) * signf(target.x - origin.x)
	var rim := Color(0.36, 0.21, 0.17, fade.a)
	p.billboard("recipe_lamp_bowl", 0.36, lamp, height - 1.0, 39, 27, rim, pitch)
	p.billboard("recipe_lamp_bowl", 0.36, lamp, height, 36, 24, fade, pitch)
	for sign_value: float in [-1.0,1.0]:
		var lip: Vector3 = p._point(lamp, height + 14.0 + 5.0 * sin(gather * PI)) + p._axis() * sign_value * (10.0 - 9.0 * gather)
		p.quad("star_wick", 0.28 + t * 0.43, lip + p._down() * sign_value * pitch * 11.0, p._axis() * 23.0,
				p._down() * 23.0 + p._axis() * sign_value * 7.0, fade)
	p.billboard("star_wick", 0.15 + t * 0.57, lamp, height + 21.0 - gather * 10.0,
			41.0 - 21.0 * gather, 46.0 - 30.0 * gather, fade)
	var start: Vector3 = p._point(lamp, height + 10.0)
	var path: Vector3 = p._point(target, 18.0) - start
	var center := start + path * dive
	var right: Vector3 = p._axis()
	var down: Vector3 = p._down()
	var projected: Vector2 = p._flat(path) if p.canvas != null else Vector2(path.dot(right), path.dot(down))
	var screen_dir := projected.normalized()
	if screen_dir.is_zero_approx():
		screen_dir = Vector2.DOWN
	var along := right * screen_dir.x + down * screen_dir.y
	var across := down * screen_dir.x - right * screen_dir.y
	if dive > 0.0:
		p.quad("star_spark", dive, start, along * 45.0, across * 39.0)
	var size := 7.0 + 27.0 * gather
	# Use the complete tapered flame, including the transparent space above its tip.
	p.quad("star_wick", 0.19 + t * 0.62, center - along * size * 0.43,
			across * size * 1.52, along * size * 1.85)
	p.quad("roller_garnet", 0.33, center, right * size * 0.46, down * size * 0.55)
	p.quad("cast_glint", 0.04, center, right * size * 0.78, down * size * 0.78, Color(1, 0.87, 0.65, gather))

static func _lamp_impact(p, at: Vector2, t: float, ink: Color) -> void:
	# The old ground-slam crop loses the smoke at its top around cell 5.
	# Keep just the ground strike and let the full flame-pillar carry the rise.
	if t < 0.34:
		var strike := t / 0.34
		p.billboard("star_impact", 0.16 * strike, at, 14.0, 68.0, 35.0, Color(1, 1, 1, 1.0 - strike * strike))
	var lift := 1.0 - pow(1.0 - minf(t / 0.42, 1.0), 3.0)
	var height := 20.0 + lift * 40.0
	var width := 119.0 - 58.0 * smoothstep(0.21, 0.84, t)
	# The last 40 rows contain the oil pool. Retain the entire crest and
	# anchor the remaining plume at the victim's feet.
	var column: Texture2D = p._sheet("oil_column")
	var region: Rect2 = p._region(column, 0.16 + 0.80 * t)
	region.size.y *= 192.0 / 232.0
	p._textured_quad(column, region, p._point(at, 5) - p._down() * height * 0.43,
			p._axis() * width, p._down() * height, ink)
	for edge: float in [-1.0, 1.0]:
		var flank := Vector2.RIGHT * edge * (5.0 + lift * 8.0)
		var tongue := (25.0 + lift * 25.0) * (1.0 - smoothstep(0.38, 0.94, t))
		p.billboard("star_wick", 0.33 + t * 0.52 + edge * 0.11, at + flank, 7.0 + tongue * 0.28,
				tongue * 0.88, tongue, ink, edge * (0.66 - lift * 0.37))
	p.billboard("star_spark", t, at, 18, 57, 43, ink, -0.92)

static func _needle_flight(p, at: Vector2, direction: Vector2) -> void:
	if direction.is_zero_approx():
		direction = p.forward
	var side := direction.orthogonal()
	# The leading tip and two glass barrels travel as one object, including bounce legs.
	p.ground("aether_shuttle", 0.42, at + direction * 7.0, 18, direction * 52, side * 13)
	for offset: float in [-1.0, 1.0]:
		var chamber := at - direction * 9.0 + side * offset * 5.4
		p.ground("aether_filament", 0.16, chamber - direction * 20.0, 17.0,
				direction * 28, side * 3.2, Color(0.78, 0.59, 1.0, 0.46))
		p.ground("aether_shuttle", 0.37, chamber, 18, direction * 32, side * 10,
				Color(0.81,0.66,0.97) if offset < 0.0 else Color.WHITE)
		p.ground("aether_fulcrum", 0.32, chamber, 19, side * 12.0, direction * 22.0)
		p.billboard("distill_dew", 0.42, chamber, 20, 11, 11)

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
	var recoil := sin(PI * smoothstep(0.38, 0.93, t))
	var tilt := -0.17 + 0.43 * kick - 0.12 * recoil
	var right: Vector3 = p._axis()
	var down: Vector3 = p._down()
	var across := (right * cos(tilt) + down * sin(tilt)) * 53.0
	var depth := (down * cos(tilt) - right * sin(tilt)) * (29.0 - 12.0 * kick) + across * 0.10
	var pan: Vector3 = p._point(center, 79.0 + 10.0 * kick - 6.0 * recoil) + right * (10.0 * kick - 4.0)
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

	var flight := ease(clampf((t - 0.21) / 0.79, 0.0, 1.0), 1.42)
	# A single bed of hot coals lights the mesh just before it empties.
	p.quad("star_trace", 0.21 + 0.63 * t, pan, across * 0.81, depth * 0.82,
			Color(1.0, 0.64, 0.31, 0.73 * (1.0 - smoothstep(0.12, 0.52, t))))
	p.quad("star_spark", 0.04 + 0.68 * t, pan + depth * 0.32, across * 1.29, down * 35.0,
			Color(1.0, 0.94, 0.64, kick))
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
		var size := 21.0 if focused else 15.0
		p.quad("roller_garnet", 0.28 + t * 0.42, grain, right * size, down * size)
		if flight > 0.0:
			p.quad("star_burn", 0.40, grain, right * size * 0.78, down * size * 0.64)

static func sieve_hit(p, at: Vector2, t: float, focused: bool) -> void:
	var size := 62.0 if focused else 44.0
	var tint := Color(1.0, 0.88, 0.62, 1.0 - smoothstep(0.42, 1.0, t))
	if t < 0.34:
		var hot := (1.0 - t / 0.34) * (13.0 if focused else 9.0)
		p.billboard("roller_garnet", 0.5, at, 18.0, hot, hot)
	p.billboard("star_spark", 0.06 + t * 0.8, at, 18.0 + 3.0 * t, size, size * 0.78, tint, -1.26)
	p.billboard("star_impact", t * 0.34, at, 16.0, size * 0.82, size * 0.65, tint)

static func _tubes(p, points: Array, progress: float) -> void:
	if points.is_empty():
		return
	var left: Vector2 = points[0]
	var siphon := smoothstep(0.1, 1.0, progress)
	if points.size() == 1:
		# One end only. Water pulls vertically into the stopper without a fake link.
		p.billboard("water_glass", 0.14 + 0.71 * progress, left, 45.0 - 10.0 * siphon, 27, 33, Color.WHITE, PI)
		p.billboard("mercury_bead", progress, left, 12 + 11 * siphon, 31.0 - 13.0 * siphon, 29.0, Color.WHITE)
		return
	var right: Vector2 = points[1]
	var middle := left.lerp(right, 0.5)
	var rise := clampf(left.distance_to(right) * 0.18, 10.0, 34.0)
	for end: Vector2 in [left, right]:
		var half := middle - end
		# Bend the two halves over the same mid-point. Each bead follows the
		# raised pipe and crosses the elbow before the actual pull.
		var mouth: Vector3 = p._point(end, 18)
		var elbow: Vector3 = p._point(end + half * 0.38, 18 + rise * 0.89)
		var joint: Vector3 = p._point(middle, 18 + rise)
		var a := mouth
		for b: Vector3 in [elbow, joint]:
			var axis := b - a
			var cross_axis: Vector3 = p._axis().cross(p._down()).cross(axis).normalized()
			p.quad("water_shutter", 0.35, a.lerp(b, 0.5), axis, cross_axis * 8.0, Color(0.44, 0.75, 0.82, 0.79))
			p.quad("water_jet", progress, a.lerp(b, 0.5), axis, cross_axis * 11.0, Color(0.87,1.0,1.0,0.93))
			a = b
		p.billboard("water_glass", 0.18 + progress * 0.65, end, 17, 20, 27)
		var bead := mouth.lerp(elbow, 2.0 * siphon) if siphon < 0.5 else elbow.lerp(joint, 2.0 * siphon - 1.0)
		p.quad("water_bead", 0.17 + progress * 0.62, bead, p._axis() * 16.0, p._down() * 18.0)
	p.billboard("mercury_bead", progress, middle, 18.0 + rise, 19.0 + 18.0 * siphon, 18.0 + 17.0 * siphon)

static func _impact(p, t: float) -> void:
	var at: Vector2 = p.aim
	var f: Vector2 = p.forward
	var side := f.orthogonal()
	var ink := Color(1,1,1,1.0 - smoothstep(0.67,1.0,t))
	var area := float(p.state.get("area_scale", 1.0))
	var frame := 0.16 + 0.70 * t
	match String(p.id):
		LAMP:
			_lamp_impact(p, at, t, ink)
		SIEVE:
			sieve_hit(p, at, t, false)
		WEIR:
			var breadth := float(p.radius) * 2.0
			var sweep := ease(t, 0.43)
			p.ground("water_crown", frame, at, 2.0, f * 179.2, side * breadth, ink)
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
			var ends: Array = p.state.get("points", [])
			var rise := clampf(Vector2(ends[0]).distance_to(ends[1]) * 0.18, 10.0, 34.0) if ends.size() >= 2 else 10.0
			var drop := smoothstep(0.0, 0.36, t)
			p.billboard("mercury_bead", t, at, 9.0 + (9.0 + rise) * (1.0 - drop),
					36.0, 35.0, Color(1, 1, 1, 1.0 - drop))
			p.billboard("water_crown", frame, at, 13 + 9 * t, 56, 43, ink)
		REED:
			# Each of the three rays starts on the same reed, including enlarged casts.
			var root: Vector2 = p.source
			var shot := ease(minf(t / 0.25, 1.0), 0.67)
			var head := root.lerp(at, shot)
			if t < 0.34:
				# Thin flash on the combat tick, followed by the three released
				# chips on that same horizontal plane. No falling slab.
				var tail := root.lerp(at, smoothstep(0.02, 0.34, t))
				var fade := 1.0 - smoothstep(0.21, 0.34, t)
				p.ground("skate_shard", 0.18 + 1.68 * t, tail.lerp(at, 0.5),
						12.0, at - tail, side * 32 * area, Color(0.87, 0.94, 1.0, fade))
				p.ground("crystal_prism", 0.57 + t, head - f * (6.0 * area),
						12.0, side * 18 * area, -f * 37 * area, Color(1, 1, 1, fade))
			if t > 0.21:
				var spray := (t - 0.21) / 0.79
				p.billboard("crystal_splinter", 0.14 + 0.84 * spray,
						at, 10.0 - 5.0 * spray, 32 * area, 25 * area, ink)
		ANVIL:
			var front := at + f * ease(t, 0.4) * 32 * area
			p.ground("stone_fault", 0.40 + 0.57 * t, front, 3, f * 62 * area, side * 90 * area, ink)
			p.quad("crystal_jaws", 0.16 + 0.83 * t, p._point(front, 12.0), p._ground(side * 92.0 * area),
					Vector3.DOWN * 30.0 - p._ground(f * 16.0), ink)
			p.billboard("frost_petals", frame, front, 19.0, 98 * area, 77 * area, ink)
			for sign_value: float in [-1.0,1.0]:
				var shoulder := front + side * sign_value * area * (11.0 + 12.0 * t)
				p.billboard("crystal_settling_grit", frame, shoulder, 8.0 + 7.0 * sin(t * PI), 35 * area, 23 * area, ink)
		BANDAGE, NEEDLE:
			if p.state.get("effect") == "heal":
				# The shared restore receipt already draws the rising life spark.
				if p.id == BANDAGE:
					p.billboard("mana_release", t, at, 21.0, 65.0, 60.0, ink)
				p.billboard("distill_dew", 0.4, at, 8.0 + 26.0 * ease(t, 0.55), 12, 18, ink)
			else:
				p.ground("aether_filament", frame, at, 17, f * (43.0 - 26.0 * t), side * (8.0 - 4.0 * t), ink)
				p.billboard("aether_knot", frame, at, 18, 29, 27, ink)

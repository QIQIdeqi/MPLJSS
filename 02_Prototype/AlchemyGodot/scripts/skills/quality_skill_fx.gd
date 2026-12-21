extends RefCounted
## Both render paths read the live cast and sample the project's licensed PixelFX sheets.
## Impact plumes have their own short tail after combat releases the cast state.
const SPARK := "sk_roasting_sieve"
const SIPHON := "sk_siphon_tube"
const REED := "sk_quartz_reed"
const ANVIL := "sk_calcite_anvil"
const BANDAGE := "sk_pulse_bandage"
const NEEDLE := "sk_dual_chamber_needle"

static func render(p, delta: float) -> bool:
	var s: Dictionary = p.state
	if p.id == NEEDLE and p.event_name == "flight" and s.get("rune_flight") == "bounce":
		if s.get("finished", false):
			return false
		_needle_flight(p, s.pos, s.direction, p.source.distance_to(s.pos), true)
		return true
	if p.event_name == "impact":
		p.peel_elapsed += delta
		var duration := 0.20 if p.id == SPARK else 0.46
		if p.id == REED:
			duration = 0.16
		elif p.id == NEEDLE:
			duration = 0.31 if s.get("effect") == "heal" else 0.23
		elif p.id == ANVIL:
			duration = 0.26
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
	match String(p.id):
		SPARK:
			draw_spark(p, s.leg_start, s.goal, s.phase, s.step, false)
		SIPHON:
			_tubes(p, s.points, clampf(age / 0.22, 0.0, 1.0))
		REED:
			_reed(p, at, f, clampf(age / float(s.impact_at), 0.0, 1.0), float(s.get("area_scale", 1.0)))
		ANVIL:
			_anvil(p, at, f, float(s.area_scale), age, false)
		BANDAGE:
			_wrap(p, at, age)
		NEEDLE:
			if int(s.step) == 0:
				_needle_flight(p, at, s.direction, s.travel)
			else:
				_needle_return(p, s)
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

# Keep just the faceted stone in the middle of the PixelFX ice-crystal
# frame. The full frame includes clipped neighbouring specks and a glow.
static func _quartz(p, at: Vector2, f: Vector2, height: float, length: float, width: float, tint: Color) -> void:
	var tex: Texture2D = p.PALETTE.texture_for(p._sheet("crystal_prism"), p.state.get("host", p.id))
	var cell: Rect2 = p._region(tex, 0.42)
	var crop := Rect2(cell.position + Vector2(11, 9), Vector2(20, 33))
	p._textured_quad(tex, crop, p._point(at, height), p._ground(f.orthogonal() * width),
			p._ground(-f * length), tint)

# Leave the rim along its tangent and arrive at the locked point with no lateral motion.
static func orbit_point(state: Dictionary, target: Vector2, t: float) -> Vector2:
	var start: Vector2 = state.orbit_from
	var tangent: Vector2 = state.orbit_tangent
	var bend := start + tangent * minf(52.0, start.distance_to(target) * 0.5)
	return start.bezier_interpolate(bend, target, target, t)

static func orbit_drop_height(t: float) -> float:
	return 24.0 + 24.0 * sin(PI * t) - 21.0 * t * t * t

const QUARTZ_PLANT := 0.21
const QUARTZ_LAUNCH := 24.0
const QUARTZ_HEIGHT := 24.0

static func _reed(p, at: Vector2, f: Vector2, t: float, scale: float) -> void:
	if p.state.get("circling", false):
		return
	# The folded sides belong to one stone. Split the facets at its hinge
	# before releasing them along the same three rays as combat.
	var plant := smoothstep(0.0, QUARTZ_PLANT, t)
	var charge := smoothstep(0.15, 0.82, t)
	var spring := smoothstep(0.61, 1.0, t)
	var length := (17.0 + 30.0 * plant - 9.0 * charge) * scale
	var width := (30.0 - 14.0 * spring) * scale
	var height := lerpf(4.0, QUARTZ_HEIGHT, spring) + 12.0 * (1.0 - plant)
	var reach := QUARTZ_LAUNCH * spring * spring * scale
	var tint := Color(0.50, 0.66, 0.93).lerp(Color(0.85, 0.96, 1.0), charge)
	tint.a = smoothstep(0.0, 0.10, t)
	if p.state.has("orbit_from") and t < QUARTZ_PLANT:
		at = orbit_point(p.state, at, t / QUARTZ_PLANT)
		f = Vector2(p.state.orbit_tangent).slerp(f, plant)
		length = lerpf(33.0, length, plant)
		width = lerpf(16.0, width, plant)
		height = lerpf(QUARTZ_HEIGHT, height, plant)
		tint = Color.WHITE.lerp(Color(tint, 1.0), plant)
	_quartz(p, at, f, 0.5, length + 6.0, 24 * scale, Color(0.17, 0.25, 0.44, plant * (0.70 - 0.51 * spring)))
	if spring > 0.0:
		for sign_value: float in [-1.0, 1.0]:
			var axis := f.rotated(sign_value * 0.40 * spring)
			_quartz(p, at + axis * reach, axis, height, length, 16 * scale,
					Color(0.54 + 0.21 * spring, 0.86, 1.0, spring))
	_quartz(p, at + f * reach, f, height, length, width, tint)
	var glint := at + f * length * lerpf(-0.25, 0.27, charge)
	p.billboard("cast_glint", 0.24 * (1.0 - charge), glint, height + 3, 30, 26,
			Color(0.89, 0.98, 1, charge * (1.0 - spring)))

static func _quartz_flight(p, origin: Vector2, at: Vector2, f: Vector2, t: float, scale: float) -> void:
	var flight := ease(t, 0.62)
	var fade := 1.0 - smoothstep(0.57, 1.0, t)
	var start := origin + f * QUARTZ_LAUNCH * scale
	var height := lerpf(QUARTZ_HEIGHT, 13.0, flight * flight)
	var head := start.lerp(at, flight)
	var tail := start.lerp(head, smoothstep(0.05, 0.96, t))
	var axis := head - tail
	var mid := tail.lerp(head, 0.5)
	var wing := f.orthogonal() * (4.8 * scale)
	var rim := PackedVector2Array([tail, mid - wing, head, mid + wing])
	p.ground_clipped("crystal_ray", flight * 0.61, mid, height, axis, wing * 2.0, rim,
			Color(0.80, 0.93, 1.0, 0.76 * fade))
	_quartz(p, head, f, height, (38.0 - 9.0 * flight) * scale, (16.0 - 3.0 * flight) * scale,
			Color(1.0, 1.0, 1.0, fade))

# Keep the PixelFX filament continuous at oblique camera angles. The mesh
# follows a centre line in combat space and keeps its thickness on screen.
static func _thread(p, path: PackedVector3Array, width: float, tint: Color, phase: float) -> void:
	var tex: Texture2D = p._sheet("aether_filament")
	var cell: Rect2 = p._region(tex, fposmod(phase, 1.0))
	var right: Vector3 = p._axis()
	var down: Vector3 = p._down()
	var points := PackedVector2Array()
	var heights := PackedFloat32Array()
	var coords := PackedVector2Array()
	var faces := PackedInt32Array()
	var last := path.size() - 1
	for i in last + 1:
		var u := float(i) / last
		var tangent := path[mini(last,i+1)] - path[maxi(i-1,0)]
		var screen: Vector2 = p._flat(tangent) if p.canvas else Vector2(tangent.dot(right), tangent.dot(down))
		var normal := (down * screen.x - right * screen.y).normalized()
		var half := width * (0.28 + 0.72 * sin(PI * u)) * (1.0 - smoothstep(0.72, 1.0, u))
		for edge in 2:
			var v := path[i] + normal * half * (edge * 2 - 1)
			points.append(Vector2(v.x, v.z))
			heights.append(v.y)
			coords.append(cell.position + cell.size * Vector2(0.06 + u * 0.87, 0.09 + edge * 0.82))
		if i < last:
			var j := 2 * i
			faces.append_array(PackedInt32Array([j,j+2,j+1,j+1,j+2,j+3]))
	p._draw_clipped(tex, points, coords, faces, heights, tint)


static func _needle_flight(p, at: Vector2, f: Vector2, travel: float, echo := false) -> void:
	if f.is_zero_approx():
		f = Vector2.RIGHT
	var wing := f.orthogonal()
	var size := 0.65 if echo else 1.0
	var length := minf(maxf(travel - 14.0, 0.0), 122.0 * size)
	var shaft := minf(57.0 * size, travel + 18.0)
	var center := at - f * shaft * 0.36
	var turn := travel / 19.0
	for sign_value: float in [-1.0, 1.0]:
		var tint := Color(0.76,0.46,1.0) if sign_value < 0 else Color(1.0,0.91,1.0)
		var path := PackedVector3Array()
		if length > 3.0:
			for i in 17:
				var u := i / 16.0
				var angle := turn - length * u / 14.0
				var twist := sign_value * size * (3.0 + 9.0 * sin(u * PI)) * smoothstep(0.0, 66.0, travel)
				var pos := at - f * (length * u) + wing * (cos(angle) * twist)
				path.append(Vector3(pos.x, 22.0 + sin(angle) * twist, pos.y))
			_thread(p, path, 6.5 * size, tint, travel / 154.0)
		var chamber := center - f * shaft * 0.17 + wing * (cos(turn) * 6.0 * size * sign_value)
		var z := 22.0 + sin(turn) * 6.0 * size * sign_value
		p.ground("aether_shuttle", 0.39, chamber, z, f * shaft * 0.77, wing * 19.0 * size, tint)
		p.ground("aether_fulcrum", 0.32, chamber, z, wing * 17.0 * size, f * 30.0 * size, tint)
	p.ground("aether_shuttle", 0.42, center, 22, f * shaft, wing * 15.0 * size)
	p.billboard("cast_glint", 0.16, at, 22, 28.0 * size, 26.0 * size, Color(1,0.88,1,0.85))


static func _needle_return(p, s: Dictionary) -> void:
	var at: Vector2 = s.pos
	var f: Vector2 = s.direction
	var side := f.orthogonal()
	var spread := smoothstep(0.0, float(s.open_time), float(s.age))
	var fold := smoothstep(0.0, 46.0, float(s.remaining))
	var width := float(s.radius) * spread * (0.15 + 0.85 * fold)
	var trail := minf(89.0, float(s.travel)) * fold
	var phase := float(s.age) * 2.0
	for hand: float in [-1.0, 1.0]:
		var tint := Color(0.79,0.54,1.0) if hand < 0 else Color(1.0,0.89,1.0)
		var tip := at + side * hand * width
		if width > 1.0:
			var stream := PackedVector3Array()
			# The two shoulders of the returning wave sit over the swept lane.
			for i in 17:
				var u := i / 16.0
				var curl := sin(u * PI)
				var twist := cos(u * 2.5 + 0.25 * sin(phase * TAU) * curl)
				var point := at + side * hand * width * twist - f * (trail * u + 0.28 * width * curl)
				stream.append(Vector3(point.x, 22.0 + curl * (8.0 + hand * 9.0), point.y))
			_thread(p, stream, 8.0, Color(tint,0.82), phase)
			var edge := PackedVector3Array()
			for i in 9:
				var u := i / 8.0
				var point := at.lerp(tip, u) + f * (width * 0.17 * sin(PI * u))
				edge.append(Vector3(point.x, 22.0 + 4.0 * sin(PI*u), point.y))
			_thread(p, edge, 6.0, tint, phase)
		var axis := f.rotated(hand * (1.0 - spread) * PI * 0.5)
		p.ground("aether_fulcrum", 0.22 + spread * 0.34, tip, 22.0,
				axis.orthogonal() * 21.0, axis * 37.0, tint)
		p.billboard("cast_glint", 0.12, tip, 22.0, 29.0, 29.0, Color(tint, 0.9))
	p.billboard("aether_knot", 0.04, at, 22.0, 50.0, 50.0, Color(0.91,0.65,1.0,0.68))
	p.billboard("distill_dew", 0.25, at, 22.0, 22.0, 25.0)

# A single upright crystal slab. Only the clean, unbroken front of the
# PixelFX cube is used; its baked ground line never appears along a seam.
static func _wall_face(p, center: Vector3, across: Vector3, down: Vector3, tint: Color, phase: float) -> void:
	var tex: Texture2D = p.PALETTE.texture_for(p._sheet("crystal_cube"), p.id)
	var cell: Rect2 = p._region(tex, phase)
	var glass := Rect2(cell.position + Vector2(3, 8), Vector2(29, 27))
	p._textured_quad(tex, glass, center, across, down, tint)

static func _anvil(p, at: Vector2, f: Vector2, scale: float, age: float, hit: bool) -> void:
	# Both halves use the same contact pose, exactly half a tile forward.
	var lift := 1.0 if hit else smoothstep(0.0, 0.17, age)
	var shove := 1.0 if hit else ease(clampf((age - 0.18) / 0.14, 0.0, 1.0), 2.0)
	var settle := smoothstep(0.20, 0.98, age) if hit else 0.0
	var alpha := lift * (1.0 - smoothstep(0.45, 1.0, settle))
	var recoil := 9.0 * sin(PI * minf(1.0, age * 1.8)) if hit else 0.0
	var center := at + f * (recoil if hit else lerpf(-5.0 * lift, 32.0, shove))
	var side := f.orthogonal()
	var front: Vector3 = p._ground(f)
	var tangent: Vector3 = p._ground(side)
	var eye: Vector3 = p._down().cross(p._axis())
	var depth := 13.0 * scale
	var span := 42.0 * scale
	var lean := lerpf(-5.0, 4.0, shove) * lift
	var rise := (Vector3.UP * 47.0 + front * lean) * lift * (1.0 - settle)
	var root: Vector3 = p._point(center, -2.0)
	var phase := 0.05 + 0.26 * shove
	var jet := (1.0 - smoothstep(0.06, 0.61, age)) if hit else shove
	p.ground("stone_fault", 0.10 + 0.42 * lift + 0.4 * settle, center, 0.2, side * 103 * scale,
			f * 23.0, Color(0.48, 0.60, 0.76, alpha))
	# At grazing angles the viewer sees both ridges. Cull by the normal
	# of each individual beveled face, not the slab's overall direction.
	for flank: float in [-1.0, 1.0]:
		var edge := root + tangent * flank * span
		for sign_value: float in [-1.0, 1.0]:
			var facing := (front - Vector3.UP * (lean / 47.0)) * sign_value
			if eye.dot(facing * span + tangent * flank * (1.09 * depth)) <= 0.0:
				continue
			var ridge := root + front * sign_value * depth * 1.65
			var rim := edge + front * sign_value * depth * 0.56
			var shade := Color(0.82, 0.92, 1, alpha) if flank * sign_value < 0.0 else Color(0.48, 0.66, 0.94, alpha)
			_wall_face(p, ridge.lerp(rim, 0.5) + rise * 0.5, rim - ridge, -rise, shade, phase)
		if eye.dot(tangent) * flank > 0.0:
			_wall_face(p, edge + rise * 0.5, front * depth * 1.12, -rise,
					Color(0.41, 0.53, 0.78, alpha), phase)
		if jet > 0.01:
			var foot := center + side * span * 0.86 * flank
			p.ground("crystal_ray", 0.22 + 0.45 * jet, foot - f * 14.0, 1.5, f * (33.0 + jet * 20.0),
					side * 6.5, Color(0.81, 0.92, 1, jet))
	# A chamfered cap, tapered to the thickness of each shoulder.
	var top := root + rise
	var cover: Texture2D = p._sheet("crystal_cube")
	var cell: Rect2 = p._region(cover, phase)
	var corners := PackedVector2Array()
	var uv := PackedVector2Array()
	var heights := PackedFloat32Array()
	for rel: Vector2 in [Vector2(-1,-0.56), Vector2(0,-1.65), Vector2(1,-0.56),
			Vector2(1,0.56), Vector2(0,1.65), Vector2(-1,0.56)]:
		var corner := top + tangent * rel.x * span + front * rel.y * depth
		corners.append(Vector2(corner.x, corner.z))
		# _draw_clipped restores ground elevation at each vertex.
		heights.append(corner.y - p._point(corners[-1]).y)
		uv.append(cell.position + Vector2(17 + 13 * rel.x, 21 + 7.0 * rel.y))
	p._draw_clipped(cover, corners, uv, PackedInt32Array([0,1,5, 5,1,4, 1,2,4, 4,2,3]),
			heights, Color(0.69 + 0.20 * jet, 0.83 + 0.14 * jet, 1, alpha))
	if jet > 0.01:
		p.quad("crystal_ray", 0.32 + 0.12 * jet, top, tangent * span * 2.0, front * 8.0, Color(1, 1, 1, jet))

# A single compact ember skips along a curved trail. Sample the same leg and
# arrival time as combat, including the high return arc on an isolated foe.
static func draw_spark(p, start: Vector2, goal: Vector2, t: float, hop: int, focused: bool) -> void:
	var right: Vector3 = p._axis()
	var down: Vector3 = p._down()
	var a: Vector3 = p._point(start, 18.0)
	var b: Vector3 = p._point(goal, 18.0)
	var distance := start.distance_to(goal)
	var close := 1.0 - smoothstep(16.0, 64.0, distance)
	var lift := lerpf(19.0 + minf(distance * 0.10, 18.0), 47.0, close)
	var curl := right * (13.0 if hop % 2 else -13.0) * close
	if focused:
		lift = 11.0
	var center := a.lerp(b, t) + Vector3.UP * (lift * 4.0 * t * (1.0 - t)) + curl * sin(TAU * t)
	var previous := center
	var strength := 1.34 if focused else 1.0 + 0.055 * hop
	# At the hand-off the new leg has zero length. Its impact owns the
	# flash until the actual arc supplies a projected direction.
	var direction := Vector2.ZERO
	var sweep := minf(t, clampf(60.0 / maxf(distance, 1.0), 0.18, 0.52))
	for i in 4:
		var u := t - sweep * (i + 1) * 0.25
		var behind := a.lerp(b, u) + Vector3.UP * (lift * 4.0 * u * (1.0 - u)) + curl * sin(TAU * u)
		var delta := previous - behind
		var flat: Vector2 = p._flat(delta) if p.canvas != null else Vector2(delta.dot(right), delta.dot(down))
		if flat.length_squared() > 0.01:
			var facing := flat.normalized()
			if i == 0:
				direction = facing
			var width := (down * facing.x - right * facing.y) * (8.5 - 1.85 * i) * strength
			p.quad("star_trace", 0.19 + 0.38 * t, previous.lerp(behind, 0.5),
					delta * 1.13, width, Color(1, 0.78 - i * 0.09, 0.44, 0.90 - i * 0.20))
		previous = behind
	var size := (40.0 + 6.0 * sin(PI * t)) * strength
	if not direction.is_zero_approx():
		var along := right * direction.x + down * direction.y
		var across := down * direction.x - right * direction.y
		p.quad("star_coal", 0.19 + 0.46 * t, center - along * size * 0.13,
				along * size, across * size * 0.61)
	p.quad("cast_glint", 0.05 + 0.12 * t, center, right * size * 0.84, down * size * 0.84,
			Color(1.0, 0.92, 0.65, 0.77))

static func spark_hit(p, at: Vector2, t: float, final_hit: bool) -> void:
	# A hit has no travel of its own. Only the next live leg draws a tail.
	var size := (84.0 if final_hit else 51.0) * (1.0 - 0.34 * smoothstep(0.28, 1.0, t))
	var glow := Color(1.0, 0.94, 0.74, 1.0 - smoothstep(0.28, 1.0, t))
	p.billboard("cast_glint", t * 0.77, at, 18.0, size, size, glow)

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
		SPARK:
			spark_hit(p, at, t, p.state.get("effect") == "final")
		SIPHON:
			var ends: Array = p.state.get("points", [])
			var rise := clampf(Vector2(ends[0]).distance_to(ends[1]) * 0.18, 10.0, 34.0) if ends.size() >= 2 else 10.0
			var drop := smoothstep(0.0, 0.36, t)
			p.billboard("mercury_bead", t, at, 9.0 + (9.0 + rise) * (1.0 - drop),
					36.0, 35.0, Color(1, 1, 1, 1.0 - drop))
			p.billboard("water_crown", frame, at, 13 + 9 * t, 56, 43, ink)
		REED:
			_quartz_flight(p, p.source, at, f, t, area)
		ANVIL:
			_anvil(p, at, f, area, t, true)
		BANDAGE, NEEDLE:
			if p.state.get("effect") == "heal":
				# The shared restore receipt already draws the rising life spark.
				if p.id == BANDAGE:
					p.billboard("mana_release", t, at, 21.0, 65.0, 60.0, ink)
					p.billboard("distill_dew", 0.4, at, 8.0 + 26.0 * ease(t, 0.55), 12, 18, ink)
				else:
					p.billboard("cast_glint", t, at, 18.0, 62.0, 58.0, ink)
			elif p.state.get("effect") == "open":
				p.billboard("cast_glint", t, at, 22.0, 108.0, 84.0, ink)
				p.billboard("aether_knot", t, at, 22, 64, 56, ink)
			else:
				p.ground("aether_filament", frame, at, 17, f * (43.0 - 26.0 * t), side * (8.0 - 4.0 * t), ink)
				p.billboard("aether_knot", frame, at, 18, 29, 27, ink)

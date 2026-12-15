extends RefCounted
## One shared field effect per cast. The first release frame is the combat hit.
## Scenery stays at the snapshot. Only recalled material follows the player.

const FLAME := Color("#ffaf66")
const FOAM := Color("#c0fff5")
const QUARTZ := Color("#c8e5ff")
const LILAC := Color("#efbcff")
const FROST := preload("res://art/vfx/family/crystal/frost_nova.png")


static func render(p, delta: float) -> bool:
	if p.state.get("finished", false):
		return false
	var event := String(p.event_name)
	var winding := event.ends_with("_windup")
	var duration := float(p.state.get("duration", 0.48 if winding else 1.32))
	p.time = float(p.state.get("age", p.time + delta)) if winding else p.time + delta
	if duration <= 0.0 or p.time >= duration:
		return false
	var t := clampf(p.time / duration, 0.0, 1.0)
	var hero: Vector2 = p.source
	if is_instance_valid(p.state.get("source_body")):
		hero = p.state.source_body.position
	var origin: Vector2 = hero if winding else p.source
	var reach := clampf(float(p.state.get("reach", 400.0)), 180.0, 820.0)
	var axis: Vector3 = p._axis()
	var right := Vector2(axis.x, axis.z).normalized()
	var points: Array = p.state.get("points", [])
	match event:
		"ultimate_star_windup": _gather_flame(p, origin, reach, t)
		"ultimate_star": _ignition(p, origin, right, reach, t)
		"ultimate_tide_windup", "ultimate_tide": _breaker(p, origin, right, reach, t, winding)
		"ultimate_crystal_windup": _faults(p, origin, right, reach, t)
		"ultimate_crystal": _spires(p, origin, hero, right, reach, t)
		"ultimate_aether_windup": _accretion(p, origin, reach, t)
		"ultimate_aether": _return_current(p, hero, reach, t, points)
		_: return false
	if not winding:
		_contacts(p, event, points, t)
	return true


# A cropped PixelFX sprite's centre can be far from its action. Translate by
# the baked pivot in the same basis as the sprite, including its billboard tilt.
static func _anchored(p, key: String, phase: float, pivot: Vector2, anchor: Vector3,
		x: Vector3, y: Vector3, color: Color) -> void:
	var center := anchor + x * (0.5 - pivot.x) + y * (0.5 - pivot.y)
	p.quad(key, phase, center, x, y, color)


static func _contacts(p, event: String, points: Array, t: float) -> void:
	if t >= 0.50:
		return
	# No target stagger. Only the decay varies, never the frame of impact.
	for i in points.size():
		var at: Vector2 = points[i]
		var local := minf(t * (2.1 + 0.17 * (i % 3)), 1.0)
		var alpha := 1.0 - smoothstep(0.24, 1.0, local)
		var size := (86.0 + float(i % 3) * 9.0) * (1.0 + 0.14 * sin(PI * local))
		var tint := FLAME
		match event:
			"ultimate_star":
				p.billboard("star_impact", local * 0.60, at, 12.0, size, size * 0.69, Color(FLAME, alpha))
			"ultimate_tide":
				tint = FOAM
				_anchored(p, "water_crown", local, Vector2(60.0 / 113.0, 50.0 / 70.0),
						p._point(at, 3.0), p._axis() * size * 1.38, p._down() * size, Color(FOAM, alpha))
			"ultimate_crystal":
				tint = QUARTZ
				# Plant the small nova under each target. Its origin is at
				# the base, and frames 0–4 contain a baked caster silhouette.
				var cell := FROST.get_size() / Vector2(8, 3)
				var frame := mini(23, 5 + floori(local * 19.0))
				var region := Rect2(Vector2(frame % 8, floori(frame / 8.0)) * cell, cell)
				var fall: Vector3 = p._down() * size * 0.72
				p._textured_quad(FROST, region, p._point(at, 3) - fall * 0.26,
						p._axis() * size, fall, Color(QUARTZ, alpha), Vector2i(8, 3))
			"ultimate_aether":
				tint = LILAC
		if t < 0.12:
			var flash := 1.0 - smoothstep(0.022, 0.12, t)
			var angle := (i % 3 - 1) * 0.24
			var direction: Vector3 = p._axis() * cos(angle) + p._down() * sin(angle)
			var normal: Vector3 = p._down() * cos(angle) - p._axis() * sin(angle)
			_anchored(p, "star_spark", t * 0.65, Vector2(27.0 / 75.0, 27.0 / 56.0),
					p._point(at, 15.0), direction * size * (1.18 + t * 3.0), normal * 66.0 * flash,
					Color(tint, flash))


static func _gather_flame(p, origin: Vector2, reach: float, t: float) -> void:
	var gather := smoothstep(0.04, 1.0, t)
	var rx: Vector3 = p._axis()
	var down: Vector3 = p._down()
	var core: Vector3 = p._point(origin, 18.0 + 20.0 * sin(PI * t))
	var radius := reach * (0.43 - 0.41 * gather)
	for i in 5:
		var angle := float(i) * TAU / 5.0 + 1.22 * gather
		var offset := rx * cos(angle) + down * sin(angle) * 0.74
		var tangent := rx * -sin(angle) + down * cos(angle) * 0.74
		var travel := (tangent * (0.78 - 0.62 * gather) - offset).normalized()
		var size := 42.0 + 40.0 * sin(PI * t)
		var ember := core + offset * radius
		var streak := (tangent * (1.0 - gather) - offset).normalized()
		p.quad("star_coal", 0.18 + 0.53 * t, ember - streak * size * 0.58,
				streak * size * 1.36, (rx * -streak.dot(down) + down * streak.dot(rx)) * 33.0,
				Color(FLAME, sin(PI * t)))
		p.quad("star_coal", fposmod(t * 0.88 + i * 0.20, 1.0), core + offset * radius,
				travel * size, (rx * -travel.dot(down) + down * travel.dot(rx)) * size * 0.51,
				Color(1.0, 0.94, 0.86, smoothstep(0.0, 0.17, t)))
	var flare := 33.0 + 86.0 * gather
	_anchored(p, "star_spark", 0.0, Vector2(27.0 / 75.0, 27.0 / 56.0), core,
			rx * flare, down * flare * 0.70, Color(FLAME, gather))


static func _ignition(p, origin: Vector2, right: Vector2, reach: float, t: float) -> void:
	var floor_point: Vector3 = p._point(origin)
	var rx: Vector3 = p._axis()
	var down: Vector3 = p._down()
	# The flame front outruns the column. Their two ground pivots stay locked
	# even as the wide skirt and the narrow mushroom rise at different speeds.
	var spread := 1.0 - pow(1.0 - t, 6.0)
	var wave := reach * lerpf(0.48, 1.12, spread)
	# The near half must run towards the camera along the floor. On a
	# vertical billboard the soil would cut off the flames at the equator.
	_anchored(p, "ultimate_firefront", 0.16 + t * 0.84, Vector2(0.5, 77.0 / 111.0),
			p._point(origin, 6.0), rx * wave, p._ground(-right.orthogonal() * wave * 0.71),
			Color(1.0, 0.69, 0.50, 0.55 * (1.0 - smoothstep(0.24, 0.62, t))))
	# The five coals drawn in during windup fly back out of the blast.
	# Their lit ends lead, then arc down and fragment at different depths.
	if t >= 0.12 and t < 0.73:
		var flight := inverse_lerp(0.12, 0.73, t)
		var travel := 1.0 - pow(1.0 - flight, 2.4)
		for i in 5:
			var dir := right.rotated(TAU * i / 5.0 + 1.22 + travel * 0.29)
			var land := origin + dir * reach * (0.04 + (0.56 + 0.055 * (i % 3)) * travel)
			var lift := (0.09 + 0.055 * (i % 3)) * reach * sin(PI * flight)
			# Project the tangent before turning the sprite so a coal travelling
			# straight at the camera never collapses into a single line.
			var angle := atan2(dir.dot(-right.orthogonal()) * 0.68, dir.dot(right))
			var axis := rx * cos(angle) + down * sin(angle)
			var normal := down * cos(angle) - rx * sin(angle)
			var span := reach * (0.23 - 0.16 * flight)
			_anchored(p, "star_coal", fposmod(flight + i * 0.17, 1.0), Vector2(0.66, 0.5),
					p._point(land, 8.0 + lift), axis * span, normal * span * 0.54,
					Color(FLAME, 1.0 - smoothstep(0.55, 1.0, flight)))
	var width := reach * lerpf(0.50, 1.03, 1.0 - pow(1.0 - t, 8.0))
	var smoke := 1.0 - smoothstep(0.31, 0.89, t)
	_anchored(p, "ultimate_ignition", t, Vector2(156.0 / 305.0, 216.0 / 243.0),
			floor_point, rx * width, down * width * 0.81, Color(1.0, 0.96, 0.90, smoke))
	# Keep a hot core as the outer sheet breaks into isolated cinders.
	if t < 0.74:
		var column := reach * (0.23 + 0.28 * sin(PI * t / 0.74))
		_anchored(p, "oil_column", t / 0.74, Vector2(0.5, 0.87), p._point(origin, 6),
				rx * column * 0.91, down * column, Color(1, 0.94, 0.80, 0.86 * smoke))


static func _breaker(p, origin: Vector2, right: Vector2, reach: float, t: float, winding: bool) -> void:
	# The atlas itself moves the lip from left to right. Keep the same frame
	# and anchor over the event boundary, then flatten the spent wave into foam.
	var u := t * 0.28 if winding else 0.28 + 0.72 * t
	var pull := smoothstep(0.0, 0.28, u)
	var surge := 1.0 - pow(1.0 - maxf(0.0, u - 0.28) / 0.72, 5.0)
	var depth := -right.orthogonal()
	var pool_width := reach * (0.15 + 0.64 * pull + 1.08 * surge)
	var wash := (0.32 * pull + 0.23 * surge) * (1.0 - smoothstep(0.52, 1.0, u))
	p.ground("ultimate_pool", u, origin, 0.6, right * pool_width, depth * pool_width * 0.83,
			Color(FOAM, wash))
	var front := origin + right * reach * (0.11 - 0.17 * pull + 0.16 * surge)
	var width := reach * (0.80 + 0.91 * pull - 0.16 * surge)
	var crest := 0.04 + 0.27 * pull if winding else 0.31 + 0.61 * t
	var alpha := smoothstep(0.0, 0.08, u) * (1.0 - smoothstep(0.64, 0.95, u))
	_anchored(p, "ultimate_breaker", crest, Vector2(108.0 / 200.0, 61.0 / 76.0),
			p._point(front, 3.0), p._axis() * width, p._down() * width * 0.38, Color(FOAM, 0.90 * alpha))
	# A low bow wave travels with the lip. It conceals the straight bottom
	# of the standing sheet as the face folds onto the horizontal pool.
	var lip := front + right * width * lerpf(-0.29, 0.14, smoothstep(0.02, 0.50, u))
	p.ground("wind_foam", u, lip, 5.0, right * width * 0.54, depth * width * 0.17,
			Color(FOAM, 0.85 * alpha))
	if winding:
		# Draw the incoming water into the foot of the wave.
		for i in 4:
			var along := (float(i) - 1.5) * reach * 0.18
			var at := front + right * along - depth * (1.0 - pull) * reach * 0.45
			var bead := 34.0 + 23.0 * sin(t * PI)
			p.billboard("mercury_bead", fposmod(t * 0.73 + i * 0.17, 1.0), at,
					8 + 32 * sin(PI * t), bead, bead, Color(FOAM, sin(t * PI)))
		return
	# Reuse the spent contact sprites. Two curling lips spill outwards along
	# the ground after the standing wave folds over.
	if t >= 0.12:
		var spill := smoothstep(0.12, 0.86, t)
		for side: float in [-1.0, 1.0]:
			var axis := (depth * 0.67 + right * side).normalized()
			var at := front + axis * reach * (0.09 + 0.55 * spill)
			p.ground("wind_foam", spill, at, 5.0, axis * reach * 0.68,
					axis.orthogonal() * reach * 0.48, Color(FOAM, sin(PI * spill) * 0.79))
		var foam := reach * (0.48 + 0.83 * surge)
		var wash_at := origin + (depth * 0.13 + right * 0.21) * reach * surge
		_anchored(p, "water_crown", minf(t * 1.12, 1.0), Vector2(60.0 / 113.0, 50.0 / 70.0),
				p._point(wash_at), p._axis() * foam, p._ground(depth * foam * 0.69),
				Color(FOAM, 0.76 * (1.0 - smoothstep(0.32, 0.86, t))))


static func _faults(p, origin: Vector2, right: Vector2, reach: float, t: float) -> void:
	var build := smoothstep(0.0, 0.78, t)
	var drop := smoothstep(0.76, 1.0, t)
	for i in 3:
		var dir := right.rotated(-0.35 + TAU * float(i) / 3.0)
		var span := reach * (0.10 + 0.46 * build)
		p.ground("stone_fault", 0.09 + 0.31 * t, origin + dir * span * 0.5, 2.0,
				dir * span, dir.orthogonal() * (12.0 + 35.0 * build), Color(QUARTZ, 0.88 * build))
		var closing := smoothstep(0.40, 1.0, t)
		var ice := origin + dir * span * (1.0 - closing)
		p.billboard("skate_shard", 0.20 + 0.49 * t, ice, 10.0 + closing * 22.0,
				73.0, 39.0, Color(QUARTZ, sin(PI * t)), dir.angle() + PI)
	var size := 29.0 + 62.0 * build
	p.billboard("crystal_prism", 0.05 + t * 0.46, origin, 27.0 + build * 58.0 - 66.0 * drop,
			size * 0.82, size, Color(0.86, 0.92, 1.0, 1.0), -0.32 * (1.0 - build))


static func _spires(p, origin: Vector2, hero: Vector2, right: Vector2, reach: float, t: float) -> void:
	var burst := 1.0 - pow(1.0 - t, 7.0)
	var bed := reach * (0.32 + 0.67 * burst)
	var down: Vector3 = p._down()
	var base: Vector3 = p._point(origin)
	p.ground("frost_petals", 0.02 + t * 0.85, origin, 3.0, right * bed,
			-right.orthogonal() * bed, Color(QUARTZ, 0.60 * (1.0 - smoothstep(0.18, 0.62, t))))
	# Banks hinge outwards along the ground. Their glints and fracture come
	# from ice-spikes itself, culminating in the collapse of the central gem.
	for i in 2:
		var dir := right.rotated(-0.39 if i == 0 else PI + 0.26)
		var width := reach * (1.03 if i == 0 else 0.92)
		var height := width * (0.42 if i == 0 else 0.35)
		var phase := minf(1.0, (0.065 if i == 0 else 0.045) + t * 1.08)
		if t >= 0.12 and t < 0.55:
			var ridge := width * (0.12 + 0.81 * burst)
			p.ground("stone_fault", phase, origin + dir * ridge * 0.48, 2.0,
					dir * ridge, dir.orthogonal() * width * 0.15,
					Color(0.55, 0.73, 1.0, 1.0 - smoothstep(0.29, 0.55, t)))
		_anchored(p, "ultimate_spires", phase, Vector2(20.0 / 257.0, 74.0 / 88.0),
				base, p._ground(dir * width), down * height + p._ground(dir * height * 0.14),
				Color(0.86, 0.94, 1.0, 1.0 - smoothstep(0.60, 0.90, t)))
	if t > 0.12 and t < 0.85:
		# Fracture advances along the same two ridges. Leave the returned
		# crystal as the last readable accent, just beside the caster.
		for i in 4:
			var crack := clampf((t - 0.12 - 0.10 * (i % 2)) / 0.61, 0.0, 1.0)
			var dir := right.rotated(-0.39 if i < 2 else PI + 0.26)
			var point := origin + dir * reach * (0.23 + 0.30 * (i % 2) + 0.09 * crack)
			var height := reach * (0.035 + 0.10 * sin(PI * crack))
			p.billboard("frost_petals", 0.03 + 0.91 * crack, point, height, reach * 0.36,
					reach * 0.33, Color(QUARTZ, sin(PI * crack)), 0.5 * crack + i)
	if t > 0.48:
		var return_t := smoothstep(0.39, 0.95, t)
		var size := lerpf(55.0, 19.0, return_t)
		var at := (origin + right * reach * 0.26).lerp(hero + right * 15.0, return_t)
		p.billboard("crystal_prism", 0.26 + t * 0.62, at, 20.0 + 55.0 * sin(PI * return_t), size * 0.83, size,
				Color(QUARTZ, smoothstep(0.48, 0.55, t) * (1.0 - smoothstep(0.90, 1.0, t))), 0.81 * (1.0 - return_t))


static func _accretion(p, origin: Vector2, reach: float, t: float) -> void:
	var gather := smoothstep(0.0, 1.0, t)
	var radius := reach * (0.41 - 0.37 * gather)
	var core: Vector3 = p._point(origin, 16.0 + 43.0 * gather)
	var rx: Vector3 = p._axis()
	var down: Vector3 = p._down()
	for i in 5:
		var angle := TAU * float(i) / 5.0 + 2.6 * gather
		var dot_at := core + (rx * cos(angle) + down * sin(angle) * 0.58) * radius
		var size := 40.0 + 29.0 * sin(PI * t)
		var tangent := rx * -sin(angle) + down * cos(angle) * 0.58
		p.quad("aether_shuttle", 0.18 + t * 0.54, dot_at - tangent * radius * 0.28,
				tangent * radius * 0.63, (rx * cos(angle) + down * sin(angle)) * 20.0, Color(LILAC, sin(t * PI)))
		_anchored(p, "aether_knot", 0.02 + 0.12 * t, Vector2(24.0 / 93.0, 25.0 / 56.0),
				dot_at, rx * size, down * size, Color(LILAC, 0.93))
	_void(p, core, reach * (0.08 + 0.28 * gather), t * 0.26, gather)


static func _void(p, core: Vector3, width: float, phase: float, alpha: float) -> void:
	_anchored(p, "ultimate_void", phase, Vector2(83.0 / 168.0, 50.0 / 125.0),
			core, p._axis() * width, p._down() * width * 0.74, Color(1.0, 0.92, 1.0, alpha))


static func _return_current(p, hero: Vector2, reach: float, t: float, points: Array) -> void:
	var open := 1.0 - pow(1.0 - t, 8.0)
	var close := smoothstep(0.28, 0.70, t)
	var width := reach * (0.36 + 0.52 * open) * (1.0 - close)
	var heart: Vector3 = p._point(hero, 18.0)
	var core: Vector3 = heart + Vector3.UP * (41.0 + reach * open * 0.19) * (1.0 - close)
	if width > 1.0:
		_void(p, core, width, 0.26 + 0.73 * t, 1.0 - close * close)
	if t < 0.53:
		var burst := t / 0.53
		var size := reach * (0.22 + 0.64 * (1.0 - pow(1.0 - burst, 3.0)))
		p.quad("mana_release", burst, core, p._axis() * size, p._down() * size * 0.74,
				Color(LILAC, 0.46 * (1.0 - smoothstep(0.19, 1.0, burst))))
	for i in points.size():
		var flight := t * (1.03 + 0.043 * (i % 4))
		if flight >= 1.0:
			continue
		var hit: Vector3 = p._point(points[i], 15.0)
		var delta := hit - heart
		var screen := Vector2(delta.dot(p._axis()), delta.dot(p._down())) if p.world != null else Vector2(delta.x, delta.z - delta.y)
		if screen.length_squared() < 25.0:
			continue
		# Life-steal has actual tapered comet paths. Map its two action points
		# directly onto the enemy and the moving caster, even on vertical shots.
		var side := -screen.orthogonal().normalized()
		if (hit - Vector3(p.source.x, 0.0, p.source.y)).dot(p._axis()) < 0.0:
			side = -side
		var y: Vector3 = (p._axis() * side.x + p._down() * side.y) * clampf(screen.length() / 104.0, 0.78, 1.65)
		var x := (delta + 4.0 * y) / 103.0
		p.quad("ultimate_soul", flight, heart + x * 58.5 - y * 9.5, x * 167.0, y * 71.0,
				Color(1.0, 0.93, 1.0, 1.0 - smoothstep(0.67, 1.0, flight)))
	if t > 0.49:
		var glow := sin((t - 0.49) * PI / 0.51)
		var size := 52.0 + 78.0 * glow
		p.billboard("dew_halo", inverse_lerp(0.49, 1.0, t), hero, 21.0, size * 1.20, size, Color(LILAC, glow))
		_anchored(p, "aether_knot", (t - 0.49) * 0.76, Vector2(24.0 / 93.0, 25.0 / 56.0),
				heart, p._axis() * size, p._down() * size * 0.79, Color(LILAC, glow))

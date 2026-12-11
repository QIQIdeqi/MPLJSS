extends RefCounted
## One field-wide PixelFX sequence per five-of-a-kind cast. Contact locations are
## the combat snapshot, so the afterimages stay in the field where the hit landed.

const FLAME := Color("#ffb873")
const FOAM := Color("#d7fff6")
const QUARTZ := Color("#c7eeec")
const LILAC := Color("#edcbff")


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
	var origin: Vector2 = p.source
	if winding and is_instance_valid(p.state.get("source_body")):
		origin = p.state.source_body.position
	var reach := clampf(float(p.state.get("reach", 400.0)), 245.0, 700.0)
	var axis: Vector3 = p._axis()
	var right := Vector2(axis.x, axis.z).normalized()
	var points: Array = p.state.get("points", [])
	match event:
		"ultimate_star_windup": _gather_flame(p, origin, right, reach, t)
		"ultimate_tide_windup": _drawback(p, origin, right, reach, t)
		"ultimate_crystal_windup": _faults(p, origin, right, reach, t)
		"ultimate_aether_windup": _accretion(p, origin, right, reach, t)
		"ultimate_star": _ignition(p, origin, right, reach, t, points)
		"ultimate_tide": _breaker(p, origin, right, reach, t, points)
		"ultimate_crystal": _spires(p, origin, right, reach, t, points)
		"ultimate_aether": _return_current(p, origin, right, reach, t, points)
		_: return false
	return true


static func _gather_flame(p, origin: Vector2, right: Vector2, reach: float, t: float) -> void:
	var inward := smoothstep(0.0, 0.95, t)
	for i in 4:
		var dir := right.rotated(float(i) * TAU / 4.0 + 1.18 * inward)
		var pos := origin + dir * (reach * (0.20 - 0.17 * inward))
		var wisp_size := lerpf(27.0, 13.0, inward)
		p.billboard("star_wick", 0.19 + 0.54 * t, pos, 9.0 + 11.0 * inward, wisp_size * 0.73, wisp_size,
				Color(FLAME, 0.40 + 0.58 * t), dir.dot(right) * 0.68)
	var size := lerpf(17.0, 73.0, inward)
	p.billboard("star_wick", 0.16 + 0.60 * t, origin, 22.0, size * 0.68, size, FLAME)
	p.billboard("star_spark", 0.22, origin, 24.0, size * 0.93, size * 0.32, Color(1, 0.93, 0.72, inward))


static func _ignition(p, origin: Vector2, right: Vector2, reach: float, t: float, points: Array) -> void:
	var spread := 1.0 - pow(1.0 - t, 3.3)
	var fade := 1.0 - smoothstep(0.60, 1.0, t)
	# Each jet begins at the furnace lip, fans outward and burns away at the tip.
	for i in 4:
		var travel := clampf(t * 1.49 - float(i % 3) * 0.075, 0.0, 1.0)
		if travel <= 0.0 or travel >= 1.0:
			continue
		var turn: float = [-0.38, 1.20, 2.86, 4.32][i]
		var direction := right.rotated(turn + 0.25 * travel)
		var jet_length := reach * (0.24 + 0.30 * sin(PI * travel))
		var pos := origin + direction * (reach * (0.13 + 0.76 * travel))
		p.ground("fire_fan", 0.22 + 0.64 * travel, pos, 6.0 + sin(PI * travel) * 15.0,
				direction * jet_length, direction.orthogonal() * jet_length * 0.33,
				Color(1.0, 0.81, 0.61, sin(PI * travel)))
	var width := reach * lerpf(0.63, 1.04, smoothstep(0.0, 0.29, t))
	var height := width * (243.0 / 305.0)
	var plume := origin - right.orthogonal() * reach * (0.08 + 0.17 * spread)
	p.billboard("ultimate_ignition", minf(t * 1.13, 1.0), plume, height * 0.46, width, height,
			Color(1.0, 0.98, 0.93, fade))
	for i in points.size():
		var at: Vector2 = points[i]
		var pulse := clampf(t * 2.4 - 0.025 * i, 0.0, 1.0)
		if pulse < 1.0:
			var hit_size := 62.0 + 20.0 * sin(pulse * PI)
			p.billboard("star_impact", 0.15 + 0.79 * pulse, at, 13.0, hit_size, hit_size * 0.72,
					Color(FLAME, 1.0 - pulse))


static func _drawback(p, origin: Vector2, right: Vector2, reach: float, t: float) -> void:
	var depth := right.orthogonal()
	var gather := smoothstep(0.0, 1.0, t)
	var trough := origin - right * reach * 0.49
	for i in 5:
		var lane := (float(i) - 2.0) * reach * 0.11
		var path := clampf(t * 1.28 - 0.059 * i, 0.0, 1.0)
		var at := origin.lerp(trough, path) + depth * (lane * (1.0 - path) + 20.0 * sin(PI * path))
		var lift := 6.0 + (28.0 + 6.0 * i) * sin(PI * path)
		var drop_size := 9.0 + 12.0 * sin(PI * path)
		p.billboard("water_bead", 0.3 + path * 0.5, at, lift, drop_size, drop_size * 1.31,
				Color(FOAM, 0.81), 0.24 + 0.75 * path)
	var width := reach * (0.40 + gather * 0.47)
	p.billboard("ultimate_breaker", 0.02 + 0.22 * gather, trough, width * 0.13, width, width * (64.0 / 201.0))


static func _breaker(p, origin: Vector2, right: Vector2, reach: float, t: float, points: Array) -> void:
	var depth := right.orthogonal()
	var sweep := smoothstep(0.0, 0.91, t)
	var front := origin + right * lerpf(-0.64 * reach, 0.84 * reach, sweep)
	var width := reach * (1.45 + 0.23 * sweep)
	var height := width * (64.0 / 201.0)
	var fade := 1.0 - smoothstep(0.79, 1.0, t)
	# Stage the spray behind and in front of the travelling crest.
	if t > 0.17:
		var back_spray := clampf((t - 0.17) * 1.55, 0.0, 1.0)
		var back := front + right * reach * 0.16 - depth * reach * 0.22
		p.billboard("water_crown", back_spray, back, height * 0.17, width * 0.37, height * 0.83,
				Color(FOAM, sin(PI * back_spray) * 0.73))
	p.billboard("ultimate_breaker", 0.23 + 0.76 * t, front, height * 0.37, width, height, Color(FOAM, fade))
	if t > 0.39:
		var wake := clampf((t - 0.39) * 1.64, 0.0, 1.0)
		var near := front - right * reach * 0.21 + depth * reach * 0.14
		p.ground("water_crown", 0.19 + wake * 0.74, near, 4.0, right * width * 0.45,
				depth * height * 0.9, Color(FOAM, sin(PI * wake) * 0.81))
	for i in points.size():
		var at: Vector2 = points[i]
		var kick := clampf(t * 2.2 + 0.03 * (i % 3), 0.0, 1.0)
		if kick < 1.0:
			p.billboard("water_crown", 0.20 + kick * 0.75, at, 12.0, 65.0, 42.0, Color(FOAM, 1.0 - kick))


static func _faults(p, origin: Vector2, right: Vector2, reach: float, t: float) -> void:
	for i in 3:
		var dir := right.rotated(-0.30 + TAU * float(i) / 3.0)
		var span := reach * lerpf(0.08, 0.68, smoothstep(0.0, 0.85, t))
		p.ground("stone_fault", 0.20 + 0.45 * t, origin + dir * span * 0.5, 2.0,
				dir * span, dir.orthogonal() * (16.0 + 16.0 * t), Color(QUARTZ, 0.47 + 0.46 * t))
		var at := origin + dir * (42.0 - t * 28.0)
		p.billboard("crystal_prism", 0.30 + t * 0.30, at, 11.0 + 11.0 * t,
				13.0 + 8.0 * t, 26.0 + 21.0 * t, QUARTZ, dir.dot(right) * 0.34)


static func _spires(p, origin: Vector2, right: Vector2, reach: float, t: float, points: Array) -> void:
	var rise := 1.0 - pow(1.0 - t, 4.0)
	var fade := 1.0 - smoothstep(0.77, 1.0, t)
	# The two banks grow along ground-space faults, so their bases follow the
	# perspective into the field. Isolated chunks break up the ends of each bank.
	for i in 2:
		var direction := right.rotated(-0.38 if i == 0 else 2.12)
		var width := reach * (1.07 if i == 0 else 0.63)
		var height := width * (88.0 / 257.0) * (1.62 if i == 0 else 1.18)
		var start := origin + direction * (width * (0.24 + 0.20 * rise))
		var phase := clampf(t * 1.16 + (0.09 if i == 0 else 0.0), 0.0, 1.0)
		p.ground("stone_fault", phase, start, 2.0, direction * width, direction.orthogonal() * height * 0.65,
				Color(0.68, 0.86, 0.92, fade * 0.70))
		p.quad("ultimate_spires", phase, p._point(start, height * 0.40), p._ground(direction * width),
				Vector3.DOWN * height + p._ground(direction.orthogonal() * height * 0.15),
				Color(1.0, 1.0, 1.0, fade))
	var shard_age := clampf(t * 1.08, 0.0, 1.0)
	var shards := smoothstep(0.0, 0.22, shard_age) * (1.0 - smoothstep(0.50, 1.0, shard_age))
	for i in 3:
		var dir := right.rotated(3.44 + i * 0.37)
		var size := reach * (0.44 - 0.093 * i) * shards
		if size > 1.0:
			var pos := origin + dir * reach * (0.30 + 0.062 * i) * rise
			p.billboard("crystal_prism", 0.22 + shard_age * 0.50, pos, size * 0.40,
					size * 0.63, size, Color(QUARTZ, fade), -0.31 + 0.23 * i)
	for i in points.size():
		var at: Vector2 = points[i]
		var shard := clampf(t * 1.65 - 0.02 * (i % 3), 0.0, 1.0)
		if shard < 1.0:
			p.billboard("crystal_splinter", 0.12 + shard * 0.78, at, 10.0 + 32.0 * sin(PI * shard),
					62.0, 68.0, Color(QUARTZ, 1.0 - shard))


static func _accretion(p, origin: Vector2, right: Vector2, reach: float, t: float) -> void:
	var roll := smoothstep(0.0, 1.0, t)
	for i in 4:
		var direction := right.rotated(TAU * float(i) / 4.0 + 1.4 * roll)
		var radius := reach * (0.29 - 0.22 * roll)
		var at := origin + direction * radius
		p.ground("aether_filament", 0.28 + 0.40 * t, at, 22.0 + roll * 5.0,
				direction.rotated(-0.82) * (radius * 0.97), direction.rotated(0.75) * 12.0, Color(LILAC, 0.82))
	var size := lerpf(22.0, 77.0, roll)
	p.billboard("ultimate_void", t * 0.34, origin, 30.0, size, size * 0.74, Color(LILAC, 0.85))


static func _return_current(p, origin: Vector2, right: Vector2, reach: float, t: float, points: Array) -> void:
	var open := smoothstep(0.0, 0.21, t)
	var close := smoothstep(0.48, 0.91, t)
	var focus := origin - right.orthogonal() * reach * 0.09
	var width := reach * (0.41 + 0.58 * open) * (1.0 - close)
	var lift := 27.0 + 15.0 * open - 26.0 * close
	var fade := 1.0 - smoothstep(0.68, 0.94, t)
	for i in points.size():
		var at: Vector2 = points[i]
		var delay := 0.018 * (i % 4)
		var flight := clampf((t - delay) / 0.76, 0.0, 1.0)
		if flight >= 1.0:
			continue
		var bend := (focus - at).orthogonal() * (0.22 if i % 2 == 0 else -0.22)
		var head := at.lerp(focus, flight) + bend * sin(PI * flight)
		var trailing := maxf(flight - 0.22, 0.0)
		var tail := at.lerp(focus, trailing) + bend * sin(PI * trailing)
		var span := head - tail
		if span.length_squared() > 1.0:
			p.ground("aether_filament", 0.30 + 0.40 * flight, (head + tail) * 0.5, 22.0,
					span, span.orthogonal().normalized() * 16.0, Color(LILAC, 0.9))
		p.billboard("aether_knot", 0.14 + 0.57 * flight, head, 22.0, 29.0, 31.0, LILAC)
	if width > 1.0:
		p.billboard("ultimate_void", t, focus, lift + width * 0.22, width, width * (125.0 / 168.0),
				Color(1, 1, 1, fade), 0.11 * sin(t * PI))
	if t >= 0.60:
		var return_phase := (t - 0.60) / 0.40
		var at := focus.lerp(origin, smoothstep(0.0, 0.75, return_phase))
		var glow := sin(PI * return_phase)
		p.billboard("aether_simmer", 0.22 + 0.57 * return_phase, at, 16.0 + 13.0 * glow,
				38.0 + 22.0 * glow, 47.0 + 25.0 * glow, Color(LILAC, glow))

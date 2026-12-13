extends RefCounted

static func draw(p) -> void:
	match p.id:
		"sk_shadow_shuttle":
			_shadow_shuttle(p)
		"sk_wraith_whale":
			_boiling_distillate(p)
		"sk_vital_scales":
			_vital_scales(p)


static func _shadow_shuttle(p) -> void:
	var s: Dictionary = p.state
	var age: float = p.time
	var first: float = s.first_at
	var second: float = s.second_at
	var phase := fposmod(age * 2.8, 1.0)
	if age < first:
		# The thread unspools from the feet, not from an invisible point
		# between the two enemies.
		var start := age / first
		p.billboard("aether_fulcrum", start, s.origin, 4.0, 26.0, 22.0,
				Color(0.83, 0.74, 1.0, 1.0 - start), 1.2 * start)
	else:
		var stitch := smoothstep(0.0, 0.13, age - first)
		_silk(p, Vector2(s.origin).lerp(s.a, stitch), s.a, phase, 0.78 * (1.0 - stitch))
	if age < second:
		var departure: Vector2 = s.origin if age < first else s.a
		var head: Vector2 = s.pos
		var dir: Vector2 = s.dir
		var tail_length := minf(head.distance_to(departure), 55.0)
		var leg := age / first if age < first else (age - first) / (second - first)
		var lift := 5.0 + 6.0 * sin(PI * leg)
		var point := head - dir * minf(tail_length * 0.5, 11.0)
		_silk(p, departure, head, phase, 0.54 + 0.35 * leg)
		var side := dir.orthogonal()
		# Two loose ends braid into the same shuttle, then pull tight on impact.
		for sign_value: float in [-1.0, 1.0]:
			var loose := side * sign_value * 14.0 * sin(PI * leg)
			var thread := head - dir * tail_length + loose
			p.ground("aether_shuttle", phase, (thread + head) * 0.5, lift,
					head - thread, side * 13.0, Color(0.92, 0.79, 1.0, sin(PI * leg)))
		p.ground("aether_shuttle", phase, point, lift - 1.0, dir * 48.0, side * 26.0, Color(0.27, 0.15, 0.46))
		p.ground("aether_shuttle", phase, point, lift, dir * 45.0, side * 21.0)
		p.ground("aether_fulcrum", phase, head, lift + 0.5, side * 20.0, dir * 29.0)
	if age >= first:
		var flare := clampf((age - first) / 0.18, 0.0, 1.0)
		if flare < 1.0:
			var out: Vector2 = Vector2(s.a).direction_to(s.b)
			p.billboard("aether_fulcrum", 0.12 + 0.69 * flare, s.a, 12.0,
					41.0, 38.0, Color(1, 0.85, 1, 1.0 - flare), -1.8 * flare)
			p.ground("aether_knot", flare, s.a + out * 14.0, 9.0, out * 59.0,
					out.orthogonal() * 42.0, Color(1, 1, 1, 1.0 - flare))
	if age >= second:
		var flare := clampf((age - second) / (float(s.duration) - second), 0.0, 1.0)
		_silk(p, Vector2(s.a).lerp(s.b, ease(flare, 0.65)), s.b, phase, 0.95 * (1.0 - flare))
		p.billboard("aether_knot", flare, s.b, 8.0 + 11.0 * flare, 54.0, 39.0, Color(1, 1, 1, 1.0 - flare))


static func _silk(p, a: Vector2, b: Vector2, phase: float, alpha: float) -> void:
	var span := b - a
	if span.length_squared() < 0.25:
		return
	var side := span.normalized().orthogonal()
	var mid := (a + b) * 0.5
	p.ground("aether_filament", phase, mid, 4.0, span, side * 13.0, Color(0.34, 0.14, 0.57, alpha))
	p.ground("aether_filament", phase, mid, 4.5, span, side * 6.0, Color(1, 1, 1, alpha))


static func _boiling_distillate(p) -> void:
	var age: float = p.time
	var start: Vector2 = p.state.points[0]
	var end: Vector2 = p.state.points[1]
	var area := float(p.state.get("area_scale", 1.0))
	var at: Vector2 = p.state.pos
	if age < 0.40:
		# A low, rolling dose splits into steam and bubbling liquid at the
		# start of the sweep. No damaging spray before this delivery ends.
		var warm := age / 0.40
		var direction := Vector2(p.state.origin).direction_to(start)
		var rise := sin(warm * PI)
		var foam := smoothstep(0.56, 1.0, warm)
		p.ground("aether_simmer", warm, at, 2.0, direction * (29.0 + warm * 24.0),
				direction.orthogonal() * (18.0 + 25.0 * foam) * area)
		p.billboard("aether_dose", warm, at, 11.0 + 11.0 * rise, 28.0 + 14.0 * warm,
				29.0 - 14.0 * foam, Color(1, 1, 1, 1.0 - 0.48 * foam))
		p.billboard("valve_steam", warm, at - direction * (8.0 + 13.0 * rise), 8.0 + 16.0 * rise,
				45.0 * warm, 23.0 * warm, Color(0.75, 0.64, 0.91, 0.59 * warm))
		return
	var returning := bool(p.state.get("reversal", false)) and age >= 0.72
	var pass_time := age - (0.72 if returning else 0.40)
	if pass_time < 0.32:
		var travel := end.direction_to(start) if returning else start.direction_to(end)
		var width := 57.6 * area
		var across := travel.orthogonal() * width
		var front := pass_time / 0.32
		var swell := sin(PI * front)
		# A crosswise, tilted crest connects the individual geysers. Its
		# full width follows the same half-width as the moving hit strip.
		var crest: Vector3 = p._ground(travel * (6.0 + 4.0 * swell)) + Vector3.UP * (15.0 + 16.0 * swell)
		p.quad("aether_simmer", 0.38 + 0.62 * front, p._point(at, 2.0) + crest * 0.34,
				p._ground(across * 1.19), -crest * 1.75, Color(0.94, 0.82, 1.0))
		p.ground("aether_filament", front, at, 4.0, across, travel * 11.0, Color(1.0, 0.93, 1.0, 0.92))
		# Wave Crash includes a still waterline along the whole cell. Only
		# use the breaking lip, and mirror it on the actual return sweep.
		var spray: Texture2D = p.PALETTE.texture_for(p.SHEETS["distill_surge"], p.id)
		var lip: Rect2 = p._region(spray, 0.04 + front * 0.57)
		lip.size.y -= 5.0
		var facing := -1.0 if p._ground(travel).dot(p._axis()) < 0.0 else 1.0
		var axis: Vector3 = p._axis() * facing * 0.8 + p._ground(travel) * 0.2
		var body := 0.55 + 0.45 * swell
		p._textured_quad(spray, lip, p._point(at - travel * 9.0, 18.0 + 4.0 * swell),
				axis * (75.0 + 15.0 * swell) * area, p._down() * (38.0 + 11.0 * swell),
				Color(0.95, 0.88, 1.0, body))
		for edge: float in [-1.0, 1.0]:
			var bob := sin(PI * fposmod(front * 2.0 + edge * 0.15, 1.0))
			p.billboard("distill_dew", front, at + across * 0.39 * edge,
					8.0 + 18.0 * bob, 8.0 * area, 9.0 + 3.0 * bob)
	# Each vent stays rooted where the damaging front passed, then falls back into its own pool.
	for index in 5:
		var along := index * 0.25
		var elapsed := age - (0.40 + 0.32 * along)
		if p.state.get("reversal", false):
			var reverse_age := age - (0.72 + 0.32 * (1.0 - along))
			if reverse_age >= 0.0:
				elapsed = reverse_age
		if elapsed < 0.0 or elapsed >= 0.18:
			continue
		var phase := elapsed / 0.18
		var foot := start.lerp(end, along)
		var fade := 1.0 - smoothstep(0.66, 1.0, phase)
		var tint := Color(1, 1, 1, fade)
		p.billboard("aether_simmer", phase, foot, 4.0, 65.0 * area, 21.0, tint)
		var plume := 1.0 - smoothstep(0.22, 0.92, phase)
		p.billboard("aether_eruption", phase, p.state.vents[index], 9.0 + 8.0 * plume,
				(36.0 + 16.0 * plume) * area, 18.0 + 20.0 * plume,
				Color(0.78, 0.56, 0.97, fade), (0.18 if index % 2 == 0 else -0.18) * plume)
		if phase > 0.28:
			p.billboard("valve_steam", phase, foot, 12.0 + 20.0 * phase, 48.0 * area, 25.0,
					Color(0.82, 0.72, 0.93, 0.56 * fade))


static func _vital_scales(p) -> void:
	var s: Dictionary = p.state
	var age: float = p.time
	var launch: float = s.launch_at
	var impact: float = s.impact_at
	var player: Vector2 = s.player_pos
	var phase := fposmod(age * 1.8, 1.0)
	var scale_alpha := 1.0 - smoothstep(launch, launch + 0.22, age)
	if scale_alpha > 0.0:
		# Both pans share one overhead pivot, regardless of the direction to the enemy.
		var open := smoothstep(0.0, 0.11, age)
		var pull := smoothstep(launch * 0.53, launch, age)
		var pivot: Vector3 = p._point(player, 86.0 + 8.0 * open)
		var tilt := lerpf(-9.0, 8.0, smoothstep(0.0, launch * 0.70, age))
		tilt *= 1.0 - smoothstep(launch * 0.70, launch, age)
		var arm: Vector3 = p._axis() * (14.0 + 12.0 * open) + p._down() * tilt
		_balance_cord(p, pivot - arm, pivot + arm, phase, 8.0, Color(0.37, 0.19, 0.52, scale_alpha))
		_balance_cord(p, pivot - arm, pivot + arm, phase, 4.5, Color(1, 0.88, 0.82, scale_alpha))
		p.billboard("aether_fulcrum", phase, player, 84.0 + 8.0 * open, 19.0, 28.0, Color(1, 1, 1, scale_alpha))
		_pan(p, pivot - arm, phase, scale_alpha)
		_pan(p, pivot + arm, phase, scale_alpha)
		if age <= launch:
			# The two counterweights meet as a single projectile at balance.
			for side: float in [-1.0, 1.0]:
				var pan: Vector3 = pivot + arm * side + p._down() * 10.0
				var bead := pan.lerp(p._point(player, 80.0), pull)
				var size := 10.0 + 6.0 * pull
				p.quad("distill_dew", phase, bead, p._axis() * size, p._down() * size,
						Color(1.0, 0.96, 1.0, open))
	if age >= launch and age < impact:
		var flight := clampf((age - launch) / (impact - launch), 0.0, 1.0)
		var height := lerpf(80.0, 18.0, flight) + 9.0 * sin(PI * flight)
		var start: Vector3 = p._point(s.launch_pos, 80.0)
		var point: Vector3 = p._point(s.pos, height)
		var tail := start.lerp(point, smoothstep(0.05, 1.0, flight))
		_balance_cord(p, tail, point, phase, 8.0, Color(0.81, 0.62, 0.99, 0.87))
		p.billboard("aether_dose", flight, s.pos, height, 32.0, 32.0)
		p.billboard("distill_dew", phase, s.pos, height, 12.0, 12.0)
	elif age >= impact:
		var after := clampf((age - impact) / (float(s.duration) - impact), 0.0, 1.0)
		p.billboard("aether_knot", after, s.pos, 18.0, 51.0, 39.0, Color(1, 0.87, 0.99, 1.0 - after))
		if float(s.healed) > 0.0:
			var source: Vector3 = p._point(s.pos, 18.0)
			var receiver: Vector3 = p._point(player, 39.0)
			var pull := ease(after, 0.67)
			var drop := source.lerp(receiver, pull) + Vector3.UP * 14.0 * sin(PI * pull)
			_balance_cord(p, source.lerp(drop, pull * pull), drop, phase, 6.0, Color(1, 1, 1, 0.87 * (1.0 - after)))
			p.quad("aether_dose", after, drop, p._axis() * 21.0, p._down() * 21.0,
					Color(1, 1, 1, 1.0 - smoothstep(0.78, 1.0, after)))


static func _pan(p, hook: Vector3, phase: float, alpha: float) -> void:
	var rim: Vector3 = hook + p._down() * 16.0
	var edge: Vector3 = p._axis() * 10.0
	var cord := Color(1, 0.90, 0.89, alpha)
	_balance_cord(p, hook, rim - edge, phase, 3.4, cord)
	_balance_cord(p, hook, rim + edge, phase, 3.4, cord)
	p.quad("aether_pan", phase, rim + p._down() * 3.0, p._axis() * 26.0,
			p._down() * 13.0, Color(0.29, 0.18, 0.38, alpha))
	p.quad("aether_pan", phase, rim + p._down() * 2.0, p._axis() * 22.0,
			p._down() * 10.0, Color(1, 1, 1, alpha))


static func _balance_cord(p, a: Vector3, b: Vector3, phase: float, width: float, tint: Color) -> void:
	var span := b - a
	var normal: Vector3 = p._axis().cross(p._down()).normalized()
	var across := normal.cross(span).normalized()
	p.quad("aether_filament", phase, (a + b) * 0.5, span, across * width, tint)

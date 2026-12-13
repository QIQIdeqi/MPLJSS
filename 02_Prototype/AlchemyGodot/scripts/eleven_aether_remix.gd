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
	if age < second:
		var departure: Vector2 = s.origin if age < first else s.a
		var head: Vector2 = s.pos
		var dir: Vector2 = s.dir
		var tail_length := minf(head.distance_to(departure), 44.0)
		_silk(p, head - dir * tail_length, head, phase, 0.86)
		p.ground("aether_shuttle", phase, head - dir * minf(tail_length * 0.5, 9.0),
				5.0, dir * 30.0, dir.orthogonal() * 17.0)
	if age >= first:
		var flare := clampf((age - first) / 0.18, 0.0, 1.0)
		if flare < 1.0:
			p.billboard("aether_knot", flare, s.a, 8.0, 34.0, 28.0, Color(1, 1, 1, 1.0 - flare))
	if age >= second:
		var flare := clampf((age - second) / (float(s.duration) - second), 0.0, 1.0)
		p.billboard("aether_knot", flare, s.b, 8.0, 38.0, 31.0, Color(1, 1, 1, 1.0 - flare))


static func _silk(p, a: Vector2, b: Vector2, phase: float, alpha: float) -> void:
	var span := b - a
	if span.length_squared() < 0.25:
		return
	p.ground("aether_filament", phase, (a + b) * 0.5, 4.0, span,
			span.normalized().orthogonal() * 7.0, Color(1, 1, 1, alpha))


static func _boiling_distillate(p) -> void:
	var age: float = p.time
	var start: Vector2 = p.state.points[0]
	var end: Vector2 = p.state.points[1]
	if age < 0.40:
		# The pocket of reagent travels along the floor before it boils over.
		var warm := age / 0.40
		p.billboard("aether_simmer", warm, p.state.pos, 3.0, 24.0 + warm * 24.0, 13.0 + warm * 5.0)
		return
	var returning := bool(p.state.get("reversal", false)) and age >= 0.72
	var pass_time := age - (0.72 if returning else 0.40)
	if pass_time < 0.32:
		var travel := end.direction_to(start) if returning else start.direction_to(end)
		var width := 57.6 * float(p.state.get("area_scale", 1.0))
		p.ground("aether_simmer", 0.28 + 0.48 * pass_time / 0.32, p.state.pos, 4.0,
				travel * 18.0, travel.orthogonal() * width, Color(0.95,0.84,1.0))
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
		var at := start.lerp(end, along)
		var fade := 1.0 - smoothstep(0.66, 1.0, phase)
		var tint := Color(1, 1, 1, fade)
		var area := float(p.state.get("area_scale", 1.0))
		p.billboard("aether_simmer", phase, at, 3.0, 58.0 * area, 16.0, tint)
		var plume := 1.0 - smoothstep(0.22, 0.92, phase)
		p.billboard("aether_eruption", phase, p.state.vents[index], 13.0 + 11.0 * plume,
				(39.0 + 8.0 * plume) * area, 28.0 + 30.0 * plume, tint)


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
		var pivot: Vector3 = p._point(player, 86.0)
		var tilt := lerpf(-6.0, 5.0, smoothstep(0.0, launch * 0.70, age))
		tilt *= 1.0 - smoothstep(launch * 0.70, launch, age)
		var arm: Vector3 = p._axis() * 18.0 + p._down() * tilt
		_balance_cord(p, pivot - arm, pivot + arm, phase, 4.0, Color(1, 0.85, 0.59, scale_alpha))
		p.billboard("aether_fulcrum", phase, player, 84.0, 12.0, 20.0, Color(1, 1, 1, scale_alpha))
		_pan(p, pivot - arm, phase, scale_alpha)
		_pan(p, pivot + arm, phase, scale_alpha)
	if age >= launch and age < impact:
		var flight := clampf((age - launch) / (impact - launch), 0.0, 1.0)
		var height := lerpf(80.0, 18.0, flight) + 9.0 * sin(PI * flight)
		p.billboard("aether_dose", flight, s.pos, height, 20.0, 20.0)
	elif age >= impact:
		var after := clampf((age - impact) / (float(s.duration) - impact), 0.0, 1.0)
		p.billboard("aether_knot", after, s.pos, 18.0, 31.0, 27.0, Color(1, 0.76, 0.47, 1.0 - after))
		if float(s.healed) > 0.0:
			var source: Vector3 = p._point(s.pos, 18.0)
			var receiver: Vector3 = p._point(player, 39.0)
			_balance_cord(p, source, receiver, phase, 4.5, Color(1, 1, 1, 0.87 * (1.0 - after)))
			var drop := source.lerp(receiver, ease(after, 0.55))
			p.quad("aether_dose", after, drop, p._axis() * 12.0, p._down() * 12.0,
					Color(1, 1, 1, 1.0 - smoothstep(0.78, 1.0, after)))
			p.billboard("aether_life", after, player, 39.0 + 13.0 * after, 23.0, 24.0,
					Color(1.12, 0.95, 0.70, 1.0 - after))


static func _pan(p, hook: Vector3, phase: float, alpha: float) -> void:
	var rim: Vector3 = hook + p._down() * 13.0
	var edge: Vector3 = p._axis() * 8.0
	var cord := Color(1, 0.85, 0.65, alpha)
	_balance_cord(p, hook, rim - edge, phase, 2.4, cord)
	_balance_cord(p, hook, rim + edge, phase, 2.4, cord)
	p.quad("aether_pan", phase, rim + p._down() * 2.0, p._axis() * 19.0,
			p._down() * 9.0, Color(1, 1, 1, alpha))


static func _balance_cord(p, a: Vector3, b: Vector3, phase: float, width: float, tint: Color) -> void:
	var span := b - a
	var normal: Vector3 = p._axis().cross(p._down()).normalized()
	var across := normal.cross(span).normalized()
	p.quad("aether_filament", phase, (a + b) * 0.5, span, across * width, tint)

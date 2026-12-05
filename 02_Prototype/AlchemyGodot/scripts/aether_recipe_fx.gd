extends RefCounted
## PixelFX layers are positioned from the combat state's seam, valve and discharge.
const COMBAT := preload("res://scripts/skills/aether_recipe_combat.gd")
const BASE_FX := preload("res://scripts/eleven_aether_remix.gd")
const SCALE_METAL := Color(0.92, 0.90, 0.98)


static func draw(p) -> void:
	if p.id == "combo_copy_film":
		_zipper(p)
	else:
		_valve(p)


static func _zipper(p) -> void:
	var s: Dictionary = p.state
	var age: float = p.time
	var a: Vector2 = s.a
	var b: Vector2 = s.b
	var center: Vector2 = s.center
	var axis := a.direction_to(b)
	if axis.is_zero_approx():
		axis = Vector2.RIGHT
	var cross_axis := axis.orthogonal()
	var phase := fposmod(age * 3.2, 1.0)
	var after := maxf(0.0, age - COMBAT.PINCH_AT)
	var fade := 1.0 - smoothstep(0.03, 0.24, after)
	var tint := Color(1, 1, 1, fade)
	var close := float(s.closure)
	var reveal := smoothstep(0.0, COMBAT.THREAD_AT, age)
	var sewing_tip := a.lerp(b, reveal)
	for side: int in [-1, 1]:
		var edge := cross_axis * float(side) * lerpf(7.5, 0.8, close)
		_thread(p, a + edge, sewing_tip + edge, phase, tint)
	if reveal < 1.0:
		p.ground("aether_shuttle", phase, sewing_tip, 8.0, axis * 28.0, cross_axis * 16.0)
	var length := a.distance_to(b)
	var teeth := clampi(ceili(length / 9.5), 2, 14)
	for i in teeth:
		var along := (float(i) + 0.5) / float(teeth)
		if along > reveal:
			continue
		var side := 1.0 if i % 2 == 0 else -1.0
		var zipped := close > 2.0 * minf(along, 1.0 - along)
		var at := a.lerp(b, along) + cross_axis * side * (1.5 if zipped else 6.5 * (1.0 - close))
		var tooth := (cross_axis * side + axis * (0.13 if zipped else 0.58)).normalized()
		p.ground("copy_film_strip", 0.4, at, 5.5, tooth * 10.0, tooth.orthogonal() * 5.0,
				Color(1.14, 1.09, 1.18, fade))
	if reveal > 0.0 and close < 1.0:
		for end: Vector2 in [a, b]:
			var at := end.lerp(center, close)
			var nose := end.direction_to(center)
			if nose.is_zero_approx():
				nose = axis
			p.ground("aether_shuttle", phase, at, 7.5, nose * 25.0, nose.orthogonal() * 18.0, tint)
	if s.pinched:
		var strike := clampf(after / 0.23, 0.0, 1.0)
		p.billboard("aether_knot", strike, center, 9.0, 47.0, 35.0, tint)
		for i in mini(4, s.contacts.size()):
			p.billboard("aether_knot", strike, s.contacts[i], 21.0, 23.0, 30.0, tint)


static func _thread(p, a: Vector2, b: Vector2, phase: float, tint: Color) -> void:
	var span := b - a
	if span.length_squared() > 0.25:
		p.ground("aether_filament", phase, (a + b) * 0.5, 4.0, span,
				span.normalized().orthogonal() * 5.0, tint)


static func _valve(p) -> void:
	var s: Dictionary = p.state
	var age: float = p.time
	var phase := fposmod(age * 2.5, 1.0)
	var filled := smoothstep(0.05, COMBAT.FILL_TIME, age)
	var deploy := smoothstep(0.0, 0.18, age)
	var exhausted: bool = s.mode == "empty"
	var triggered: bool = s.mode == "vent"
	var release := maxf(0.0, age - float(s.release_at))
	var fade := clampf((float(s.end_at) - age) / 0.14, 0.0, 1.0)
	var tint := Color(1, 1, 1, fade)
	var metal := Color(SCALE_METAL, fade)
	var x: Vector3 = p._axis()
	var y: Vector3 = p._down()
	if x.dot(p._ground(s.pose_direction)) < 0.0:
		x = -x
	var pivot: Vector3 = p._point(s.player_pos, 108.0)
	var swing := (4.0 + sin(age * 13.0) * 1.5) * filled
	var remaining := 1.0
	if triggered:
		swing = lerpf(swing, -13.0, smoothstep(0.0, 0.12, release))
		remaining -= smoothstep(0.10, 0.32, release)
	elif exhausted:
		swing *= 1.0 - smoothstep(0.0, 0.22, release)
		remaining -= smoothstep(0.0, 0.26, release)
	var arm := x * lerpf(3.0, 30.0, deploy) + y * swing
	var boiler_hook := pivot + arm
	var weight_hook := pivot - arm
	var drop := y * lerpf(2.0, 16.0, deploy)
	var boiler := boiler_hook + drop
	var weighing := weight_hook + drop
	BASE_FX._balance_cord(p, weight_hook, boiler_hook, phase, 6.0, metal)
	p.quad("aether_fulcrum", phase, pivot, x * 15.0, y * 24.0, tint)
	# Two broad pan silhouettes remain visible throughout the window, even before the counterweight falls.
	_hangers(p, weight_hook, weighing, x * 11.0, phase, metal)
	p.quad("aether_pan", phase, weighing + y * 4.0, x * 26.0, y * 14.0, tint)
	_hangers(p, boiler_hook, boiler, x * 13.0, phase, metal)
	p.quad("aether_pan", phase, boiler + y * 3.0, x * 30.0, y * 18.0, tint)
	var rim := boiler - y * 1.0
	if filled * remaining > 0.01:
		var size := 7.0 + filled * remaining * 12.0
		p.quad("aether_simmer", phase, rim - y * 2.0, x * 23.0, y * size, tint)
		p.quad("aether_eruption", phase, rim - y * 6.0, x * 14.0, y * size, Color(1, 1, 1, 0.68 * fade))
	var outlet := rim + x * 15.0 - y * 2.0
	p.quad("distill_mouth", phase, outlet, x * 11.0 - y * 3.0, y * 5.0, metal)
	if triggered:
		var force := clampf(float(s.absorbed) / (12.0 * float(s.power)), 0.0, 1.0)
		var fall := smoothstep(0.0, 0.12, release)
		var weight := weighing - y * lerpf(21.0, 4.0, fall)
		var size := 7.0 + 10.0 * force
		p.quad("star_copper", 0.28, weight, x * size, y * size, metal)
		if not s.target.is_empty():
			var impact: Vector3 = p._point(s.jet_end, 18.0)
			_steam_jet(p, outlet, impact, release, force, fade)
			if s.landed and release >= COMBAT.JET_HIT_AT:
				var burst := clampf((release - COMBAT.JET_HIT_AT) / 0.22, 0.0, 1.0)
				p.billboard("valve_steam", burst, s.impact, 17.0 + burst * 12.0, 32.0 + burst * 14.0,
						29.0, Color(1, 1, 1, fade * (1.0 - burst)))
		else:
			_steam_jet(p, outlet, outlet + x * 12.0 - y * 36.0, release, 0.4, fade)
	elif exhausted:
		var puff := clampf(release / 0.32, 0.0, 1.0)
		p.quad("valve_steam", puff, rim - y * (9.0 + puff * 18.0), x * (10.0 + puff * 14.0),
				y * (11.0 + puff * 9.0), Color(1, 1, 1, (1.0 - puff) * 0.68))


static func _hangers(p, hook: Vector3, rim: Vector3, edge: Vector3, phase: float, tint: Color) -> void:
	BASE_FX._balance_cord(p, hook, rim - edge, phase, 2.7, tint)
	BASE_FX._balance_cord(p, hook, rim + edge, phase, 2.7, tint)


static func _steam_jet(p, outlet: Vector3, impact: Vector3, since: float, force: float, fade: float) -> void:
	if since < 0.08 or since >= 0.46:
		return
	var x: Vector3 = p._axis()
	var y: Vector3 = p._down()
	var travel := clampf((since - 0.08) / (COMBAT.JET_HIT_AT - 0.08), 0.0, 1.0)
	var clear := smoothstep(0.26, 0.46, since)
	var length := outlet.distance_to(impact)
	var count := clampi(ceili(length / 16.0), 2, 14)
	for i in count:
		var t := float(i) / float(count - 1)
		if t > travel or (clear > 0.0 and t < clear):
			continue
		var wobble := sin(t * TAU * 1.5 + since * 8.0) * 1.6 * t
		var at := outlet.lerp(impact, t) - y * (sin(t * PI) * 4.0 + wobble)
		var width := lerpf(10.0, 27.0 + force * 11.0, t)
		var frame := clampf(0.12 + 0.48 * t + since - 0.08, 0.0, 0.98)
		p.quad("valve_steam", frame, at, x * width, y * (width * 0.72),
				Color(1, 1, 1, fade * (0.94 - 0.32 * clear)))

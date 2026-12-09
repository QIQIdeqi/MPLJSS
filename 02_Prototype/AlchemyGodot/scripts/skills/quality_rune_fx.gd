extends RefCounted
## Rune events share the same PixelFX quads in the HD world and in the canvas arena.
const ID := "quality_rune_fx"

static func render(p, delta: float) -> bool:
	var state: Dictionary = p.state
	if state.get("finished", false):
		return false
	p.time += delta
	var age := float(p.time)
	var duration := float(state.get("duration", 0.4))
	if duration > 0.0 and age >= duration:
		return false
	# A paid transfer finishes at the last visible position if its recipient disappears.
	var transfer: bool = p.event_name in ["link_hit", "overflow"]
	if state.has("source_body"):
		if is_instance_valid(state.source_body) and not state.source_body.is_queued_for_deletion() and state.source_body.visible:
			p.source = state.source_body.position
		elif not transfer:
			return false
	if state.has("target_body"):
		if is_instance_valid(state.target_body) and not state.target_body.is_queued_for_deletion() and state.target_body.visible:
			p.aim = state.target_body.position
		elif not transfer:
			return false
	var from: Vector2 = p.source
	var to: Vector2 = p.aim
	var progress := clampf(age / maxf(duration, 0.001), 0.0, 1.0)
	var fade := 1.0 - smoothstep(0.58, 1.0, progress)
	var shimmer := 0.4 + 0.13 * sin(age * 7.0)
	match String(p.event_name):
		"link":
			# Both anchors sit at torso height so moving the camera or the enemies preserves contact.
			_strand(p, "aether_filament", from, to, 17, 6, shimmer, Color(1.0, 0.88, 1.0, 0.82))
			for anchor: Vector2 in [from, to]:
				p.billboard("crystal_prism", shimmer, anchor, 17, 13, 13, Color(1.0, 0.74, 0.99))
		"link_hit":
			var moving := from.lerp(to, smoothstep(0.0, 0.82, progress))
			p.billboard("crystal_prism", 0.35, moving, 17, 20, 19, Color(1.0, 0.86, 1.0, fade))
			if progress > 0.62:
				p.billboard("aether_knot", (progress - 0.62) / 0.38, to, 17, 32, 30)
		"film":
			p.billboard("roller_glass", shimmer, from, 30, 66, 82, Color(0.82, 1.0, 0.96, 0.74))
		"film_hit":
			p.billboard("roller_glass", 0.22 + progress * 0.45, from, 30,
					66 + 10 * progress, 82 + 8 * progress, Color(1.0, 1.0, 1.0, fade))
			p.billboard("water_crown", 0.15 + progress * 0.69, from, 26, 64, 49, Color(0.78, 1.0, 1.0, fade))
		"slowfield":
			_slow_current(p, from, float(state.get("radius", 128.0)), age)
		"overflow":
			var t := ease(progress, 0.72)
			var moving := from.lerp(to, t)
			var lift := 14 + 18 * sin(PI * t)
			_strand(p, "star_trace", from.lerp(to, maxf(0.0, t - 0.17)), moving, lift, 5, 0.48, Color(1.0, 0.8, 0.6, fade))
			p.billboard("aether_dose", 0.20 + t * 0.38, moving, lift, 23, 20, Color(1.0, 0.9, 0.65, fade))
		"decoy":
			var lift := 19.0 + 2.0 * sin(6.5 * age)
			p.billboard("wax_effigy", shimmer, from, lift, 42, 50, Color(0.91, 0.78, 1.0, 0.83 * fade))
		"pin":
			p.ground("stone_fault", 0.48, to, 1.0, Vector2(33, 0), Vector2(0, 21), Color(0.73, 0.85, 1.0, fade))
			p.billboard("crystal_jaws", shimmer, to, 5, 37, 17, Color(0.91, 0.95, 1.0, fade))
		"store", "store_heal":
			_stored_heal(p, from, progress, p.event_name == "store_heal")
		"trap":
			p.ground("wax_seal", shimmer, from, 2.0, Vector2(38, 5), Vector2(-6, 29), Color(1.0, 0.82, 0.55, 0.94))
			p.billboard("roller_garnet", shimmer, from, 7, 16, 15, Color(1.0, 0.97, 0.78))
		"trap_fire":
			p.ground("wax_seal", 0.30 + progress * 0.46, from, 2.0, Vector2.RIGHT * (38 + 12 * progress),
					Vector2.DOWN * (29 + 8 * progress), Color(1.0, 0.82, 0.55, fade))
			p.billboard("star_spark", progress * 0.75, from, 8, 38, 36, Color(1.0, 1.0, 0.85, fade))
		"reserve_hit":
			p.billboard("distill_dew", 0.41, to, 17 + 10 * (1.0 - progress), 13, 17, Color(0.91, 1, 0.78, fade))
			p.billboard("water_crown", 0.16 + 0.67 * progress, to, 12, 36, 26, Color(0.85, 1, 0.63, fade))
		"focus", "focus_hit":
			_focus(p, from, to, progress, p.event_name == "focus_hit")
		_:
			return false
	return true


static func _strand(p, sheet: String, from: Vector2, to: Vector2, lift: float,
		width: float, frame: float, tint: Color) -> void:
	var span := to - from
	if span.length_squared() < 1.0:
		return
	p.ground(sheet, frame, (from + to) * 0.5, lift, span, span.orthogonal().normalized() * width, tint)


static func _slow_current(p, at: Vector2, radius: float, age: float) -> void:
	# Three drifting crests at different depths leave the character and incoming shots readable.
	for i in 3:
		var angle := 0.28 + float(i) * TAU / 3.0
		var radial := Vector2.RIGHT.rotated(angle)
		var phase := fposmod(age * 0.8 + float(i) / 3.0, 1.0)
		var alpha := 0.30 + 0.36 * sin(PI * phase)
		var center := at + radial * radius * (0.42 + 0.42 * phase)
		p.ground("water_crest", 0.23 + 0.43 * phase, center, 2.0, radial.orthogonal() * radius * 0.57,
				radial * radius * 0.27, Color(0.62, 0.91, 1.0, alpha))


static func _stored_heal(p, at: Vector2, t: float, pay: bool) -> void:
	var flask := at + Vector2(15, 0)
	var fade := 1.0 - smoothstep(0.66, 1.0, t)
	p.billboard("water_glass", 0.42, flask, 21, 16, 20, Color(0.79, 1, 0.83, fade))
	var path := smoothstep(0.08, 0.84, t)
	var bead := flask.lerp(at, path) if pay else at.lerp(flask, path)
	p.billboard("distill_dew", 0.42, bead, 21 + 8 * sin(PI * path), 9, 12, Color(0.92, 1, 0.73, fade))
	if pay:
		p.billboard("aether_life", 0.22 + t * 0.48, at, 24 + t * 7, 17, 19, Color(1, 1, 1, fade))


static func _focus(p, from: Vector2, to: Vector2, t: float, hit: bool) -> void:
	var dir := from.direction_to(to)
	if dir.is_zero_approx():
		dir = Vector2.RIGHT
	var side := dir.orthogonal()
	var host := String(p.state.get("host", ""))
	var fade := 1.0 - smoothstep(0.50, 1.0, t)
	var phase := 0.25 + 0.42 * t
	if host == "sk_roasting_sieve":
		if hit:
			p.billboard("star_impact", phase, to, 4, 39, 27, Color(1, 1, 1, fade))
		else:
			p.billboard("recipe_lamp_bowl", 0.38, to, 48, 42, 16)
			for i: float in [-1.0, 0.0, 1.0]:
				var grain := to + side * i * 17.0 * (1.0 - t)
				p.billboard("star_coal", phase, grain, lerpf(40.0, 9.0, t * t), 14, 12)
		return
	var ray := "crystal_ray"
	var marker := "crystal_prism"
	var spark := "crystal_splinter"
	var width := 7.0
	if host == "sk_wash_bottle":
		ray = "water_jet"
		marker = "water_glass"
		spark = "water_crown"
		width = 19.0
	elif host == "sk_carbon_paper":
		ray = "star_ribbon"
		marker = "star_ribbon"
		spark = "star_spark"
		width = 9.0
	if hit:
		p.billboard(spark, 0.14 + 0.66 * t, to, 13, 37, 31, Color(1, 1, 1, fade))
		return
	# The three paths share a single endpoint. Cap their length to keep distant targets readable.
	var reach := minf(105.0, from.distance_to(to))
	var mouth := to - dir * reach
	p.billboard(marker, 0.4, mouth, 15, 20, 23)
	for i: float in [-1.0, 0.0, 1.0]:
		var start := mouth + side * i * minf(16.0, reach * 0.36)
		var front := start.lerp(to, 0.2 + 0.8 * smoothstep(0.0, 0.85, t))
		_strand(p, ray, start, front, 14, width, phase, Color.WHITE)

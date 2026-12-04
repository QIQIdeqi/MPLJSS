extends RefCounted
## Every visible surface uses a baked upstream PixelFX animation.

static func draw(p) -> void:
	match p.id:
		"combo_polarizer":
			_cage(p)
		"combo_crystal_rollers":
			_core(p)


static func _cage(p) -> void:
	var s: Dictionary = p.state
	var t: float = s.age
	var center: Vector2 = s.center
	var fold := smoothstep(0.0, 0.20, t)
	var charge := smoothstep(0.20, 0.80, t)
	var recoil := smoothstep(0.80, 0.95, t)
	var fade := 1.0 - smoothstep(0.87, 1.04, t)
	var reach := (0.22 + 0.78 * fold) * (1.0 - recoil * 0.91)
	var height := (8.0 + 37.0 * fold + 9.0 * charge) * (1.0 - recoil * 0.72)
	if fold > 0.1 and not s.collapsed:
		p.ground_clipped("crystal_prism", 0.32 + 0.28 * charge, center, 1.0,
				Vector2.RIGHT * 120.0 * reach, Vector2.DOWN * 120.0 * reach, s.outline,
				Color(0.62, 0.96, 1.0, 0.15 + 0.28 * charge))
	# The three physical walls fold into one triangular prism around the fixed
	# footpoint. Each standing face has a mica body and a bright upper facet.
	for segment: PackedVector2Array in s.faces:
		var a := center.lerp(segment[0], reach)
		var b := center.lerp(segment[1], reach)
		var mid := (a + b) * 0.5
		var edge: Vector3 = p._ground(b - a)
		var inward := center.lerp(mid, lerpf(0.46, 0.75, fold) - 0.29 * recoil)
		var low: Vector3 = p._point(mid, 2.0)
		var high: Vector3 = p._point(inward, height)
		var facing := 0.23 if mid.y >= center.y else -0.08
		var tint := Color(0.74 + facing, 0.97, 1.0, fade * (0.62 + 0.26 * charge))
		p.quad("crystal_mica", 0.25 + 0.36 * charge, (low + high) * 0.5, edge,
				low - high, tint)
		p.quad("crystal_ray", fposmod(0.25 + t * 0.73, 1.0), high, edge * 0.83,
				(high - low).normalized() * (5.0 + 4.0 * charge), Color(0.75, 0.99, 1.0, fade))
		# A vertical shard at the shared vertex makes the hinge and its height readable.
		if segment[0].distance_to(center) > 62.0:
			p.billboard("crystal_prism", 0.28 + 0.31 * charge, a, height * 0.48,
					(10.0 + charge * 3.0) * fade, height, Color(0.88, 1.0, 1.0, fade))
	if t >= 0.80:
		var phase := clampf((t - 0.80) / 0.24, 0.0, 1.0)
		p.billboard("crystal_splinter", phase, center, 20.0,
				lerpf(46.0, 88.0, phase), lerpf(30.0, 59.0, phase),
				Color(0.88, 1.0, 1.0, 1.0 - smoothstep(0.69, 1.0, phase)))


static func _core(p) -> void:
	var s: Dictionary = p.state
	var t: float = s.age
	var pos: Vector2 = s.pos
	var axis: Vector2 = s.axis
	var appear := 0.24 + 0.76 * smoothstep(0.0, 0.16, t)
	var fade := 1.0
	if s.ended_at >= 0.0:
		fade = 1.0 - smoothstep(s.ended_at, s.ended_at + 0.17, t)
	var radius := float(s.radius) * appear
	var phase := fposmod(float(s.spin) / TAU, 1.0)
	var spin: float = s.spin * (-1.0 if axis.x < 0.0 else 1.0)
	var lit := 0.0
	if s.growth_at >= 0.0:
		lit = 1.0 - smoothstep(s.growth_at, s.growth_at + 0.13, t)
	var center: Vector3 = p._point(pos, radius)
	var right: Vector3 = p._axis()
	var down: Vector3 = p._down()
	if s.distance > 0.0:
		var dust := pos - axis * radius * 0.66
		p.ground("crystal_settling_grit", 0.12 + 0.70 * phase, dust, 1.0, axis.orthogonal() * radius * 1.4,
				axis * radius * 2.2, Color(0.82, 0.79, 1.0, fade * 0.73))
	# Each tooth leans into the turn. Its long edge is shared with the stone
	# and its exposed point reaches the actual collision envelope.
	var teeth: int = 6 + int(s.tier) * 2
	for i in teeth:
		var angle := spin + i * TAU / teeth
		var outward := right * cos(angle) + down * sin(angle)
		var tangent := -right * sin(angle) + down * cos(angle)
		var blade := (outward + tangent * 0.40).normalized()
		var width_axis := (tangent - outward * 0.40).normalized()
		var silver := Color(0.95, 0.95, 1.0, fade) if i % 2 == 0 else Color(0.78, 0.89, 1.0, fade)
		p.quad("crystal_prism", 0.52, center + outward * radius * 0.76,
				width_axis * radius * 0.77, -blade * radius * 0.90, silver)
	# The stabilized boulder covers about 24 x 20 pixels of a padded 59 x 39
	# atlas cell. Use its intact early frame so the rock fills the tooth roots.
	p.billboard("crystal_shell", 0.02, pos, radius, radius * 3.85, radius * 3.0,
			Color(1.0, 0.96, 1.0, fade), spin)
	# Three narrow mineral inclusions follow the curvature of the turning face.
	# The exposed rock between the flakes remains the dominant surface.
	for j in 3:
		var angle := spin + j * TAU / 3.0 + 0.38
		var radial := right * cos(angle) + down * sin(angle)
		var tangent := -right * sin(angle) + down * cos(angle)
		var vein := (radial + tangent * 0.65).normalized()
		var across := (tangent - radial * 0.65).normalized()
		var tint := Color(0.79 + 0.19 * lit, 0.96, 1.0, fade)
		p.quad("crystal_mica", 0.32 + 0.12 * j, center + radial * radius * 0.37,
				across * radius * (0.23 if j == 1 else 0.34), vein * radius * 0.81, tint)
	if lit > 0.02:
		p.billboard("crystal_splinter", 0.2 + (1.0 - lit) * 0.5, pos, radius,
				radius * 1.95, radius * 1.95, Color(0.93, 0.87, 1.0, lit * fade))

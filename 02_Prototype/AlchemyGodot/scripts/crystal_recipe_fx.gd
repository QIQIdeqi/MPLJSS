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
				Color(0.78, 0.84, 0.93, 0.15 + 0.28 * charge))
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
		var facing := 1.0 if mid.y >= center.y else 0.78
		var tint := Color(facing, facing, minf(1.0, facing + 0.07), fade * (0.62 + 0.26 * charge))
		p.quad("crystal_mica", 0.25 + 0.36 * charge, (low + high) * 0.5, edge,
				low - high, tint)
		p.quad("crystal_ray", fposmod(0.25 + t * 0.73, 1.0), high, edge * 0.83,
				(high - low).normalized() * (5.0 + 4.0 * charge), Color(0.96, 0.98, 1.0, fade))
		# A vertical shard at the shared vertex makes the hinge and its height readable.
		if segment[0].distance_to(center) > 62.0:
			p.billboard("crystal_prism", 0.28 + 0.31 * charge, a, height * 0.48,
					(10.0 + charge * 3.0) * fade, height, Color(0.95, 0.97, 1.0, fade))
	if t >= 0.80:
		var phase := clampf((t - 0.80) / 0.24, 0.0, 1.0)
		p.billboard("crystal_splinter", phase, center, 20.0,
				lerpf(46.0, 88.0, phase), lerpf(30.0, 59.0, phase),
				Color(0.97, 0.98, 1.0, 1.0 - smoothstep(0.69, 1.0, phase)))


static func _core(p) -> void:
	var s: Dictionary = p.state
	var t: float = s.age
	var pos: Vector2 = s.pos
	var direction: Vector2 = s.axis
	var radius := float(s.radius) * (0.24 + 0.76 * smoothstep(0.0, 0.16, t))
	var fade := 1.0
	if s.ended_at >= 0.0:
		fade = 1.0 - smoothstep(s.ended_at, s.ended_at + 0.17, t)

	# The physical spin increases with distance on both legs. Unwind the
	# completed return distance so the gem reverses without a jump at the turn.
	var spin := float(s.spin)
	var outward := direction
	if s.returning:
		spin -= 2.0 * float(s.distance) / float(s.radius)
		outward = -direction
	var handedness := signf(outward.x) if absf(outward.x) > 0.12 else signf(outward.y)
	var angle := spin * handedness
	var phase := fposmod(spin / TAU, 1.0)
	var seated := radius * 0.82
	p.ground("roller_garnet", phase, pos, 0.5, Vector2.RIGHT * radius * 1.62,
			Vector2.DOWN * radius * 0.67, Color(0.12, 0.14, 0.18, fade * 0.52))
	if t >= 0.14:
		var trail := pos - direction * radius * 0.94
		p.ground("crystal_settling_grit", 0.18 + 0.61 * fposmod(t * 2.3, 1.0), trail, 1.0,
				direction.orthogonal() * radius * 1.48, direction * radius * 2.0,
				Color(0.78, 0.82, 0.88, fade * 0.75))

	# One faceted stone is visible inside the two moving bands. The outer
	# band is the widest part of the roller and scales with the hit diameter.
	p.billboard("roller_glass", phase, pos, seated, radius * 2.32, radius * 2.20,
			Color(1.0, 1.0, 1.0, fade), angle)
	p.billboard("roller_garnet", phase, pos, seated, radius * 1.22, radius * 1.26,
			Color(1.0, 1.0, 1.0, fade), angle + 0.24)

	# Motes of ore converge on the bright mineral core at each real growth contact.
	if s.growth_at >= 0.0 and t < s.growth_at + 0.23:
		var intake := clampf((t - float(s.growth_at)) / 0.23, 0.0, 1.0)
		var side := direction.orthogonal()
		for i in 3:
			var residual := 1.0 - intake
			var offset := direction * (0.8 + i * 0.18) + side * (float(i) - 1.0) * 0.78
			var at := pos + offset * radius * residual
			var lift := seated + sin(PI * intake) * radius * (0.23 + i * 0.08)
			var size := radius * (0.26 - i * 0.035) * residual
			p.billboard("roller_garnet", 0.16 + i * 0.27, at, lift, size, size * 1.35,
					Color(0.94, 0.97, 1.0, fade * residual), angle + i * 1.7)

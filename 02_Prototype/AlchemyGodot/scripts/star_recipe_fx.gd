extends RefCounted

const COMBAT := preload("res://scripts/skills/star_recipe_combat.gd")


static func draw(p) -> void:
	if p.id == "combo_moth_lamp":
		_fuse(p)
	else:
		_cast_star(p)


static func _fuse(p) -> void:
	var points: PackedVector2Array = p.state.points
	var t: float = p.time
	var phase := fposmod(t * 1.6, 1.0)
	var fade := 1.0 - smoothstep(float(p.state.done_at), float(p.state.done_at) + 0.20, t) if is_finite(p.state.done_at) else 1.0
	var consumed: float = p.state.burned
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
	var laid := total * smoothstep(0.0, 0.14, t)
	var walked := 0.0
	var heading := Vector2.RIGHT
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var length := a.distance_to(b)
		if length < 0.01:
			continue
		var dir := a.direction_to(b)
		if i == mini(int(p.state.segment), points.size() - 1):
			heading = dir
		var lit := clampf(consumed - walked, 0.0, length)
		var visible := clampf(laid - walked, 0.0, length)
		_strip(p, a, dir, 0.0, lit, 8.0, "star_ribbon", 0.95, Color(0.44, 0.30, 0.27, fade * 0.65))
		_strip(p, a, dir, lit, visible, 8.0, "star_ribbon", 0.55, Color(1.0, 0.94, 0.84, fade))
		_strip(p, a, dir, maxf(0, consumed - walked - 23.0), lit, 12.0, "star_trace", phase, Color(1.0, 0.88, 0.64, fade))
		walked += length
		# A glint at each fixed bend guides the eye to the next hot junction.
		if laid >= walked - 0.01 and consumed < walked:
			var glow := 1.0 - smoothstep(0.0, 48.0, walked - consumed)
			p.billboard("star_spark", 0.22, b, 3.0, 8.0 + 7.0 * glow, 7.0 + 5.0 * glow,
				Color(1.0, 0.96, 0.85, 0.70 + 0.30 * glow))
	if t >= COMBAT.IGNITION:
		var point: Vector2 = p.state.pos
		var width := COMBAT.FUSE_RADIUS * 2.0
		p.ground("star_burn", phase, point - heading * 4.0, 4.0, heading * 30.0,
			heading.orthogonal() * width, Color(1, 0.91, 0.62, fade))
		p.billboard("star_spark", fposmod(t * 4.5, 0.74), point, 6.0, 23.0, 19.0, Color(1.0, 0.99, 0.93, fade))


static func _strip(p, a: Vector2, dir: Vector2, start: float, end: float, width: float, key: String, phase: float, tint: Color) -> void:
	if end - start > 0.1:
		p.ground(key, phase, a + dir * (start + end) * 0.5, 2.0, dir * (end - start), dir.orthogonal() * width, tint)


static func _cast_star(p) -> void:
	var s: Dictionary = p.state
	var t: float = p.time
	var phase := fposmod(t * 2.6, 1.0)
	if t < COMBAT.SPIN_UP:
		var blend := clampf(t / COMBAT.SPIN_UP, 0.0, 1.0)
		var angle := TAU * (0.2 * blend + 1.7 * blend * blend)
		var c: Vector2 = s.origin
		for i in 3:
			var axis := Vector2.RIGHT.rotated(angle + TAU * float(i) / 3.0)
			var drop := c + axis * lerpf(24.0, 4.0, blend)
			p.ground("star_coal", phase, drop, 20.0, axis.orthogonal() * 24.0, axis * 11.0,
				Color(1, 0.85, 0.55, 1.0 - 0.4 * blend))
		_copper_star(p, c, Vector2(s.dir), 12.0 + 16.0 * blend, angle, 1.0)
	elif s.parent.live:
		_flying_star(p, s.parent, 29.0, 1.0)
	if is_finite(s.burst_at):
		var after := t - float(s.burst_at)
		if after < 0.18:
			p.billboard("recipe_rivet_thud", clampf(after / 0.18, 0.0, 1.0), s.burst, 16.0, 45.0, 31.0,
				Color(1.0, 0.98, 0.91, 1.0 - smoothstep(0.08, 0.18, after)))
	for shard: Dictionary in s.children:
		if shard.live:
			_flying_star(p, shard, 19.0, 0.96)
	if not s.arc.is_empty():
		_flying_star(p, s.arc, 19.0, 1.0)


static func _flying_star(p, shot: Dictionary, size: float, alpha: float) -> void:
	var dir: Vector2 = shot.dir
	var pos: Vector2 = shot.pos
	var tail := minf(shot.origin.distance_to(pos), size * 1.35)
	if tail > 0.1:
		p.ground("star_coal", fposmod(p.time * 2.2, 1.0), pos - dir * tail * 0.50, 16.0,
			dir * tail, dir.orthogonal() * size * 0.60, Color(1, 0.84, 0.58, alpha))
	_copper_star(p, pos, dir, size, float(p.time) * 18.0, alpha)


static func _copper_star(p, at: Vector2, dir: Vector2, size: float, angle: float, alpha: float) -> void:
	# Cross two rotating profiles of the copper mold. The shared molten hub survives the split.
	var blade := dir.rotated(angle)
	var cool := Color(0.94, 0.70, 0.55, alpha)
	p.ground("star_copper", 0.30, at, 18.0, blade * size, blade.orthogonal() * (size * 0.32), cool)
	p.ground("star_copper", 0.50, at, 18.7, blade.orthogonal() * size, -blade * (size * 0.32), Color(1.0, 0.88, 0.68, alpha))
	p.billboard("star_hammerstone", fposmod(angle / TAU, 1.0), at, 19.0, size * 0.42, size * 0.40,
		Color(1.0, 0.97, 0.90, alpha), angle)

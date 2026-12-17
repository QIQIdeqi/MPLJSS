extends RefCounted

## Snapshot of the single skill's footprint. All measurements are in world pixels.
## The two sides and the finisher use this same contour, never one hit per side.
const RULES := preload("res://scripts/run/quality_reactions.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const DATA := preload("res://data/skills/skill_data.gd")
const U := DATA.UNIT

static func create(id: String, origin: Vector2, focus: Vector2, partner: Vector2,
		motion: Vector2, clip: Callable, stage: int) -> Dictionary:
	var dir := origin.direction_to(focus)
	if dir.is_zero_approx():
		dir = Vector2.RIGHT
	var c := {"form":RULES.form(id), "start":focus, "end":focus, "radius":U * 1.1,
		"angle":0.0, "square":false, "sides":[]}
	match c.form:
		"area":
			var row := CATALOG.definition(id, DATA.by_id(id))
			var size = row.get("radius_units", 1.0)
			c.radius = U * maxf(1.0, float(size[0]) if size is Array else float(size))
			c.square = id == "sk_copper_stamp"
		"self":
			c.start = origin
			c.end = origin
			c.radius = 2.5 * U
		"line", "path":
			if c.form == "path" and not motion.is_zero_approx():
				dir = motion.normalized()
			c.start = origin
			c.end = clip.call(origin, origin + dir * U * (5.0 if c.form == "line" else 3.5))
			c.radius = 0.5 * U
		"chain":
			if partner.is_finite():
				c.end = clip.call(focus, focus.move_toward(partner, 4.0 * U))
			else:
				# A distant solitary enemy must be included at the end of the segment.
				c.start = clip.call(focus, focus.move_toward(origin, 4.0 * U))
			c.radius = 0.5 * U
		"sweep":
			_sweep(c, id, origin, focus, dir, clip, stage)
	return c

static func _sweep(c: Dictionary, id: String, origin: Vector2, focus: Vector2,
		dir: Vector2, clip: Callable, stage: int) -> void:
	match id:
		"sk_magnesium_ribbon":
			var path := PackedVector2Array()
			var start: Vector2 = clip.call(focus, focus - 1.2 * U * dir)
			path.append(start)
			# Sample the same alternating S-bend as the base ribbon.
			var width := (0.49 + 0.08 * stage) * U * (1 if stage == 0 else -1)
			for i in range(1, 17):
				var t := i / 16.0
				var bend := sin(t * TAU) * (0.88 + 0.22 * cos(t * TAU))
				var p := focus + dir * lerpf(-1.2, 1.2, t) * U + dir.orthogonal() * bend * width
				var next: Vector2 = clip.call(path[-1], p)
				path.append(next)
				if not next.is_equal_approx(p):
					break
			c.start = start
			c.end = path[-1]
			c.radius = 0.18 * U
			c.path = path
		"sk_calcite_anvil", "sk_wraith_whale":
			var wall := id == "sk_calcite_anvil"
			c.start = clip.call(focus, focus - dir * U * (0.75 if wall else 0.9))
			c.end = clip.call(focus, focus + dir * U * (1.0 if wall else 0.9))
			c.radius = U * (0.75 if wall else 0.45)
			c.box = true
		_:
			var row := CATALOG.definition(id, DATA.by_id(id))
			var half := float(row.get("half_angle_degrees", 30.0))
			c.angle = deg_to_rad(64.0 if id == "sk_carbon_paper" else 2.0 * half)
			c.start = origin
			c.radius = float(row.get("range_units", 3.0)) * U
			c.end = clip.call(origin, origin + dir * c.radius)

static func segment(point: Vector2, a: Vector2, b: Vector2) -> Vector2:
	return a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(point, a, b)

## Closest point on the central path for pulls and line-of-sight checks.
static func axis(c: Dictionary, point: Vector2) -> Vector2:
	if not c.has("path"):
		return segment(point, c.start, c.end)
	var path: PackedVector2Array = c.path
	var closest := path[0]
	for i in range(1, path.size()):
		var p := segment(point, path[i - 1], path[i])
		if p.distance_squared_to(point) < closest.distance_squared_to(point):
			closest = p
	return closest

## Clearance from the true footprint, including corners and the sector's outer arc.
## Zero is inside. One comparison selects inner hit, fringe hit, or miss.
static func gap(c: Dictionary, point: Vector2, on_axis: Vector2) -> float:
	var start: Vector2 = c.start
	var end: Vector2 = c.end
	var r: float = c.radius
	if c.square:
		return ((point - start).abs() - Vector2.ONE * r).max(Vector2.ZERO).length()
	if c.angle > 0.0:
		var dir := start.direction_to(end)
		var delta := point - start
		var angle := dir.angle_to(delta)
		if absf(angle) <= c.angle * 0.5:
			return maxf(0.0, delta.length() - r)
		var edge := start + dir.rotated(signf(angle) * c.angle * 0.5) * r
		return point.distance_to(segment(point, start, edge))
	if c.has("box"):
		var local := (point - start).rotated(-(end - start).angle())
		var corner := Vector2(clampf(local.x, 0.0, start.distance_to(end)), clampf(local.y, -r, r))
		return local.distance_to(corner)
	return maxf(0.0, point.distance_to(on_axis) - r)

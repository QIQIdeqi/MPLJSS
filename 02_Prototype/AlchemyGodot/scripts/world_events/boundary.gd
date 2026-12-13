extends RefCounted
## World-pixel line segments. Both renderers consume these same pairs.
static func circle(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 128:
		points.append(center + Vector2.from_angle(TAU * i / 128.0) * radius)
	return points

static func box(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y)])

static func segments(paths: Array[PackedVector2Array], dashed := false) -> PackedVector2Array:
	var lines := PackedVector2Array()
	for path in paths:
		for i in path.size():
			var a := path[i]
			var b := path[(i + 1) % path.size()]
			if not dashed:
				lines.append(a)
				lines.append(b)
				continue
			# Fit whole dash periods into each side so the corners are balanced.
			var count := maxi(1, roundi(a.distance_to(b) / 32.0))
			for n in count:
				lines.append(a.lerp(b, (n + 0.17) / count))
				lines.append(a.lerp(b, (n + 0.83) / count))
	return lines

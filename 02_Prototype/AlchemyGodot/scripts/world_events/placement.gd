extends RefCounted
## Work with streamed layouts, not fixed scene coordinates or random timers at spawn.
const ARENA := 167.0

static func choose(field: Node2D, direction: Vector2, used: Dictionary, rng: RandomNumberGenerator) -> Vector2:
	var origin: Vector2 = field.player.position
	var best := Vector2.INF
	var merit := -INF
	for coord: Vector2i in field.infinite_layout.active_chunks:
		if used.has(coord):
			continue
		var layout: Dictionary = field.infinite_layout.active_chunks[coord]
		var bounds: Rect2 = layout.bounds.grow(-ARENA - 12.0)
		if not layout.bounds.grow(580.0).has_point(origin):
			continue
		for y in range(ceili(bounds.position.y / 48.0) * 48, floori(bounds.end.y) + 1, 48):
			for x in range(ceili(bounds.position.x / 48.0) * 48, floori(bounds.end.x) + 1, 48):
				var candidate := Vector2(x, y)
				var offset := candidate - origin
				var distance := offset.length()
				if distance < 323.0 or distance > 525.0 or direction.dot(offset.normalized()) < 0.20:
					continue

				if not clear_of_existing(field, candidate) or not footprint_clear(layout, candidate):
					continue
				var score := 1.28 * direction.dot(offset.normalized()) - absf(distance - 355.0) / 115.0 + rng.randf() * 0.48
				if approach_clear(field, origin, origin.move_toward(candidate, distance - 95.0)):
					score += 1.8
				if score > merit:
					merit = score
					best = candidate
	return best

static func footprint_clear(layout: Dictionary, point: Vector2) -> bool:
	if not layout.bounds.grow(-ARENA).has_point(point):
		return false
	for prop: Dictionary in layout.props:
		var dimensions: Vector2 = prop.collision
		if dimensions == Vector2.ZERO:
			continue
		var foot := Rect2(prop.position - dimensions * 0.5, dimensions)
		if point.distance_squared_to(point.clamp(foot.position, foot.end)) < ARENA * ARENA:
			return false
	return true

static func clear_of_existing(field: Node2D, point: Vector2) -> bool:
	if field.portal_ready and field.portal_position.distance_to(point) < ARENA + 105.0:
		return false
	if field.field_events:
		for alchemy_point: Vector2 in field.field_events.points.values():
			if alchemy_point.distance_to(point) < ARENA + 90.0:
				return false
	return true

static func approach_clear(field: Node2D, from: Vector2, to: Vector2) -> bool:
	for block in field.blocks:
		var shape: RectangleShape2D = block.get_child(0).shape
		var bounds := Rect2(block.position - shape.size * 0.5, shape.size).grow(20.0)
		if not bounds.intersects(Rect2(from.min(to), (from - to).abs()).grow(1.0)):
			continue
		if bounds.has_point(from) or bounds.has_point(to):
			return false
		var corners := [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]
		for i in 4:
			if Geometry2D.segment_intersects_segment(from, to, corners[i], corners[(i+1) % 4]) != null:
				return false
	return true

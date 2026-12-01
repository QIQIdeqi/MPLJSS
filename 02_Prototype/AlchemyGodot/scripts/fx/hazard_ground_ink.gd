extends RefCounted

# Paint the same extent during warning and contact. Each clump stays inside the live radius.
# Cleanser removes only the part of a deposit inside its actual safe polygon.
static func paint(layer: CanvasItem, at: Vector2, radius: float, tint: Color, phase: float,
		armed: bool, visibility := 1.0, cuts: Array = []) -> void:
	var count := clampi(ceili(radius * 0.52), 15, 72)
	for index in count:
		var turn := index * 2.39996
		var wave := 0.5 + 0.5 * sin(phase * 5.5 + turn * 1.7)
		var span := radius * (0.09 + 0.08 * wave)
		var spread := sqrt((float(index) + 0.45) / float(count))
		var center := at + Vector2.from_angle(turn) * (radius - span) * spread
		var tangent := Vector2.from_angle(turn + wave) * span
		var across := tangent.orthogonal() * (0.46 + wave * 0.22)
		var spot := PackedVector2Array([center - tangent, center - across - tangent * 0.23,
			center + tangent * 0.83, center + across])
		var color := tint.lerp(Color.WHITE, 0.13 + wave * 0.44)
		color.a = visibility * ((0.57 + wave * 0.40) if armed else (0.26 + wave * 0.31))
		if cuts.is_empty():
			layer.draw_colored_polygon(spot, color)
			continue
		var pieces: Array[PackedVector2Array] = [spot]
		for cut: PackedVector2Array in cuts:
			var remainder: Array[PackedVector2Array] = []
			for piece: PackedVector2Array in pieces:
				remainder.append_array(Geometry2D.clip_polygons(piece, cut))
			pieces = remainder
		for piece: PackedVector2Array in pieces:
			if piece.size() >= 3 and not Geometry2D.triangulate_polygon(piece).is_empty():
				layer.draw_colored_polygon(piece, color)

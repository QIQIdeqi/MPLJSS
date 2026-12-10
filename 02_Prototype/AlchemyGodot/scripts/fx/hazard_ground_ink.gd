extends RefCounted

const SPORE_FX := "enemy_spore_wafts"

## Small rising clusters reveal a deposit above tall HD grass. Its ground ink owns the footprint.
static func spore_wafts(p) -> bool:
	var patch: Dictionary = p.state.patch
	var left := float(patch.remaining)
	if left <= 0.0:
		return false
	var age := 2.8 - left
	var armed := age >= 0.32
	var alpha := clampf(left / 0.45, 0.0, 1.0)
	var cleanser = p.state.cleanser
	for i in 6:
		var direction := Vector2.from_angle(TAU * i / 6.0 + 0.23)
		var point: Vector2 = p.aim + direction * p.radius * 0.80
		if cleanser != null and cleanser.hazard_safe(int(patch.id), point):
			continue
		var rise := fposmod(age * (1.7 if armed else 0.85) + i * 0.37, 1.0)
		p.billboard("aether_eruption", 0.19 + rise * 0.19, point, 13.0 + rise * 3.0,
				16.0, 21.0 if armed else 14.0, Color(1, 0.46, 0.76, alpha * 0.82))
		p.billboard("aether_dose", 0.33, point, 18.0 + rise * 5.0,
				10.0, 8.0, Color(1, 0.55, 0.78, alpha))
	return true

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

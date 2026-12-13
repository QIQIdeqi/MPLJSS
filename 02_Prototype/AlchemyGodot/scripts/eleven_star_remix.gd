extends RefCounted
## Starfire effects position upstream PixelFX frames on the combat geometry.

static func draw(p) -> void:
	match p.id:
		"sk_magnesium_ribbon": _ribbon(p)
		"sk_cinder_moths": _moths(p)
		"sk_copper_stamp": _stamp(p)
		"sk_ember_flail": _flail(p)


static func _ribbon(p) -> void:
	var state: Dictionary = p.state
	var t: float = p.time
	var returning := bool(state.get("reversal", false)) and t >= 0.78
	if returning:
		# Shrink the glowing span toward the original wick as the head returns.
		t = maxf(0.18, 1.56 - t)
	var points: PackedVector2Array = state.points
	var length: float = state.length
	var laid := clampf(t / 0.18, 0.0, 1.0) * length
	var burned := clampf((t - 0.18) / 0.60, 0.0, 1.0) * length
	var ash_alpha := 0.66 * (1.0 - smoothstep(float(state.duration) - 0.18, state.duration, p.time))
	if returning:
		_ribbon_span(p, "star_ribbon", 1.0, 0.0, length, 10.0, 0.6, Color(0.38, 0.29, 0.24, ash_alpha))
		_ribbon_span(p, "star_trace", fposmod(p.time, 1.0), burned, minf(burned + 18.0, length),
			14.0, 2.2, Color(1, 0.81, 0.53, ash_alpha))
	else:
		_ribbon_span(p, "star_ribbon", 1.0, 0.0, burned, 10.0, 0.6, Color(0.38, 0.29, 0.24, ash_alpha))
		_ribbon_span(p, "star_ribbon", t, burned, laid, 19.0, 1.0, Color.WHITE)
		_ribbon_span(p, "star_trace", fposmod(t * 1.1, 1.0), burned, laid, 7.0, 1.6, Color(1, 1, 0.94, 0.82))
	if t >= 0.18 and t <= 0.78 and (not returning or p.time < 1.38):
		var walked := 0.0
		var head_dir: Vector2 = state.dir
		for index in range(1, points.size()):
			var span := points[index] - points[index - 1]
			if span.length_squared() > 0.0001:
				head_dir = span.normalized()
			walked += span.length()
			if walked >= burned:
				break
		if returning:
			head_dir = -head_dir
		var at: Vector2 = state.pos - head_dir * 10.0
		p.ground("star_burn", fposmod((t - 0.18) * 2.0, 1.0), at, 5.0,
			head_dir * 48.0, head_dir.orthogonal() * 32.0 * float(state.get("area_scale", 1.0)))

## Wrap one continuous upstream frame along the actual path, including partial deployment and ash.
static func _ribbon_span(p, key: String, phase: float, start: float, end: float,
		width: float, height: float, tint: Color) -> void:
	if end - start < 0.1 or tint.a <= 0.005:
		return
	var path: PackedVector2Array = p.state.points
	var total: float = p.state.length
	width *= float(p.state.get("area_scale", 1.0))
	var centers := PackedVector2Array()
	var fractions := PackedFloat32Array()
	var walked := 0.0
	for i in range(1, path.size()):
		var span := path[i] - path[i - 1]
		var length := span.length()
		var first := maxf(start, walked)
		var last := minf(end, walked + length)
		if last - first > 0.001:
			if centers.is_empty():
				centers.append(path[i - 1] + span * ((first - walked) / length))
				fractions.append(first / total)
			centers.append(path[i - 1] + span * ((last - walked) / length))
			fractions.append(last / total)
		walked += length
	if centers.size() < 2:
		return
	var tex: Texture2D = p.SHEETS[key]
	var region: Rect2 = p._region(tex, phase)
	var polygon := PackedVector2Array()
	var uv := PackedVector2Array()
	var count := centers.size()
	polygon.resize(2 * count)
	uv.resize(2 * count)
	for i in count:
		var tangent := centers[maxi(0, i - 1)].direction_to(centers[mini(count - 1, i + 1)])
		var u := fractions[i]
		var taper := 0.34 + 0.66 * sin(PI * u)
		var edge := tangent.orthogonal() * width * taper * 0.5
		var opposite := 2 * count - 1 - i
		polygon[i] = centers[i] + edge
		polygon[opposite] = centers[i] - edge
		var px := region.position.x + 0.5 + u * (region.size.x - 1.0)
		uv[i] = Vector2(px, region.position.y + 0.5)
		uv[opposite] = Vector2(px, region.end.y - 0.5)
	# A quad per centerline interval keeps the material following both bends of the strip.
	var triangles := PackedInt32Array()
	for i in range(count - 1):
		var opposite := 2 * count - 1 - i
		triangles.append_array(PackedInt32Array([i, i + 1, opposite, i + 1, opposite - 1, opposite]))
	var heights := PackedFloat32Array()
	heights.resize(polygon.size())
	heights.fill(height)
	p._draw_clipped(tex, polygon, uv, triangles, heights, tint)


static func _moths(p) -> void:
	var state: Dictionary = p.state
	var t: float = p.time
	var c: Vector2 = state.center
	var ember_alpha := 1.0 - smoothstep(0.83, 0.96, t)
	p.billboard("star_wick", fposmod(t * 1.35, 1.0), c, 27.0, 21.0, 33.0, Color(1, 1, 1, ember_alpha))
	var wing_cell: Vector2 = p.SHEETS["star_moth"].get_size() / p.GRID
	var hits := 0
	var body = state.victim.get("body")
	if is_instance_valid(body):
		hits = int(state.hits.get(body.get_instance_id(), 0))
	for i in 3:
		var launch := 0.20 + float(i) * 0.22
		var dive_time := float(state.get("dive_time", 0.20))
		var contact := launch + dive_time
		if (int(state.moth_mask) & (1 << i)) != 0:
			var at: Vector2 = state.moths[i]
			var dive := clampf((t - launch) / dive_time, 0.0, 1.0)
			var height := 23.0 + 10.0 * sin(dive * PI)
			var bank := at.direction_to(c).x * lerpf(0.12, 0.44, dive)
			p.billboard("star_moth", fposmod(t * 1.9 + i * 0.31, 1.0), at, height,
				wing_cell.x * 1.12, wing_cell.y * 1.12, Color.WHITE, bank)
		elif (hits & (1 << i)) != 0 and t >= contact and t < contact + 0.12:
			p.billboard("star_spark", (t - contact) / 0.12, c, 24.0, 42.0, 36.0, Color.WHITE, float(i) * 2.1)


static func _stamp(p) -> void:
	var state: Dictionary = p.state
	# The old demo lands at .42 s; the production cast and its trap land at .45 s.
	var contact := float(state.get("impact_at", 0.42))
	var t := 0.42 * minf(float(p.time) / contact, 1.0) + maxf(0.0, float(p.time) - contact)
	var c: Vector2 = state.center
	var d: Vector2 = state.dir
	var n := d.orthogonal()
	var outline: PackedVector2Array = state.outline
	var height := lerpf(73.0, 111.0, smoothstep(0.0, 0.19, t))
	var descent := clampf((t - 0.245) / 0.175, 0.0, 1.0)
	height *= 1.0 - descent * descent
	var phase := clampf(t / 0.42, 0.0, 1.0)
	var opacity := 1.0 - smoothstep(0.46, 0.62, t)
	var diameter := 2.0 * float(state.get("stamp_half", 57.6))
	var face := d * diameter
	var depth := n * diameter
	var thickness := 18.0 - 4.0 * sin(PI * clampf((t - 0.42) / 0.095, 0, 1))
	if t < 0.46:
		var shadow_alpha := lerpf(0.21, 0.51, descent)
		p.ground_clipped("star_copper", 0.0, c, 0.3, face * 0.94, depth * 0.94, outline, Color(0.18, 0.12, 0.14, shadow_alpha))
	if t >= 0.42:
		var ember := 1.0 - smoothstep(0.51, 0.78, t)
		p.ground_clipped("star_glyph", phase, c, 1.0, -face * 0.94, depth * 0.955, outline, Color(1.0, 0.61, 0.30, ember))
	if opacity > 0.01:
		# The edge follows the same wall-clipped polygon as the top face.
		var edge_index := 0
		while edge_index < outline.size():
			var a := outline[edge_index]
			var next_index := edge_index + 1
			var edge := a.direction_to(outline[next_index % outline.size()])
			while next_index < outline.size() and edge.dot(outline[next_index].direction_to(outline[(next_index + 1) % outline.size()])) > 0.999:
				next_index += 1
			var b := outline[next_index % outline.size()]
			if a.distance_squared_to(b) > 0.01:
				var shade := 0.52 + 0.15 * edge.dot(Vector2(-0.6, 0.8))
				p.quad("star_copper", phase, p._point((a + b) * 0.5, height + thickness * 0.5),
					p._ground(b - a), Vector3.DOWN * thickness, Color(shade, shade * 0.81, shade * 0.72, opacity))
			edge_index = next_index
		p.ground_clipped("star_copper", phase, c, height + thickness, face, depth, outline, Color(1.0, 0.96, 0.88, opacity))
		p.ground_clipped("star_glyph", phase, c, height + thickness + 0.9, face * 0.85, depth * 0.85, outline, Color(1.0, 0.87, 0.63, opacity))
	if t >= 0.42:
		var hit_time := clampf((t - 0.42) / 0.36, 0, 1)
		var dust_alpha := 1.0 - smoothstep(0.63, 1.0, hit_time)
		var flash := 1.0 - smoothstep(0.0, 0.19, hit_time)
		if flash > 0.0:
			p.ground_clipped("star_glyph", 0.45, c, 2.2, face * 0.94, depth * 0.94, outline,
					Color(1.0, 0.88, 0.65, flash))
		# The crop contains the low dust plumes and ejected hot fragments from ground-slam.
		for side: float in [-1.0, 1.0]:
			var foot := c + n * 29.0 * side + d * 12.0
			if Geometry2D.is_point_in_polygon(foot, outline):
				p.billboard("star_impact", hit_time, foot, 17.0, 70.0 * side, 34.0, Color(1, 0.91, 0.79, dust_alpha))


static func _flail(p) -> void:
	var t: float = p.time
	var origin: Vector2 = p.state.origin
	var head: Vector2 = p.state.pos
	if t < 0.14:
		head = origin.lerp(head, smoothstep(0.0, 0.14, t))
	var start: Vector3 = p._point(origin, 17.0)
	var end: Vector3 = p._point(head, 13.0)
	var axis := end - start
	var lateral := origin.direction_to(head).orthogonal()
	var strand_phase := smoothstep(0.0, 0.20, t)
	var alpha := 1.0 - smoothstep(0.82, float(p.state.duration), t)
	var heat := smoothstep(0.06, 0.16, t)
	var screen_right: Vector3 = p._axis()
	var screen_down: Vector3 = p._down()
	var sideways := screen_right.cross(screen_down).cross(axis).normalized()
	if p.canvas != null:
		var flat_axis: Vector2 = p._flat(axis)
		var perp := flat_axis.normalized().orthogonal()
		sideways = Vector3(perp.x, -perp.y, 0.0)
	# The solid ribbon core joins the hand and ball in both camera projections;
	# the original whip animation adds a rolling kink and sparks over that core.
	var middle := (start + end) * 0.5
	p.quad("star_ribbon", 0.5, middle, axis, sideways * 4.6, Color(0.94, 0.69, 0.50, alpha))
	p.quad("star_lash", strand_phase, middle, axis, sideways * 18.0,
		Color(1, 1, 1, alpha))
	if lateral.is_zero_approx():
		lateral = p.state.dir
	# The cropped comet nose meets the damaging head; its tail points back along the swing.
	var tangent := -lateral
	var head_scale := float(p.state.get("area_scale", 1.0))
	var size := lerpf(31.0, 55.0, heat) * head_scale
	p.ground("star_coal", fposmod(t * 1.8, 1.0), head - tangent * 0.24 * size, 11.0,
		tangent * size, tangent.orthogonal() * size * 0.74, Color(1, 1, 1, alpha * heat))
	p.billboard("star_hammerstone", fposmod(t * 2.6, 1.0), head, 13.0, 32.0 * head_scale, 30.0 * head_scale,
		Color(1, 1, 1, alpha), minf(0.82, t) * 3.8)

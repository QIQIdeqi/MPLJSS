extends RefCounted
## Starfire effects position upstream PixelFX frames on the combat geometry.

const COMBAT := preload("res://scripts/skills/expanded_skill_combat.gd")

# Preserve the flapping poses without holding an edge-on silhouette for a
# third of a dive. Indices reference the baked butterfly, no axis stretching.
const WING_BEAT := [4, 3, 5, 8, 9, 10, 17, 19, 21, 22]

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
	# Throw the fuse to the head of the actual curved strip. The throw is a
	# compact ember; only the burning front gets the full damage width.
	if t < 0.18 and not returning:
		var throw_t := t / 0.18
		var launch: Vector2 = state.origin
		var tip := launch.lerp(points[0], throw_t)
		var angle := launch.direction_to(points[0]).angle()
		p.billboard("star_coal", throw_t * 0.86, tip, 16.0 + 16.0 * sin(PI * throw_t) - 10.0 * throw_t,
				36.0, 20.0, Color.WHITE, angle)
	if returning:
		_ribbon_span(p, "star_ribbon", 1.0, 0.0, length, 10.0, 0.6, Color(0.38, 0.29, 0.24, ash_alpha))
		_ribbon_span(p, "star_trace", fposmod(p.time, 1.0), burned, minf(burned + 18.0, length),
			14.0, 2.2, Color(1, 0.81, 0.53, ash_alpha))
	else:
		_ribbon_span(p, "star_ribbon", 1.0, 0.0, burned, 10.0, 0.6, Color(0.38, 0.29, 0.24, ash_alpha))
		_ribbon_span(p, "star_ribbon", t, burned, laid, 18.0, 3.8, Color(0.62, 0.33, 0.24))
		_ribbon_span(p, "star_trace", fposmod(t * 1.1, 1.0), burned, laid, 15.0, 4.1, Color(1, 1, 0.94))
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
		var area := float(state.get("area_scale", 1.0))
		var at: Vector2 = state.pos - head_dir * 13.0
		var tail := clampf(burned + (50.0 if returning else -50.0), 0.0, length)
		_ribbon_span(p, "star_trace", fposmod(p.time * 2.3, 1.0), minf(tail, burned), maxf(tail, burned),
				21.0, 2.0, Color(1.0, 0.76, 0.48, 0.94))
		p.ground("star_burn", fposmod((t - 0.18) * 2.0, 1.0), at, 5.0,
			head_dir * 56.0, head_dir.orthogonal() * 37.0 * area)
		var phase := fposmod(p.time * 5.0, 1.0)
		p.ground("star_spark", 0.06 + 0.18 * phase, at, 8.0,
				-head_dir * 74.0, head_dir.orthogonal() * 55.0 * area, Color(1, 1, 1, 0.92))
		p.billboard("star_wick", fposmod(p.time * 2.0, 1.0), state.pos, 14.0,
				40.0, 39.0 + 6.0 * sin(phase * TAU), Color(1, 1, 1, 0.83), -0.4 * head_dir.x)
	var last := 1.38 if returning else 0.78
	if p.time >= last:
		var cool := clampf((p.time - last) / 0.18, 0.0, 1.0)
		p.billboard("star_spark", 0.21 + 0.69 * cool, state.pos, 12 + 13 * cool,
				56, 34, Color(1, 0.89, 0.71, 1.0 - cool), -1.3)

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
	var dive_time := float(state.get("dive_time", 0.20))
	var beat := fposmod(t - 0.20 - dive_time, 0.22) if t >= 0.20 + dive_time else 0.22
	var flare := 1.0 - smoothstep(0.0, 0.15, beat)
	p.billboard("star_wick", fposmod(t * 1.35, 1.0), c, 32.0 + 7.0 * flare,
			48.0 + 26.0 * flare, 52.0 + 20.0 * flare, Color(1, 1, 1, ember_alpha))
	var wing_cell: Vector2 = p.SHEETS["star_moth"].get_size() / p.GRID
	var hits := 0
	var body = state.victim.get("body")
	if is_instance_valid(body):
		hits = int(state.hits.get(body.get_instance_id(), 0))
	for i in 3:
		var launch := 0.20 + float(i) * 0.22
		var contact := launch + dive_time
		if (int(state.moth_mask) & (1 << i)) != 0:
			var at: Vector2 = state.moths[i]
			var dive := clampf((t - launch) / dive_time, 0.0, 1.0)
			var wing := fposmod(t * 1.9 + i * 0.31, 1.0)
			var height := 25.0 + 4.0 * sin(wing * TAU) * (1.0 - dive) + 13.0 * sin(dive * PI)
			var bank := at.direction_to(c).x * lerpf(0.15, 0.78, dive)
			# Keep the source aspect intact, and show the open-wing pose on approach.
			var scale := (0.62 + 0.59 * smoothstep(0.0, 0.11, t)) * (1.0 + 0.19 * sin(PI * dive))
			if dive > 0.0:
				var behind := at.direction_to(state.moth_starts[i])
				var streak := behind * minf(at.distance_to(state.moth_starts[i]), 29.0)
				p.ground("star_burn", dive, at + streak * 0.37, height, -streak * 1.63,
						behind.orthogonal() * 19.0, Color(1, 0.76, 0.53, 0.88))
				wing = lerpf(wing, 0.80, smoothstep(0.12, 0.60, dive))
			var frame := int(WING_BEAT[int(wing * WING_BEAT.size()) % WING_BEAT.size()])
			p.billboard("star_moth", (frame + 0.5) / 24.0, at, height, wing_cell.x * scale, wing_cell.y * scale, Color.WHITE, bank)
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
	var height := lerpf(53.0, 129.0, smoothstep(0.0, 0.19, t))
	var descent := clampf((t - 0.245) / 0.175, 0.0, 1.0)
	height *= 1.0 - descent * descent
	var phase := clampf(t / 0.42, 0.0, 1.0)
	var opacity := 1.0 - smoothstep(0.46, 0.62, t)
	var diameter := 2.0 * float(state.get("stamp_half", 57.6))
	var face := d * diameter
	var depth := n * diameter
	var thickness := 22.0 - 7.0 * sin(PI * clampf((t - 0.42) / 0.095, 0, 1))
	if t < 0.46:
		var shadow_alpha := lerpf(0.21, 0.51, descent)
		p.ground_clipped("star_copper", 0.0, c, 0.3, face * 0.94, depth * 0.94, outline, Color(0.18, 0.12, 0.14, shadow_alpha))
		if t < 0.42:
			# The hot imprint brightens exactly under the hanging die. Side
			# streaks are vertical; they never expand the clipped footprint.
			p.ground_clipped("star_glyph", phase, c, 1.0, -face, depth, outline,
					Color(1.0, 0.78, 0.51, 0.24 + 0.56 * descent))
			if descent > 0.0:
				var drag := 58.0 * descent
				for side: float in [-1.0, 1.0]:
					var flank := c + n * diameter * 0.34 * side
					if Geometry2D.is_point_in_polygon(flank, outline):
						p.quad("star_coal", descent, p._point(flank, height + thickness + drag * 0.26),
								Vector3.DOWN * drag, p._axis() * 26.0, Color(1.0, 0.84, 0.61, 0.86 * descent))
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
		p.ground_clipped("star_copper", phase * 0.58, c, height + thickness, face, depth, outline,
				Color(0.86, 0.66, 0.47, opacity))
		p.ground_clipped("star_glyph", phase, c, height + thickness + 0.9, face * 0.96, depth * 0.96, outline,
				Color(1.0, 0.87, 0.63, opacity))
		# The press has a raised, bevelled anvil head. Its four side faces
		# are narrow strips of the same metal, not a painted emblem floating
		# on a flat sheet. Skip the bevel where the wall cuts its base.
		var cap := 0.34 * diameter
		var top := height + thickness + 2.0
		var neck := 0.15 * diameter
		for outward: Vector2 in [d, n, -d, -n]:
			var flank := c + outward * cap * 0.5
			var along := outward.orthogonal() * cap
			if Geometry2D.is_point_in_polygon(flank + along * 0.5, outline) and Geometry2D.is_point_in_polygon(flank - along * 0.5, outline):
				var tone := 0.54 + outward.dot(Vector2(-0.6, -0.8)) * 0.16
				p.quad("star_copper", 0.3, p._point(flank, top + neck * 0.5), p._ground(along),
						Vector3.DOWN * (neck + 3.0), Color(tone, tone * 0.64, tone * 0.5, opacity))
		p.ground_clipped("star_copper", 0.22, c, top + neck, d * cap, n * cap, outline,
				Color(0.9, 0.56, 0.36, opacity))
		p.ground_clipped("star_glyph", 0.50, c, top + neck + 1.0, d * cap, n * cap, outline,
				Color(1, 1, 0.96, opacity))
	if t >= 0.42:
		var hit_time := clampf((p.time - contact) / maxf(0.01, float(state.duration) - contact), 0, 1)
		var dust_alpha := 1.0 - smoothstep(0.63, 1.0, hit_time)
		var flash := 1.0 - smoothstep(0.0, 0.19, hit_time)
		if flash > 0.0:
			p.ground_clipped("star_glyph", 0.45, c, 2.2, face * 0.94, depth * 0.94, outline,
					Color(1.0, 0.88, 0.65, flash))
		# The crop contains the low dust plumes and ejected hot fragments from ground-slam.
		for side: float in [-1.0, 1.0]:
			var foot := c + n * diameter * (0.31 + 0.13 * hit_time) * side + d * diameter * 0.10
			if Geometry2D.is_point_in_polygon(foot, outline):
				p.billboard("star_impact", hit_time, foot, 17.0, diameter * 0.79 * side, 45.0,
						Color(1, 0.91, 0.79, dust_alpha))


static func _flail_chain(p, head: Vector2, tangent: Vector2, t: float, alpha: float) -> void:
	# Swing the grip ahead of the actual contact point. Momentum straightens
	# the loose links from the inside out, then lets them sag on release.
	var origin: Vector2 = p.state.origin
	var reach := origin.distance_to(head)
	if reach < 6.0 or alpha < 0.01:
		return
	var sweep := clampf(inverse_lerp(COMBAT.FLAIL_START, COMBAT.FLAIL_END, t), 0.0, 1.0)
	var release := smoothstep(COMBAT.FLAIL_END, float(p.state.duration), t)
	var lead := 0.82 + 0.32 * sin(sweep * TAU + 0.8) - 1.41 * release
	var grip := origin + origin.direction_to(head).rotated(lead) * minf(16.0, reach * 0.33)
	var start: Vector3 = p._point(grip, 21.0 - release * 6.0)
	var end: Vector3 = p._point(head, 13.0)
	var normal: Vector3 = p._axis().cross(p._down())
	var previous := start
	for i in range(1, 7):
		var u := float(i) / 6.0
		var tension := smoothstep(0.04, 0.22, t - u * 0.085)
		var bow := 0.23 - 0.15 * tension + 0.054 * sin(sweep * TAU * 1.5 - u * 2.4) - 0.21 * release
		var sag := 0.12 - 0.10 * tension + 0.09 * release
		var offset: Vector3 = p._ground(tangent * bow) - Vector3.UP * sag
		var joint := start.lerp(end, u) + offset * (reach * sin(PI * u))
		var axis := joint - previous
		var across := normal.cross(axis).normalized()
		if p.canvas != null:
			var perp: Vector2 = p._flat(axis).normalized().orthogonal()
			across = Vector3(perp.x, -perp.y, 0)
		p.quad("star_ribbon", 0.5, (previous + joint) * 0.5, axis * 1.08,
				across * 3.7, Color(0.66, 0.43, 0.30, alpha))
		if i < 6:
			p.quad("star_copper", 0.26, joint, axis.normalized() * 5.0, across * 4.5,
					Color(1, 0.89, 0.66, alpha))
		previous = joint

static func _flail(p) -> void:
	var t: float = p.time
	var origin: Vector2 = p.state.origin
	var head: Vector2 = p.state.pos
	if t < COMBAT.FLAIL_START:
		var extend := smoothstep(0.0, COMBAT.FLAIL_START, t)
		head = origin + (head - origin).rotated(-0.95 * (1.0 - extend)) * extend
	var tangent := -origin.direction_to(head).orthogonal()
	if tangent.is_zero_approx():
		tangent = p.state.dir
	var alpha := 1.0 - smoothstep(COMBAT.FLAIL_END, float(p.state.duration), t)
	var heat := smoothstep(0.06, COMBAT.FLAIL_START, t)
	_flail_chain(p, head, tangent, t, alpha * alpha)
	var head_scale := float(p.state.get("area_scale", 1.0))
	var size := lerpf(31.0, 63.0, heat) * head_scale
	if t >= COMBAT.FLAIL_START:
		# Sample the actual clipped head rather than inventing a full circle
		# behind a wall. History belongs to this renderer, never to the cast.
		var wake: Array = p.get_meta("flail_wake", [])
		const WAKE_TIME := 0.146
		while not wake.is_empty() and t - float(wake[0].age) >= WAKE_TIME:
			wake.pop_front()
		for sample: Dictionary in wake:
			var age := (t - float(sample.age)) / WAKE_TIME
			var dir: Vector2 = sample.tangent
			p.ground("star_burn", 0.09 + age * 0.83, sample.at, 11.0, dir * size * (0.91 - age * 0.43),
					dir.orthogonal() * size * (0.54 - age * 0.45), Color(1.0, 0.82, 0.55, alpha * (1.0 - age)))
		if t <= COMBAT.FLAIL_END and (wake.is_empty() or t - float(wake.back().age) >= 0.025):
			wake.append({"age":t, "at":head, "tangent":tangent})
			p.set_meta("flail_wake", wake)
	p.ground("star_coal", fposmod(t * 1.8, 1.0), head - tangent * 0.24 * size, 11.0,
		tangent * size, tangent.orthogonal() * size * 0.74, Color(1, 1, 1, alpha * heat))
	p.billboard("star_hammerstone", fposmod(t * 2.6, 1.0), head, 13.0, 47.0 * head_scale, 39.0 * head_scale,
		Color(1, 0.81, 0.61, alpha), minf(COMBAT.FLAIL_END, t) * 3.8)
	p.billboard("star_wick", fposmod(t * 2.2, 1.0), head, 22.0, 45.0 * head_scale, 42.0 * head_scale,
			Color(1, 0.95, 0.79, alpha * heat), tangent.x * -0.58)
	if t > COMBAT.FLAIL_END:
		var shed := smoothstep(COMBAT.FLAIL_END, float(p.state.duration), t)
		p.billboard("star_spark", 0.19 + shed * 0.67, head, 14.0 + 22.0 * shed, 70.0, 50.0,
				Color(1.0, 0.91, 0.66, alpha), -1.08)

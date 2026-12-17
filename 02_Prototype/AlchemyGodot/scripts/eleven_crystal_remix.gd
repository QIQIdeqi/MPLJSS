extends RefCounted
## All visible surfaces sample baked PixelFX modules. Combat supplies the path,
## clipped endpoints, hit timestamps, and remaining armour layers.

const PRISM_FIRE := 0.18
const OPTIC_HEIGHT := 17.0
const JAWS_CLOSED_FRAME := 0.36

static func draw(p) -> void:
	match p.id:
		"sk_iceland_prism":
			_prism(p)
		"sk_geode_jaws":
			_jaws(p)
		"sk_mica_armor":
			_mica(p)
		"sk_sandcrystal_die":
			_die(p)

## Both the furnace lens and paired mirrors use the glass from PixelFX's
## arcane-orb. Keep the narrow axis aligned with the projected light path.
static func optic_angle(p, direction: Vector2) -> float:
	if p.world == null:
		return direction.angle()
	var axis: Vector3 = p._ground(direction)
	return Vector2(axis.dot(p._axis()), axis.dot(p._down())).angle()

static func lens_face(p, at: Vector2, angle: float, phase: float, diameter: float,
		aperture: float, alpha: float) -> void:
	# Glass occupies the middle half of this crop. Its outer pixels carry the glints.
	var w := diameter * aperture * 2.0
	var h := diameter * 1.94
	p.billboard("roller_glass", phase, at, OPTIC_HEIGHT, w + 4.0, h + 5.0,
			Color(0.24, 0.21, 0.29, alpha), angle)
	p.billboard("roller_glass", phase, at, OPTIC_HEIGHT, w, h, Color(Color.WHITE, alpha), angle)

## The white filament and darker twisting edges share the whole clipped strip
## on the damage frame. Pinch the light shut without implying a second shot.
static func pulse_beam(p, sheet: String, start: Vector2, end: Vector2, width: float,
		progress: float, edge: Color) -> void:
	var axis := end - start
	if axis.length_squared() < 0.04 or progress >= 1.0:
		return
	var center := (start + end) * 0.5
	var flash := 1.0 - smoothstep(0.03, 0.31, progress)
	var alpha := 1.0 - smoothstep(0.38, 1.0, progress)
	var span := axis.normalized().orthogonal() * width * (1.0 - 0.80 * smoothstep(0.10, 1.0, progress))
	var frame := progress * 0.76
	# Both layers taper into the actual ray end. A flat sprite edge would look
	# like a wall even when the ray simply reached its maximum range.
	var shoulder := end - axis.normalized() * minf(width * 2.4, axis.length() * 0.32)
	var trim := span * 0.82
	var outline := PackedVector2Array([start - trim, shoulder - trim, end, shoulder + trim, start + trim])
	p.ground_clipped(sheet, frame, center, OPTIC_HEIGHT, axis, span * 1.64, outline, Color(edge, alpha))
	p.ground_clipped(sheet, frame, center, OPTIC_HEIGHT, axis, span * (0.47 + 0.51 * flash),
			outline, Color(Color.WHITE, alpha))

# One beveled mirror turns from edge-on to face-on. Reuse the silver rim
# of PixelFX arcane-orb and reflect its polished ice face inside that rim.
static func _mirror(p, at: Vector2, angle: float, charge: float, shot: float) -> void:
	var open := smoothstep(0.0, 0.71, charge)
	var close := smoothstep(0.20, 1.0, shot)
	var alpha := smoothstep(0.0, 0.26, charge) * (1.0 - close)
	if alpha < 0.01:
		return
	var radius := (12.0 + 10.0 * open + 2.5 * charge) * (1.0 - 0.61 * close)
	var width := radius * (0.16 + 0.51 * open) * (1.0 - 0.68 * close)
	var turn := angle + (1.0 - open) * 0.28
	var normal: Vector3 = p._axis() * cos(turn) + p._down() * sin(turn)
	var tangent: Vector3 = p._down() * cos(turn) - p._axis() * sin(turn)
	var center: Vector3 = p._point(at, OPTIC_HEIGHT)
	var glass: Texture2D = p.PALETTE.texture_for(p._sheet("roller_glass"), p.id)
	var cell: Rect2 = p._region(glass, 0.10)
	var edge := Rect2(cell.position + Vector2(17, 16), Vector2(38, 38))
	p._textured_quad(glass, edge, center - normal * 2.0, normal * (2.0 * width + 3.0),
			tangent * (2.0 * radius + 3.0), Color(0.19, 0.32, 0.51, alpha))
	p._textured_quad(glass, edge, center, normal * (2.0 * width), tangent * (2.0 * radius),
			Color(1, 1, 1, alpha))
	# The reflection moves across the aperture while the rim remains fixed.
	var face: Texture2D = p._sheet("crystal_cube")
	var frame: Rect2 = p._region(face, 0.05 + 0.24 * charge)
	var gleam := smoothstep(0.1, 1.0, charge) * (1.0 - shot)
	var corners := PackedVector2Array()
	var uv := PackedVector2Array()
	var heights := PackedFloat32Array()
	var indices := PackedInt32Array()
	const SIDES := 20
	for i in SIDES:
		var unit := Vector2.from_angle(TAU * i / SIDES)
		var vertex := center + normal * width * unit.x * 0.76 + tangent * radius * unit.y * 0.78
		corners.append(Vector2(vertex.x, vertex.z))
		# _draw_clipped restores ground elevation at each vertex.
		heights.append(vertex.y - p._point(corners[-1]).y)
		uv.append(frame.position + Vector2(12.5 + gleam * 9.0, 21.0) + unit * Vector2(8.5, 12.0))
		if i >= 2:
			indices.append_array(PackedInt32Array([0, i-1, i]))
	p._draw_clipped(face, corners, uv, indices, heights, Color(0.68 + gleam * 0.32, 0.85 + gleam * 0.15, 1.0, alpha))

static func _prism(p) -> void:
	var t: float = p.time
	var origin: Vector2 = p.state.origin
	var jewel: Vector2 = p.state.pos
	var incoming := jewel - origin
	var charge := clampf(t / PRISM_FIRE, 0.0, 1.0)
	var shot := clampf((t - PRISM_FIRE) / 0.16, 0.0, 1.0)
	if incoming.length_squared() > 0.04:
		p.ground("crystal_ray", t * 2.6, (origin + jewel) * 0.5, OPTIC_HEIGHT,
				incoming, incoming.normalized().orthogonal() * (3.0 + 5.0 * charge),
				Color(0.77, 0.89, 1.0, charge * (1.0 - smoothstep(0.0, 0.50, shot))))
	_mirror(p, jewel, optic_angle(p, p.state.dir), charge, shot)
	if t >= PRISM_FIRE:
		var width := 0.24 * 64.0 * float(p.state.get("area_scale", 1.0))
		for end: Vector2 in p.state.points:
			pulse_beam(p, "crystal_ray", jewel, end, width, shot, Color("#598bd9"))

static func focused_prism(p, origin: Vector2, target: Vector2, t: float, hit: bool) -> void:
	var ray := origin.direction_to(target)
	if ray.is_zero_approx():
		ray = Vector2.RIGHT
	var jewel := origin + ray * minf(28.8, origin.distance_to(target) * 0.46)
	var shot := minf(1.0, t * 1.5) if hit else 0.0
	_mirror(p, jewel, optic_angle(p, ray), 1.0 if hit else t, shot)
	if hit:
		pulse_beam(p, "crystal_ray", jewel, target, 25.0, shot, Color("#6399ef"))
	else:
		# Three fine incident rays meet at the glass, forming one focused beam.
		var spread := 9.0 * (1.0 - smoothstep(0.28, 1.0, t))
		for i in [-1.0, 0.0, 1.0]:
			var root := origin + ray.orthogonal() * float(i) * spread
			p.ground("crystal_ray", t * 0.67, root.lerp(jewel, 0.5), OPTIC_HEIGHT,
					jewel - root, ray.orthogonal() * 4.0, Color(0.87, 0.95, 1, smoothstep(0.0, 0.46, t)))

static func _jaws(p) -> void:
	var t: float = p.time
	var impact := float(p.state.get("impact_at", JAWS_CLOSED_FRAME))
	var lock: Dictionary = p.state.get("jaw_lock", {})
	var center: Vector2 = p.state.center
	var anchor := center
	var release := impact + (0.15 if p.state.get("show_control", false) else 0.65)
	# The very same two jaws settle around the recipient. A missed bite,
	# immunity or an early kill must not leave an empty trap on the ground.
	if not lock.is_empty():
		release = float(lock.until)
		var body = lock.body.get_ref()
		if is_instance_valid(body) and not body.is_queued_for_deletion():
			p.set_meta("jaw_anchor", body.position)
		elif not p.has_meta("jaw_released"):
			p.set_meta("jaw_released", t)
		release = minf(release, float(p.get_meta("jaw_released", release)))
		anchor = center.lerp(p.get_meta("jaw_anchor", center), smoothstep(impact, impact + 0.12, t))
	var sink := smoothstep(release, release + 0.12, t)
	if sink >= 1.0:
		return
	var dir: Vector2 = p.state.dir
	var outline: PackedVector2Array = p.state.outline
	var area := float(p.state.get("area_scale", 1.0))
	var wind := clampf(t / impact, 0.0, 1.0)
	var rise := smoothstep(0.04, 0.64, wind)
	var close := smoothstep(0.64, 1.0, wind)
	var rebound := sin(PI * smoothstep(impact, impact + 0.12, t))
	var hold := smoothstep(impact, impact + 0.17, t)
	var spread := 1.0 - close + 0.13 * rebound + 0.48 * sink
	var lift := rise * (1.0 - sink) * (1.0 - 0.11 * close + 0.10 * rebound - 0.19 * hold)
	var opacity := rise * (1.0 - sink)
	p.ground_clipped("stone_fault", 0.09 + 0.33 * wind + 0.30 * hold, center, -3.0,
			dir * 76.0 * area, dir.orthogonal() * 17.0 * area, outline,
			Color(0.68, 0.85, 1.0, 0.72 * smoothstep(0.0, 0.25, wind) * (1.0 - hold)))
	if lift < 0.01:
		return
	# Keep the opening visible from all four aim directions. The actual
	# footprint and wall intersections still determine how far each bank goes.
	var right: Vector3 = p._axis()
	var lateral := Vector2(right.x, right.z).normalized()
	var shine := (1.0 - smoothstep(0.0, 0.65, spread)) * (1.0 - hold * (0.44 + 0.16 * sin((t - impact) * 8.0)))
	var tint := Color(Color(0.63, 0.80, 1.0).lerp(Color.WHITE, shine), opacity)
	for side: float in [-1.0, 1.0]:
		var outward := lateral * side
		var reach := 34.0 * area
		for i in outline.size():
			var crossing = Geometry2D.segment_intersects_segment(center, center + outward * reach,
					outline[i], outline[(i+1) % outline.size()])
			if crossing != null:
				reach = minf(reach, center.distance_to(crossing))
		if reach < 3.0:
			continue
		var width := reach * (1.0 - 0.20 * hold)
		var root := anchor + outward * width * 0.37
		_jaw_fang(p, anchor, outward, width, lift, spread, tint)
		p.billboard("crystal_mica", 0.22 + 0.22 * wind + 0.18 * sink, root, 4.0,
				minf(width, 18.0) * lift, 17.0 * lift, Color(0.72, 0.87, 1.0, opacity), side * 0.92)

# Bend one coherent faceted PixelFX crystal around each side of the target.
# The heels stay seated while the tips snap in, recoil and finally open.
static func _jaw_fang(p, anchor: Vector2, outward: Vector2, width: float, lift: float,
		spread: float, tint: Color) -> void:
	var tex: Texture2D = p._sheet("crystal_prism")
	var cell: Rect2 = p._region(tex, 0.42)
	var root := Vector2(width * 0.28, -2.0)
	var elbow := Vector2(width * 0.90, 3.0 * lift)
	var arch := Vector2(width * (0.93 + 0.12 * spread), 27.0 * lift)
	var point := Vector2(width * (0.16 + 0.78 * spread), (34.0 + 9.0 * spread) * lift)
	var coords := PackedVector2Array()
	var uv := PackedVector2Array()
	var heights := PackedFloat32Array()
	var faces := PackedInt32Array()
	const STEPS := 10
	for i in STEPS + 1:
		var u := float(i) / STEPS
		var spine := root.bezier_interpolate(elbow, arch, point, u)
		var normal := root.bezier_derivative(elbow, arch, point, u).normalized().orthogonal()
		var half := minf(width * 0.24, 8.5) * lift * (0.70 + 0.30 * sin(PI * u))
		for edge in 2:
			var pos := spine + normal * half * (2.0 * edge - 1.0)
			coords.append(anchor + outward * pos.x)
			heights.append(pos.y)
			uv.append(cell.position + Vector2(12.5 + 16.0 * edge, 33.5 - 24.0 * u))
		if i < STEPS:
			var j := i * 2
			faces.append_array(PackedInt32Array([j, j+2, j+1, j+1, j+2, j+3]))
	p._draw_clipped(tex, coords, uv, faces, heights, tint)

static func _mica(p) -> void:
	var facing: Vector2 = p.state.facing
	for layer in clampi(p.state.layers, 0, 3):
		var slot := _mica_slot(facing, layer, p.time)
		var phase := fposmod(float(p.time) / 2.8 + 0.23 * layer, 1.0)
		var form := smoothstep(0.04 * layer, 0.20 + 0.04 * layer, p.time)
		var tilt := _mica_angle(facing, layer) + 0.09 * sin(TAU * phase) - 0.39 * (1.0 - form)
		var size := Vector2(19, 27) * (0.48 + 0.52 * form)
		var shine := pow(maxf(0.0, sin(TAU * phase)), 8.0)
		_mica_sprite(p, "crystal_mica", phase, p.state.pos, slot + Vector2(0, 1), size + Vector2(3, 3),
				tilt, Color(0.17, 0.29, 0.48, 0.94))
		_mica_sprite(p, "crystal_mica", phase, p.state.pos, slot, size,
				tilt, Color(0.70, 0.86, 1.0).lerp(Color.WHITE, shine))
		if shine > 0.04:
			_mica_sprite(p, "roller_garnet", phase, p.state.pos, slot - Vector2(1, 4), Vector2(11, 12),
					tilt, Color(1.0, 1.0, 1.0, shine))

## Slot coordinates are measured on the character's art, from the feet.
## Match the four poses used by Lilita, including her vertical pose for diagonal input.
static func _mica_slot(facing: Vector2, layer: int, age: float) -> Vector2:
	var wing := float(layer - 1)
	var middle := 1.0 - absf(wing)
	var slot: Vector2
	if absf(facing.x) > absf(facing.y):
		slot = Vector2(-signf(facing.x) * (34.0 + 8.0 * middle), -39.0 + 21.0 * wing)
	elif facing.y < 0.0:
		slot = Vector2(21.0 * wing, -25.0 + 6.0 * middle)
	else:
		slot = Vector2(36.0 * wing, -55.0 - 21.0 * middle)
	slot.y += 2.2 * sin(age * 3.1 + 1.3 * layer) + 5.0 * (1.0 - smoothstep(0.0, 0.21, age))
	return slot

## Keep the entire plate on a plane parallel to the actor, so its lower edge
## stays above the terrain even with the overhead camera.
static func _mica_sprite(p, key: String, phase: float, feet: Vector2, slot: Vector2,
		size: Vector2, angle: float, tint: Color) -> void:
	var card: Basis = p.actor_basis
	var depth := 0.0
	if p.world != null:
		depth = 2.0 if p._looking_at_back() else -2.0
	var center: Vector3 = p._ground(feet) + card * Vector3(slot.x, -slot.y, depth)
	var right := card * Vector3(cos(angle), -sin(angle), 0.0)
	var down := card * Vector3(-sin(angle), -cos(angle), 0.0)
	p.quad(key, phase, center, right * size.x, down * size.y, tint)

static func _mica_angle(facing: Vector2, layer: int) -> float:
	return -0.38 * facing.x + 0.32 * (layer - 1.0) * (facing.y if absf(facing.y) > 0.1 else 1.0)

static func peel(p) -> void:
	var t: float = clampf(p.peel_elapsed / 0.30, 0.0, 1.0)
	var layer := clampi(p.peel_layer, 0, 2)
	var facing: Vector2 = p.peel_facing
	var slot := _mica_slot(facing, layer, p.peel_cast_age)
	slot.x += (-12.0 * facing.x + 6.0 * (layer - 1)) * t
	slot.y += 8.0 * t - 8.0 * sin(t * PI)
	var tint := Color(Color("#bfdcff"), 1.0 - smoothstep(0.12, 0.65, t))
	var phase := fposmod(float(p.peel_cast_age) / 2.8 + 0.23 * layer + t, 1.0)
	_mica_sprite(p, "crystal_mica", phase, p.peel_at, slot, Vector2(19, 27), _mica_angle(facing, layer) + 1.4 * t, tint)
	_mica_sprite(p, "crystal_splinter", 0.09 + 0.62 * t, p.peel_at, slot, Vector2(61, 36), _mica_angle(facing, layer),
			Color(1.0, 1.0, 1.0, 1.0 - smoothstep(0.7, 1.0, t)))

# Reuse the flat front of the PixelFX cube. Its baked side, top and floor
# would fight the real rotation. The inset gems ride on their own faces.
static func _die_face(p, tex: Texture2D, rect: Rect2, center: Vector3, normal: Vector3,
		view: Vector3, x: Vector3, y: Vector3, depth: float, value: int, alpha: float) -> void:
	if normal.dot(view) < 0.002:
		return
	var face := center + normal * (depth * 0.5)
	var light := clampf(0.25 + 0.67 * normal.y - 0.21 * normal.x, 0.0, 1.0)
	var tint := Color("#7593c4").lerp(Color.WHITE, light)
	p._textured_quad(tex, rect, face, x, y, Color(tint, alpha))
	if alpha <= 0.04:
		return
	for i in value:
		# Opposite faces total seven. Each pair is mirrored about the centre.
		var pip := Vector2.ZERO
		if i < value - value % 2:
			pip = Vector2(0.225, 0.225 if i < 2 else (-0.225 if i < 4 else 0.0))
			if i % 2 != 0:
				pip = -pip
		var pos := face + x * pip.x + y * pip.y + normal * 0.05
		p.quad("roller_garnet", 0.18, pos, x * 0.23, y * 0.23, Color(0.17, 0.32, 0.56, alpha))

static func _cube(p, at: Vector2, angle: float, size: float, crush: float) -> void:
	if size < 1.0 or crush >= 1.0:
		return
	var tex: Texture2D = p.PALETTE.texture_for(p.SHEETS["crystal_cube"], p.id)
	var cell: Rect2 = p._region(tex, 0.12 + 0.63 * crush)
	var rect := Rect2(cell.position + Vector2(2, 8), Vector2(30, 28))
	var dir: Vector2 = p.state.dir
	var axis: Vector3 = p._ground(dir)
	var side: Vector3 = p._ground(dir.orthogonal())
	var forward := axis * cos(angle) - Vector3.UP * sin(angle)
	var up := axis * sin(angle) + Vector3.UP * cos(angle)
	var view: Vector3 = p._down().cross(p._axis()) if p.world != null else Vector3(0, 1, 1).normalized()
	# The lowest edge remains planted even halfway through the turn.
	var height := size * 0.5 * (absf(sin(angle)) + absf(cos(angle)))
	var center: Vector3 = p._point(at, height - 5.0)
	var opacity := 1.0 - crush
	p.ground("roller_glass", 0.35, at, -5.0, dir * size * 2.07, dir.orthogonal() * size * 1.65,
			Color(0.05, 0.08, 0.16, 0.74 * opacity))
	for sign_value: float in [-1.0, 1.0]:
		_die_face(p, tex, rect, center, up * sign_value, view,
				forward * size, side * size, size, 1 if sign_value > 0.0 else 6, opacity)
		_die_face(p, tex, rect, center, forward * sign_value, view,
				-side * size, -up * size, size, 5 if sign_value > 0.0 else 2, opacity)
		_die_face(p, tex, rect, center, side * sign_value, view,
				forward * size, -up * size, size, 3 if sign_value > 0.0 else 4, opacity)

static func _die(p) -> void:
	var roll: Dictionary = p.state.roll
	var landed: int = roll.landed
	var steps: int = p.state.steps
	var stride: float = roll.stride
	var returning := bool(p.state.get("reversal", false))
	var done := landed >= (2 * steps if returning else steps)
	var dir: Vector2 = p.state.dir
	var last: Vector2 = roll.last
	var age := float(p.time) - float(roll.at)
	var area := float(p.state.get("area_scale", 1.0))
	var size := stride * 0.70 * sqrt(area)
	var angle := float(landed) * PI * 0.5
	var at := last
	if done:
		var crush := smoothstep(0.035, 0.21, age)
		# The turnaround strikes the far tile twice, so the returning die
		# comes to rest with the same face up as the very first landing.
		_cube(p, at, PI * 0.5 if returning else angle, size * (1.0 - 0.43 * crush), crush)
		_die_settle(p, last, age, -1.0 if p._ground(dir).dot(p._axis()) < -0.01 else 1.0)
	else:
		var u := clampf(float(roll.fraction), 0.0, 1.0)
		if landed > 0:
			# Plant the face on the hit frame, then absorb the fractional tick.
			u = lerpf(minf(u, age / 0.20), u, smoothstep(0.0, 0.095, age))
		var turn := u * PI * 0.5
		if landed == 0:
			# Cast from the hand into the first half-tile, already rotating.
			var wind := smoothstep(0.0, 0.12, p.time)
			angle = 0.36 * wind + (PI * 0.5 - 0.36) * u
			at += dir * stride * 0.5 * (0.50 * wind + 0.50 * u)
			size *= wind * (0.40 + 0.60 * u * u)
		elif returning and landed == steps:
			# Rock backward on the rear edge, landing on the same tile.
			var recoil := 0.46 * sin(PI * u)
			angle -= recoil
			at -= dir * size * 0.5 * (1.0 + sin(recoil) - cos(recoil))
		else:
			var back := returning and landed > steps
			var sign_value := -1.0 if back else 1.0
			var completed := 2 * steps - landed + 1 if back else landed
			angle = completed * PI * 0.5 + sign_value * turn
			# Corner pivot plus the small horizontal slide left in the tile.
			var pivot := size * 0.5 * (1.0 + sin(turn) - cos(turn))
			at += dir * sign_value * (pivot + (stride - size) * u)
		_cube(p, at, angle, size, 0.0)
	if landed == 0 or age >= 0.16:
		return
	var phase := age / 0.16
	var spread := dir.orthogonal() * (13.0 + phase * 11.0) * area
	var ink := Color(0.86, 0.96, 1.0, 1.0 - smoothstep(0.42, 1.0, phase))
	p.ground("stone_fault", 0.15 + 0.60 * phase, last, 0.0, dir * stride, spread * 2.0, ink)
	for flank: float in [-1.0, 1.0]:
		p.billboard("crystal_sand", 0.25 + 0.43 * phase, last + spread * flank,
				7.0 + sin(phase * PI) * 6.0, flank * 54.0 * area, 31.0, ink)

static func _die_settle(p, at: Vector2, age: float, direction: float) -> void:
	if age > 0.035 and age < 0.54:
		var phase := clampf((age - 0.035) / 0.50, 0.0, 1.0)
		var alpha := smoothstep(0.035, 0.13, age) * (1.0 - smoothstep(0.32, 0.54, age))
		# The shatter's source is off-centre (its debris travels right).
		var right: Vector3 = p._axis() * direction
		var down: Vector3 = p._down()
		var center: Vector3 = p._point(at, 1.0) + right * 23.0 - down * 13.0
		p.quad("crystal_sand", phase, center, right * 85.0, down * 39.0, Color(1.0, 1.0, 1.0, alpha))
	if age > 0.14:
		var phase := clampf((age - 0.14) / 0.56, 0.0, 1.0)
		var alpha := 0.88 * smoothstep(0.14, 0.27, age) * (1.0 - smoothstep(0.43, 0.70, age))
		p.billboard("crystal_settling_grit", phase, at, lerpf(7.0, 4.0, phase),
			70.0 + 8.0 * phase, lerpf(18.0, 11.0, phase), Color(1.0, 1.0, 1.0, alpha))

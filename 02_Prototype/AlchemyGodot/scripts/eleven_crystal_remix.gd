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

static func _prism(p) -> void:
	var t: float = p.time
	var origin: Vector2 = p.state.origin
	var jewel: Vector2 = p.state.pos
	var incoming := jewel - origin
	var charge := smoothstep(0.0, PRISM_FIRE, t)
	var shot := clampf((t - PRISM_FIRE) / 0.16, 0.0, 1.0)
	var open := smoothstep(0.0, 0.12, t)
	var clear := 1.0 - smoothstep(0.34, 0.93, shot)
	if incoming.length_squared() > 0.04:
		p.ground("crystal_ray", t * 2.6, (origin + jewel) * 0.5, OPTIC_HEIGHT,
				incoming, incoming.normalized().orthogonal() * (4.0 + 10.0 * charge),
				Color(0.77, 0.89, 1.0, open * (1.0 - smoothstep(0.0, 0.50, shot))))
	if t >= PRISM_FIRE:
		var width := 0.24 * 64.0 * float(p.state.get("area_scale", 1.0))
		var ends: PackedVector2Array = p.state.points
		for end: Vector2 in ends:
			pulse_beam(p, "crystal_ray", jewel, end, width, shot, Color("#598bd9"))
			# One instantaneous shot. A narrow reflection runs along the
			# existing beam as it collapses; it never travels through a wall.
			var axis := end - jewel
			if axis.length() > 18.0 and shot < 0.87:
				var glint := jewel.lerp(end, 0.09 + 0.82 * ease(shot, 0.53))
				var reach := minf(width * 4.5, minf(glint.distance_to(end), glint.distance_to(jewel)) * 2.0)
				var intensity := 1.0 - smoothstep(0.44, 0.87, shot)
				var ray := axis.normalized()
				p.ground("crystal_mica", 0.28 + 0.42 * shot, glint, OPTIC_HEIGHT + 1.0,
						ray * reach, ray.orthogonal() * width * 1.23, Color(0.67, 0.89, 1.0, intensity))
				p.billboard("crystal_splinter", 0.09 + 0.43 * shot, glint, OPTIC_HEIGHT, reach, 48.0,
						Color(0.89, 0.96, 1, intensity), optic_angle(p, axis))
	# A single upright crystal unfolds into three aligned facets before firing.
	var angle := optic_angle(p, incoming)
	var scale := (0.32 + 0.68 * open) * (1.0 + 0.18 * charge - 0.47 * smoothstep(0.0, 0.83, shot))
	var center: Vector3 = p._point(jewel, OPTIC_HEIGHT)
	var tangent: Vector3 = p._down() * cos(angle) - p._axis() * sin(angle)
	for side: float in [-1.0, 1.0]:
		var tip := center + tangent * side * (29.0 * charge + 14.0 * shot)
		var angle_out := angle + side * (0.12 + 0.46 * charge + 0.34 * shot)
		var right: Vector3 = p._axis() * cos(angle_out) + p._down() * sin(angle_out)
		var down: Vector3 = p._down() * cos(angle_out) - p._axis() * sin(angle_out)
		p.quad("crystal_mica", 0.18 + t * 1.7, tip, right * 40.0 * scale,
				down * 42.0 * scale, Color(0.74, 0.93, 1.0, open * clear))
		# The side facets open out from the original point of refraction.
		var link := tip - center
		p.quad("crystal_ray", t * 2.5, center + link * 0.5, link, right * 7.0,
				Color(0.81, 0.92, 1.0, 0.83 * charge * clear))
	# Edge-on glass turns toward the firing line, then recoils with the facets.
	if clear > 0.0:
		lens_face(p, jewel, angle, 0.17 + t * 1.3, 45.0 * scale, 0.17 + 0.44 * open,
				0.79 * open * clear)
	p.billboard("crystal_prism", t * 2.7, jewel, OPTIC_HEIGHT - 1.0, 59.0 * scale, 57.0 * scale,
			Color(0.22, 0.37, 0.61, clear), angle - 0.45 * (1.0 - charge))
	p.billboard("crystal_prism", t * 2.7, jewel, OPTIC_HEIGHT, 54.0 * scale, 52.0 * scale,
			Color(Color.WHITE, clear), angle - 0.45 * (1.0 - charge))
	if t >= PRISM_FIRE:
		# The shatter clip starts off centre and throws its chips to the right.
		var along: Vector3 = p._axis() * cos(angle) + p._down() * sin(angle)
		p.quad("crystal_splinter", 0.53 * shot, center + along * 16.0, along * 70.0,
				tangent * 42.0, Color(Color.WHITE, 1.0 - smoothstep(0.44, 1.0, shot)))

static func _jaws(p) -> void:
	var t: float = p.time
	var impact_at := float(p.state.get("impact_at", JAWS_CLOSED_FRAME))
	var lock: Dictionary = p.state.get("jaw_lock", {})
	# A trap closes sooner. The clang is always 0.15s; stretch only the hold
	# while an actual ordinary victim is locked. Immunity grants no extra hold.
	if t < impact_at:
		t *= JAWS_CLOSED_FRAME / impact_at
	elif not lock.is_empty():
		var release := float(lock.until)
		var body = lock.body.get_ref()
		if not is_instance_valid(body) or body.is_queued_for_deletion():
			if not p.has_meta("jaw_released"):
				p.set_meta("jaw_released", t)
			release = minf(release, float(p.get_meta("jaw_released")))
		if t >= release:
			t = 1.01 + (t - release) * 0.17 / 0.12
		elif t > impact_at + 0.15:
			t = lerpf(0.51, 1.01, (t - impact_at - 0.15) / maxf(0.01, release - impact_at - 0.15))
		else:
			t = JAWS_CLOSED_FRAME + (t - impact_at)
	elif p.state.get("show_control", false) and t >= impact_at + 0.15:
		# No hold silhouette for a miss, a kill or an immune target.
		t = 1.01 + (t - impact_at - 0.15)
	else:
		t = JAWS_CLOSED_FRAME + (t - impact_at)
	if t >= 1.18:
		return
	var c: Vector2 = p.state.center
	var dir: Vector2 = p.state.dir
	var n := dir.orthogonal()
	var outline: PackedVector2Array = p.state.outline
	var area := float(p.state.get("area_scale", 1.0))
	var closing := smoothstep(0.255, JAWS_CLOSED_FRAME, t)
	var reopening := smoothstep(1.01, 1.18, t)
	var spring := sin(PI * smoothstep(JAWS_CLOSED_FRAME, 0.49, t))
	var near_side := -1.0 if n.y < 0.0 else 1.0
	# The two banks stay buried in the original footprint. Individual teeth
	# pivot inwards from the same roots, with no translucent strip joining them.
	for side: float in [-near_side, near_side]:
		var outward := n * side
		var bank := c + outward * (16.0 * area)
		var crack := smoothstep(0.0, 0.075, t)
		p.ground_clipped("stone_fault", 0.13 + clampf(t, 0.0, 0.84), bank, -1.0,
				dir * 75.0 * area, outward * 22.0 * area, outline,
				Color(0.47, 0.65, 0.85, crack * (1.0 - reopening)))
		for tooth in 3:
			var middle := tooth == 1
			var emerge := smoothstep(0.04 if middle else 0.08, 0.24 if middle else 0.27, t)
			var seat := bank + dir * ((tooth - 1) * 21.0 + side * 2.5) * area
			var reach := (2.0 + 15.0 * closing - 4.0 * spring) * (1.0 - reopening)
			var lean := (-outward * reach - dir * ((tooth - 1) * 3.0)) * area
			if not Geometry2D.is_point_in_polygon(seat, outline) or not Geometry2D.is_point_in_polygon(seat + lean, outline):
				continue
			var lift := (38.0 if middle else 27.0) + (8.0 if side != near_side else 0.0)
			lift *= emerge * (1.0 - reopening) * (1.0 - 0.18 * closing + 0.16 * spring)
			var breadth := (20.0 if middle else 15.0) * area * emerge * (1.0 - reopening)
			var light := Color(0.90, 0.97, 1.0) if side == near_side else Color(0.55, 0.75, 0.96)
			p._ground_shard(seat, lean, lift, breadth, light)
			if t > 0.10 and t < 0.31:
				var eject := (t - 0.10) / 0.21
				p.billboard("crystal_mica", 0.14 + eject * 0.57, seat + outward * (4 * eject),
						4.0 + 12 * sin(PI * eject), 11.0, 13.0, Color(light, sin(PI * eject)), side * eject * PI)
	# Keep the original hit box on the floor. Only the small teeth follow
	# the creature that was actually caught, even when several were hit.
	if not lock.is_empty() and t >= 0.36 and t < 1.01:
		var caught = lock.body.get_ref()
		if is_instance_valid(caught):
			var clamp_t := smoothstep(0.36, 0.51, t)
			for edge: float in [-1.0, 1.0]:
				var at: Vector2 = caught.position + Vector2.RIGHT * edge * (18 - 7 * clamp_t)
				p.billboard("crystal_mica", 0.19 + clamp_t * 0.29, at, 12.0, 13.0, 23.0,
						Color(0.89, 0.96, 1.0, 0.94), -edge * 0.44)
	if t >= 0.36 and t < 0.51:
		var hit := (t - 0.36) / 0.15
		p.billboard("crystal_splinter", 0.24 + 0.32 * hit, c, 17.0 + 8.0 * hit,
				82.0 * area, 58.0, Color(0.96, 0.99, 1.0, 1.0 - hit))
	if reopening > 0.0:
		for side: float in [-1.0, 1.0]:
			p.billboard("crystal_sand", 0.26 + 0.44 * reopening, c + n * side * 12.0 * area, 8.0,
					side * 70.0 * area, 38.0, Color(0.84, 0.96, 1.0, 1.0 - reopening))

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

static func _cube(p, phase: float, at: Vector2, height: float, width: float, size_y: float,
		tint: Color, angle: float) -> void:
	# The bottom two scanlines of the sheet are the ground, which would
	# otherwise rotate through the air as a bright edge outside the die.
	var tex: Texture2D = p.PALETTE.texture_for(p.SHEETS["crystal_cube"], p.id)
	var rect: Rect2 = p._region(tex, phase)
	rect.size.y -= 2.0
	var right: Vector3 = p._axis() * cos(angle) + p._down() * sin(angle)
	var down: Vector3 = p._down() * cos(angle) - p._axis() * sin(angle)
	p._textured_quad(tex, rect, p._point(at, height), right * width, down * size_y, tint)

static func _die(p) -> void:
	var roll: Dictionary = p.state.roll
	var landed: int = roll.landed
	var steps: int = p.state.steps
	var stride: float = roll.stride
	var returning := bool(p.state.get("reversal", false))
	var done := landed >= (2 * steps if returning else steps)
	var dir: Vector2 = p.state.dir
	var origin: Vector2 = p.state.origin
	var last: Vector2 = roll.last
	var age := float(p.time) - float(roll.at)
	var area := float(p.state.get("area_scale", 1.0))
	var sign_x := -1.0 if p._ground(dir).dot(p._axis()) < -0.01 else 1.0
	if done:
		_die_settle(p, last, age, sign_x, 0 if returning else steps)
	else:
		# The contact footprint is one tile, never the leading edge of the next
		# tile. Hold a landed face first, lift the heel, then snap down.
		var back := returning and landed >= steps
		var cell := steps * 2 - landed - 1 if back else landed
		var goal := origin + dir * ((cell + 0.5) * stride)
		var u := clampf((float(roll.fraction) - 0.16) / 0.84, 0.0, 1.0)
		var spin := smoothstep(0.0, 1.0, u)
		var turn := float(steps * 2 - landed) - spin if back else float(landed) + spin
		var angle := sign_x * turn * PI * 0.5
		var arc := 4.0 * u * (1.0 - u)
		var at := last.lerp(goal, spin)
		if back and landed == steps:
			at += dir * (stride * 0.42 * arc)
		var press := 1.0 - smoothstep(0.0, 0.06, age)
		var extent := (53.0 + 6.0 * press) * area
		var wind := smoothstep(0.0, 0.12, p.time)
		p.ground("stone_fault", 0.36, at, 0.0, dir * extent, dir.orthogonal() * 34.0 * area,
				Color(0.39, 0.50, 0.68, wind * (0.76 - 0.48 * arc)))
		_cube(p, 0.4 * turn / steps, at, 16.0 + 33.0 * arc,
				extent * wind, (45.0 - 8.0 * press) * wind, Color.WHITE, angle)
	if landed == 0 or age >= 0.16:
		return
	var phase := age / 0.16
	var spread := dir.orthogonal() * (13.0 + phase * 11.0) * area
	var ink := Color(0.86, 0.96, 1.0, 1.0 - smoothstep(0.42, 1.0, phase))
	p.ground("stone_fault", 0.15 + 0.60 * phase, last, 0.0, dir * stride, spread * 2.0, ink)
	for flank: float in [-1.0, 1.0]:
		p.billboard("crystal_sand", 0.25 + 0.43 * phase, last + spread * flank,
				7.0 + sin(phase * PI) * 6.0, flank * 54.0 * area, 31.0, ink)

static func _die_settle(p, at: Vector2, age: float, direction: float, steps: int) -> void:
	# Hold the landed orientation, fracture the cube, then crossfade the
	# tumbling amber chips into the close-to-ground grit from Dirt Explosion.
	var crush := smoothstep(0.03, 0.21, age)
	if age < 0.21:
		var angle := direction * steps * PI / 2.0
		_cube(p, lerpf(0.4, 1.0, crush), at, lerpf(18.0, 7.0, crush),
			58.0 * float(p.state.get("area_scale", 1.0)) * (1.0 - 0.32 * crush), 39.0 * (1.0 - 0.29 * crush),
			Color(1.0, 1.0, 1.0, 1.0 - crush), angle)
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

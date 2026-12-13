extends RefCounted
## All visible surfaces sample baked PixelFX modules. Combat supplies the path,
## clipped endpoints, hit timestamps, and remaining armour layers.

const BEAM_TINTS := [Color("#d9e5ff"), Color("#f1dbff"), Color("#d3ffe2")]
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

static func _prism(p) -> void:
	var t: float = p.time
	var origin: Vector2 = p.state.origin
	var jewel: Vector2 = p.state.pos
	var incoming := jewel - origin
	if incoming.length_squared() > 0.01:
		p.ground("crystal_ray", fposmod(t * 3.0, 1.0), (origin + jewel) * 0.5, 9.0,
			incoming, incoming.normalized().orthogonal() * 5.0, Color(0.83, 0.92, 1.0, 0.65))
	if t >= 0.18:
		var progress := clampf((t - 0.18) / 0.16, 0.0, 1.0)
		var ends: PackedVector2Array = p.state.points
		for i in ends.size():
			var ray := ends[i] - jewel
			if ray.length_squared() < 0.01:
				continue
			var tint: Color = BEAM_TINTS[i]
			tint.a = 1.0 - smoothstep(0.34, 1.0, progress)
			p.ground("crystal_ray", fposmod(progress + 0.2 * i, 1.0),
				jewel + ray * 0.5, 9.0, ray, ray.normalized().orthogonal() * 18.0 * float(p.state.get("area_scale", 1.0)), tint)
	var opening := lerpf(0.68, 1.0, smoothstep(0.0, 0.13, t))
	var clear := 1.0 - smoothstep(0.25, 0.34, t)
	p.billboard("crystal_prism", clampf(t / 0.34, 0.0, 1.0), jewel, 19.0,
		39.0 * opening, 42.0 * opening, Color(1.0, 1.0, 1.0, clear), -0.20)

static func _jaws(p) -> void:
	var t: float = p.time
	var impact_at := float(p.state.get("impact_at", JAWS_CLOSED_FRAME))
	if not is_equal_approx(impact_at, JAWS_CLOSED_FRAME):
		# A planted jaw closes sooner. Play its existing hold and shatter at full length.
		if t < impact_at:
			t *= JAWS_CLOSED_FRAME / impact_at
		else:
			t = JAWS_CLOSED_FRAME + (t - impact_at)
	var c: Vector2 = p.state.center
	var dir: Vector2 = p.state.dir
	var n := dir.orthogonal()
	var outline: PackedVector2Array = p.state.outline
	var area := float(p.state.get("area_scale", 1.0))
	var closing := smoothstep(0.26, JAWS_CLOSED_FRAME, t)
	var reopening := smoothstep(1.01, 1.18, t)
	var separation := (lerpf(17.0, 8.5, closing) + reopening * 5.0) * area
	# Ramp to PixelFX's fully formed row of ice blades, keep its faceted
	# faces through the hold, then advance the same clip into its shatter.
	var phase := lerpf(0.01, 0.50, smoothstep(0.0, 0.31, t))
	if t >= 0.31:
		phase = lerpf(0.50, 0.61, clampf((t - 0.31) / 0.70, 0.0, 1.0))
	if t >= 1.01:
		phase = lerpf(0.61, 1.0, reopening)
	var emerged := smoothstep(0.0, 0.21, t)
	var rise := (19.0 + 13.0 * closing) * emerged * (1.0 - reopening * 0.72)
	var opacity := 1.0 - reopening
	var near_side := -1.0 if n.y < 0.0 else 1.0
	for side: float in [-near_side, near_side]:
		var outward := n * side
		var across := c + outward * separation
		var along := dir * (76.8 * side * area)
		var span := outward * lerpf(20.0, 28.0, closing) * area
		# From outer heel to inner tip the teeth physically rise. Two joined
		# faces share the crest; the wider outside face is in shadow.
		var heel_width := 6.0 * emerged
		var shoulder_height := 4.5 * emerged
		var shade := Color(0.40, 0.36, 0.56, opacity)
		var lit := Color(0.87, 0.85, 1.0, opacity) if side != near_side else Color(1.0, 0.97, 1.0, opacity)
		for lobe in range(3):
			var base := across + dir * ((lobe - 1) * 19.0 * area) + outward * 2.0
			if Geometry2D.is_point_in_polygon(base, outline):
				p.billboard("crystal_shell", 0.2 + 0.55 * closing, base, 4.0 + 4.0 * emerged,
						50.0 * emerged, (29.0 if lobe == 1 else 24.0) * emerged, lit)
		p.ground_clipped("crystal_jaws", phase, across + outward * heel_width * 0.5,
			1.0 + rise * 0.5, along, span + outward * heel_width, outline, shade, -rise)
		p.ground_clipped("crystal_jaws", phase, across, 1.0 + (rise + shoulder_height) * 0.5,
			along, span, outline, lit, shoulder_height - rise)
		# Raised facets give the near and far halves a distinct silhouette at shallow camera angles.
		for tooth in range(3):
			var heel := across + dir * ((tooth - 1) * 21.0 + side * 3.0) * area
			var lean := -outward * (5.0 + 4.0 * closing)
			if not Geometry2D.is_point_in_polygon(heel, outline) or not Geometry2D.is_point_in_polygon(heel + lean, outline):
				continue
			var peak := (34.0 if tooth == 1 else 25.0) + (10.0 if side != near_side else 0.0)
			var spine: Vector3 = Vector3.UP * peak * emerged * (1.0 - 0.65 * reopening) + p._ground(lean)
			var start: Vector3 = p._point(heel, 2.0)
			var facet := Color(0.84, 0.66, 0.99, opacity) if side == near_side else Color(0.56, 0.50, 0.80, opacity)
			p.quad("crystal_prism", 0.40 + 0.16 * closing, start + spine * 0.5,
					p._axis() * (13.0 if tooth == 1 else 9.0), -spine, facet)
	if t >= 0.36 and t < 0.51:
		var hit := (t - 0.36) / 0.15
		p.billboard("crystal_splinter", hit, c, 12.0, 44.0, 24.0,
			Color(0.88, 0.83, 1.0, 0.9 * (1.0 - hit)))

static func _mica(p) -> void:
	var facing: Vector2 = p.state.facing
	for layer in clampi(p.state.layers, 0, 3):
		var slot := _mica_slot(facing, layer, p.time)
		var phase := fposmod(float(p.time) / 2.8 + 0.23 * layer, 1.0)
		_mica_sprite(p, "crystal_mica", phase, p.state.pos, slot, Vector2(16, 25),
				_mica_angle(facing, layer), Color("#b8dfd2"))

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
	slot.y += 3.0 * (1.0 - smoothstep(0.0, 0.15, age))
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
	var tint := Color(Color("#b8dfd2"), 1.0 - smoothstep(0.12, 0.65, t))
	var phase := fposmod(float(p.peel_cast_age) / 2.8 + 0.23 * layer + t, 1.0)
	_mica_sprite(p, "crystal_mica", phase, p.peel_at, slot, Vector2(16, 25), _mica_angle(facing, layer) + 1.4 * t, tint)
	_mica_sprite(p, "crystal_splinter", t, p.peel_at, slot, Vector2(40, 29), 0.0,
			Color(1.0, 1.0, 1.0, 1.0 - smoothstep(0.7, 1.0, t)))

static func _die(p) -> void:
	var t: float = p.time
	var steps: int = p.state.steps
	var origin: Vector2 = p.state.origin
	var dir: Vector2 = p.state.dir
	var current: Vector2 = p.state.pos
	var end_time := 0.12 + 0.20 * steps
	var reversed_roll := bool(p.state.get("reversal", false)) and t >= end_time
	var settled := reversed_roll and t >= end_time + steps * 0.20
	if reversed_roll:
		t = t - steps * 0.20 if settled else maxf(0.12, 2.0 * end_time - t)
	var side: float = p._ground(dir).dot(p._axis())
	var rotation_sign := -1.0 if side < -0.01 else 1.0
	if t < end_time or (reversed_roll and not settled):
		var turns := clampf((t - 0.12) / 0.20, 0.0, steps)
		var within_step := fposmod(turns, 1.0)
		var tumble := floorf(turns) + smoothstep(0.0, 1.0, within_step)
		var angle := rotation_sign * tumble * PI / 2.0
		p.billboard("crystal_cube", 0.4 * turns / steps, current, 19.0 + 12.0 * sin(within_step * PI),
			47.0 * float(p.state.get("area_scale", 1.0)), 43.0, Color.WHITE, angle)
	else:
		_die_settle(p, current, t - end_time, rotation_sign, 0 if settled else steps)
	for i in range(1, steps):
		var age := t - (0.12 + 0.20 * i)
		if age < 0.0 or age >= 0.16:
			continue
		var phase := age / 0.16
		var contact := origin + dir * (64.0 * i)
		p.billboard("crystal_sand", phase, contact, 7.0, 37.0 * float(p.state.get("area_scale", 1.0)), 17.0,
			Color(1.0, 1.0, 1.0, 1.0 - smoothstep(0.73, 1.0, phase)))

static func _die_settle(p, at: Vector2, age: float, direction: float, steps: int) -> void:
	# Hold the landed orientation, fracture the cube, then crossfade the
	# tumbling amber chips into the close-to-ground grit from Dirt Explosion.
	var crush := smoothstep(0.03, 0.21, age)
	if age < 0.21:
		var angle := direction * steps * PI / 2.0
		p.billboard("crystal_cube", lerpf(0.4, 1.0, crush), at, lerpf(19.0, 7.0, crush),
			47.0 * (1.0 - 0.22 * crush), 43.0 * (1.0 - 0.32 * crush),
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

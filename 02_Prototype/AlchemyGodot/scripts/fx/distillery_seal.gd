extends RefCounted
## PixelFX ground seals and the three blows of the fire stamp.
## Position, height and contact events belong to the live cast.
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const RING := preload("res://art/vfx/family_traits/guard_ring.png")
# quad() takes axes in 64-pixel cells. Both textures have a transparent margin.
const GLYPH_SCALE := 64.0 / 28.5
const RING_SCALE := 64.0 / 45.0


static func compose(p, form: String) -> bool:
	if p.state.has("afterglow") or p.state.get("circling", false):
		return false
	if p.number == 39 and form == "mark":
		_brand(p)
		return true
	# Before the first motion tick a hammer still has the caster's position.
	if form == "hammer" and p.age == 0.0: return true
	if p.number == 40 and form == "hammer":
		_triple(p)
		return true
	return false


# The original rune-circle cells include a foreshortened halo and upright
# motes. Use the top-down glyphs here and let the camera project them once.
static func ground(p, row: int, point: Vector2, radius: float, opacity: float, dye: Color) -> void:
	if radius <= 0.0 or opacity <= 0.01: return
	var center: Vector3 = p.at(point, -4.0 if p.world else -6.0)
	var x := Vector3.RIGHT * radius
	var z := Vector3.BACK * radius
	if p.world and p.ground_height.is_valid():
		# Follow a ramp without tilting the whole seal over a cliff edge.
		x.y = _slope(p, point, Vector2.RIGHT * radius, center.y)
		z.y = _slope(p, point, Vector2.DOWN * radius, center.y)
	if p.number == 133:
		# The mirror only hits the annulus between 1.95 and 2.8 spell radii.
		var inner := RING_SCALE * 1.95 / 2.8
		var sweep := lerpf(inner, RING_SCALE, p.phase)
		p.quad(0, center, x * inner, z * inner, opacity * 0.75, 0, Color("8dbaff"), RING)
		p.quad(0, center, x * sweep, z * sweep, opacity * 0.90, 0, Color("92edff"), RING)
		p.quad(0, center, x * RING_SCALE, z * RING_SCALE, opacity, 0, Color("b7edff"), RING)
		return
	if p.number == 40 and p.hit:
		p.quad(0, center, x * RING_SCALE, z * RING_SCALE, opacity, 0, Color("ffc969"), RING)
		return
	if row == 19 and dye == Color.WHITE:
		dye = Color(1.55, 0.62, 1.0)
	p.quad(2 if row == 45 else 3, center, x * GLYPH_SCALE, z * GLYPH_SCALE,
			opacity, 0, dye, p.EMBER)


static func _slope(p, point: Vector2, arm: Vector2, height: float) -> float:
	var a: Vector3 = p.at(point - arm, -4.0)
	var b: Vector3 = p.at(point + arm, -4.0)
	if maxf(absf(a.y - height), absf(b.y - height)) > 30.0: return 0.0
	return (b.y - a.y) * 0.5


static func _brand(p) -> void:
	var fade := smoothstep(0.0, 0.18, float(p.state.get("left", 1.0)))
	var heat := 0.89 + 0.11 * sin(p.age * 8.0)
	ground(p, 45, p.position, p.radius, heat * fade, Color.WHITE)
	# The two sparks chase each other along the actual re-entry boundary.
	var arm := Vector2.from_angle(p.age * 3.2) * float(p.radius)
	for i in 2:
		p.stamp(46, p.position + arm, 0.0, 24.0, 0.0, 1.0, fade, i * 6)
		arm = -arm


static func _triple(p) -> void:
	var at: Vector2 = p.position
	var age: float = p.age
	var heavy: bool = p.state.phase == 2
	var charge := smoothstep(0.31, 0.60, age) if heavy else 0.0
	var fall := smoothstep(0.68, 0.79, age) if heavy else 0.0
	var size: float = (63.0 + 54.0 * charge) * sqrt(maxf(1.0, float(p.state.get("power", 1.0)))) * p.body_scale
	var radius := float(p.state.get("extent", p.radius)) * (1.0 + charge * 0.24)
	ground(p, 45, at, radius, 0.40 + 0.46 * charge + 0.14 * fall, Color.WHITE)

	# Anchor the lower lip, including during the stretch on the way down.
	var height := size * (1.0 + 0.32 * fall)
	var center: Vector3 = p.at(at, p.height) - p.down * height * 0.32
	if heavy:
		var glow := size * (1.0 + 0.35 * charge)
		p.quad(46, center, p.right * glow, p.down * glow, 0.78 * charge)
		# Taper the streaks away from the accelerating stamp.
		var length := 128.0 * fall
		for i in range(-1, 2):
			var edge: Vector3 = center + p.right * i * size * 0.26
			p.quad(6, edge - p.down * length * 0.5, p.down * length,
					p.right * size * (0.98 if i == 0 else 0.38), fall, i * 4, Color.WHITE, p.EMBER)
	p.quad(30, center, p.right * size, p.down * height)


static func impact(p, size: float) -> void:
	var at: Vector2 = p.position
	var u: float = p.phase
	if not p.slam:
		p.stamp(24, at, size * 0.07, size * 0.83, 0.0, 0.61, 0.84)
		return
	var wave := 1.0 - pow(1.0 - minf(u * 2.3, 1.0), 3.0)
	var rim := float(p.radius) * (0.34 + 0.66 * wave)
	ground(p, 45, at, rim, 1.0 - smoothstep(0.24, 0.69, u), Color.WHITE)
	var span := size * 1.26
	p.stamp(24, at, span * 0.12, span, 0.0, 0.92)
	if u < 0.23:
		# Brief compression keeps the stone visible through the contact flash.
		var fade := 1.0 - smoothstep(0.08, 0.23, u)
		p.stamp(30, at, 17.0, 136.0*p.body_scale, 0.0, 0.46, fade)
		p.stamp(27, at, 7.0, span, 0.0, 0.19, fade, 0, Color(1.0, 0.91, 0.61))
	# Scatter independently of combat RNG. Vary launch, spin and landing time.
	var count := 8 if float(QUALITY.current().decorative_density) >= 0.5 else 4
	for i in count:
		var t := (u - 0.015 * (i % 3)) / (0.72 + 0.08 * (i % 4))
		if t <= 0.0 or t >= 1.0: continue
		var arm := Vector2.from_angle(i * 2.4 + 0.3) * float(p.radius)
		var spot := at + arm * (0.15 + (0.62 + 0.11 * (i % 3)) * t)
		var lift := (24.0 + 12.0 * (i % 4)) * 4.0 * t * (1.0 - t)
		p.stamp(36, spot, lift, 10.0 + 3.0 * (i % 3), i + t * 6.0, 0.70,
				1.0 - smoothstep(0.68, 1.0, t), i, Color(1.8, 0.69, 0.24))

extends RefCounted
## Both render paths read the live cast and sample the project's licensed PixelFX sheets.
## Impact plumes have their own short tail after combat releases the cast state.
const LAMP := "sk_sulfur_wick_lamp"
const SIEVE := "sk_roasting_sieve"
const WEIR := "sk_drip_weir"
const SIPHON := "sk_siphon_tube"
const REED := "sk_quartz_reed"
const ANVIL := "sk_calcite_anvil"
const BANDAGE := "sk_pulse_bandage"
const NEEDLE := "sk_dual_chamber_needle"

static func render(p, delta: float) -> bool:
	var s: Dictionary = p.state
	if p.event_name == "impact":
		p.peel_elapsed += delta
		var tail := clampf(float(p.peel_elapsed) / 0.46, 0.0, 1.0)
		if tail >= 1.0:
			return false
		_impact(p,tail)
		return true
	if p.event_name != "cast" or s.get("finished", false):
		return false
	var age := float(s.age)
	var at: Vector2 = s.pos
	var f: Vector2 = s.dir
	var side := f.orthogonal()
	match String(p.id):
		LAMP:
			var fall := clampf(age / 0.25, 0.0, 1.0)
			var lamp := Vector2(s.origin).lerp(at,fall)
			var lift := 18.0 + sin(PI * fall) * 41.0
			p.billboard("recipe_lamp_bowl", 0.36, lamp, lift, 32, 15)
			p.billboard("star_wick", 0.15 + fall * 0.57, lamp, lift + 13.0, 30, 38)
		SIEVE:
			var fall := clampf(age / 0.15, 0.0, 1.0)
			var center := Vector2.ZERO
			for end: Vector2 in s.points:
				center += end
			center /= maxi(1,s.points.size())
			p.billboard("recipe_lamp_bowl", 0.38, center, 51, 74, 24, Color(1, 0.83, 0.54), (fall - 0.5) * 0.38)
			p.ground("star_glyph", 0.42, center, 57, Vector2(67,0), Vector2(0,46))
			for end: Vector2 in s.points:
				var ray := center.lerp(end, fall)
				p.billboard("star_coal", 0.33, ray, 55.0 * (1.0 - fall) + 10.0, 15, 17)
				p.billboard("star_spark", 0.22 + 0.44 * fall, ray, 58.0 * (1.0 - fall) + 10.0, 24, 35)
		WEIR:
			var wave := fposmod(age, 1.0)
			var half_width := float(s.radius)
			for lane: float in [-0.68,0.0,0.68]:
				var section := at + f * lane * 80
				p.ground("water_jet", 0.42, section, 3.5, f * 78, side * (2.0 * half_width), Color(0.35,0.74,0.83,0.95))
				p.ground("water_crest", 0.18 + 0.50 * wave, section, 5.0, f * 76, side * (2.0 * half_width))
			for end: float in [-1.0,1.0]:
				p.billboard("water_glass", 0.43, at + f * 84 * end, 12, 17, 27)
		SIPHON:
			_tubes(p, s.points, clampf(age / 0.22, 0.0, 1.0))
		REED:
			var charge := clampf(age / 0.6, 0.0, 1.0)
			for sign_value: float in [-1.0,1.0]:
				p.billboard("crystal_mica", 0.43, at + side * sign_value * 7, 14, 20, 34, Color.WHITE, sign_value * (0.62 - 0.42 * charge))
		ANVIL:
			var fall := clampf(age / 0.32, 0.0, 1.0)
			var lift := 13.0 + (1.0 - fall * fall) * 31.0
			var strike := at + f * (32.0 * fall * fall)
			p.billboard("crystal_cube", 0.36, strike, lift, 49, 39, Color.WHITE, -0.14 * (1.0 - fall))
			p.billboard("crystal_prism", 0.40, strike, lift + 15, 20, 23)
		BANDAGE:
			for offset: float in [0.0,PI]:
				var angle := age * 5.2 + offset
				var middle := at + Vector2(cos(angle) * 13.0, sin(angle) * 6)
				p.billboard("aether_filament", 0.41, middle, 18 + sin(angle) * 10, 36, 12, Color.WHITE, sin(angle) * 0.6)
			p.billboard("aether_knot", 0.18 + 0.46 * fposmod(age,1.0), at, 22, 23, 27)
		NEEDLE:
			if int(s.step) == 0:
				var direction: Vector2 = s.direction
				for sign_value: float in [-1.0,1.0]:
					var nib := at + direction.orthogonal() * sign_value * 8
					p.ground("aether_shuttle", 0.44, nib, 17, direction * 56, direction.orthogonal() * 20)
					p.billboard("aether_dose", 0.35, nib - direction * 7, 17, 14, 13)
			else:
				p.billboard("aether_dose", 0.25 + 0.32 * fposmod(age,1.0), at, 11 + sin(age * 4) * 3, 26, 29)
	return true

static func _tubes(p, points: Array, progress: float) -> void:
	if points.is_empty():
		return
	var left: Vector2 = points[0]
	if points.size() == 1:
		p.billboard("water_glass", 0.44, left, 16, 27, 33)
		p.billboard("water_bead", 0.38, left, 17 + 8 * progress, 16, 17)
		return
	var right: Vector2 = points[1]
	var middle := left.lerp(right, 0.5)
	for end: Vector2 in [left, right]:
		var half := middle - end
		p.quad("water_jet", 0.42, p._point(end + half * 0.5, 19), p._ground(half), Vector3.DOWN * 16 + p._ground(half.normalized().orthogonal() * 18), Color(0.50,0.84,0.94))
		p.billboard("water_glass", 0.44, end, 16, 27, 33)
		for bead in 3:
			var flow := fposmod(progress + float(bead) / 3.0,1.0)
			p.billboard("water_bead", 0.38, end.lerp(middle,flow), 21 + sin(flow * PI) * 6, 16, 17)

static func _impact(p, t: float) -> void:
	var at: Vector2 = p.aim
	var f: Vector2 = p.forward
	var side := f.orthogonal()
	var ink := Color(1,1,1,1.0 - smoothstep(0.67,1.0,t))
	var frame := 0.16 + 0.70 * t
	match String(p.id):
		LAMP:
			p.billboard("star_impact",frame,at,20,57,60,ink)
		SIEVE:
			p.billboard("star_spark",frame,at,11 + 15 * t,32,41,ink)
		WEIR:
			p.ground("water_crest",frame,at,6,f * 170,side * float(p.radius) * 2,ink)
		SIPHON:
			_tubes(p, p.state.points, t)
			p.billboard("water_crown",frame,at,12,41,36,ink)
		REED:
			var endpoint := at - f * (1.0 - t) * 48.0
			p.ground("crystal_splinter",frame,endpoint,10,f * 43,side * 24,ink)
		ANVIL:
			p.ground("stone_fault",frame,at + f * t * 31,3,f * 95,side * 68,ink)
			p.billboard("crystal_settling_grit",frame,at,16,68,46,ink)
		BANDAGE, NEEDLE:
			var healing: bool = p.state.get("effect") == "heal"
			p.billboard("aether_life" if healing else "aether_knot",frame,at,18 + t * 12,41,46,ink)

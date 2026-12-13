extends RefCounted
## Five materials react beside the caster. Gameplay contacts have their own short cues.
## All marks below sample the project's transparent PixelFX frame atlases.

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const OPTICS := preload("res://scripts/eleven_crystal_remix.gd")
const GRAINS := {
	"star":"star_wick", "tide":"mercury_bead", "crystal":"crystal_prism", "aether":"mana_wisp"
}
const TRAILS := {
	"star":"star_coal", "tide":"wind_foam", "crystal":"skate_shard", "aether":"aether_shuttle"
}

static func render(p, delta: float) -> bool:
	p.time += delta
	if p.state.get("finished", false) or p.time >= p.lifetime:
		return false
	var phase := clampf(float(p.time) / maxf(p.lifetime, 0.001), 0.0, 1.0)
	var event: String = p.event_name
	var family := event.get_slice("_", 1)
	if not GRAINS.has(family):
		return false
	var tint: Color = p.state.get("tint", CATALOG.COLORS[family])
	tint = tint.lightened(0.81)
	tint.a = 1.0 - smoothstep(0.79, 1.0, phase)
	if event.get_slice_count("_") > 2:
		return _contact(p, family, event.get_slice("_", 2), phase, tint)

	var at: Vector2 = p.source
	var direction := Vector2.RIGHT
	var points: Array = p.state.get("points", [])
	if not points.is_empty() and at.distance_squared_to(points[0]) > 1.0:
		direction = at.direction_to(points[0])
	if is_instance_valid(p.state.get("source_body")):
		at = p.state.source_body.position
	var shape: String = p.state.get("shape", "")
	match shape:
		"41":
			# Four reagents compress into one lifted dose. The single dose gets the accent.
			for i in 4:
				var axis := Vector2.from_angle(float(i) * TAU / 4.0 + 0.3)
				_travel(p, family, at + axis * 68.0, at, phase, 0.02*i, 0.49+0.02*i, tint)
			_bloom(p, family, at, phase, 0.46, 1.0, tint, 1.0)
		"32":
			# Two separate groups meet at an offset junction, then produce one reaction.
			var side := direction.orthogonal()
			var left := at - side * 42.0
			var right := at + side * 42.0
			_cluster(p, family, left, 3, phase, 0.0, 0.32, tint)
			_cluster(p, family, right, 2, phase, 0.04, 0.36, tint)
			var junction := at + direction * 17.0
			_travel(p, family, left, junction, phase, 0.22, 0.54, tint)
			_travel(p, family, right, junction, phase, 0.29, 0.61, tint)
			_bloom(p, family, junction, phase, 0.53, 1.0, tint, 0.90)
		"311":
			# Two individual reagents arrive in succession. The triad rises on the second beat.
			var wing := direction.orthogonal() * 52.0
			var core := at + direction * 12.0
			_travel(p, family, at - wing, core, phase, 0.0, 0.32, tint)
			_travel(p, family, at + wing, core, phase, 0.18, 0.54, tint)
			_cluster(p, family, core, 3, phase, 0.17, 0.63, tint)
			_bloom(p, family, core, phase, 0.51, 1.0, tint, 0.94)
		"221":
			if family == "crystal":
				_paired_mirrors(p, at, phase, tint)
				return true
			# Two pairs cross through the fifth reagent. Leave the outgoing pair readable.
			var wing := direction.orthogonal() * 51.0
			for i in 2:
				var offset := direction * (float(i) * 15.0 - 7.5)
				_travel(p, family, at-wing+offset, at+wing-offset, phase, 0.0, 0.70, tint)
				_travel(p, family, at+wing+offset, at-wing-offset, phase, 0.12, 0.84, tint)
			_bloom(p, family, at, phase, 0.34, 1.0, tint, 0.82)
		"2111":
			# A paired charge breaks into three outward-moving motes.
			var rear := at - direction * 33.0
			var wing := direction.orthogonal() * 22.0
			_travel(p, family, rear-wing, at, phase, 0.00, 0.31, tint)
			_travel(p, family, rear+wing, at, phase, 0.04, 0.35, tint)
			_bloom(p, family, at, phase, 0.27, 0.83, tint, 0.76)
			for i in 3:
				var axis := direction.rotated((float(i)-1.0) * 0.78)
				_travel(p, family, at, at + axis * 78.0, phase, 0.35+0.035*i, 0.91+0.035*i, tint)
		_:
			return false
	return true

## On activation the two pairs condense into facing mirrors beside the caster.
## Only cross() emits the actual enemy-to-enemy transfer.
static func _paired_mirrors(p, at: Vector2, phase: float, tint: Color) -> void:
	var focus := smoothstep(0.0, 0.38, phase)
	var onset := smoothstep(0.15, 0.39, phase)
	var close := smoothstep(0.63, 1.0, phase)
	var snap := sin(PI * smoothstep(0.38, 0.60, phase))
	var radius := 66.0 - 24.0 * focus + 11.0 * snap + 15.0 * close
	for sign_value: float in [-1.0, 1.0]:
		var mirror := at + Vector2.RIGHT * sign_value * radius
		for side: float in [-1.0, 1.0]:
			var flank := at + Vector2(sign_value * 60.0, side * 27.0)
			_travel(p, "crystal", flank, mirror, phase, 0.0, 0.38, tint)
		var angle := sign_value * (0.48 * (1.0 - focus) - 0.23 * close)
		OPTICS.lens_face(p, mirror, angle, phase, (47.0 + 7.0 * snap) * onset,
				0.18 + 0.48 * onset * (1.0 - close), tint.a * onset)
	if phase >= 0.36:
		var span := Vector2.RIGHT * radius
		OPTICS.pulse_beam(p, "crystal_ray", at - span, at + span, 9.0,
				(phase - 0.36) / 0.36, Color("#598bd9"))
		# The same glint makes a return trip, timed to the receiver opening.
		var u := inverse_lerp(0.36, 0.92, phase)
		if u < 1.0:
			var glint := at - span * cos(TAU * u)
			p.billboard("frost_petals", 0.08 + u * 0.65, glint, 19, 48, 44, tint, PI * u)

static func _mirror_transfer(p, t: float) -> void:
	var start: Vector2 = p.source
	var end: Vector2 = p.aim
	var angle := OPTICS.optic_angle(p, end - start)
	# The replay is immediate. Show both ends at once, then let the receiver
	# remain a little longer while the copied skill plays at its own anchor.
	var separation := start.distance_to(end)
	if separation > 12.0:
		OPTICS.pulse_beam(p, "crystal_ray", start, end, 13.0, t / 0.76, Color("#598bd9"))
		var release := 1.0 - smoothstep(0.12, 0.72, t)
		OPTICS.lens_face(p, start, angle, t, minf(29.0, separation) * release,
				0.22 + 0.40 * release, release)
	var settle := smoothstep(0.28, 1.0, t)
	var diameter := 22.0 + 12.0 * smoothstep(0.0, 0.23, t) - 24.0 * settle
	OPTICS.lens_face(p, end, angle + PI, t, diameter, 0.60 - 0.47 * settle, 1.0 - settle)

static func _cluster(p, family: String, at: Vector2, count: int, phase: float,
		start: float, end: float, tint: Color) -> void:
	if phase < start or phase >= end:
		return
	var t := inverse_lerp(start, end, phase)
	var spread := lerpf(32.0, 4.0, smoothstep(0.20, 1.0, t))
	tint.a *= 1.0 - smoothstep(0.80, 1.0, t)
	for i in count:
		var axis := Vector2.from_angle(TAU * float(i) / count + 0.32 + t * 1.63)
		var lift := 24.0 + 18.0 * sin(t * PI)
		_strand(p, family, at + axis.rotated(-0.91) * spread, at + axis * spread, lift, 9.0, t, tint)
		_grain(p, family, at + axis * spread, lift, 30.0, t, tint, axis.x * 0.4)

static func _travel(p, family: String, start: Vector2, end: Vector2,
		phase: float, begins: float, finishes: float, tint: Color) -> void:
	if phase < begins or phase >= finishes:
		return
	var t := inverse_lerp(begins, finishes, phase)
	var progress := smoothstep(0.0, 1.0, t)
	var behind := smoothstep(0.0, 1.0, maxf(0.0, t - 0.33))
	# Opposing reagents part in the middle, but still meet at the recipe's node.
	var side := (end - start).orthogonal() * (0.06 if family == "crystal" else 0.23)
	var tip := start.lerp(end, progress) + side * sin(PI * progress)
	var tail := start.lerp(end, behind) + side * sin(PI * behind)
	var lift := 23.0 + sin(t * PI) * 23.0
	tint.a *= 1.0 - smoothstep(0.86, 1.0, t)
	_strand(p, family, tail, tip, lift, 14.0, t, tint)
	_grain(p, family, tip, lift, 33.0 + 8.0 * sin(t * PI), t, tint, 0.45 * start.direction_to(end).x)

static func _strand(p, family: String, start: Vector2, end: Vector2, lift: float,
		width: float, phase: float, tint: Color) -> void:
	var span := end - start
	if span.length_squared() > 2.0:
		p.ground(TRAILS[family], 0.22+phase*0.52, (start+end)*0.5, lift,
				-span if family == "tide" else span, span.orthogonal().normalized()*width*1.52, tint)

static func _grain(p, family: String, at: Vector2, lift: float, size: float,
		phase: float, tint: Color, roll: float) -> void:
	var frame := 0.16 + 0.57 * phase
	p.billboard(GRAINS[family], frame, at, lift, size, size*1.08, tint, roll)

static func _bloom(p, family: String, at: Vector2, phase: float, begins: float,
		finishes: float, tint: Color, scale: float) -> void:
	if phase < begins or phase >= finishes:
		return
	var t := inverse_lerp(begins, finishes, phase)
	var opening := 1.0 - pow(1.0-t, 3.0)
	tint.a *= 1.0 - smoothstep(0.62, 1.0, t)
	var span := (55.0 + 53.0 * opening) * scale
	match family:
		"star":
			# A flattened flare lifts into a slender kiln flame.
			for sign_value: float in [-1.0, 1.0]:
				var wick := at + Vector2.RIGHT * (5.0 + opening * 16.0) * scale * sign_value
				p.billboard("star_wick", t, wick, 15.0+opening*23.0, span*0.68,
						span*(0.51+0.51*opening), tint, sign_value * (0.57 - opening * 0.43))
			p.billboard("star_spark", t*0.76, at, 20.0, span, span*0.55, tint)
		"tide":
			# The upright crest topples forwards into the wider crown on the floor.
			for edge: float in [-1.0, 1.0]:
				var droplet := at + Vector2.RIGHT * span * edge * t * 0.52
				p.billboard("mercury_bead", t, droplet, 12 + span * 0.50 * sin(PI * t),
						span * 0.27, span * 0.32, tint, -edge * 0.41)
			p.ground("water_crown", 0.13+0.77*t, at, 3.0, Vector2.RIGHT*span,
					Vector2.DOWN*span*0.74, tint)
			p.billboard("water_crest", 0.09+t*0.80, at, 11.0+9.0*(1.0-t),
					span*0.88, span*0.66, tint)
		"crystal":
			for i in 3:
				var tilt := float(i)-1.0
				var root := at + Vector2.RIGHT*tilt*(6.0+opening*15.0) * scale
				# Keep the central facet above the face as the two sides part.
				var lift := (13.0 + opening * (41.0 - absf(tilt) * 32.0)) * scale
				p.billboard("crystal_prism", 0.23+0.55*t, root,
						lift, span*0.32, span*0.58, tint, tilt*0.45)
			p.billboard("frost_petals", 0.14+0.84*t, at, 40 * scale, span, span*0.87,
					Color(tint, tint.a * 0.72), 0.42*t)
		"aether":
			var axis := Vector2.from_angle(0.24+t*1.2) * span
			p.ground("wax_seal", 0.20+0.65*t, at, 7.0, axis, axis.orthogonal(), tint)
			p.billboard("mana_release", t, at, 17+32*opening, span, span, tint)
			p.billboard("mana_wisp", t, at, 17+32*opening, span*0.46, span*0.46, tint, -t*PI)

static func _contact(p, family: String, event: String, t: float, tint: Color) -> bool:
	if event in ["inherit", "break"]:
		_bloom(p, family, p.aim, t, 0.0, 1.0, tint, 0.65)
		return true
	if event != "trace":
		return false
	if family == "crystal":
		_mirror_transfer(p, t)
		return true
	var from: Vector2 = p.source
	var to: Vector2 = p.aim
	var tip := from.lerp(to, smoothstep(0.0, 0.67, t))
	var tail := from.lerp(to, smoothstep(0.22, 0.92, t))
	var lift := 17.0 if family != "tide" else 6.0
	_strand(p, family, tail, tip, lift, 13.0, t, tint)
	if t < 0.70:
		_grain(p, family, tip, lift+2.0, 21.0, t, tint, 0.0)
	_bloom(p, family, to, t, 0.54, 1.0, tint, 0.46)
	return true

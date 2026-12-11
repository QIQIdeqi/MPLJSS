extends RefCounted
## Five materials react beside the caster. Gameplay contacts have their own short cues.
## All marks below sample the project's transparent PixelFX frame atlases.

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const GRAINS := {
	"star":"star_wick", "tide":"water_bead", "crystal":"crystal_prism", "aether":"aether_knot"
}
const TRAILS := {
	"star":"star_trace", "tide":"water_jet", "crystal":"crystal_ray", "aether":"aether_filament"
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
	tint = tint.lightened(0.54)
	tint.a = 1.0 - smoothstep(0.65, 1.0, phase)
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

static func _cluster(p, family: String, at: Vector2, count: int, phase: float,
		start: float, end: float, tint: Color) -> void:
	if phase < start or phase >= end:
		return
	var t := inverse_lerp(start, end, phase)
	var spread := lerpf(23.0, 5.0, smoothstep(0.20, 1.0, t))
	tint.a *= 1.0 - smoothstep(0.80, 1.0, t)
	for i in count:
		var axis := Vector2.from_angle(TAU * float(i) / count + 0.32 + t * 0.67)
		_grain(p, family, at+axis*spread, 17.0+9.0*sin(t*PI), 19.0, t, tint, 0.0)

static func _travel(p, family: String, start: Vector2, end: Vector2,
		phase: float, begins: float, finishes: float, tint: Color) -> void:
	if phase < begins or phase >= finishes:
		return
	var t := inverse_lerp(begins, finishes, phase)
	var progress := smoothstep(0.0, 1.0, t)
	var tip := start.lerp(end, progress)
	var tail := start.lerp(end, smoothstep(0.0, 1.0, maxf(0.0, t-0.26)))
	var lift := 19.0 + sin(t * PI) * 12.0
	tint.a *= 1.0 - smoothstep(0.86, 1.0, t)
	_strand(p, family, tail, tip, lift, 8.0, t, tint)
	_grain(p, family, tip, lift, 22.0, t, tint, 0.18 * (end.x-start.x) / maxf(1, start.distance_to(end)))

static func _strand(p, family: String, start: Vector2, end: Vector2, lift: float,
		width: float, phase: float, tint: Color) -> void:
	var span := end - start
	if span.length_squared() > 2.0:
		p.ground(TRAILS[family], 0.22+phase*0.52, (start+end)*0.5, lift,
				span, span.orthogonal().normalized()*width, tint)

static func _grain(p, family: String, at: Vector2, lift: float, size: float,
		phase: float, tint: Color, roll: float) -> void:
	# The knot breaks into flecks after the first quarter of the hit-spark atlas.
	var frame := phase * 0.21 if family == "aether" else 0.22 + 0.46 * phase
	p.billboard(GRAINS[family], frame, at, lift, size, size*1.08, tint, roll)

static func _bloom(p, family: String, at: Vector2, phase: float, begins: float,
		finishes: float, tint: Color, scale: float) -> void:
	if phase < begins or phase >= finishes:
		return
	var t := inverse_lerp(begins, finishes, phase)
	var opening := 1.0 - pow(1.0-t, 3.0)
	tint.a *= 1.0 - smoothstep(0.62, 1.0, t)
	var span := (44.0 + 32.0 * opening) * scale
	match family:
		"star":
			# A flattened flare lifts into a slender kiln flame.
			p.billboard("star_wick", t, at, 16.0+opening*15.0, span*0.80,
					span*(0.47+0.63*opening), tint)
			p.billboard("star_spark", t*0.76, at, 20.0, span, span*0.55, tint)
		"tide":
			# The upright crest topples forwards into the wider crown on the floor.
			p.ground("water_crown", 0.13+0.77*t, at, 3.0, Vector2.RIGHT*span,
					Vector2.DOWN*span*0.74, tint)
			p.billboard("water_crest", 0.09+t*0.80, at, 11.0+9.0*(1.0-t),
					span*0.88, span*0.66, tint)
		"crystal":
			for i in 3:
				var tilt := float(i)-1.0
				var root := at + Vector2.RIGHT*tilt*(5.0+opening*5.0)
				p.billboard("crystal_prism", 0.23+0.55*t, root,
						13.0+opening*(12.0-absf(tilt)*5.0), span*0.32,
						span*(0.80-absf(tilt)*0.29), tint, tilt*0.45)
			p.billboard("crystal_splinter", 0.18+0.79*t, at, 10, span, span*0.59, tint)
		"aether":
			var axis := Vector2.from_angle(0.24+t*1.2) * span
			p.ground("wax_seal", 0.20+0.65*t, at, 7.0, axis, axis.orthogonal(), tint)
			p.billboard("aether_knot", 0.02+0.43*t, at, 17+14*opening,
					span*0.85, span*0.85, tint)

static func _contact(p, family: String, event: String, t: float, tint: Color) -> bool:
	if event in ["inherit", "break"]:
		_bloom(p, family, p.aim, t, 0.0, 1.0, tint, 0.65)
		return true
	if event != "trace":
		return false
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

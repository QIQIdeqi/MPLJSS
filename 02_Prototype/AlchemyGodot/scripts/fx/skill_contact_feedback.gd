extends RefCounted
## Accent actual contact at the victim's position. The host still owns the attack art.

const ID := "quality_contact_fx"
const DATA := preload("res://data/skills/skill_data.gd")

static func render(p, delta: float) -> bool:
	p.time += delta
	if p.event_name == "bolt_flight":
		return _bolt(p)
	if p.event_name == "bolt_hit":
		var flash := float(p.time) / 0.14
		if flash >= 1.0:
			return false
		var reach := 27.0 if p.state.rear else 18.0
		p.ground("aether_filament", 0.25 + flash * 0.54, p.aim + p.forward * (4.0 * flash), 22,
				p.forward * reach, p.side * 13, Color(1, 1, 1, 1.0 - flash))
		return true
	if p.event_name == "displace":
		return _slide(p)
	if p.event_name == "mist_catch":
		var body: Node2D = p.state.body.get_ref()
		var t := float(p.time) / 0.37
		if t >= 1.0 or not is_instance_valid(body) or body.is_queued_for_deletion() or not body.visible:
			return false
		p.billboard("water_vapour", 0.13 + 0.60 * t, body.position, 5.0 + t * 10.0,
				36.0 - 12.0 * t, 15.0 + 6.0 * t, Color(0.70, 0.96, 0.95, 1.0 - t * t))
		return true
	if p.event_name == "brittle_open":
		var t := float(p.time) / 0.22
		if t >= 1.0:
			return false
		for side: float in [-1.0, 1.0]:
			p.billboard("star_copper", 0.32 + t * 0.35, p.aim + Vector2.RIGHT * side * (3.0 + 9.0 * t),
					16.0 + 4.0 * sin(t * PI), 7.0, 17.0, Color(1, 0.91, 0.75, 1.0 - t * t), side * (0.3 + t * 0.5))
		return true
	var t := float(p.time) / 0.25
	if t >= 1.0:
		return false
	var finish: bool = p.event_name == "finish"
	var size := 46.0 if finish else 33.0
	var tint := Color(1, 1, 1, 1.0 - smoothstep(0.36, 1.0, t))
	var phase := lerpf(0.12, 0.83, ease(t, 0.6))
	match p.state.attribute:
		DATA.ATTRIBUTE_STARFIRE:
			p.billboard("star_spark", phase, p.aim, 16 + t * 12, size, size * 0.78, tint)
		DATA.ATTRIBUTE_TIDE:
			p.billboard("water_crown", phase, p.aim, 10 + 3 * sin(PI * t), size, size * 0.75, tint)
		DATA.ATTRIBUTE_CRYSTAL_CORE:
			p.billboard("crystal_splinter", phase, p.aim, 15 + 8 * sin(PI * t), size, size * 0.84, tint, -0.42)
		DATA.ATTRIBUTE_AETHER:
			p.billboard("aether_knot", phase, p.aim, 17 + t * 10, size * (1.0 - 0.35 * t), size, tint)
	return true

static func _bolt(p) -> bool:
	var s: Dictionary = p.state
	if s.finished:
		return false
	var at: Vector2 = s.pos
	var dir: Vector2 = s.get("onward", s.direction)
	if dir.is_zero_approx():
		dir = Vector2.RIGHT
	var height := 22.0
	if s.visual_branch != 0 and not s.has("onward"):
		# Both bolts converge at the true hit point. Separate their height, never their hit lane.
		var target_body = s.target.get("body")
		if not is_instance_valid(target_body):
			return false
		var travelled := at.distance_to(s.origin)
		var remaining := at.distance_to(target_body.position)
		height += int(s.visual_branch) * minf(11.0, 0.45 * minf(travelled, remaining))
	p.ground("aether_filament", 0.32, at - dir * 8.0, height, dir * 22, dir.orthogonal() * 7.0)
	p.billboard("aether_dose", 0.32 + fmod(float(p.time) * 2.0, 0.35), at, height, 14.0, 16.0)
	return true

static func _slide(p) -> bool:
	var t := float(p.time) / 0.23
	if t >= 1.0:
		return false
	# Start with the full, already traversed segment. The near end evaporates first.
	var start: Vector2 = p.source.lerp(p.aim, smoothstep(0.22, 1.0, t))
	var span: Vector2 = p.aim - start
	var width := minf(12.0, span.length() * 0.32)
	var sheet := "stone_fault" if p.state.attribute == DATA.ATTRIBUTE_CRYSTAL_CORE else "water_jet"
	p.ground(sheet, 0.24 + t * 0.48, start.lerp(p.aim, 0.5), 4.0, span,
			p.side * width, Color(1, 1, 1, 0.72 * (1.0 - t)))
	return true

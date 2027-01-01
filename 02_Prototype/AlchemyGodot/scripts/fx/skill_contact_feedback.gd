extends RefCounted
## Accent actual contact at the victim's position. The host still owns the attack art.

const ID := "quality_contact_fx"
const DATA := preload("res://data/skills/skill_data.gd")

static func render(p, delta: float) -> bool:
	p.time += delta
	if p.event_name == "bolt_flight":
		return _bolt(p)
	if p.event_name == "windup":
		# Live readiness drives the cue. Losing the target or swapping the
		# slot cancels it without producing a launch, hit or sound receipt.
		var caster = p.state.caster.get_ref()
		var skill = p.state.skill.get_ref()
		if caster==null or skill==null or skill.prepared_for<=0 or skill.preparation!=p.state.token:
			return false
		var charge := clampf(skill.prepared_for/p.state.seconds,0.0,1.0)
		var size := lerpf(88.0,54.0,charge)
		var at: Vector2 = caster.quality_origin+p.forward*lerpf(48.0,30.0,charge)
		p.billboard("cast_glint",0.54-charge*0.52,at,29.0+charge*7.0,
				size,size,Color(1,1,1,0.76+charge*0.21),charge*PI)
		return true
	if p.event_name == "release":
		var start := float(p.time) / 0.17
		if start >= 1.0:
			return false
		var at: Vector2 = p.source + p.forward * (13.0 + start * 8.0)
		var size := 57.0 + 23.0 * sin(PI * start)
		p.billboard("cast_glint", start, at, 17.0 + 6.0 * start, size, size,
				Color(1, 1, 1, 0.91 * (1.0 - start * start)), 0.32 * start)
		return true
	if p.event_name == "restore":
		var rise := float(p.time) / 0.38
		if rise >= 1.0:
			return false
		p.billboard("aether_life", 0.14 + 0.75 * rise, p.aim, 8 + 35 * ease(rise, 0.66),
				28, 36, Color(1, 1, 1, 1.0 - rise * rise))
		return true
	if p.event_name == "bolt_hit":
		var flash := float(p.time) / 0.14
		if flash >= 1.0:
			return false
		var reach := 27.0 if p.state.rear else 18.0
		_strike(p, flash, false, 0.88 if p.state.rear else 0.76)
		p.billboard("mana_release", flash * 0.78, p.aim, 19, 38 + reach, 33 + reach,
				Color(1, 1, 1, 1.0 - flash))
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
	var finish: bool = p.event_name == "finish"
	var heavy: bool = finish or p.event_name == "cluster"
	var t := float(p.time) / (0.32 if heavy else 0.21)
	if t >= 1.0:
		return false
	_strike(p, t, heavy, 1.16 if finish else 1.0)
	if not heavy:
		return true
	var size := 75.0 if finish else 61.0
	var tint := Color(1, 1, 1, 1.0 - smoothstep(0.36, 1.0, t))
	var phase := lerpf(0.12, 0.83, ease(t, 0.6))
	match p.state.attribute:
		DATA.ATTRIBUTE_STARFIRE:
			p.billboard("star_spark", phase, p.aim, 16 + t * 12, size, size * 0.78, tint)
		DATA.ATTRIBUTE_TIDE:
			if p.state.get("acid",false): tint *= Color(1.2,1.0,.26)
			p.billboard("water_crown", phase, p.aim, 10 + 3 * sin(PI * t), size, size * 0.75, tint)
		DATA.ATTRIBUTE_CRYSTAL_CORE:
			p.billboard("crystal_splinter", phase, p.aim, 15 + 8 * sin(PI * t), size, size * 0.84, tint, -0.42)
		DATA.ATTRIBUTE_AETHER:
			p.billboard("aether_knot", phase, p.aim, 17 + t * 10, size * (1.0 - 0.35 * t), size, tint)
	return true

static func _strike(p, t: float, heavy: bool, strength: float) -> void:
	# Resolve above the host's bright beam or pool, beneath HUD damage numbers.
	p.draw_order = 24
	var direction: Vector3 = p._ground(p.forward)
	var angle: float = Vector2(direction.dot(p._axis()), direction.dot(p._down())).angle() if p.world != null else p.forward.angle()
	# Hold the first hot pixels long enough to survive a 30 Hz frame; the spray
	# disperses along the projected incoming hit, with its pivot fixed on the body.
	var phase := smoothstep(0.0, 1.0, t)
	var snap := 1.0 + 0.28 * sin(PI * minf(1.0, t * 2.7))
	var size := (181.0 if heavy else 148.0) * strength * snap
	# Let a short ivory core collapse into the host colour. Keep the
	# travel axis visible even when several sparks overlap on one target.
	var edge: Color = p.PALETTE.main_color(String(p.state.get("attribute", "")))
	if p.state.get("acid",false): edge = Color("c0ff48")
	var ink := Color.WHITE.lerp(edge, 0.74 * smoothstep(0.04, 0.46, t))
	if p.state.get("acid",false): ink *= Color(1.55,1.0,.36)
	if p.state.get("lash", false) and not heavy:
		# A steep, mirrored flash at the point that actually took damage.
		angle = -0.88 if p.forward.x >= 0.0 else -2.26
		size *= 1.58 - 0.58 * smoothstep(0.16, 0.50, t)
	if not heavy and t < 0.42 and strength >= 1.0:
		# Cross the incoming ray for a short, readable cut on the first frame.
		p.billboard("contact_spark", phase * 1.6, p.aim, 19.0, 0.80 * size, 0.29 * size,
				Color(edge, 0.93 * (1.0 - smoothstep(0.12, 0.42, t))), angle - 1.19)
	p.billboard("contact_burst" if heavy else "contact_spark", phase, p.aim, 19.0, size,
			size * (0.58 if heavy else 0.39), Color(ink, 1.0 - smoothstep(0.40, 1.0, t)), angle)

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
	var phase := fposmod(float(p.time) * 2.6, 1.0)
	var scale := float(s.get("body_scale",1.0))
	var trail := minf(44.0, at.distance_to(s.get("orbit_from",s.origin)))
	if not s.get("circling",false) and trail>0:
		p.ground("aether_shuttle", 0.23 + 0.48 * phase, at - dir * trail * 0.5, height,
				dir * trail, dir.orthogonal() * (19.0 + 3.0 * sin(phase * TAU)) * scale)
	p.billboard("mana_wisp", phase, at, height, 65.0*scale, 65.0*scale)
	p.billboard("aether_dose", 0.32 + phase * 0.35, at, height, 22.0*scale, 23.0*scale)
	# A small travelling corona reads at game scale without hiding the hit.
	p.billboard("mana_release", 0.09 + 0.06 * sin(phase * TAU), at, height,
			37.0*scale, 35.0*scale, Color(1.0, 0.91, 1.0, 0.67))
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

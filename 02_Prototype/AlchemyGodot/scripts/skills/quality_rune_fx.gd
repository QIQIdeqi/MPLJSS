extends RefCounted
## Rune events share the same PixelFX quads in the HD world and in the canvas arena.
const ID := "quality_rune_fx"
const SKILL_ART := preload("res://scripts/skills/quality_skill_fx.gd")
const FLOW_RING := preload("res://art/vfx/family_traits/guard_ring.png")

static func render(p, delta: float) -> bool:
	var state: Dictionary = p.state
	if state.get("finished", false):
		return false
	# The short focused stroke must still be visible on the last tick before impact.
	if state.has("lash_cast"):
		if state.lash_cast.finished:
			return false
		p.time = state.lash_cast.age
	else:
		p.time += delta
	var age := float(p.time)
	var duration := float(state.get("duration", 0.4))
	# The slow field's gameplay ticket closes on expiry, removal or replacement.
	if p.event_name != "slowfield" and duration > 0.0 and age >= duration:
		return false
	# A paid transfer finishes at the last visible position if its recipient disappears.
	var transfer: bool = p.event_name in ["link_hit", "overflow"]
	if state.has("source_body"):
		if is_instance_valid(state.source_body) and not state.source_body.is_queued_for_deletion() and state.source_body.visible:
			p.source = state.source_body.position
		elif not transfer:
			return false
	if state.has("target_body"):
		if is_instance_valid(state.target_body) and not state.target_body.is_queued_for_deletion() and state.target_body.visible:
			p.aim = state.target_body.position
		elif not transfer:
			return false
	var from: Vector2 = p.source
	var to: Vector2 = p.aim
	var progress := clampf(age / maxf(duration, 0.001), 0.0, 1.0)
	var fade := 1.0 - smoothstep(0.58, 1.0, progress)
	var shimmer := 0.4 + 0.13 * sin(age * 7.0)
	match String(p.event_name):
		"fusion_beam", "fusion_chain":
			_fusion_stream(p, from, to, progress)
		"fusion_burst", "fusion_wave":
			_fusion_splash(p, to, progress)
		"fusion_crystal":
			var collapse := smoothstep(0.12,0.74,progress)
			var tint: Color = state.tint.lightened(0.35)
			tint.a = fade
			p.ground("stone_fault",progress,to,1,Vector2(66,0),Vector2(0,36),tint)
			for i in 3:
				var axis := Vector2.from_angle(float(i)*TAU/3.0 + 0.35)
				var at := to + axis * (5.0+12.0*collapse)
				p.billboard("crystal_prism",progress,at,9 + 16*sin(PI*collapse),18,30*(1.0-0.6*collapse),tint,axis.x*collapse)
		"fusion_aether":
			var tint: Color = state.tint.lightened(0.35)
			tint.a = fade
			p.ground("aether_dose",progress,to,1,Vector2(53,0),Vector2(0,31),tint)
			p.billboard("aether_knot",progress,to,14,32,40,tint)
			var point := to.lerp(from,smoothstep(0.12,1.0,progress))
			p.billboard("distill_dew",progress,point,12+sin(PI*progress)*18,14,14,tint)
		"link":
			# Both anchors sit at torso height so moving the camera or the enemies preserves contact.
			_strand(p, "aether_filament", from, to, 17, 10, shimmer, Color(0.42, 0.20, 0.56, 0.88))
			_strand(p, "aether_filament", from, to, 17.2, 5, shimmer, Color(0.98, 0.83, 1.0, 0.93))
			for anchor: Vector2 in [from, to]:
				p.billboard("crystal_prism", shimmer, anchor, 17, 13, 13, Color(1.0, 0.74, 0.99))
		"link_hit":
			_link_pulse(p, from, to, progress)
		"film":
			p.billboard("roller_glass", shimmer, from, 30, 66, 82, Color(0.82, 1.0, 0.96, 0.52))
		"film_hit":
			_membrane_rebound(p, from, state.get("direction", Vector2.ZERO), progress)
		"slowfield":
			_slow_current(p, from, float(state.get("radius", 128.0)), age)
		"overflow":
			_overflow_arc(p, from, to, progress)
		"decoy":
			var rise := smoothstep(0.0, 0.12, age)
			var lift := 9.0 + 10.0 * rise + 2.0 * sin(6.5 * age)
			p.billboard("wax_effigy", shimmer, from, lift, 49 - 7 * rise, 29 + 21 * rise, Color(0.91, 0.78, 1.0, 0.83 * fade))
			if age < 0.20:
				p.ground("wax_seal", 0.36, from, 2, Vector2.RIGHT * 29, Vector2.DOWN * 16,
						Color(0.8, 0.70, 0.97, 1.0 - age / 0.20))
		"pin":
			var drive := 1.0 - smoothstep(0.0, 0.10, age)
			p.ground("stone_fault", 0.48, to, 1.0, Vector2(33, 0), Vector2(0, 21), Color(0.73, 0.85, 1.0, fade))
			p.billboard("crystal_jaws", shimmer, to, 5 + 16 * drive, 32 + 5 * drive, 17 + 12 * drive, Color(0.91, 0.95, 1.0, fade))
			if age < 0.22:
				p.billboard("crystal_settling_grit", age / 0.22, to, 4, 35, 15)
		"store", "store_heal":
			_stored_heal(p, from, progress, p.event_name == "store_heal")
		"trap":
			p.ground("wax_seal", shimmer, from, 2.0, Vector2(38, 5), Vector2(-6, 29), Color(1.0, 0.82, 0.55, 0.94))
			p.billboard("roller_garnet", shimmer, from, 7, 16, 15, Color(1.0, 0.97, 0.78))
		"trap_fire":
			# Pull the seal inward, then throw a few flecks upward to reveal the host's cast.
			var pinch := smoothstep(0.0, 0.49, progress)
			p.ground("wax_seal", 0.30 + progress * 0.46, from, 2.0, Vector2.RIGHT * (38 - 24 * pinch),
					Vector2.DOWN * (29 - 17 * pinch), Color(1.0, 0.82, 0.55, fade))
			p.billboard("star_spark", 0.12 + 0.7 * progress, from, 6 + 15 * pinch, 24 + 9 * pinch, 18 + 10 * pinch,
					Color(1.0, 0.95, 0.75, 1.0 - smoothstep(0.34, 0.82, progress)))
		"reserve_hit":
			var drop := smoothstep(0.0, 0.26, progress)
			if progress < 0.30:
				p.billboard("distill_dew", 0.41, to, 31 - 17 * drop, 16 - 2 * drop, 15 + 7 * drop,
						Color(0.97, 1, 0.76))
			var splash := clampf(inverse_lerp(0.21, 1.0, progress), 0.0, 1.0)
			if splash > 0.0:
				p.billboard("water_crown", 0.11 + 0.71 * splash, to, 13, 39 + 6 * splash, 24, Color(0.87, 1, 0.66, fade))
		"focus", "focus_hit":
			_focus(p, from, to, progress, p.event_name == "focus_hit")
		_:
			return false
	return true

static func _fusion_stream(p, from: Vector2, to: Vector2, progress: float) -> void:
	var tint: Color = p.state.tint
	var t := progress
	if p.event_name == "fusion_chain":
		# Stagger the flashes so a three-hop discharge reads in travel order.
		var delay := 0.06 * int(p.state.hop)
		if p.time < delay:
			return
		t = clampf((float(p.time) - delay) / 0.38, 0.0, 1.0)
		var tip := from.lerp(to, smoothstep(0.0, 0.34, t))
		var tail := from.lerp(to, smoothstep(0.23, 0.88, t))
		_strand(p, "aether_filament", tail, tip, 16, 13, 0.25 + 0.5 * t, tint.lightened(0.42))
		p.billboard("aether_knot", 0.2 + 0.65 * t, tip, 16, 24, 21, tint.lightened(0.32))
		return
	# The two bands run once along the actual wall-clipped attack corridor.
	var tip := from.lerp(to, smoothstep(0.0, 0.18, t))
	var after := 1.0 - smoothstep(0.22, 1.0, t)
	var width := 2.0 * float(p.state.radius)
	tint.a *= after
	_strand(p, "crystal_ray", from, tip, 13, width * (0.5 + 0.5 * after), 0.22 + 0.53 * t, tint)
	_strand(p, "star_trace", from, tip, 15, width * after * 0.33, 0.42 + 0.25 * t, tint.lightened(0.75))

static func _fusion_splash(p, center: Vector2, t: float) -> void:
	var tint: Color = p.state.tint
	var radius := float(p.state.radius)
	var wave: bool = p.event_name == "fusion_wave"
	var spread := 1.0 - pow(1.0 - t, 3.0)
	tint.a *= 1.0 - smoothstep(0.48, 1.0, t)
	if not wave:
		p.billboard("star_impact", 0.16 + t * 0.74, center, 14 + 13 * spread, 66, 54, tint.lightened(0.42))
	for i in 8:
		var direction := Vector2.from_angle(float(i) * TAU / 8)
		var crest := center + direction * (radius * (0.18 + 0.80 * spread))
		if wave:
			p.ground("water_crown", 0.18 + 0.68 * t, crest, 8, direction.orthogonal() * (radius * 0.62),
					direction * (radius * 0.25), tint.lightened(0.45))
		else:
			p.ground("star_trace", 0.23 + 0.60 * t, crest, 7 + 5 * sin(PI * t), direction * (radius * 0.4),
					direction.orthogonal() * 12.0, tint)


static func _strand(p, sheet: String, from: Vector2, to: Vector2, lift: float,
		width: float, frame: float, tint: Color) -> void:
	var span := to - from
	if span.length_squared() < 1.0:
		return
	p.ground(sheet, frame, (from + to) * 0.5, lift, span, span.orthogonal().normalized() * width, tint)


static func _link_pulse(p, from: Vector2, to: Vector2, t: float) -> void:
	# The flash travels once along the existing cord. An idle link never pulses as if it paid damage.
	var head := smoothstep(0.0, 0.54, t)
	var tail := smoothstep(0.10, 0.74, t)
	var tip := from.lerp(to, head)
	_strand(p, "aether_filament", from.lerp(to, tail), tip, 17, 12, 0.42, Color(1, 0.91, 1))
	if t < 0.58:
		p.billboard("crystal_prism", 0.42, tip, 17, 20, 18)
	if t >= 0.49:
		var arrival := inverse_lerp(0.49, 1.0, t)
		p.billboard("aether_knot", 0.12 + 0.72 * arrival, to, 17, 42, 33,
				Color(1, 0.90, 1, 1.0 - smoothstep(0.55, 1.0, arrival)))


static func _overflow_arc(p, from: Vector2, to: Vector2, t: float) -> void:
	var flight := smoothstep(0.0, 0.62, t)
	var previous := smoothstep(0.075, 0.71, t)
	var height := minf(29.0, from.distance_to(to) * 0.32)
	var tip: Vector3 = p._point(from.lerp(to, flight), 15 + height * sin(flight * PI))
	var start: Vector3 = p._point(from.lerp(to, previous), 15 + height * sin(previous * PI))
	var axis := tip - start
	var facing: Vector3 = p._axis().cross(p._down())
	if axis.length_squared() > 1.0:
		p.quad("star_trace", 0.44, (tip + start) * 0.5, axis, facing.cross(axis).normalized() * 8.0,
				Color(1, 0.81, 0.46))
	if t < 0.65:
		p.quad("aether_dose", 0.24 + 0.43 * flight, tip, p._axis() * 22.0, p._down() * 20.0,
				Color(1, 0.89, 0.68))
	if t >= 0.60:
		var arrival := inverse_lerp(0.60, 1.0, t)
		p.billboard("star_spark", 0.13 + 0.64 * arrival, to, 15, 39, 28, Color(1, 0.90, 0.67, 1.0 - arrival))


static func _membrane_rebound(p, at: Vector2, toward_source: Vector2, t: float) -> void:
	var spring := sin(PI * sqrt(t)) * (1.0 - t)
	var fade := 1.0 - smoothstep(0.55, 1.0, t)
	var normal := toward_source.normalized()
	var rim := at + normal * (19.0 + 6.0 * spring)
	p.billboard("roller_glass", 0.23 + 0.43 * t, at - normal * (3.0 * spring), 30,
			65 + 7 * spring, 79 - 6 * spring, Color(0.87, 1.0, 1.0, fade * 0.70))
	p.billboard("water_crown", 0.14 + 0.67 * t, rim, 27 + 5 * spring,
			33 + 7 * spring, 28 + 5 * spring, Color(0.79, 1, 1, fade))


static func _slow_current(p, at: Vector2, radius: float, age: float) -> void:
	# The authored strand repeats three times. Offset its two banks by half a repeat
	# so one stays visible where the other thins out. Both keep the true diameter.
	var diameter := radius * 2.0
	var heading := age * 0.62
	var lift := 9.0 # Leave the lower edge in the grass, with the crest just above the blades.
	var bank := Vector2.from_angle(heading + PI / 3.0) * diameter
	p.ground_texture(FLOW_RING, at, lift, bank, bank.orthogonal(), Color(0.27, 0.85, 0.86, 0.92))
	var crest := Vector2.from_angle(heading) * diameter
	p.ground_texture(FLOW_RING, at, lift + 0.2, crest, crest.orthogonal(), Color(0.67, 1.0, 0.94, 0.94))
	var wake := Vector2.from_angle(-age * 0.37) * diameter * 0.935
	p.ground_texture(FLOW_RING, at, lift, wake, wake.orthogonal(), Color(0.32, 0.83, 0.86, 0.46))


static func _stored_heal(p, at: Vector2, t: float, pay: bool) -> void:
	var flask := at + Vector2(22, 0)
	var fade := 1.0 - smoothstep(0.66, 1.0, t)
	var path := smoothstep(0.04, 0.58, t)
	var tip := 0.52 * sin(path * PI)
	p.billboard("water_glass", 0.42, flask, 23, 18, 23, Color(0.79, 1, 0.83, fade), tip if pay else -tip)
	var bead := flask.lerp(at, path) if pay else at.lerp(flask, path)
	p.billboard("distill_dew", 0.42, bead, 21 + 13 * sin(PI * path), 12, 15, Color(0.92, 1, 0.73, fade))
	if pay and t >= 0.48:
		var received := inverse_lerp(0.48, 1.0, t)
		p.billboard("aether_life", 0.13 + 0.67 * received, at, 23 + 9 * received, 31, 29, Color(1, 1, 1, fade))


static func _focus(p, from: Vector2, to: Vector2, t: float, hit: bool) -> void:
	var dir: Vector2 = p.forward if hit else from.direction_to(to)
	if dir.is_zero_approx():
		dir = Vector2.RIGHT
	var side := dir.orthogonal()
	var host := String(p.state.get("host", ""))
	var fade := 1.0 - smoothstep(0.50, 1.0, t)
	var phase := 0.25 + 0.42 * t
	if host == SKILL_ART.SPARK:
		if hit:
			SKILL_ART.spark_hit(p, to, t, true)
		else:
			SKILL_ART.draw_spark(p, from, to, t, 0, true)
		return
	if host == "sk_carbon_paper":
		_focused_jet(p, from, to, dir, t, hit)
		return
	if host == "sk_iceland_prism":
		p.CRYSTAL.focused_prism(p, from, to, t, hit)
		return
	if host == "sk_wash_bottle":
		if not hit:
			p.water_lash(from, dir, from.distance_to(to), 12.0, t)
			return
		if t < 0.42:
			p.water_lash(from, from.direction_to(to), from.distance_to(to), 12.0, 1.0,
					0.0, t * 1.6, maxf(0.0, p.time - 0.05))
	var ray := "crystal_ray"
	var marker := "crystal_prism"
	var spark := "crystal_splinter"
	var width := 7.0
	if host == "sk_wash_bottle":
		spark = "water_crown"
	if hit:
		var shock := sin(PI * smoothstep(0.0, 0.68, t))
		p.billboard(spark, 0.14 + 0.66 * t, to, 13, 38 + 12 * shock, 34 + 8 * shock, Color(1, 1, 1, fade))
		var chip := "water_bead" if host == "sk_wash_bottle" else "crystal_splinter"
		for sign_value: float in [-1.0, 1.0]:
			var splash := dir.rotated(sign_value * 0.58)
			var ejected := to + splash * (5.0 + 17.0 * ease(t, 0.6))
			p.ground(chip, 0.22 + t * 0.44, ejected, 13.0 + 5.0 * sin(PI * t), splash * 15, splash.orthogonal() * 9,
					Color(1, 1, 1, fade))
		return
	# The wide mouth snaps shut and hands the energy to one bolt.
	var reach := minf(105.0, from.distance_to(to))
	var mouth := to - dir * reach
	var neck := mouth.lerp(to, 0.42)
	var aperture := (1.0 - smoothstep(0.39, 0.96, t)) * minf(22.0, reach * 0.36)
	p.billboard(marker, 0.4, mouth, 15, 20 + 4 * sin(PI * t), 23)
	for i: float in [-1.0, 0.0, 1.0]:
		var start := mouth + side * i * aperture
		var front := start.lerp(neck, 0.12 + 0.88 * smoothstep(0.0, 0.44, t))
		_strand(p, ray, start, front, 14, width * 0.63, phase, Color(1, 1, 1, 0.73))
	if t > 0.42:
		var flight := smoothstep(0.42, 1.0, t)
		var tip := neck.lerp(to, flight)
		_strand(p, ray, neck, tip, 14, width * (0.85 + 0.35 * sin(PI * flight)), phase, Color.WHITE)
		p.billboard("crystal_prism", 0.35 + 0.22 * flight,
				tip, 14, 16, 16)


static func _focused_jet(p, from: Vector2, at: Vector2, dir: Vector2, t: float, hit: bool) -> void:
	var side := dir.orthogonal()
	if hit:
		var fading := 1.0 - smoothstep(0.36, 1.0, t)
		p.billboard("star_wick",0.17+0.62*t,at,17+12*t,41,61,Color(1,0.87,0.62,fading))
		p.billboard("star_spark",0.12+0.6*t,at,17,55,43,Color(1,0.93,0.75,fading),dir.angle())
		return
	var nozzle := from + dir * minf(16.0,from.distance_to(at)*0.42)
	var tip := nozzle.lerp(at,0.08 + 0.92*smoothstep(0.0,1.0,t))
	var flare := 1.0-smoothstep(0.1,0.77,t)
	p.billboard("cast_glint",0.08+0.26*t,nozzle,17,31,31,Color(1,0.73,0.4,flare))
	for sign_value: float in [-1.0, 1.0]:
		var start := nozzle + side*sign_value*(2.0+9.0*flare)
		_strand(p,"fire_fan",start,tip,17,17+11*flare,0.12+0.55*t,Color(1,0.80,0.56,0.8))
	p.ground("star_coal",t,tip,17,dir*(19+23*t),side*25,Color.WHITE)

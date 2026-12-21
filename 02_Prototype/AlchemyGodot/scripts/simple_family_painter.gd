extends "res://scripts/eleven_skill_painter.gd"
## Transparent, nearest-filtered PixelFX sheets. The combat cast owns age and hit timing.

const EXTRA := preload("res://scripts/simple_family_sheets.gd").SHEETS
const WHIP := preload("res://scripts/skills/simple_family_combat.gd")
const JET_PROFILE := [0.08,0.74,1.0,0.015]

const QUALITY_IDS := preload("res://scripts/skills/quality_skill_catalog.gd").NEW_IDS
const QUALITY_ART := preload("res://scripts/skills/quality_skill_fx.gd")
const RUNE_ART := preload("res://scripts/skills/quality_rune_fx.gd")
const ULTIMATE_ART := preload("res://scripts/skills/resonance_ultimate_fx.gd")
const MIXED_ART := preload("res://scripts/skills/resonance_mixed_fx.gd")
const ULTIMATE_SHEETS := preload("res://scripts/resonance_ultimate_sheets.gd").SHEETS
const GRAPHICS := preload("res://scripts/settings/graphics.gd")
const CONTACT := preload("res://scripts/fx/skill_contact_feedback.gd")
const HAZARD := preload("res://scripts/fx/hazard_ground_ink.gd")

var source := Vector2.ZERO
var aim := Vector2.ZERO
var forward := Vector2.RIGHT
var side := Vector2.DOWN
var width := 0.0
var length := 0.0
var radius := 0.0
var arc := 0.0
var lifetime := 0.0
var impact := 0.0
var wind := 0.0
var after := 0.0
var ink := Color.WHITE
var field_animation: CanvasLayer
var reaction_family := ""
var low_flash := false


func _sheet(key: String) -> Texture2D:
	if ULTIMATE_SHEETS.has(key):
		return ULTIMATE_SHEETS[key]
	var tex: Texture2D = EXTRA[key] if EXTRA.has(key) else super._sheet(key)
	if id == HAZARD.SPORE_FX:
		return PALETTE.texture_for(tex, PALETTE.DATA.ATTRIBUTE_AETHER)
	if id == CONTACT.ID:
		return PALETTE.texture_for(tex, state.attribute)
	if id == "resonance_mixed_fx":
		return PALETTE.texture_for(tex, MIXED_ART.CATALOG.FAMILY_NAMES.get(reaction_family, ""))
	if id == RUNE_ART.ID and event_name in ["focus", "focus_hit"]:
		return PALETTE.texture_for(tex, String(state.get("host", "")))
	return tex


func setup(info: Dictionary) -> void:
	sample_height = info.get("surface_y", Callable())
	id = String(info.skill_id)
	event_name = String(info.event)
	state = info.get("state", info)
	if id in ["resonance_mixed_fx","resonance_ultimate_fx"]:
		reaction_family = state.get("family", event_name.get_slice("_", 1))
		var owner_fx: Node = world if world != null else canvas
		if is_instance_valid(owner_fx) and owner_fx.is_inside_tree():
			low_flash = GRAPHICS.workshop_low_flash(owner_fx.get_node_or_null("/root/GameSettings"))
		low_flash = low_flash or state.get("low_flash", false)
	source = state.get("origin", info.get("from", Vector2.ZERO))
	aim = info.get("target", source) if event_name == "bolt_flight" else state.get("target", info.get("target", source))
	forward = state.get("direction", source.direction_to(aim))
	if forward.is_zero_approx():
		forward = Vector2.RIGHT
	side = forward.orthogonal()
	width = float(state.get("width", 28.0))
	length = float(state.get("length", 100.0))
	radius = float(state.get("radius", 60.0))
	arc = float(state.get("angle", PI / 3.0))
	lifetime = float(state.get("duration", 0.5))
	impact = float(state.get("impact_at", 0.1))


func render(delta: float) -> bool:
	surfaces_used = 0
	if id in QUALITY_IDS or id in [RUNE_ART.ID, CONTACT.ID, HAZARD.SPORE_FX, "resonance_ultimate_fx", "resonance_mixed_fx"]:
		cursor = 0
		draw_order = 0
		var active: bool
		match id:
			"resonance_ultimate_fx": active = ULTIMATE_ART.render(self, delta)
			"resonance_mixed_fx": active = MIXED_ART.render(self, delta)
			HAZARD.SPORE_FX: active = HAZARD.spore_wafts(self)
			CONTACT.ID: active = CONTACT.render(self, delta)
			RUNE_ART.ID: active = RUNE_ART.render(self, delta)
			_: active = QUALITY_ART.render(self, delta)
		if not active:
			return false
		_hide_unused()
		return true
	if event_name != "cast" or state.get("finished", false):
		return false
	time = float(state.get("age", time + delta))
	if time >= lifetime:
		return false
	cursor = 0
	draw_order = 0
	wind = clampf(time / maxf(impact, 0.001), 0.0, 1.0)
	after = clampf((time - impact) / maxf(lifetime - impact, 0.001), 0.0, 1.0)
	ink = Color(1.0, 1.0, 1.0, 1.0 - smoothstep(0.58, 1.0, after))
	match id:
		"sk_carbon_paper": _flame_jet()
		"sk_furnace_lens": _lens()
		"combo_louver_lamp": _lamp()
		"sk_condensing_tube": _condense()
		"sk_wash_bottle": _wash()
		"sk_flow_baffle": _bubble()
		"combo_rain_rack": _rain()
		"combo_sluice_gate": _sluice()
		"sk_crystal_spring": _spring()
		"sk_rift_wedge": _shard_star()
		"combo_tilting_slab": _slab()
		"sk_tuning_fork": _fork()
		"combo_soul_record": _record()
	_hide_unused()
	return true


func _hide_unused() -> void:
	for i in range(cursor, sprites.size()):
		sprites[i].hide()
	for i in range(surfaces_used, clipped_surfaces.size()):
		clipped_surfaces[i].hide()


func _flame_jet() -> void:
	var nozzle := source + forward * 17.0
	var pressure := smoothstep(0.0,impact,time) * (1.0-smoothstep(0.22,0.35,time))
	if pressure > 0.0:
		billboard("cast_glint",0.05+0.09*wind,nozzle,19,35,35,Color(1,0.67,0.27,pressure))
	if time < impact:
		return
	# A constant narrow root and one continuous sheet out to the clipped
	# advancing front. Read PixelFX's fireball back-to-front: the hot white
	# core sits at the nozzle, the ragged red tail becomes the edge of the jet.
	var front := float(state.front)
	var cooling := smoothstep(float(state.sweep_end),lifetime,time)
	var heat := (1.0-smoothstep(0.30,0.46,time))*smoothstep(0.02,0.13,after)
	var rays: PackedFloat32Array = state.ray_lengths
	var last := rays.size()-1
	if heat > 0.01:
		var sheet := _sheet("star_coal")
		var frame := _region(sheet, fposmod(after*1.46,1.0))
		var vertices := PackedVector2Array()
		var indices := PackedInt32Array()
		var uv := PackedVector2Array()
		var heights := PackedFloat32Array()
		for i in rays.size():
			var u := float(i)/last
			var axis := forward.rotated(arc*(u-0.5))
			var roll := sin(23.0*u-21.0*time)
			var end := minf(rays[i],front*(0.94+0.06*roll))
			var base := minf(end,13.0+radius*cooling*0.74)
			vertices.append(source+axis*base)
			vertices.append(source+axis*end)
			heights.append(18.0+cooling*13.0)
			heights.append(14.0+cooling*26.0+roll*5.0)
			uv.append(frame.position+frame.size*Vector2(0.68,u*0.76+0.12))
			uv.append(frame.position+frame.size*Vector2(0.018,u*0.76+0.12))
			if i > 0:
				var j := 2*i
				indices.append_array(PackedInt32Array([j-2,j-1,j,j,j-1,j+1]))
		_draw_clipped(sheet,vertices,uv,indices,heights,Color(1,0.43,0.15,0.58*heat))
		# Taper each tongue to a tip instead of exposing the cut end of the source sheet.
		# The six disjoint ribbons share one material and draw call.
		vertices.clear()
		uv.clear()
		heights.clear()
		indices.clear()
		for i in range(1,last,2):
			var u := float(i)/last
			var roll := sin(25.0*time+float(i)*2.41)
			var axis := forward.rotated(arc*(u-0.5)+0.027*roll)
			var distance := minf(rays[i],front)
			var base := 14.0+distance*cooling*(0.72+0.22*roll)
			var tip := distance*(0.93+0.07*roll)
			if tip <= base:
				continue
			frame = _region(sheet,fposmod(after*1.4+float(i)*0.17,1.0))
			var span := (13.0+distance*arc*0.29)*0.5
			for k in 4:
				var v := float(k)/3.0
				var bend := sin(PI*v)*span*roll*0.19
				var center := source+axis*lerpf(base,tip,v)+axis.orthogonal()*bend
				var lip := axis.orthogonal()*span*float(JET_PROFILE[k])
				var height := 18.0+v*roll*6.0+cooling*24.0
				vertices.append(center-lip)
				vertices.append(center+lip)
				uv.append(frame.position+frame.size*Vector2(0.86-0.84*v,0.025))
				uv.append(frame.position+frame.size*Vector2(0.86-0.84*v,0.975))
				heights.append(height)
				heights.append(height)
				if k > 0:
					var j := vertices.size()-2
					indices.append_array(PackedInt32Array([j-2,j-1,j,j,j-1,j+1]))
		if not indices.is_empty():
			_draw_clipped(sheet,vertices,uv,indices,heights,Color(1,0.73,0.38,0.72*heat))
	if time <= 0.24:
		return
	for i in range(1,last,2):
		var u := float(i)/last
		var roll := sin(25.0*time+float(i)*2.41)
		var axis := forward.rotated(arc*(u-0.5)+0.027*roll)
		var distance := minf(rays[i],front)
		var width_at_tip := (14.0+distance*arc*0.31)
		if distance > 30.0:
			var shed := smoothstep(0.24,0.33,time)*(1.0-cooling)
			var ember := source+axis*distance*(0.91+0.06*roll)
			billboard("star_spark",0.20+cooling*0.6,ember,17.0+cooling*27.0,
					width_at_tip,width_at_tip*0.86,Color(1,0.78,0.50,shed),axis.angle())


func _lens() -> void:
	# Both the animated seal and the ray read the same, final clipped axis.
	source = state.origin
	aim = state.target
	forward = state.direction
	length = state.length
	var aperture := smoothstep(0.0,0.78,wind)
	var discharge := 1.0-smoothstep(0.0,0.45,after)
	var remain := 1.0-smoothstep(0.31,1.0,after)
	var opacity := aperture*remain
	var circle: Vector2 = state.lens_muzzle
	var hub := _point(circle,CRYSTAL.OPTIC_HEIGHT)
	var angle := CRYSTAL.optic_angle(self,forward)
	var along := _axis()*cos(angle)+_down()*sin(angle)
	var across := _down()*cos(angle)-_axis()*sin(angle)
	# Spin inside the projected ellipse: rotating a flat billboard here would
	# swing the aperture away from the beam's centre as the caster turned.
	var spin := -1.24*(1.0-smoothstep(0.04,1.0,wind))+0.12*after
	var diameter := (37.0+16.0*aperture+6.0*sin(PI*(1.0-discharge)))*remain
	var right := along*diameter*0.79
	var down := across*diameter
	var sigil_x := right*cos(spin)+down*sin(spin)
	var sigil_y := down*cos(spin)-right*sin(spin)
	_fire_seal(hub,sigil_x,sigil_y,opacity)
	var glow := smoothstep(0.54,1.0,wind)*discharge
	if time >= impact:
		CRYSTAL.pulse_beam(self,"star_trace",circle,source+forward*length,width,after/0.75,Color("#ec5423"))
		quad("star_spark",after,hub,along*71.0,across*48.0,Color(1,0.91,0.73,remain))
	quad("cast_glint",0.04,hub,along*diameter*0.62,across*diameter*0.62,Color(1,0.94,0.68,glow))


func _fire_seal(hub: Vector3, x: Vector3, y: Vector3, opacity: float) -> void:
	# The closed ring and the three filaments share the beam's focal point.
	# The fire sign stays within the inner edge as the aperture rotates.
	quad("cast_glint",0.35,hub,x*2.47,y*2.47,Color(1,0.52,0.18,opacity))
	for i in 3:
		var normal := Vector2.from_angle(PI*0.5+i*TAU/3.0)
		var rim := x*normal.x+y*normal.y
		var tangent := y*normal.x-x*normal.y
		quad("star_trace",0.28,hub+rim*0.201,tangent*0.72,rim*0.081,Color(1,0.81,0.45,opacity))
	quad("cast_glint",0.35,hub,x*0.79,y*0.79,Color(1,0.91,0.56,opacity))


func _lamp() -> void:
	billboard("star_ribbon", 0.55, source + forward * 12.0, 15.0, 15.0 + 17.0 * wind, 16.0, ink)
	if time < impact:
		return
	var reach := radius
	var ray_width := 2.0 * reach * sin(arc / 10.0)
	for i in 5:
		var ray := forward.rotated(arc * (float(i) / 4.0 - 0.5) * 0.83)
		ground("fire_fan", 0.18 + after * 0.7, source + ray * reach * 0.5, 6.0,
			ray * reach, ray.orthogonal() * ray_width, ink)


func _condense() -> void:
	if state.get("circling", false):
		return
	if state.has("orbit_from"):
		# The bead is already formed. Carry it over the landing point, then let it fall.
		if time >= impact:
			_splash(aim, radius * 2.0, after)
			return
		var at := QUALITY_ART.orbit_point(state, aim, minf(wind / 0.8, 1.0))
		var lift := QUALITY_ART.orbit_drop_height(wind)
		var stretch := smoothstep(0.55, 1.0, wind)
		billboard("mercury_bead", 0.16 + 0.66 * wind, at, lift, 34.0 - 3.0 * stretch, 34.0 + 16.0 * stretch, ink)
		billboard("water_bead", 0.25 + 0.48 * wind, at, lift, 14.0, 17.0 + stretch, ink)
		return
	# Inverted reservoir and tilted neck. Grow a single bead and let its
	# weight stretch the meniscus before the whole drop detaches.
	var release := smoothstep(0.0, 0.36, after)
	var tilt := -0.24 * signf(forward.x)
	var neck := Color(0.76, 0.98, 1.0, 1.0 - release)
	billboard("water_glass", 0.2 + 0.62 * wind, aim, 74.0 + 10.0 * release, 26.0, 33.0, neck, PI + tilt)
	billboard("water_shutter", 0.24 + wind * 0.34, aim, 56.0 + 10.0 * release,
			10.0, 14.0, neck, tilt)
	if time < impact:
		var form := smoothstep(0.0, 0.52, wind)
		var fall := pow(maxf(0.0, (wind - 0.35) / 0.65), 1.63)
		var height := lerpf(49.0 - form * 6.0, 3.0, fall)
		var size := 8.0 + form * 20.0
		billboard("water_jet", 0.14 + wind * 0.62, aim, (height + 53.0) * 0.5,
				53.0 - height, 18.0 - 12.0 * form, Color(0.82, 1, 1, 1.0 - fall), PI * 0.5)
		billboard("mercury_bead", 0.12 + 0.84 * wind, aim, height + size * 0.09,
				size * (1.52 - 0.40 * fall), size * (1.40 + 0.46 * fall), ink)
		billboard("water_bead", 0.22 + 0.74 * wind, aim, height, size * 0.50, size * 0.65, ink)
	else:
		_splash(aim, radius * 2.0, after)


func _splash(at: Vector2, span: float, progress: float) -> void:
	# The rising crown forms a short upright lip; the spray on the ground shows the actual footprint.
	var wave := ease(progress, 0.39)
	ground("water_crown", 0.14 + progress * 0.84, at, 2.0, Vector2.RIGHT * span, Vector2.DOWN * span, ink)
	billboard("water_crown", progress * 0.62, at, span * 0.14, span * 0.92, span * 0.63, ink)
	for i in 5:
		var jet := forward.rotated(TAU * i / 5.0 + 0.5)
		var pos := at + jet * span * (0.06 + 0.41 * wave)
		var size := 13.0 - 7.0 * progress
		billboard("water_bead", 0.22 + 0.5 * progress, pos, 4.0 + (14.0 + 5.0 * (i % 3)) * sin(PI * progress),
				size, size * 1.32, ink, 0.25 * i)


func _wash() -> void:
	var sweep := arc * float(state.sweep_side)
	var hand: Vector2 = state.get("grip_at", source)
	var back := int(state.get("reverse_level", 0)) > 0 and time >= WHIP.WASH_RETURN - WHIP.WASH_HIT
	var elapsed := time - (WHIP.WASH_RETURN if back else WHIP.WASH_HIT)
	var axis := forward.rotated(sweep) if back else forward
	var swing := -sweep if back else sweep
	var snap := clampf(1.0 + elapsed / WHIP.WASH_HIT, 0.0, 1.0)
	var t := clampf(elapsed / WHIP.WASH_SWING, 0.0, 1.0)
	var release := maxf(0.0, elapsed - WHIP.WASH_SWING)
	if release < 0.05:
		var strike_at: Vector2 = source + axis * radius if back else state.get("direct", aim)
		water_lash(source, axis, radius, width, snap, swing, t, release, hand-source, strike_at)
	if elapsed > 0.0:
		_lash_spray(axis, swing, elapsed, WHIP.WASH_SWING)


# The lash travels from the wrist around the shoulder and over the head.
# Its lit section moves to the far end, then burns off on contact.
func _overhand(hand: Vector2, target: Vector2, bearing: Vector2, breadth: float,
		snap: float, t: float, sweep_sign: float) -> void:
	var right := _axis()
	var down := _down()
	var axis := _ground(bearing)
	var projected := _flat(axis) if canvas else Vector2(axis.dot(right), axis.dot(down))
	var upper := (right * projected.y - down * projected.x).normalized() * sweep_sign
	# A low return stroke must travel across the floor, never through it.
	var view := right.cross(down)
	if upper.y < 0.0 and absf(view.y) > 0.1:
		upper -= view * (upper.y / view.y)
	var span := clampf(hand.distance_to(target), 106.0, 216.0)
	var up := upper * clampf(span * 0.48, 64.0, 98.0)
	var along := _ground(target - hand)
	var wrist := _ground(hand) + Vector3.UP * 22.0
	var behind := axis * minf(76.0, span * 0.55)
	var crest := wrist - behind * 0.29 + up
	var end := _ground(target) + Vector3.UP * 17.0
	var front := 0.10 + 0.90 * smoothstep(0.04, 1.05, snap)
	var tail := 0.46 * smoothstep(0.47, 1.0, snap) + 0.54 * smoothstep(0.0, 0.34, t)
	var alpha := smoothstep(0.0, 0.33, snap) * (1.0 - smoothstep(0.0, 0.34, t))
	if alpha < 0.01:
		return
	var path := PackedVector3Array()
	const STEPS := 24
	for i in STEPS + 1:
		var u := lerpf(tail, front, float(i) / STEPS)
		if u < 0.48:
			path.append(wrist.bezier_interpolate(wrist - behind * 1.18 - up * 0.06,
					crest - behind, crest, u / 0.48))
		else:
			path.append(crest.bezier_interpolate(crest + along * 0.48,
					end + up * 0.57 - along * 0.14, end, (u - 0.48) / 0.52))
	_lash_ribbon(path, breadth * lerpf(0.28, 0.69, smoothstep(0.25, 0.76, snap)), alpha, true)
	var tip := path[-1]
	billboard("water_bead", 0.18 + snap * 0.46, Vector2(tip.x,tip.z), tip.y, 12, 10,
			Color(1, 1, 1, 0.86 * alpha))


func water_lash(start: Vector2, bearing: Vector2, reach: float, breadth: float, snap: float,
		swing := 0.0, t := 0.0, release := 0.0, hand_delta := Vector2.ZERO, strike_at := Vector2.INF) -> void:
	if reach < 1.0:
		return
	var hand := start + hand_delta
	var sweep_sign := signf(swing) if swing != 0.0 else (-1.0 if bearing.x < -0.001 else 1.0)
	if t < 0.34:
		var contact := start + bearing * reach if strike_at == Vector2.INF else strike_at
		_overhand(hand, contact, bearing, breadth, snap, t, sweep_sign)
	# A brief straight chord below the overhead streak, then a low follow-through.
	if snap < 0.89:
		return
	var strength := smoothstep(0.89, 1.0, snap)
	var alpha := strength * (1.0 - smoothstep(0.0, 0.05, release))
	var grip := minf(14.0, reach * 0.24)
	var path := PackedVector3Array()
	const STEPS := 16
	for i in STEPS + 1:
		var u := float(i) / STEPS
		var r := lerpf(grip, reach, u)
		var axis := bearing.rotated(swing * WHIP.wash_phase(t, r / reach))
		var point := start + axis * r + hand_delta * (1.0 - smoothstep(0.0, 0.68, u))
		var height := lerpf(22.0, 16.0, u) - 8.0 * smoothstep(0.80, 1.32, t + release / WHIP.WASH_SWING) * sin(PI * u)
		path.append(_ground(point) + Vector3.UP * height)
	_lash_ribbon(path, breadth * (0.39 + 0.21 * sin(t * PI)), alpha, false)


func _lash_ribbon(path: PackedVector3Array, breadth: float, alpha: float, trail: bool) -> void:
	var steps := path.size() - 1
	var right := _axis()
	var down := _down()
	var texture := _sheet("water_jet")
	var cell := _region(texture, fposmod(time * 3.6, 1.0))
	var contour := PackedVector2Array()
	var heights := PackedFloat32Array()
	var uv := PackedVector2Array()
	var foam := PackedVector2Array()
	var faces := PackedInt32Array()
	for i in steps + 1:
		var u := float(i) / steps
		var tangent := path[mini(i+1, steps)] - path[maxi(0, i-1)]
		var screen := _flat(tangent) if canvas else Vector2(tangent.dot(right), tangent.dot(down))
		var normal := (down * screen.x - right * screen.y).normalized()
		var thick := breadth * (sin(PI * u) if trail else 0.58 + 0.22 * u)
		thick *= 1.0 - 0.89 * smoothstep(0.82, 1.0, u)
		for edge in 2:
			var v := path[i] + normal * thick * (edge * 2.0 - 1.0)
			contour.append(Vector2(v.x,v.z))
			heights.append(v.y)
			uv.append(cell.position + Vector2(12+74*u, 4+20*edge))
			foam.append(cell.position + Vector2(78-66*u, 1+32*edge))
		if i < steps:
			var j := i * 2
			faces.append_array(PackedInt32Array([j,j+2,j+1,j+1,j+2,j+3]))
	_draw_clipped(texture, contour, uv, faces, heights, Color(0.10, 0.65, 0.76, alpha))
	_draw_clipped(texture, contour, foam, faces, heights, Color(0.96, 1.0, 1.0, alpha))


# Each drop keeps the tangent it had at release, even as the lash reverses.
func _lash_spray(axis: Vector2, swing: float, elapsed: float, sweep_time: float) -> void:
	for i in 8:
		var emission := 0.14 + i * 0.119
		var age := elapsed - emission * sweep_time
		var span := 0.093 + (i % 3) * 0.016
		if age <= 0.0 or age >= span:
			continue
		var u := 0.66 + i * 0.047
		var direction := axis.rotated(swing * WHIP.wash_phase(emission,u))
		var tangent := direction.rotated(signf(swing) * PI * 0.5)
		var velocity := tangent * (255.0 + 28.0 * i) + direction * (55.0 + 37.0 * (i % 3))
		var pos := source + direction * radius * u + velocity * age
		var height := 16.0 + age * (100.0 + 49.0 * (i % 3) - 1550.0 * age)
		var size_px := 10.0 + (i % 3) * 2.0
		var life := age / span
		var motion := velocity.normalized()
		ground("water_bead", 0.23 + life * 0.48, pos, maxf(1.0, height),
				motion * size_px * (3.2 - 2.0 * life), motion.orthogonal() * size_px,
				Color(1,1,1,sin(PI * life)*0.96))


func _bubble() -> void:
	var at: Vector2 = state.target
	if time < impact:
		var rise := smoothstep(0.0, 0.14, time)
		var pop := smoothstep(0.0, 0.11, impact - time)
		var wobble := sin(PI * wind * 4.0)
		var span := (16.0 + 36.0 * rise) * (0.88 + 0.12 * pop)
		var height := 13.0 + 10.0 * rise + 4.0 * sin(PI * wind)
		var sx := span * (1.0 + wobble * 0.056)
		var sy := span * (1.0 - wobble * 0.056)
		var phase := fposmod(time * 1.23, 1.0)
		# A translucent water skin keeps the captive legible through the moving rim.
		billboard("mercury_bead", phase, at, height + sy * 0.14, sx * 2.31, sy * 2.08, Color(0.73, 1, 1, 0.58))
		billboard("cast_glint", 0.35, at, height, sx * 2.39, sy * 2.39, Color(0.50, 1, 1, 0.73))
		billboard("cast_glint", 0.08, at + Vector2.LEFT * sx * 0.26, height + sy * 0.37, 30, 30,
				Color(0.92, 1, 1, 0.78 + 0.20 * wobble))
		for i in 3:
			var phase_y := fposmod(0.31 * i + time * 1.65, 1.0)
			var flank := 1.0 if i % 2 else -1.0
			var pos := at + Vector2.RIGHT * flank * sx * (0.50 + 0.07 * phase_y)
			billboard("mercury_bead",phase_y,pos,height + sy * (phase_y - 0.24),16,16,
					Color(1,1,1,rise * sin(PI * phase_y)))
		return
	var spread := ease(after, 0.35)
	billboard("water_crown", 0.05 + after * 0.90, at, 22 - 12 * after, 60 + 18 * spread, 59, ink)
	for i in 8:
		var axis := Vector2.from_angle(TAU * float(i) / 8.0 + 0.2)
		var drop := at + axis * (16.0 + (19.0 + (i % 3) * 8.0) * spread)
		var size := 13.0 - 7.0 * after
		billboard("water_bead", 0.24 + 0.48 * after, drop, 19.0 + 12.0 * sin(PI * after) - 16.0 * after,
				size, size * 1.25, ink, axis.angle())


func _rain() -> void:
	ground("water_vapour", 0.20 + 0.70 * after, aim, 48.0, side * width, forward * length,
		Color(0.83, 1, 1, ink.a * 0.55))
	for i in 6:
		var column := i % 3
		var row := floori(i / 3.0)
		var at := aim + side * (float(column) - 1.0) * width / 3.0 + forward * (float(row) - 0.5) * length * 0.48
		if time <= impact or after < 0.18:
			var stream := 13.0 + 37.0 * wind
			var tip := 47.0 * (1.0 - wind)
			billboard("water_jet", wind, at, tip + stream * 0.5, stream, 13.0, ink, PI * 0.5)
		if time >= impact:
			ground("water_crown", after, at, 2.0, side * width / 2.72, forward * length / 1.85, ink)


func _sluice() -> void:
	for sign_value: float in [-1.0, 1.0]:
		var inward := side * -sign_value
		var end := aim + side * sign_value * width * 0.5
		var leaf := end + inward * (0.42 * width * wind)
		quad("water_shutter", 0.4, _point(leaf, 10.0), _ground(forward * length),
			_ground(inward * 10.0) + Vector3.DOWN * 20.0, ink)
		var reach := maxf(3.0, width * wind * 0.52)
		ground("water_jet", 0.2 + 0.6 * wind, end + inward * reach * 0.5, 6.0,
			inward * reach, forward * length, ink)
	if time >= impact:
		billboard("water_crown", after, aim, 9.0, length * 1.3, length * 0.84, ink)


func _spring() -> void:
	# The buried strips bow under load and snap upright on the lift frame.
	# They then sink back without leaving an ice block under the victim.
	var snap := smoothstep(0.58, 1.0, wind)
	var recoil := smoothstep(0.02, 0.19, time - impact)
	var kick := snap * (1.0 - recoil)
	var settle := smoothstep(0.17, 0.37, time - impact)
	var grow := smoothstep(0.0, 0.49, wind)
	var axis := side
	if absf(side.x) < 0.62:
		axis = forward
	var normal := axis.orthogonal()
	ground("stone_fault", 0.16 + wind * 0.34 + 0.46 * after, aim, 0.7,
			axis * radius * 2.0, normal * radius * 0.84, Color(0.45, 0.60, 0.80, ink.a * grow))
	for hand: float in [-1.0, 1.0]:
		var foot := aim + axis * hand * radius * 0.59
		var tip := -axis * hand * radius * (0.48 - 0.19 * kick)
		var lift := (9.0 + 33.0 * kick) * (1.0 - settle) * grow
		var shade := Color(0.45, 0.63, 0.87, ink.a)
		_ground_shard(foot + normal * radius * 0.10, tip * 0.80, lift * 0.86, radius * 0.47, shade)
		_ground_shard(foot, tip, lift, radius * 0.36, ink)
		_ground_shard(aim.lerp(foot, 0.34), -tip * 0.27, lift * 0.65, radius * 0.27, ink)
		if time >= impact:
			var flight := minf(1.0, (time - impact) / 0.34)
			var crumb := aim + axis * hand * radius * (0.26 + 0.58 * flight)
			billboard("crystal_mica", 0.24 + flight * 0.62, crumb, 7.0 + 35.0 * sin(PI * flight),
					radius * 0.34, radius * 0.40, Color(1, 1, 1, 1.0 - flight), hand * flight * 2.2)


func _shard_star() -> void:
	# All five tips converge on the one damage frame, then leave a short star-shaped flash.
	var turn := 1.0 - pow(1.0 - wind, 2.0)
	var close := pow(clampf((wind - 0.49) / 0.51, 0.0, 1.0), 2.15)
	var appear := smoothstep(0.0, 0.27, wind)
	var orbit := radius * (0.67 + 0.17 * appear) * (1.0 - close)
	var height := 14.0 + 10.0 * sin(PI * wind)
	var size := lerpf(0.45, 1.0, appear) * (1.0 - 0.45 * close)
	var right := _axis()
	var down := _down()
	for i in 5:
		var ray := Vector2.UP.rotated(TAU * i / 5.0 - 1.36 * (1.0 - turn))
		var axis := _ground(ray)
		var screen := _flat(axis) if canvas else Vector2(axis.dot(right), axis.dot(down))
		var angle := screen.angle()
		if time < impact:
			var at := aim + ray * orbit
			var tail := minf(radius - orbit, 10.0 + 27.0 * close)
			billboard("crystal_ray", 0.12 + 0.46 * wind, at + ray * (tail * 0.5),
					height, tail * screen.length(), 7.0, Color(0.6, 0.91, 1.0, appear * 0.62), angle)
			billboard("crystal_prism", 0.09 + 0.61 * wind, at, height,
					32.0 * size, 43.0 * size, Color(0.72 + 0.28 * wind, 1.0, 1.0, appear),
					angle - PI * 0.5 - 0.7 * (1.0 - turn))
		elif after < 0.79:
			var lead := 0.38 + 0.62 * (1.0 - pow(1.0 - after, 5.0))
			var trail := smoothstep(0.09, 0.8, after)
			var center := aim + ray * (radius * (lead + trail) * 0.5)
			billboard("crystal_prism", 0.12 + after, center, height, 15.0 * (1.0 - after),
					(lead - trail) * radius * screen.length() * 1.24,
					Color(0.81, 1.0, 1.0, 1.0 - after), angle + PI * 0.5)
	if time >= impact:
		billboard("crystal_prism", 0.48 + 0.43 * after, aim, height, 64.0, 68.0,
				Color(0.84, 1.0, 1.0, 1.0 - smoothstep(0.0, 0.79, after)))


func _slab() -> void:
	var turn := smoothstep(0.0, 1.0, wind) * (1.0 - smoothstep(0.40, 1.0, after))
	# Facing the low battle camera, a steep lift would put the entire face
	# edge-on. Keep its crack and hinge readable even on that side.
	var toward_camera := clampf(-side.y, 0.0, 1.0)
	var angle := turn * lerpf(0.61, 0.19, toward_camera)
	var pivot := aim + side * width * 0.5
	var face := -_ground(side * width * cos(angle)) + Vector3.UP * width * sin(angle)
	var hinge := _point(pivot)
	var long_axis := _ground(forward * length)
	var thickness := Vector3.UP * 10.0
	ground("stone_fault", 0.50 + after * 0.5, pivot, 0.4, forward * length * 1.12, side * 26.0, ink)
	quad("crystal_cube", 0.24, hinge + face + thickness * 0.5, long_axis, thickness,
		Color(0.51, 0.59, 0.72, ink.a))
	for end_sign: float in [-1.0, 1.0]:
		var end := hinge + long_axis * end_sign * 0.5
		quad("crystal_cube", 0.24, end + face * 0.5 + thickness * 0.5, face, thickness,
			Color(0.57, 0.65, 0.78, ink.a))
	var top := hinge + face * 0.5 + thickness
	quad("crystal_cube", 0.28 + after * 0.28, top, face, long_axis, ink)
	if time >= impact:
		quad("stone_fault", 0.50 + after * 0.5, top + Vector3.UP * 0.35, long_axis * 0.83, face * 0.32,
			Color(0.82, 0.88, 0.97, ink.a))


func _fork() -> void:
	var strike := ease(wind, 1.68)
	var fork_at := _point(aim, 18.0 + 23.0 * (1.0 - strike))
	var shake := sin(after * 34.0) * exp(-3.3 * after)
	var right := _axis()
	var up := -_down()
	# A shared bridge keeps the two vibrating tines attached through the strike.
	quad("aether_shuttle", 0.36, fork_at - up * 8.0, up * 24.0, right * 10.0, ink)
	quad("aether_filament", 0.37, fork_at, right * 19.0, up * 7.0, ink)
	for sign_value: float in [-1.0, 1.0]:
		var base := fork_at + right * sign_value * 8.5
		var tine := up * 23.0 + right * sign_value * shake * 4.0
		quad("aether_filament", 0.20 + after * 0.62, base + tine * 0.5, tine, right * 6.0, ink)
		quad("aether_fulcrum", 0.20 + after * 0.68, base + tine, right * 13.0, up * 17.0, ink)
	if time >= impact:
		var span := radius * 2.0
		var wave := 0.81 + 0.19 * ease(minf(after * 3, 1.0), 0.42)
		ground("wax_resonance", 0.09 + 0.81 * after, aim, 4.0, Vector2.RIGHT * span * wave,
				Vector2.DOWN * span * wave, ink)
		billboard("cast_glint", after, aim, 18.0, 63.0, 63.0, ink)
		for sign_value: float in [-1.0, 1.0]:
			var crest := fork_at + right * sign_value * (12.0 + 16.0 * ease(after, 0.48))
			quad("wax_resonance", 0.11 + 0.82 * after, crest + up * 9.0,
					up * 42.0, right * (11.0 + 13.0 * after), Color(1, 1, 1, ink.a * 0.82))


func _record() -> void:
	ground("wax_seal", 0.33 + after * 0.50, source, 31.0, Vector2.RIGHT * 32.0,
		Vector2.DOWN * 32.0, ink)
	billboard("aether_shuttle", 0.48, source + Vector2.RIGHT * 9.0, 34.0 + 9.0 * (1.0 - wind),
		19.0, 6.0, ink, -0.85)
	if time >= impact:
		for point: Vector2 in state.get("targets", []):
			billboard("wax_seal", 0.26 + after * 0.70, point, 18.0, 26.0, 26.0, ink)
			billboard("aether_knot", after, point, 18.0, 31.0, 31.0, ink)

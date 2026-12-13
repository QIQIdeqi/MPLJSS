extends "res://scripts/eleven_skill_painter.gd"
## Transparent, nearest-filtered PixelFX sheets. The combat cast owns age and hit timing.

const EXTRA := preload("res://scripts/simple_family_sheets.gd").SHEETS

const QUALITY_IDS := preload("res://scripts/skills/quality_skill_catalog.gd").NEW_IDS
const QUALITY_ART := preload("res://scripts/skills/quality_skill_fx.gd")
const RUNE_ART := preload("res://scripts/skills/quality_rune_fx.gd")
const ULTIMATE_ART := preload("res://scripts/skills/resonance_ultimate_fx.gd")
const MIXED_ART := preload("res://scripts/skills/resonance_mixed_fx.gd")
const ULTIMATE_SHEETS := preload("res://scripts/resonance_ultimate_sheets.gd").SHEETS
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


func _sheet(key: String) -> Texture2D:
	if ULTIMATE_SHEETS.has(key):
		return ULTIMATE_SHEETS[key]
	var tex: Texture2D = EXTRA[key] if EXTRA.has(key) else super._sheet(key)
	if id == HAZARD.SPORE_FX:
		return PALETTE.texture_for(tex, PALETTE.DATA.ATTRIBUTE_AETHER)
	if id == CONTACT.ID:
		return PALETTE.texture_for(tex, state.attribute)
	if id == "resonance_mixed_fx":
		var family := event_name.get_slice("_", 1)
		return PALETTE.texture_for(tex, MIXED_ART.CATALOG.FAMILY_NAMES.get(family, ""))
	if id == RUNE_ART.ID and event_name in ["focus", "focus_hit"]:
		return PALETTE.texture_for(tex, String(state.get("host", "")))
	return tex


func setup(info: Dictionary) -> void:
	sample_height = info.get("surface_y", Callable())
	id = String(info.skill_id)
	event_name = String(info.event)
	state = info.get("state", info)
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
		"sk_carbon_paper": _paper()
		"sk_furnace_lens": _lens()
		"combo_louver_lamp": _lamp()
		"sk_condensing_tube": _condense()
		"sk_wash_bottle": _wash()
		"sk_flow_baffle": _baffle()
		"combo_rain_rack": _rain()
		"combo_sluice_gate": _sluice()
		"sk_crystal_spring": _spring()
		"sk_rift_wedge": _wedge()
		"combo_tilting_slab": _slab()
		"sk_effigy_wax": _wax()
		"sk_tuning_fork": _fork()
		"combo_soul_record": _record()
	_hide_unused()
	return true


func _hide_unused() -> void:
	for i in range(cursor, sprites.size()):
		sprites[i].hide()
	for i in range(surfaces_used, clipped_surfaces.size()):
		clipped_surfaces[i].hide()


func _paper() -> void:
	# The shot reaches the target in 60 ms. Keep the folded packet in flight
	# until that beat, then let the glowing creases spring open at its feet.
	var travel := ease(wind, 0.82)
	var center := source.lerp(aim, travel)
	var height := 19.0 * (1.0 - travel) + 14.0 * sin(PI * travel)
	var open := smoothstep(0.48, 1.96, time / maxf(impact, 0.001))
	var settle := smoothstep(0.0, 0.44, after)
	var span := width * (0.12 + 0.88 * open)
	var ridge := 8.0 + 12.0 * open - 14.0 * settle
	var pleat := side.rotated((1.0 - open) * 0.79)
	var fold := -pleat.orthogonal()
	var depth := fold * length * (0.68 + 0.32 * open)
	if time < impact:
		var tail := center - source
		var trail := _ground(tail) + Vector3.UP * (height - 18.0)
		quad("star_coal", wind * 0.56, _point(center, height + 5.0) - trail * 0.5,
				trail, _ground(side * 18.0), Color(1, 0.81, 0.58, wind))
	# Each wing tapers from the first broad fold to a pointed paper tip.
	# Reuse the instantaneous contact highlights at the outer victims while
	# the two wings fan out. Only one deal of damage, even on the far edge.
	var paper := PALETTE.texture_for(_sheet("star_copper"), id)
	var faces := PackedInt32Array([0, 1, 2, 0, 2, 3])
	for hand: float in [-1.0, 1.0]:
		var hinge := center
		var base := height + 3.0 + 4.0 * open * (1.0 - settle)
		var previous := base
		var half := depth * 0.33
		for i in 3:
			var u := (i + 1.0) / 3.0
			var scorch := smoothstep(0.16 + 0.25 * u, 0.62 + 0.37 * u, after)
			var tip := center + pleat * (u * hand * span * 0.5)
			var crease := base
			var lip := depth * 0.50
			match i:
				0:
					crease += ridge
				1:
					tip -= depth * open * 0.26
					lip *= 0.83
				2:
					tip += depth * open * 0.48
					# The far wing is foreshortened by the tilted camera. Lift its
					# outer fold so it clears the central ridge before burning off.
					var away := maxf(0.0, -_ground(pleat * hand).dot(_down()))
					crease += ridge * (0.68 + away * 1.02)
					lip *= 0.04
			var light := Color(1.0, 0.88, 0.67) if i != 1 else Color(0.63, 0.35, 0.24)
			var opacity := 1.0 - scorch
			if opacity > 0.005:
				var corners := PackedVector2Array([hinge - half, hinge + half, tip + lip, tip - lip])
				var y := PackedFloat32Array([previous, previous, crease, crease])
				var cell := _region(paper, 0.21 + 0.77 * scorch).grow(-0.5)
				var uv := PackedVector2Array([cell.position, Vector2(cell.end.x, cell.position.y),
						cell.end, Vector2(cell.position.x, cell.end.y)])
				_draw_clipped(paper, corners, uv, faces, y, Color(light, opacity))
				var seam := _point(tip, crease) - _point(hinge, previous)
				quad("star_ribbon", 0.42, _point(tip, crease + 0.5), _ground(lip * 2.0),
						seam.normalized() * 3.0, Color(1, 0.81, 0.46, opacity))
			hinge = tip
			previous = crease
			half = lip
		if time >= impact:
			var burn := ease(after, 0.57)
			var at := aim + side * hand * span * (0.11 + 0.36 * burn)
			var flame := 1.0 - smoothstep(0.39, 1.0, after)
			var lift := 12.0 + 8.0 * after + ridge * maxf(0.0, -_ground(pleat * hand).dot(_down()))
			billboard("star_wick", 0.11 + 0.76 * after, at, lift,
					32.0 + 12.0 * flame, 31.0 + 10.0 * flame, ink, hand * 0.52)
			billboard("star_spark", after, at, 12.0, 55.0, 40.0, ink, hand * 0.68)


func _lens() -> void:
	var open := smoothstep(0.0, 1.0, wind)
	var close := smoothstep(0.36, 0.96, after)
	var recoil := sin(PI * smoothstep(0.0, 0.32, after))
	# The mouth, beam and glints share a single moving optical axis. Keep
	# enough space in front of a point-blank target and respect clipped walls.
	var gap := minf(length * 0.61, maxf(34.0, source.distance_to(aim) * 0.74))
	var lens := source + forward * minf(gap, 32.0 + 15.0 * open - 4.0 * recoil)
	var remaining := maxf(0.0, length - source.distance_to(lens))
	var angle: float = CRYSTAL.optic_angle(self, forward)
	var along := _axis() * cos(angle) + _down() * sin(angle)
	var across := _down() * cos(angle) - _axis() * sin(angle)
	var rim := _point(lens, CRYSTAL.OPTIC_HEIGHT)
	if time >= impact:
		CRYSTAL.pulse_beam(self, "star_trace", lens, source + forward * length,
				width, after / 0.72, Color("#ed5728"))
	var diameter := (18.0 + 29.0 * open + 6.0 * recoil) * (1.0 - 0.68 * close)
	CRYSTAL.lens_face(self, lens, angle, 0.39 * wind + 0.56 * after, diameter,
			0.15 + 0.49 * open * (1.0 - close), ink.a)
	# Opposed copper jaws slide open. Filaments meet at the optical centre.
	for hand: float in [-1.0, 1.0]:
		var jaw := rim + across * hand * diameter * 0.46
		var tilt := 0.38 * hand * (1.0 - open + 0.68 * recoil + close)
		quad("star_copper", 0.19 + after * 0.58, jaw, (along + across * tilt) * 28.0,
				(across - along * tilt) * 13.0, ink)
		quad("roller_garnet", 0.10 + wind * 0.28 + after * 0.59, jaw, along * 19.0, across * 15.0, ink)
		var ray := rim - jaw + along * 2.0
		quad("star_trace", 0.20 + 0.62 * after, jaw + ray * 0.5, ray, along * 4.0, ink)
	if time >= impact:
		quad("star_spark", after, rim + along * 10.0,
				along * 67.0, across * 38.0, ink)
		var focus := 1.0 - smoothstep(0.05, 0.53, after)
		quad("star_coal", 0.22 + after * 0.54, rim + along * 3.0, along * 40.0, across * 22.0,
				Color(1, 0.96, 0.82, focus))
		# Carry the orange rim of the hot lens down the *same* lit ray.
		# The two spark showers skim its edges and converge before it shuts.
		if after < 0.53 and remaining > 48.0:
			var travel := ease(after / 0.53, 0.57)
			for sign_value: float in [-1.0, 1.0]:
				var glide := 0.24 + 0.60 * travel + 0.06 * sign_value
				var path := lens + forward * remaining * glide
				var ember := _point(path, CRYSTAL.OPTIC_HEIGHT) + across * sign_value * width * (0.64 - 0.49 * travel)
				var size := minf(114.0, remaining * 2.0 * minf(glide, 1.0 - glide))
				quad("star_coal", 0.18 + 0.68 * travel, ember, along * size * 0.86, across * sign_value * 22.0,
						Color(1, 0.84, 0.55, 0.9 * focus))
				quad("star_spark", 0.13 + 0.59 * travel, ember, along * size, across * sign_value * 52.0,
						Color(1, 0.91, 0.66, focus))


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
	var sweep_end := float(state.get("sweep_end", 0.31))
	var returning := int(state.get("reverse_level", 0)) > 0 and time >= 0.50
	var sweep_time := maxf(impact, sweep_end - (time - 0.50)) if returning else time
	var sweep := clampf((sweep_time - impact) / maxf(sweep_end - impact, 0.001), 0.0, 1.0)
	var ray := forward.rotated(arc * sweep)
	var kick := sin(PI * smoothstep(0.0, 0.12, time - impact))
	var mouth := source + ray * (16.0 - 5.0 * kick)
	var shoulder := mouth + ray.orthogonal() * 5.0
	var bend: float = CRYSTAL.optic_angle(self, ray)
	billboard("water_glass", 0.17 + 0.7 * sweep, shoulder, 15.0, 31.0, 34.0, ink, bend + 0.88)
	ground("water_shutter", 0.32, mouth + ray * 6.0, 19.0, ray * 14.0, ray.orthogonal() * 5.0, ink)
	if time >= impact:
		var since_sweep := time - (0.50 + sweep_end - impact if returning else sweep_end)
		var jet_ink := Color(1.0,1.0,1.0,1.0 - smoothstep(0.0,0.075,since_sweep))
		var reach := maxf(radius - source.distance_to(mouth), 1.0)
		var center := mouth + ray * reach * 0.5
		# The original jet occupies only the middle of its crop. Its upright face
		# provides water depth while keeping its ground footprint ten pixels wide.
		var depth := Vector3.DOWN * 36.0 + _ground(ray.orthogonal() * width * 0.45)
		quad("water_jet", sweep, _point(center, 12.0), _ground(ray * reach), depth,
			Color(0.20, 0.81, 0.84, jet_ink.a))
		ground("water_jet", sweep, center, 15.0, ray * reach, ray.orthogonal() * width,
			Color(0.82, 1.0, 0.98, jet_ink.a))
		# Small pressure waves run through the stream. Trailing spray comes
		# off its swept side, keeping both forward and reversed hits readable.
		for i in 3:
			var flow := fposmod((time - impact) * 4.8 + i / 3.0, 1.0)
			var body := mouth + ray * reach * flow
			var swell := sin(PI * flow) * jet_ink.a
			var segment := minf(68.0, reach * 2.0 * minf(flow, 1.0 - flow))
			# The sheet starts flush against its left edge. Meet two halves
			# at the crest so both ends taper to foam instead of a square cut.
			for end: float in [-1.0, 1.0]:
				var half := _ground(ray * segment * 0.5 * end)
				quad("water_jet", flow, _point(body, 15.0) + half * 0.5, half,
						Vector3.DOWN * 42.0, Color(0.77, 1.0, 0.98, swell))
			var back := clampf(sweep + (1.0 if returning else -1.0) * flow * 0.094, 0.0, 1.0)
			var spray := source + forward.rotated(arc * back) * radius * flow
			billboard("mercury_bead", flow, spray, 17.0 + 3.0 * sin(PI * flow),
					24.0, 17.0, Color(0.79, 0.97, 1.0, swell), bend)
		# Lagging droplets stay inside the part of the arc already swept, including reversal.
		for i in 4:
			var trail := clampf(sweep + (1.0 if returning else -1.0) * (0.025 + i * 0.041), 0.0, 1.0)
			var pos := source + forward.rotated(arc * trail) * radius * (0.98 - 0.085 * (i % 2))
			billboard("water_bead", 0.18 + 0.62 * sweep, pos, 12.0 - i * 2.0,
					12.0 - i, 16.0 - i, jet_ink, bend - 0.7)
		if state.has("direct_at") and time < impact + 0.13:
			var at: Vector2 = state.direct_at
			var jet := at - mouth
			var flash := (time - impact) / 0.13
			ground("water_jet", flash, mouth + jet * 0.5, 18.0, jet, jet.normalized().orthogonal() * width,
					Color(1, 1, 1, 1.0 - smoothstep(0.16, 0.61, flash)))
			billboard("water_crown", flash * 0.68, at, 12, 42, 36)


func _baffle() -> void:
	# The hinge swings towards direction.orthogonal(), the side used by the actual shove.
	var slap := 0.5 * ease(wind, 1.85) + 0.5 * ease(minf(after * 4.4, 1.0), 0.48)
	var plate_dir := forward.rotated(arc * (0.5 - slap))
	var center := source + plate_dir * radius * 0.53
	var plate_alpha := 1.0 - smoothstep(0.18, 0.56, after)
	var face := _ground(plate_dir * radius * 0.91)
	# Bias the glass face toward the viewer. An upright plate seen end-on
	# still needs a visible bevel along the sweeping edge.
	var facing := 1.0 if _ground(side).dot(_down()) >= 0.0 else -1.0
	var slant := _ground(plate_dir.orthogonal() * facing * 11.0) + Vector3.DOWN * 23.0
	quad("water_shutter", 0.15 + 0.56 * slap, _point(center, 14.0), face,
			slant, Color(0.29, 0.65, 0.74, plate_alpha * 0.83))
	quad("water_jet", slap, _point(center, 14.0) - slant * 0.44, face, slant * 0.45,
			Color(0.9, 1, 1, plate_alpha))
	ground("water_jet", 0.28 + 0.35 * slap, center, 25.0, plate_dir * radius * 0.91,
			plate_dir.orthogonal() * 13.0, Color(0.71, 1.0, 0.96, plate_alpha))
	if time >= impact:
		var rush := ease(minf(1.0, after * 1.63), 0.39)
		for i in 3:
			var extent := radius * (0.32 + 0.27 * i)
			var leading := source + forward * extent + side * extent * (rush * 0.73 - 0.24)
			ground("water_crest", 0.18 + after * 0.79, leading, 4.0, side * extent * 0.97,
					forward * radius * 0.40, ink)
			billboard("water_crown", 0.06 + 0.87 * after, leading, 11.0 + 7.0 * sin(PI * rush),
					34.0 + i * 9.0, 27.0 + i * 5.0, ink, 0.30 * signf(side.x))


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


func _wedge() -> void:
	var slam := wind * wind
	var embedded := 1.0 - smoothstep(0.12, 0.60, after)
	billboard("crystal_prism", 0.13 + 0.71 * wind, aim, 10.0 + 38.0 * (1.0 - slam),
			38.0, 51.0, Color(1, 1, 1, embedded), -0.42 * signf(forward.x))
	if time < impact or length < 1.0:
		return
	# The entire fissure breaks on impact. Individual teeth kick up from its
	# alternating banks immediately afterwards, with their feet fixed in place.
	var middle := aim + forward * length * 0.5
	ground("stone_fault", 0.72 + 0.28 * after, middle, 0.6,
			forward * length, side * width * 1.24, Color(0.40, 0.55, 0.73, ink.a))
	var count := clampi(ceili(length / 16.0), 1, 8)
	var spacing := length / count
	for index in count:
		var u := (index + 0.5) / count
		var edge := 1.0 if index % 2 == 0 else -1.0
		var foot := aim + forward * length * u + side * (edge * width * 0.19)
		var age := clampf(after - 0.17 * u, 0.0, 1.0)
		var raised := smoothstep(0.0, 0.19, age) * (1.0 - smoothstep(0.26, 0.77, age))
		var power := 0.65 + 0.35 * sin(PI * u)
		var height := width * power * (0.24 + 1.13 * raised) * (1.0 - smoothstep(0.72, 1.0, after))
		var lean := forward * spacing * (0.15 + 0.35 * raised) + side * (edge * width * 0.19 * raised)
		var tone := Color(0.57, 0.75, 0.96, ink.a) if edge < 0.0 else ink
		var base := minf(spacing * 1.46, width * 0.84)
		_ground_shard(foot, lean, height, base, tone)
		ground("crystal_shell", 0.04, foot, 0.8, forward * spacing * 1.52, side * width * 0.74,
				Color(0.66, 0.75, 0.91, ink.a))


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


func _wax() -> void:
	# Constrain the sympathetic thread to the live marked body, then cut it
	# from the caster end while the broken seal stays on the recipient.
	var marked: Vector2 = state.target
	var squeeze := smoothstep(0.37, 1.0, wind)
	var tear := smoothstep(0.04, 0.64, after)
	var hand := source + forward * minf(26.0, source.distance_to(marked) * 0.45)
	var doll := hand.lerp(marked, tear)
	var height := 28.0 - 8.0 * squeeze
	var thread := marked - doll
	var body := Color(1, 1, 1, 1.0 - smoothstep(0.0, 0.26, after))
	ground("aether_filament", 0.15 + 0.60 * wind, doll + thread * 0.5, height,
			thread, side * (2.5 + 4.5 * squeeze), Color(0.88, 0.72, 1, 0.61 * (1.0 - tear)))
	billboard("wax_effigy", wind * 0.89, hand, height, 32.0 + 13.0 * squeeze,
			39.0 - 25.0 * squeeze, body, -0.16 * (1.0 - squeeze))
	for sign_value: float in [-1.0, 1.0]:
		var claw := _point(hand, height) + _axis() * sign_value * (19.0 - 13.0 * squeeze)
		quad("aether_fulcrum", 0.38 + 0.31 * wind, claw, _axis() * 14.0, _down() * 23.0, body)
	billboard("wax_seal", 0.14 + after * 0.84, marked, 20.0, 26.0 + 12.0 * squeeze,
			26.0 + 12.0 * squeeze, Color(0.94, 0.79, 1.0, (0.27 + 0.61 * squeeze) * ink.a), -0.47 + 0.58 * wind)
	if time >= impact:
		billboard("mana_release", after, marked, 21.0, 83.0, 83.0, ink)
		for i in 3:
			var drip := hand + forward.rotated(-1.3 + i * 1.3) * (5.0 + 13.0 * after)
			billboard("distill_dew", 0.24 + after * 0.66, drip, lerpf(19.0, 2.0, after * after),
					10.0, 14.0 + after * 5.0, ink)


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

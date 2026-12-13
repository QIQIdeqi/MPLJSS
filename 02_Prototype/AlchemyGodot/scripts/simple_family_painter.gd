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
		for i in range(cursor, sprites.size()):
			sprites[i].hide()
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
	for i in range(cursor, sprites.size()):
		sprites[i].hide()
	return true


func _paper() -> void:
	# Four concertina folds unroll sideways from the first struck enemy.
	var span := width * lerpf(0.12, 1.0, ease(wind, 0.5))
	for i in 4:
		var parity := 1.0 if i % 2 == 0 else -1.0
		var middle := aim + side * span * ((i + 0.5) / 4.0 - 0.5)
		var rise := Vector3.UP * parity * (1.0 - wind * 0.72) * 12.0
		quad("star_ribbon", 0.28 + 0.40 * after, _point(middle, 6.0),
			_ground(side * span / 4.0) + rise, _ground(forward * length), ink)
	if time >= impact:
		ground("star_trace", 0.20 + after * 0.65, aim, 8.0, side * width, forward * 11.0, ink)


func _lens() -> void:
	var lens := source + forward * 12.0
	billboard("star_copper", 0.25, lens, 17.0, 18.0, 22.0, ink, -0.18)
	if time >= impact:
		ground("star_trace", 0.23 + after * 0.64, source + forward * length * 0.5,
			12.0, forward * length, side * width, ink)
		billboard("star_spark", after, lens, 16.0, 26.0, 26.0, ink)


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
	if time < impact:
		billboard("water_jet", 0.35, aim + Vector2.LEFT * 10.0, 52.0, 26.0, 7.0, ink, -0.22)
		billboard("water_bead", 0.35, aim, lerpf(46.0, 2.0, wind * wind), 13.0, 15.0 + wind * 8.0, ink)
	else:
		_splash(aim, radius * 2.0, after)


func _splash(at: Vector2, span: float, progress: float) -> void:
	# The rising crown forms a short upright lip; the spray on the ground shows the actual footprint.
	ground("water_crown", progress, at, 2.0, Vector2.RIGHT * span, Vector2.DOWN * span, ink)
	billboard("water_crown", progress, at, span * 0.12, span * 0.78, span * 0.44, ink)


func _wash() -> void:
	var sweep_end := float(state.get("sweep_end", 0.31))
	var returning := int(state.get("reverse_level", 0)) > 0 and time >= 0.50
	var sweep_time := maxf(impact, sweep_end - (time - 0.50)) if returning else time
	var sweep := clampf((sweep_time - impact) / maxf(sweep_end - impact, 0.001), 0.0, 1.0)
	var ray := forward.rotated(arc * sweep)
	var mouth := source + ray * 10.0
	billboard("water_glass", 0.46, mouth, 17.0, 19.0, 24.0, ink, -0.45 * signf(ray.x))
	if time >= impact:
		var since_sweep := time - (0.50 + sweep_end - impact if returning else sweep_end)
		var jet_ink := Color(1.0,1.0,1.0,1.0 - smoothstep(0.0,0.075,since_sweep))
		var reach := maxf(radius - 10.0, 1.0)
		var center := mouth + ray * reach * 0.5
		# The original jet occupies only the middle of its crop. Its upright face
		# provides water depth while keeping its ground footprint ten pixels wide.
		var depth := Vector3.DOWN * 27.0 + _ground(ray.orthogonal() * width * 0.45)
		quad("water_jet", sweep, _point(center, 12.0), _ground(ray * reach), depth,
			Color(0.20, 0.81, 0.84, jet_ink.a))
		ground("water_jet", sweep, center, 15.0, ray * reach, ray.orthogonal() * width,
			Color(0.82, 1.0, 0.98, jet_ink.a))
		if state.has("direct_at") and time < impact + 0.13:
			var at: Vector2 = state.direct_at
			billboard("water_crown", clampf((time - impact) / 0.13, 0.0, 1.0), at, 10, 25, 27)


func _baffle() -> void:
	var slap := smoothstep(0.0, 1.0, wind)
	var plate_dir := forward.rotated(-arc * 0.5 + arc * slap)
	var center := source + plate_dir * radius * 0.52
	var plate_ink := Color(0.68,0.89,0.95,1.0 - smoothstep(0.05,0.61,after))
	quad("water_shutter", 0.35, _point(center, 11.0), _ground(plate_dir * radius * 0.92),
		_ground(plate_dir.orthogonal() * 13.0) + Vector3.DOWN * 19.0, plate_ink)
	if time >= impact:
		var leading := source + forward * radius * 0.53 + side * radius * ease(after,0.42) * 0.33
		ground("water_crest", 0.23 + after * 0.65, leading, 4.0, side * radius * 0.78,
			forward * radius * 0.65, ink)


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
	# Both crystal faces meet in an arch which snaps upward at the hit.
	var lift := lerpf(2.0, 21.0, wind * wind) * (1.0 - after)
	for sign_value: float in [-1.0, 1.0]:
		var end := side * sign_value * radius
		quad("crystal_mica", 0.35, _point(aim + end * 0.46, lift * 0.5), _ground(end) + Vector3.DOWN * lift,
			_ground(forward * radius * 1.4), ink)
	if time >= impact:
		billboard("crystal_splinter", after, aim, lift + 6.0, radius * 1.1, radius * 0.84, ink)


func _wedge() -> void:
	billboard("crystal_prism", 0.52, aim, 9.0 + 15.0 * (1.0 - wind), 16.0, 25.0, ink, -0.3)
	if time >= impact:
		ground("stone_fault", 0.53 + after * 0.47, aim + forward * length * 0.5, 2.0,
			forward * length, side * width * 1.2, ink)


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
	var squeeze := smoothstep(0.7, 1.0, wind)
	billboard("wax_effigy", 0.45, source + Vector2.RIGHT * 15.0, 22.0,
		lerpf(17.0, 23.0, squeeze), lerpf(25.0, 8.0, squeeze), ink)
	if time >= impact:
		var marked: Vector2 = state.target
		billboard("wax_seal", 0.27 + after * 0.7, marked, 20.0, 26.0, 26.0, ink)
		billboard("aether_knot", after, marked, 21.0, 34.0, 34.0, ink)


func _fork() -> void:
	# A metal spine and two tines, sampled from the original PixelFX bright beam.
	var shake := sin(after * 42.0) * (1.0 - after) * 0.12
	billboard("aether_filament", 0.48, aim, 12.0, 18.0, 5.0, ink, PI * 0.5)
	for sign_value: float in [-1.0, 1.0]:
		billboard("aether_filament", 0.48, aim + Vector2.RIGHT * sign_value * 4.0, 24.0,
			16.0, 4.0, ink, PI * 0.5 + shake * sign_value)
	if time >= impact:
		var span := radius * 2.0 * lerpf(0.88, 1.0, ease(after, 0.40))
		ground("wax_resonance", 0.15 + 0.77 * after, aim, 3.0, Vector2.RIGHT * span, Vector2.DOWN * span, ink)
		var ring := 1.0 - smoothstep(0.0, 0.36, after)
		if ring > 0.0:
			billboard("aether_knot", 0.21 + after, aim, 20, 20, 23, Color(0.94,0.84,1.0,ring))


func _record() -> void:
	ground("wax_seal", 0.33 + after * 0.50, source, 31.0, Vector2.RIGHT * 32.0,
		Vector2.DOWN * 32.0, ink)
	billboard("aether_shuttle", 0.48, source + Vector2.RIGHT * 9.0, 34.0 + 9.0 * (1.0 - wind),
		19.0, 6.0, ink, -0.85)
	if time >= impact:
		for point: Vector2 in state.get("targets", []):
			billboard("wax_seal", 0.26 + after * 0.70, point, 18.0, 26.0, 26.0, ink)
			billboard("aether_knot", after, point, 18.0, 31.0, 31.0, ink)

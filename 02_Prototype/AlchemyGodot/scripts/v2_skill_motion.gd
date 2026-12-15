extends "res://scripts/eleven_skill_painter.gd"
## Shared PixelFX motion for the V2 projectile, vessel and terrain renderers.
## Local to the host in HD. The canvas renderer instead uses battle coordinates.
const EXTRA := preload("res://scripts/simple_family_sheets.gd").SHEETS
const VORTEX := preload("res://art/vfx/v2/pixelfx/gravity_flight.png")
const CRYSTAL_IMPACT := preload("res://art/vfx/v2/pixelfx/crystal_impact.png")
const BLAST := "sk_blast_flask"
const MARK := "sk_brittle_mark"
const MIST := "sk_mist_flask"
const ACID := "sk_corrosive_flask"
const GRAVITY := "sk_gravity_stone"
const SILVER := "sk_mithril_drop"
const GROWTH := "sk_crystal_growth"
const BLADE := "sk_obsidian_blade"
const GEL := "sk_spirit_gel"
const NEEDLE := "sk_soul_needle"
const IMPACT_TIME := {BLAST:0.51, MARK:0.36, MIST:0.37, ACID:0.49, GRAVITY:0.37,
		SILVER:0.34, GROWTH:0.38, BLADE:0.32, GEL:0.53, NEEDLE:0.21}

var source: Vector2
var aim: Vector2
var forward: Vector2
var radius: float
var phase_offset: float


static func supports(skill: String, event: String) -> bool:
	if not IMPACT_TIME.has(skill):
		return false
	if event == "zone_start":
		return skill in [MIST, GRAVITY, ACID]
	if event == "zone_tick":
		return skill in [MIST, ACID]
	return event in ["flight", "impact"] or (event == "cast" and skill == BLAST)


func setup(info: Dictionary) -> void:
	id = String(info.skill_id)
	event_name = String(info.event)
	state = info.get("state", info.get("projectile", {}))
	source = info.get("from", Vector2.ZERO)
	aim = info.get("target", source)
	forward = state.get("direction", source.direction_to(aim))
	if forward.is_zero_approx():
		forward = Vector2.RIGHT
	radius = maxf(1.0, float(state.get("radius", info.get("radius", 42.0))))
	if id == GRAVITY and event_name == "impact":
		radius = float(info.get("impact_radius", radius * 0.62))
	# Lock the phase to this particular pulse. Subsequent ticks reuse the same state.
	phase_offset = float(state.get("left", 0.0)) * 4.8 + aim.dot(Vector2(0.012, 0.006))


func _sheet(key: String) -> Texture2D:
	return EXTRA[key] if EXTRA.has(key) else super._sheet(key)


func render(delta: float) -> bool:
	time += delta
	cursor = 0
	draw_order = 0
	var point := Vector2.ZERO if world else aim
	var active := true
	match event_name:
		"cast", "flight":
			active = not state.is_empty() and not state.get("finished", false)
			if active:
				var at: Vector2 = state.get("pos", source)
				var dir: Vector2 = state.get("direction", forward)
				if not dir.is_zero_approx():
					forward = dir
				_flight(Vector2.ZERO if world else at, source.distance_to(at))
		"impact":
			var t := time / float(IMPACT_TIME[id])
			active = t < 1.0
			if active:
				_impact(point, t)
		"zone_start":
			active = not state.is_empty() and not state.get("finished", false)
			if active:
				_zone(Vector2.ZERO if world else state.get("pos", aim))
		"zone_tick":
			active = time < 0.22
			if active:
				_pulse(point, time / 0.22)
	for i in range(cursor, sprites.size()):
		sprites[i].hide()
	return active


func _flight(at: Vector2, distance: float) -> void:
	var progress := clampf(distance / maxf(0.01, source.distance_to(aim)), 0.0, 1.0)
	var trail := minf(1.0, distance / 42.0)
	var angle: float = CRYSTAL.optic_angle(self, forward)
	var phase := fposmod(time * 2.5, 1.0)
	var height := (31.0 if world else 24.0) - FLOOR_HEIGHT
	match id:
		BLAST, MARK:
			# A blast trails a burning fuse. The non-damaging brittle vial instead
			# turns two flakes of copper about its axis before the seal opens.
			var spin := 0.38 + progress * TAU
			height = (lerpf(39.0, 14.0, progress) + sin(progress * PI) * 30.0) - FLOOR_HEIGHT
			var neck := _point(at, height) + (_axis() * sin(spin) - _down() * cos(spin)) * 10.0
			if id == BLAST:
				quad("star_wick", phase, neck - _down() * 6.0, _axis() * 22, _down() * 29)
				billboard("star_spark", 0.13 + 0.40 * phase, at - forward * (11.0 * trail),
						height + 4, 37, 23, Color(1, 0.81, 0.56, trail), angle + PI)
			else:
				for sign_value: float in [-1.0, 1.0]:
					var orbit := (_axis() * cos(spin) + _down() * sin(spin)) * sign_value
					var edge := _down() * cos(spin) - _axis() * sin(spin)
					quad("star_copper", phase, _point(at, height) + orbit * 14.0, orbit * 4.0, edge * 12.0)
		MIST, ACID:
			if world:
				height = lerpf(32.0, 13.0, progress) + sin(progress * PI) * 25.0 - FLOOR_HEIGHT
			draw_order = -3
			if id == MIST:
				billboard("water_vapour", phase, at - forward * (21.0 * trail), height + 6,
						39, 18, Color(0.85, 0.96, 1.0, 0.64 * trail), angle)
			else:
				for i in 3:
					var back := 14.0 + 12.0 * i
					var size := 18.0 - 3.5 * i
					billboard("water_bead", phase, at - forward * (back * trail),
							height + sin(phase * TAU + 2.0 * i) * 4.0, size, size, Color(1,1,1,trail))
		GRAVITY:
			for sign_value: float in [-1.0, 1.0]:
				var tangent := _axis() * cos(phase * TAU) + _down() * sin(phase * TAU)
				quad("water_bead", phase, _point(at,height) + tangent * (17.0 * sign_value),
						_axis() * 17, _down() * 17)
		SILVER:
			# The long tail tapers off before the first hop. Do not synthesize a fourth bead.
			var axis := forward * 42 * trail
			ground("water_jet", 0.27 + 0.35 * phase, at - axis * 0.5, height, -axis,
					forward.orthogonal() * 11, Color(0.71, 0.98, 1.0, trail))
			billboard("mercury_bead", phase, at, height, 34, 32, Color.WHITE, angle)
		BLADE:
			# A broad, dark facet turns edge-on. Both faces share the projectile's pivot.
			var spin := sin(time * 22.0)
			var width := 8.0 + 14.0 * absf(spin)
			var axis: float = angle + 0.27 * spin
			billboard("skate_shard", 0.22 + 0.47 * phase, at - forward * (21 * trail), height, 60 * trail,
					22.0, Color(0.64,0.81,1.0,0.87), angle)
			billboard("crystal_mica", 0.38, at, height, width, 50, Color(0.18,0.26,0.42,1), axis + PI * 0.5)
			billboard("crystal_mica", 0.38, at, height + 2.0, width * 0.55, 46, Color.WHITE, axis + PI * 0.5)
		GEL:
			var stretch := sin(phase * TAU)
			draw_order = -3
			# The parent orb spans about 44px. Keep the two smaller lobes
			# just outside it so the whole chain stretches visibly on release.
			billboard("aether_dose", phase, at - forward * (28 * trail), height - 2,
					39 + 7 * stretch, 24 - 5 * stretch, Color(1,0.96,1,trail), angle)
			billboard("aether_dose", phase, at - forward * (47 * trail), height - 5, 19, 16,
					Color(1,1,1,trail * 0.83))
		NEEDLE:
			# A single strand drawn taut behind the needle even on steep screen angles.
			var along := _axis() * cos(angle) + _down() * sin(angle)
			var across := _down() * cos(angle) - _axis() * sin(angle)
			var center := _point(at, height)
			var length := 46.0 * trail
			quad("aether_filament", phase, center - along * (10 + 0.5 * length), along * length,
					across * 4, Color(0.87,0.76,1,0.83))
			quad("aether_shuttle", 0.38, center, along * 47, across * 9)

func _impact(at: Vector2, t: float) -> void:
	var decay := 1.0 - smoothstep(0.48, 1.0, t)
	var ink := Color(1, 1, 1, decay)
	var burst := 1.0 - pow(1.0 - t, 4.0)
	var side := forward.orthogonal()
	match id:
		BLAST:
			# The upright grenade atlas carries the column. A handful of hot
			# brands ejected along the floor mark the active edge at touchdown.
			draw_order = -9
			for i in 5:
				var dir := forward.rotated(1.256637 * i + 0.26 + sin(2.31 * i) * 0.25)
				var dist := radius * (0.18 + (0.51 + 0.07 * cos(i * 2.6)) * burst)
				var width := radius * (0.56 - t * 0.22 + 0.09 * sin(i * 2.0))
				ground("star_burn", fposmod(t + i * 0.18, 1.0), at + dir * dist,
						1.0 + 11.0 * sin(t * PI), dir * width, dir.orthogonal() * width * 0.55,
						Color(1, 0.71 + 0.16 * (i % 2), 0.47, 0.90 * decay))
		MARK:
			# Open the seal once below the returning chips. Never use the
			# damage-hit burst here; the debuff itself has no direct damage.
			draw_order = -5
			var span := radius * (0.50 + 1.18 * burst)
			var axis := Vector2.RIGHT.rotated(-0.3 + burst * 0.51)
			ground("star_glyph", t, at, 6.0, axis * span, axis.orthogonal() * span,
					Color(1.0,0.89,0.62,0.92 * decay))
		MIST:
			for i in 3:
				var dir := forward.rotated(i * TAU / 3.0)
				var pos := at + dir * (radius * burst * 0.44)
				billboard("water_vapour", t, pos, 7.0 + t * 12.0, radius * 0.98,
						radius * 0.47, Color(0.83,1.0,0.98,0.73 * decay))
		ACID:
			# The first splash settles into the pool, while later ticks
			# boil up from separate points on the same surface.
			billboard("water_crown", 0.01 + 0.45 * t, at, radius * 0.16,
					radius * 1.71, radius * 0.85, Color(0.72,1.0,0.91,0.88 * decay))
		GRAVITY:
			for i in 3:
				var dir := Vector2.RIGHT.rotated(i * TAU / 3 + t * 1.45)
				var reach := dir * radius * (1.0 - 0.9 * burst)
				ground("water_jet", 0.2 + t * 0.62, at + reach * 0.5, 7, reach, dir.orthogonal() * 21, ink)
		SILVER:
			billboard("water_crown", 0.10 + 0.79 * t, at, 9.0 + 12.0 * sin(t * PI), 54, 33, ink)
		GROWTH:
			_crystal_crest(at, t)
		BLADE:
			var angle: float = CRYSTAL.optic_angle(self, forward)
			billboard("skate_shard", t * 0.72, at + forward * (25 * burst - 12), 23,
					83 - 28 * t, 32 - 9 * t, ink, angle - 0.47 + 0.28 * burst)
			billboard("crystal_splinter", 0.12 + t * 0.36, at, 23, 62, 39, ink, angle)
		GEL:
			# Stretch and flatten along the incoming axis, then sag off the body.
			var squash := sin(PI * smoothstep(0.0, 0.41, t))
			billboard("aether_dose", t, at, 17 - 15 * t * t, 40 + 27 * squash, 34 - 16 * squash,
					Color(0.87,0.79,1.0,0.91 * decay))
			for sign_value: float in [-1.0, 1.0]:
				var pos := at + side * (sign_value * 23 * burst)
				billboard("aether_dose", 0.30 + t * 0.57, pos, 24.0 - 19 * t * t,
						17.0 - 5.0 * t, 16.0 + 19 * t, ink)
		NEEDLE:
			var angle: float = CRYSTAL.optic_angle(self, forward)
			# A thread springs free above and below the pin on contact.
			for edge: float in [-1.0, 1.0]:
				var offset := side * edge * 9.0 * burst - forward * (5 + 8 * burst)
				billboard("aether_shuttle", 0.36 + t * 0.41, at + offset, 20 - edge * 8 * burst,
						39.0 * (1.0 - t), 14.0, ink, angle + edge * (0.24 + 0.6 * burst))
			var length := 52.0 * (1.0 - t)
			billboard("aether_shuttle", 0.39, at - forward * (length * 0.24), 23.0 - 6 * t,
					length, 11, ink, angle)
			billboard("aether_knot", t * 0.47, at + forward * 10.0, 22, 62, 47, ink, angle)
			billboard("mana_wisp", 0.08 + 0.53 * t, at + forward * (13.0 * burst), 21.0,
					48, 47, ink, angle + 0.7)


func _crystal_crest(at: Vector2, t: float) -> void:
	# One crest per hit, 60 ms apart. The leading shard is already visible
	# on the damage frame. The previous one sinks as the next takes its place.
	var rise := 1.0 - pow(1.0 - minf(time / 0.036, 1.0), 3.0)
	var release := clampf((time - 0.036) / 0.145, 0.0, 1.0)
	var settle := 1.0 - pow(1.0 - release, 2.6)
	var alpha := 1.0 - smoothstep(0.11, 0.29, time)
	draw_order = -5
	ground("stone_fault", 0.34 + 0.24 * t, at, 0.0, forward * radius * 1.94,
			forward.orthogonal() * radius * 0.53, Color(0.48, 0.62, 0.85, 1.0 - t))
	# ice-spikes has its ground contact at (44, 62) in an 88 x 76 cell.
	# Skip the atlas' second flash. All frames share this same buried heel.
	var texture := PALETTE.texture_for(CRYSTAL_IMPACT, id)
	var frame := mini(19, floori(time * 68.0))
	var region := Rect2(88 * (frame % 8), 76 * floori(frame / 8.0), 88, 76)
	var right := _axis()
	var mirror := -1.0 if _ground(forward).dot(right) < 0.0 else 1.0
	var width := radius * (2.10 + 0.56 * rise)
	var height := radius * (1.76 + 2.0 * rise) * (1.0 - 0.85 * settle)
	var down := _down() * height
	var root := _point(at, -2.0)
	var shade := Color.WHITE.lerp(Color("#88addc"), settle)
	_textured_quad(texture, region, root - down * (24.0 / 76.0), right * width * mirror, down,
			Color(shade, alpha), Vector2i(8, 3))
	# Use only the scattered chips, never the intact block in the shatter clip.
	if time < 0.19:
		var chips := time / 0.19
		var spray := _down() * radius * 0.93
		quad("crystal_splinter", 0.57 + 0.41 * chips, root - 0.39 * spray,
				right * radius * 1.79 * mirror, spray, Color(0.86, 0.94, 1, 0.84 * (1.0 - chips)))


func _zone(at: Vector2) -> void:
	var fade := clampf(float(state.get("left", 1.0)) / 0.16, 0.0, 1.0)
	var beat := fposmod(time * 0.78, 1.0)
	# Zone mats render at -2. Their moving surface sits above the settled film.
	draw_order = -2
	match id:
		GRAVITY:
			# Reuse the flying core at the landing position. The larger floor
			# vortex now contracts into a readable centre even in high grass.
			var tex := PALETTE.texture_for(VORTEX, id)
			var cell := tex.get_size() / Vector2(8, 3)
			var frame := floori(beat * 24.0)
			var region := Rect2(cell * Vector2(frame % 8, floori(frame / 8.0)), cell)
			var size := minf(76.0, radius * 0.58) * (0.90 + cos(time * TAU * 2.0) * 0.08) * fade
			_textured_quad(tex, region, _point(at, 9), _ground(Vector2.RIGHT * size),
					_ground(Vector2.DOWN * size), Color(1,1,1,fade), Vector2i(8, 3))
			# Pull lines originate only from actual, still eligible bodies.
			for entry: Dictionary in state.get("pull_targets", []):
				if not is_instance_valid(entry.get("body")) or entry.body.is_queued_for_deletion() \
						or float(entry.get("hp", 0.0)) <= 0.0 or entry.get("rewinding", false) or entry.get("anchored", false):
					continue
				var delta: Vector2 = Vector2(entry.body.position) - Vector2(state.pos)
				var length := delta.length()
				if length < 12.0 or length > radius:
					continue
				var phase := fposmod(time * 3.2 + length * 0.006, 1.0)
				var from := delta * (1.0 - 0.64 * phase)
				var axis := from.limit_length(0.44 * length)
				ground("water_jet", 0.19 + phase * 0.54, at + from - axis * 0.5, 12, axis,
						axis.normalized().orthogonal() * 22.0, Color(0.75,1.0,0.97,sin(PI * phase) * fade))
			for i in 3:
				var dir := Vector2.RIGHT.rotated(i * TAU / 3 + time * 8.0)
				var dist := radius * (0.46 - 0.36 * fposmod(time * 1.8 + i * 0.33, 1.0))
				ground("water_bead", beat, at + dir * dist, 12,
						dir * 19, dir.orthogonal() * 24, Color(1,1,1,fade))
		MIST:
			for i in 3:
				var phase := fposmod(time * 0.74 + i * 0.34, 1.0)
				var shift := Vector2(phase - 0.5, (i - 1) * 0.41)
				billboard("water_vapour", phase, at + shift * radius, 4 + 7 * phase,
						radius * 0.99, radius * 0.33, Color(0.82,0.95,1.0,sin(phase * PI) * fade * 0.52))
		ACID:
			for i in 3:
				var phase := fposmod(time * 1.23 + 0.33 * i, 1.0)
				var drift := Vector2.RIGHT.rotated(phase_offset + TAU * i / 3 + 0.30 * phase)
				var width := 17.0 + phase * 15.0
				billboard("water_bead", phase, at + drift * radius * 0.65,
						phase * 25.0, width, width, Color(0.68,1.0,0.85,sin(PI * phase) * fade))


func _pulse(at: Vector2, t: float) -> void:
	var burst := 1.0 - pow(1.0 - t, 3.0)
	draw_order = -1
	for i in 3:
		var radius_axis := Vector2.RIGHT.rotated(phase_offset + i * TAU / 3.0)
		if id == ACID:
			var pos := at + radius_axis * radius * (0.36 + 0.22 * burst)
			billboard("water_crown", t * 0.44, pos, 10.0 + sin(t * PI) * 8.0,
					radius * 0.65, radius * 0.51, Color(0.74,1.0,0.81,1.0 - t * t))
		else:
			var pos := at + radius_axis * radius * (0.76 - 0.47 * burst)
			billboard("water_vapour", t, pos, 6 + sin(t * PI) * 9.0,
					radius * 0.81, radius * 0.27, Color(0.93,1,0.98,0.85 * (1.0 - t * t)))

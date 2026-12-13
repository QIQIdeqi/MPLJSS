extends "res://scripts/eleven_skill_painter.gd"
## Local to the existing expansion effect. Its collision clock, landing position,
## tracking, branch, expiry and terrain mask remain authoritative in both views.
const EXTRA := preload("res://scripts/simple_family_sheets.gd").SHEETS
const WIND := "sk_return_wind_powder"
var heading := Vector2.RIGHT
var radius := 0.0
var kind := ""
var base := Color.WHITE
var drift := Vector2.ZERO
var previous := Vector2.ZERO

func _sheet(key: String) -> Texture2D:
	return EXTRA[key] if EXTRA.has(key) else super._sheet(key)

func bind(host: Node, info: Dictionary, mode: String, dir: Vector2, reach: float, ink: Color) -> void:
	id = String(info.skill_id)
	state = info.get("state", {})
	kind = mode
	heading = dir
	radius = reach
	base = ink
	previous = info.get("from", Vector2.ZERO)
	if host is Node3D:
		world = host
	else:
		canvas = Node2D.new()
		host.add_child(canvas)

func thaw(t: float) -> void:
	cursor = 0
	draw_order = 2
	billboard("crystal_splinter", 0.31 + t * 0.61, Vector2.ZERO, 12.0, 54.0, 46.0, Color(base, 1.0 - t))
	for i in range(cursor, sprites.size()):
		sprites[i].hide()

func play(age: float, phase: float, fade: float, lift: float, tip: Vector2, current: float, position: Vector2) -> void:
	cursor = 0
	draw_order = 2
	time = age
	var tint := Color(base, fade)
	var f: Vector2 = state.get("direction", heading)
	if f.is_zero_approx():
		f = heading
	var side := f.orthogonal()
	var at := Vector2.ZERO
	var beat := fposmod(age * 1.6, 1.0)
	match kind:
		"arc", "spark":
			# A charged grain and a folded spray travel on the combat arc.
			var progress := phase
			if state.has("left") and state.has("duration"):
				progress = 1.0 - float(state.left) / maxf(0.01, float(state.duration))
			var salt := id == "sk_thunder_salt"
			var trail := minf(43.0, 8.0 + progress * 108.0)
			var along := _ground(f * trail) + Vector3.UP * clampf((0.5 - progress) * 58.0, -lift * 0.5, 28.0)
			var head := _point(at, lift)
			quad("star_coal" if salt else "skate_shard", 0.15 + progress * 0.65,
					head - along * 0.5, along, _ground(side * (19.0 if salt else 18.0)), tint)
			if salt:
				billboard("salt_charge", 0.16 + beat * 0.29, at, lift, 54, 39, tint, age * 7.0)
			else:
				billboard("frost_petals", 0.12 + 0.14 * progress, at, lift, 43, 43, tint, -age * 4.0)
		"burst":
			match id:
				"sk_thunder_salt":
					# One stroke from sky to target. The secondary branches are
					# condensed into the same short receipt, without a second hit.
					var power := 1.0 - smoothstep(0.25, 1.0, phase)
					billboard("salt_arc", phase * 0.38, at, 97, 116 + 61 * power, 214, tint)
					billboard("salt_charge", 0.12 + 0.87 * phase, at, 20, 89, 67, tint)
					ground("star_glyph", phase, at, 1.0, Vector2.RIGHT * 53, Vector2.DOWN * 44, Color(base, power * 0.72))
				"sk_fire_oil":
					for edge: float in [-1.0, 1.0]:
						billboard("star_coal", 0.3 + phase * 0.41, -f * (6 + 16 * phase) + side * edge * phase * 10.0,
								5.0 + 9.0 * sin(PI * phase), 21, 19, tint, edge * phase)
				"sk_frost_powder":
					# Fragments land inside the same area as the powder.
					var reach := radius * ease(minf(1.0, phase * 3.5), 0.48)
					for i in 6:
						var ray := Vector2.from_angle(i * TAU / 6.0 + 0.22)
						var scale := 0.87 if i % 2 == 0 else 0.66
						ground("skate_shard", phase, ray * reach * scale * 0.67, 4.0, ray * reach * 0.67,
								ray.orthogonal() * 16, tint)
					billboard("frost_petals", phase, at, 13.0 + 21.0 * sin(PI * phase), radius * 1.44, radius * 1.12, tint)
		"freeze":
			# Only the two targets selected by the actual freeze event get facets.
			for edge: float in [-1.0, 1.0]:
				var settle := smoothstep(0.0, 0.16, age)
				billboard("crystal_mica", beat, Vector2.RIGHT * edge * (20.0 - 8.0 * settle),
						9 + 6 * settle, 18, 28 * settle, Color(base, 0.88), edge * 0.37)
			billboard("frost_petals", 0.20 + beat * 0.3, at, 20, 52, 54, Color(base, 0.65))
		"zone":
			if id == "sk_fire_oil":
				# The trail smoulders. Only oil_flare can raise a column.
				var fire := 0.5 + 0.5 * sin(age * 13.0 + position.x * 0.17 + position.y * 0.11)
				billboard("star_wick", beat, at, 9.0 + fire * 3.0, radius * 1.41,
						radius * (0.86 + 0.56 * fire), Color(base, fade * 0.94))
				var tail := -f * radius * 0.47
				ground("star_coal", beat, tail, 6.0, f * radius * 1.54, side * radius * 0.64,
						Color(base, fade * (0.52 + fire * 0.29)))
			else:
				# A low glass reservoir. Four petals inhale just before each heal.
				var pulse := fposmod(age, 0.5) * 2.0
				var pool := radius * 2.12
				ground("vital_root", 0.21 + pulse * 0.40, at, 1.0, Vector2.RIGHT * pool,
						Vector2.DOWN * pool, Color(base, (0.64 + 0.25 * sin(PI * pulse)) * fade))
				for i in 4:
					var ray := Vector2.from_angle(TAU * i / 4.0 + age * 0.72)
					var spot := ray * radius * (0.81 - 0.27 * smoothstep(0.50, 1.0, pulse))
					billboard("distill_dew", beat, spot, 5.0 + sin(PI * pulse) * 6.0,
							13.0, 17.0, Color(base, fade * (1.0 - smoothstep(0.78, 1.0, pulse))))
		"oil_flare":
			billboard("oil_column", phase, at, 16.0 + 8 * sin(PI * phase), 39.0, 56.0, tint)
			billboard("star_spark", phase, at, 14, 46, 28, tint)
		"ring":
			if current > 1.0:
				# Spherical moving beads stay on the live annulus, never fill its centre.
				var count := clampi(int(current / 12.0), 5, 12)
				for i in count:
					var ray := Vector2.from_angle(TAU * i / count + phase * 0.94)
					var size := 21.0 + 5.0 * cos(3.0 * age + i * 1.8)
					var bead := ray * current
					billboard("mercury_bead", beat, bead, 7.0, size * 1.25, size, Color(base, 0.94))
					ground("water_jet", 0.22 + 0.3 * phase, bead - ray * minf(12.0, current * 0.25),
							4, ray * minf(30, current * 0.5), ray.orthogonal() * 12.0, Color(base, 0.74))
		"cone":
			var half := float(state.get("half_angle", deg_to_rad(35.0)))
			var reach := radius * lerpf(0.33, 1.0, ease(minf(1.0, phase * 3.0), 0.4))
			for i in 3:
				var ray := f.rotated((i - 1.0) * half * 0.58)
				var head := ray * reach * (1.0 if i == 1 else 0.93)
				var breadth := maxf(4.0, reach * sin(half) * 0.96)
				ground("wind_foam", fposmod(0.28*i + phase, 1.0), head * 0.5, 12.0,
						head, ray.orthogonal() * breadth, tint)
				billboard("water_vapour", phase, head * 0.89, 9.0 + phase * 13.0, breadth * 0.8, 31, tint)
		"return_ready":
			# The first landing scatters powder at the heels. The player has
			# not chosen a second direction, so no wave or dash plays yet.
			for i in 6:
				var u := clampf((phase - 0.025 * i) / (1.0 - 0.025 * i), 0.0, 1.0)
				var spread := 1.0 - pow(1.0 - u, 3.0)
				var grain := -f.rotated((i - 2.5) * 0.64) * (5.0 + spread * (16.0 + 3.0 * (i % 3)))
				var lift_px := 2.0 + sin(PI * u) * (6.0 + 4.0 * (i % 2))
				var size := (14.0 + 5.0 * (i % 2)) * (1.0 - u * 0.54)
				billboard("water_bead", 0.54 - 0.42 * u, grain, lift_px, size, size, tint)
		"dash":
			if tip.length_squared() > 1.0:
				var forward := tip.normalized()
				var crosswise := forward.orthogonal()
				var closed: bool = state.get("closed", false)
				var finish := clampf((phase - 0.49) * 1.9, 0.0, 1.0)
				if id == WIND:
					# The bright end of the PixelFX spray points left in the
					# atlas. Lock it to the true foot position, including stops at walls.
					var trail := tip * (1.0 - smoothstep(0.38, 1.0, phase))
					ground("wind_foam", beat, tip - 0.5 * trail, 8.0, -trail, crosswise * 52.0, tint)
					for i in 4:
						var lane := crosswise * (9.0 if i % 2 else -9.0)
						var grain := tip - trail * (0.16 + 0.18 * i) + lane * (0.6 + phase)
						billboard("water_bead", beat, grain, 8.0 + 7.0 * sin(PI * phase + i), 15, 15, tint)
					if closed:
						billboard("water_crown", finish, tip, 8.0, 53.0, 32.0, tint)
				else:
					for edge: float in [-1.0, 1.0]:
						var lane := crosswise * edge * (7.0 + phase * 5.0)
						ground("skate_shard", beat, tip * 0.5 + lane, 7.0, tip, crosswise * 32.0, tint)
						var wake := lane + tip * (0.21 + 0.42 * phase)
						billboard("crystal_mica", beat, wake, 6 + 13 * sin(PI * phase),
								16.0, 20.0, tint, edge * phase * 1.4)
					if closed:
						billboard("frost_petals", finish, tip, 8.0, 69.0, 43.0, tint)
					else:
						ground("crystal_mica", phase, tip, 4.0, forward * 32, crosswise * 23, tint)
		"follow":
			if position.distance_squared_to(previous) > 0.01:
				drift = previous.direction_to(position)
			if drift.is_zero_approx():
				drift = heading
			var wake := -drift * (22.0 + 10.0 * sin(PI * phase))
			for hand: float in [-1.0, 1.0]:
				var wing := drift.orthogonal() * hand * (10.0 + 6.0 * sin(time * 12.0))
				ground("aether_shuttle", 0.25 + beat * 0.3, (wake + wing) * 0.56, 13.0,
						-(wake + wing), drift.orthogonal() * 17, tint)
			billboard("wing_fall", fposmod(age * 1.75, 0.77) + 0.09, wake * 0.76,
					19, 81, 65, tint)
		"charge":
			var fill := clampf(float(state.get("progress", phase)), 0, 1)
			for i in 3:
				var angle := TAU * i / 3.0 + 6.0 * phase
				var spot := Vector2.RIGHT * (14.0 + cos(angle) * 14 * (1.0 - fill))
				billboard("distill_dew", beat, spot, 12 + 26 * fill + 12 * sin(angle) * (1.0 - fill),
						8.0, 10.0, Color(base, 0.84 - 0.7 * fill))
			billboard("mana_release", 0.06, Vector2.RIGHT * 14, 12.0 + 26 * fill,
					27 + 24 * fill, 27 + 24 * fill, Color(base, 0.70 * fill))
		"spill":
			billboard("aether_knot", 0.07 + phase * 0.72, Vector2.RIGHT * 19, 7, 38, 29, tint)
		"heal", "recovery":
			billboard("dew_halo", beat, at, 26 + 8 * phase, 43, 70, tint)
			if kind == "heal":
				billboard("mana_release", phase, at, 32, 71, 64, Color(base, 0.66 * fade))
	previous = position
	for i in range(cursor, sprites.size()):
		sprites[i].hide()

extends Node2D
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
## Visual layer only. The plan lists the real units consumed by Field once;
## flecks/rings never create pickups or touch the run ledger.
const BONE := Color("#fff0cc")
const AMBER := Color("#edb766")
const INK := Color("#3f3228")
const LOOT_VISUAL := preload("res://scripts/run/loot_visual.gd")
const EMISSIONS := [0.04, 0.54, 1.10, 1.71]
const BURST_FLECKS := 28
const UNIT_FLECKS := 5
const CORNERS := 32
const TAIL_SECONDS := 0.060

# World events borrow existing PixelFX frames (art/vfx/simple_family/NOTICE.md).
const GLINT := preload("res://art/vfx/simple_family/cast_glint.png")
const BLOOM := preload("res://art/vfx/simple_family/contact_burst.png")
const SETTINGS := preload("res://scripts/settings/graphics.gd")
const MAX_EVENT_UNITS := 6 # Two full sets of three in a major encounter.
var _quiet := false
var _density := 1.0

var field: Node2D
var center := Vector2.ZERO
var units: Array[Dictionary] = []
var flecks: Array[Dictionary] = []
var age := 0.0
var duration := 0.0
var _active := false
var _fountain_tint := AMBER
var _waves: Array = EMISSIONS
var _ceremonial := false

## This uses isolated RNG, preserving both the encounter deck and enemy loot RNG.
static func plan_rewards(origin: Vector2, material_ids: Array[String], seed: int) -> Array[Dictionary]:
	var random := RandomNumberGenerator.new()
	random.seed = seed
	var base_angle := random.randf_range(0.0, TAU)
	var planned: Array[Dictionary] = []
	var batch_size := maxi(1, ceili(float(material_ids.size()) / EMISSIONS.size()))
	# Walk a fixed permutation around the circle so even two consecutive
	# drops fan out instead of landing shoulder-to-shoulder.
	var sectors := maxi(3, material_ids.size())
	var stride := sectors / 2 + 1 if sectors % 4 == 0 else (sectors - 1)
	for i in material_ids.size():
		var wave := mini(EMISSIONS.size() - 1, floori(float(i) / batch_size))
		var angle := base_angle + TAU * float(posmod(i * stride, sectors)) / float(sectors)
		angle += random.randf_range(-0.09, 0.09)
		var tier := LOOT_VISUAL.tier(material_ids[i])
		var radius := random.randf_range(91.0, 112.0) + float(wave) * 8.0 + tier * 2.0
		var launch_delay: float = float(EMISSIONS[wave]) + float(i % batch_size) * 0.12
		var airtime := 0.72 + float(wave) * 0.045 + tier * 0.022
		var peak := 108.0 + float(wave) * 13.0 + tier * 21.0 + random.randf_range(0.0, 14.0)
		planned.append({"material_id": material_ids[i], "landing": origin + Vector2.from_angle(angle) * radius,
			"delay": launch_delay, "airtime": airtime, "peak_height": peak, "bearing": angle, "tier":tier, "wave":wave})
	return planned

func _ready() -> void:
	name = "WorldEventLootFountain"
	z_index = 7
	process_priority = 21
	set_process(false)
	hide()

## Start one reward fountain. Runtime advances it only on playable field ticks
## so visual landings and real uncollectable-to-collectable transitions agree.
func play(origin: Vector2, rewards: Array[Dictionary], seed: int, ceremonial := false) -> void:
	center = origin
	_ceremonial = ceremonial
	units = rewards.duplicate(true)
	# Pacing may reduce the shower to a single trophy. Keep every burst
	# attached to a real emission, including the longer Boss sequence.
	_waves = []
	for reward: Dictionary in units:
		if int(reward.wave) == _waves.size():
			_waves.append(float(reward.delay))
	_fountain_tint = _reward_tint(String(units.back().material_id)) if not units.is_empty() else AMBER
	flecks.clear()
	age = 0.0
	duration = 0.0
	if not ceremonial and units.is_empty():
		_active = false
		set_process(false)
		hide()
		return
	var random := RandomNumberGenerator.new()
	random.seed = seed ^ 0x3C504B
	# A broad trophy burst plus thin material-tinted streamers from each unit.
	# Cosmetic fragments are deliberately smaller and shaped differently than loot.
	var base := random.randf_range(0.0, TAU)
	var density := float(QUALITY.current().loot_density)
	_density = density
	_quiet = not ceremonial and is_inside_tree() and SETTINGS.workshop_low_flash(get_node_or_null("/root/GameSettings"))
	var burst_count := maxi(3,roundi(float(BURST_FLECKS * (2 if ceremonial else 1))*density))
	for i in burst_count:
		var angle := base + TAU * float(i) / burst_count + random.randf_range(-0.13, 0.13)
		var tint := BONE.lerp(_fountain_tint, random.randf_range(0.14, 0.84))
		_add_fleck(random, angle, random.randf_range(28.0, 144.0), i % 7 * 0.029,
			random.randf_range(0.38, 0.77), random.randf_range(55.0, 168.0), tint, i % 4 == 0)
	# Reuse part of the opening spray as echoes on subsequent launches.
	# Reserve every third fleck, with no extra emitters or random draws.
	if not ceremonial and _waves.size() > 1:
		for i in range(2, burst_count, 3):
			var beat := 1 + floori(i / 3.0) % (_waves.size() - 1)
			flecks[i].delay += float(_waves[beat])
	var per_unit := maxi(1, roundi(UNIT_FLECKS * density))
	for slot in units.size():
		var reward := units[slot]
		duration = maxf(duration, float(reward.delay) + float(reward.airtime) + 0.64)
		if not ceremonial and slot >= MAX_EVENT_UNITS:
			continue
		var tint := _reward_tint(String(reward.material_id))
		for i in per_unit:
			var arc: float = float(reward.bearing) + random.randf_range(-0.21, 0.21)
			var radius := center.distance_to(reward.landing) * random.randf_range(0.46, 0.94)
			_add_fleck(random, arc, radius, float(reward.delay) + float(i) * 0.022,
				float(reward.airtime) * random.randf_range(0.64, 0.91),
				float(reward.peak_height) * random.randf_range(0.57, 0.91), tint, i == 0)
	_active = true
	set_process(true)
	_update_visibility()
	queue_redraw()

func _add_fleck(random: RandomNumberGenerator, angle: float, distance: float, delay: float,
		airtime: float, peak: float, tint: Color, broad: bool) -> void:
	flecks.append({
		"direction":Vector2.from_angle(angle), "distance":distance, "delay":delay,
		"airtime":airtime, "peak":peak, "tint":tint, "broad":broad,
		"width":random.randf_range(0.72, 1.55),
	})

func advance(delta: float) -> void:
	if not _active:
		return
	age += maxf(0.0, delta)
	if age >= duration:
		_active = false
		flecks.clear()
		units.clear()
		set_process(false)
		hide()
		queue_redraw()

func _process(_delta: float) -> void:
	# Redraw at the visual camera's rate, but do not advance a second clock.
	_update_visibility()
	if visible:
		queue_redraw()

func _update_visibility() -> void:
	visible = _active and is_instance_valid(field) and field.stage_active and not field.ended 		and not field.world_controls_blocked() and not get_tree().paused

func _project(at: Vector2, height: float = 0.0) -> Vector2:
	if field.has_method("project_event_reward"):
		return field.call("project_event_reward", at, height)
	var hd: Node = field.hd_view
	if is_instance_valid(hd) and is_instance_valid(hd.world_view):
		var world: Node3D = hd.world_view
		var camera: Camera3D = world.camera
		var elevated: Vector3 = world.surface_at(at) + Vector3.UP * (height * world.UNITS_PER_PIXEL)
		if camera.is_position_behind(elevated):
			return Vector2.INF
		return camera.unproject_position(elevated)
	return field.get_global_transform_with_canvas() * (at - Vector2(0.0, height))

func _reward_tint(material: String) -> Color:
	if is_instance_valid(field) and field.has_method("loot_color"):
		var tier_color: Color = field.call("loot_color", material)
		return BONE.lerp(tier_color, 0.83)
	return AMBER

func _draw() -> void:
	if not visible or not is_instance_valid(field):
		return
	if not _ceremonial:
		_event_shower()
		return
	for i in _waves.size():
		var since := age - float(_waves[i])
		if since < 0.0 or since > 0.64:
			continue
		var tint := AMBER if i == 0 else AMBER.lerp(_fountain_tint, 0.32 * i)
		var power := [1.0, 0.73, 0.70, 0.90, 1.0][i] as float
		if _ceremonial:
			power *= 1.45
		_ground_wave(center, since / 0.64, tint, power)
		if since < 0.48:
			_launch_flash(since / 0.48, tint, power)
	for mote: Dictionary in flecks:
		_draw_fleck(mote)
	for unit: Dictionary in units:
		_draw_reward_trace(unit)
		var touchdown := age - (float(unit.delay) + float(unit.airtime))
		if touchdown >= 0.0 and touchdown <= 0.38:
			_landing_mark(unit.landing, touchdown / 0.38, _reward_tint(String(unit.material_id)), float(unit.bearing))
		if int(unit.tier) > 0 and touchdown >= 0.0 and touchdown <= 0.60:
			_grade_flare(unit.landing, touchdown / 0.60, _reward_tint(String(unit.material_id)), int(unit.tier))

func _ground_wave(at: Vector2, ratio: float, tint: Color, power: float) -> void:
	var path := PackedVector2Array()
	var radius := 10.0 + 89.0 * (1.0 - pow(1.0 - ratio, 2.0))
	for i in range(CORNERS + 1):
		var vertex := _project(at + Vector2.from_angle(TAU * float(i) / CORNERS) * radius)
		if not vertex.is_finite():
			return
		path.append(vertex)
	var strength := pow(1.0 - ratio, 1.18) * power
	draw_polyline(path, Color(INK.lerp(tint, 0.13), strength * 0.82), 6.3, true)
	draw_polyline(path, Color(tint, strength * 0.96), 3.0, true)

func _launch_flash(phase: float, tint: Color, power: float) -> void:
	var root := _project(center, 3.0)
	var tip := _project(center, 18.0 + 178.0 * power * smoothstep(0.0, 0.41, phase))
	if not root.is_finite() or not tip.is_finite() or root.is_equal_approx(tip):
		return
	var opacity := (0.66 + 0.34 * smoothstep(0.0, 0.12, phase)) * (1.0 - smoothstep(0.30, 1.0, phase)) * power
	var across := (tip - root).normalized().orthogonal()
	# The tall foil kite is local to the event column. Its umber cut edge
	# keeps the launch legible on the yellow paths without brightening the scene.
	var foil := PackedVector2Array([root - across * 22.0, tip - across * 5.0,
		tip + across * 5.0, root + across * 22.0])
	draw_colored_polygon(foil, Color(tint, 0.61 * opacity))
	foil.append(foil[0])
	draw_polyline(foil, Color(INK, opacity * 0.6), 2.4, true)
	for sign_dir: float in [-1.0, 1.0]:
		var edge_base := root + across * sign_dir * 29.0
		var edge_tip := root.lerp(tip, 0.73) + across * sign_dir * (16.0 + phase * 16.0)
		draw_line(edge_base, edge_tip, Color(tint, opacity * 0.65), 2.5, true)
		draw_line(edge_base.lerp(edge_tip, 0.24), edge_tip, Color(BONE, opacity * 0.81), 1.0, true)
	draw_line(root, tip, Color(tint, 0.78 * opacity), 10.5, true)
	draw_line(root, tip, Color(BONE, 0.96 * opacity), 5.0, true)

func _grade_flare(at: Vector2, ratio: float, tint: Color, tier: int) -> void:
	var root := _project(at, 4.0)
	var tip := _project(at, (24.0 + tier * 33.0) * (0.6 + smoothstep(0.0, 0.30, ratio) * 0.4))
	if not root.is_finite() or not tip.is_finite():
		return
	var light := (1.0 - smoothstep(0.12, 1.0, ratio)) * (0.57 + 0.15 * tier)
	draw_line(root, tip, Color(tint, light * 0.46), 12.0 + tier * 3.0, true)
	draw_line(root, tip, Color(tint, light), 4.0 + tier * 2.0, true)
	draw_line(root, tip, Color(BONE, light * 0.94), 1.4, true)
	var cross := (tip - root).normalized().orthogonal()
	var reach := 6.0 + 5.0 * tier
	draw_line(tip - cross * reach, tip + cross * reach, Color(tint, light * 0.86), 1.7, true)

func _mote_point(mote: Dictionary, progress: float) -> Vector2:
	var spread: Vector2 = mote.direction * float(mote.distance) * pow(progress, 0.88)
	var height := 4.0 * float(mote.peak) * progress * (1.0 - progress)
	return _project(center + spread, height + 4.0 * (1.0 - progress))

func _draw_fleck(mote: Dictionary) -> void:
	var lifetime := float(mote.airtime)
	var t := (age - float(mote.delay)) / lifetime
	if t < 0.0 or t >= 1.0:
		return
	var head := _mote_point(mote, t)
	var tail := _mote_point(mote, maxf(0.0, t - TAIL_SECONDS / lifetime))
	if not head.is_finite() or not tail.is_finite():
		return
	var alpha := smoothstep(0.0, 0.11, t) * (1.0 - smoothstep(0.60, 1.0, t))
	if head.distance_squared_to(tail) > 0.08:
		draw_line(tail, head, Color(INK.lerp(Color(mote.tint), 0.32), 0.25 * alpha), float(mote.width) * 2.2, true)
		draw_line(tail, head, Color(mote.tint, 0.66 * alpha), float(mote.width) * 1.45, true)
	# The Wilds boss portal can move the camera far from an active surface fountain.
	# A screen-space fleck outside the viewport has no visible polygon to draw.
	if not get_viewport_rect().grow(4.0).has_point(head):
		return
	if mote.broad:
		var dir := (head - tail).normalized() if head.distance_squared_to(tail) > 0.08 else Vector2.UP
		var side := dir.orthogonal() * 1.9
		var diamond := PackedVector2Array([head + dir * 3.1, head + side, head - dir * 2.7, head - side])
		draw_colored_polygon(diamond, Color(mote.tint, alpha * 0.84))
		diamond.append(diamond[0])
		draw_polyline(diamond, Color(INK, alpha * 0.52), 0.85, true)
	else:
		draw_circle(head, 1.2, Color(mote.tint, alpha * 0.81), true, -1, true)

func _reward_point(unit: Dictionary, t: float) -> Vector2:
	var landing: Vector2 = unit.landing
	var at := center.lerp(landing, ease(t, 0.78))
	var height := 4.0 * float(unit.peak_height) * t * (1.0 - t)
	return _project(at, height)

func _draw_reward_trace(unit: Dictionary) -> void:
	var t := (age - float(unit.delay)) / float(unit.airtime)
	if t < 0.045 or t > 1.10:
		return
	# Each actual item leaves a short ink-edged sweep. This shows that the
	# larger drop originated at the event, without fabricating another pickup.
	var length := 0.41 + int(unit.tier) * 0.025
	var tip := clampf(t - 0.025, 0.0, 1.0)
	var tail := maxf(0.0, tip - length)
	var strength := 1.0 - smoothstep(0.89, 1.10, t)
	var tint := _reward_tint(String(unit.material_id))
	var old := _reward_point(unit, tail)
	for i in range(1, 9):
		var fraction := float(i) / 8.0
		var point := _reward_point(unit, lerpf(tail, tip, fraction))
		if old.is_finite() and point.is_finite():
			draw_line(old, point, Color(INK.lerp(tint, 0.21), fraction * strength * 0.56), (6.2 + int(unit.tier) * 0.8) * fraction + 1.4, true)
			draw_line(old, point, Color(tint, fraction * strength * 0.94), (4.5 + int(unit.tier) * 0.65) * fraction + 0.85, true)
		old = point

func _landing_mark(at: Vector2, ratio: float, tint: Color, angle: float) -> void:
	var root := _project(at)
	if not root.is_finite():
		return
	var alpha := (1.0 - ratio) * (1.0 - ratio)
	for i in 5:
		var ray := Vector2.from_angle(angle + (float(i) - 2.0) * 0.84)
		var start := _project(at + ray * (4.0 + ratio * 11.0), sin(ratio * PI) * 3.0)
		var end := _project(at + ray * (9.0 + ratio * 18.0), sin(ratio * PI) * 9.0)
		if start.is_finite() and end.is_finite():
			draw_line(start, end, Color(tint, alpha * 0.73), 1.45, true)

# Project only a small patch of the world. The loot card is the only solid
# object in flight; all of these marks expire on the same gameplay clock.
static var _light: GradientTexture2D

func _glow(p: Vector2, radius: Vector2, color: Color) -> void:
	if not _light:
		_light = GradientTexture2D.new()
		_light.width = 64
		_light.height = 64
		_light.fill = GradientTexture2D.FILL_RADIAL
		_light.fill_from = Vector2(0.5, 0.5)
		_light.fill_to = Vector2(1, 0.5)
		_light.gradient = Gradient.new()
		_light.gradient.offsets = PackedFloat32Array([0.0, 0.17, 0.48, 1.0])
		_light.gradient.colors = PackedColorArray([Color.WHITE, Color("#ffffffaa"),
			Color("#ffffff3d"), Color("#ffffff00")])
	draw_texture_rect(_light, Rect2(p - radius, radius * 2.0), false, color)

func _shine(p: Vector2, reach: float, tint: Color, intensity: float) -> void:
	if reach < 1.0 or intensity < 0.04:
		return
	var w := Vector2.RIGHT * reach * 0.73
	var h := Vector2.UP * reach
	var corner := (w + h) * 0.14
	var other := (h - w) * 0.14
	_glow(p, Vector2.ONE * reach * 1.55, Color(tint, 0.61 * intensity))
	draw_colored_polygon(PackedVector2Array([p+h, p+corner, p+w, p-other,
		p-h, p-corner, p-w, p+other]), Color(Color.WHITE, intensity))

func _stamp(sheet: Texture2D, at: Vector2, size: Vector2, phase: float, color: Color) -> void:
	if phase < 0.0 or phase >= 1.0:
		return
	var frame := int(phase * 24.0)
	var cell := sheet.get_size() / Vector2(6, 4)
	var spot := Vector2(frame % 6, floori(frame / 6.0)) * cell
	draw_texture_rect_region(sheet, Rect2(at - size * 0.5, size), Rect2(spot, cell), color)

func _event_shower() -> void:
	var base := _project(center, 4)
	if not base.is_finite() or not get_viewport_rect().grow(480.0).has_point(base):
		return
	var hero := _project(field.player.position, 27.0)
	var clear := smoothstep(32.0, 90.0, base.distance_to(hero))
	for i in _waves.size():
		var elapsed := age - float(_waves[i])
		if elapsed < 0.0 or elapsed >= 0.59:
			continue
		var pulse := 1.0 if i == 0 else (0.87 if i == _waves.size() - 1 else 0.66)
		var light := pulse * lerpf(0.36, 1.0, clear) * (0.43 if _quiet else 1.0)
		var hot := light * (1.0 - smoothstep(0.035, 0.43, elapsed))
		_glow(base, Vector2(132, 65), Color("#ff992e", hot * 0.69))
		_stamp(GLINT, base, Vector2(238, 119) * pulse, 0.23 + elapsed * 1.35, Color(AMBER, light))
		_stamp(BLOOM, base + Vector2.UP * 15, Vector2(283, 164) * pulse, elapsed / 0.49, Color(BONE, light))
		_shine(base + Vector2.UP * 15, 35.0 * hot, AMBER, hot)
		_glow(base + Vector2.UP * 40, Vector2(18, 94) * pulse, Color("#ffc759", hot * 0.9))
	for i in flecks.size():
		_scatter(flecks[i], i, hero)
	for slot in mini(units.size(), MAX_EVENT_UNITS):
		var unit := units[slot]
		var t := (age - float(unit.delay)) / float(unit.airtime)
		if t < 0.0:
			continue
		var tint := _reward_tint(unit.material_id)
		if t < 1.0:
			_arc(unit, t, tint)
		else:
			_touchdown(unit, (t - 1.0) * float(unit.airtime), tint, hero)

func _scatter(mote: Dictionary, index: int, hero: Vector2) -> void:
	var progress := (age - float(mote.delay)) / (float(mote.airtime) * 1.25)
	if progress <= 0.0 or progress >= 1.0:
		return
	var head := _mote_point(mote, progress)
	if not head.is_finite():
		return
	var alpha := (1.0 - smoothstep(0.65, 1.0, progress)) * smoothstep(20.0, 48.0, head.distance_to(hero))
	if alpha < 0.02:
		return
	var tint := Color(mote.tint).lerp(AMBER, 0.64)
	var glint := pow(maxf(0.0, sin(progress * 11.0 + index * 2.4)), 3)
	var size := float(mote.width) * (3.6 if mote.broad else 2.1)
	var tail := _mote_point(mote, maxf(0.0, progress - 0.061))
	if tail.is_finite():
		draw_line(tail, head, Color(tint, 0.55 * alpha), size * 0.55, true)
	_glow(head, Vector2.ONE * (size * 4.35), Color(tint, alpha * 0.94))
	# A rotating foil edge catches the light at a different time per fragment.
	var w := Vector2.from_angle(index + progress * 4.0) * size
	var h := w.orthogonal() * 1.52
	w *= 0.45 + glint
	if mote.broad:
		draw_polygon(PackedVector2Array([head+h, head+w, head-h, head-w]),
			PackedColorArray([Color(BONE, alpha), Color("#e88428", alpha),
				Color(AMBER, alpha), Color(Color.WHITE, alpha)]))
	else:
		draw_colored_polygon(PackedVector2Array([head+h, head+w, head-h, head-w]), Color(BONE, alpha))
	if index % 4 != 1 and not _quiet:
		_shine(head, size * (1.0 + glint * 4.0), tint, alpha * glint)

func _arc(unit: Dictionary, t: float, tint: Color) -> void:
	var tip := maxf(0.0, t - 0.025)
	var tail := maxf(0.0, tip - 0.29)
	var old := _reward_point(unit, tail)
	var strength := 1.0 - smoothstep(0.84, 1.0, t)
	var steps := 8 if _density >= 0.65 else 4
	for j in range(1, steps + 1):
		var f := float(j) / steps
		var point := _reward_point(unit, lerpf(tail, tip, f))
		if old.is_finite() and point.is_finite() and point.distance_squared_to(old) > 0.01:
			draw_line(old, point, Color(tint, f * 0.30 * strength), f * 8.5, true)
			draw_line(old, point, Color(BONE, f * 0.88 * strength), f * 2.5, true)
		old = point
	if old.is_finite():
		var lift := sin(PI * t)
		_glow(old, Vector2.ONE * 29.0, Color(tint, 0.46 * lift))
		if not _quiet:
			_shine(old + Vector2(13, -16), 19.0 * pow(lift, 8.0), tint, lift)

func _touchdown(unit: Dictionary, since: float, tint: Color, hero: Vector2) -> void:
	if since > 0.48:
		return
	var point := _project(unit.landing, 6)
	if not point.is_finite():
		return
	# Near the player the magnet can already be carrying this item away.
	# Leave only a short footlight, never an empty pillar over their face.
	var clear := smoothstep(64.0, 138.0, point.distance_to(hero))
	var weight := 1.0 - smoothstep(0.02, lerpf(0.19, 0.46, clear), since)
	if weight <= 0.0:
		return
	# Flight tier and crafting quality differ, e.g. the common magic shard.
	var quality := LOOT_VISUAL.MATERIALS.quality_of(unit.material_id)
	var grade: int = LOOT_VISUAL.AURA_GRADES.get(quality, 0)
	var intensity := weight * (0.47 if _quiet else 1.0)
	_glow(point, Vector2(55, 21), Color(tint, intensity * 0.68))
	_stamp(GLINT, point, Vector2(134, 63), 0.27 + since * 1.8, Color(tint, intensity))
	if clear > 0.1 and not _quiet and since > 0.0:
		var ray := (32.0 + 24.0 * grade) * smoothstep(0.0, 0.105, since)
		var tip := point + Vector2.UP * ray
		_glow(tip.lerp(point, 0.5), Vector2(12, ray * 0.84), Color(tint, weight * clear))
		draw_line(point, tip, Color(tint, weight * clear), 2.0, true)
		_shine(tip, (11.0 + 4.0 * grade) * weight, tint, weight * clear)
	if _quiet or clear < 0.1:
		return
	for i in roundi((4.0 + grade) * _density):
		var v := Vector2.from_angle(i * 2.4 + float(unit.bearing)) * 36.0
		var phase := clampf(since * (2.5 + i * 0.1), 0.0, 1.0)
		var sparkle := point + v * phase + Vector2.UP * (4.0 * phase * (1.0 - phase)) * (10 + i * 4)
		_shine(sparkle, (4 + i) * sin(phase * PI), tint, intensity * clear)

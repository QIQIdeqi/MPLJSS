extends Node2D
## Visual layer only. The plan lists the real units consumed by Field once;
## flecks/rings never create pickups or touch the run ledger.
const BONE := Color("#fff0cc")
const AMBER := Color("#edb766")
const INK := Color("#3f3228")
const CORNERS := 26
const TAIL_SECONDS := 0.060

var field: Node2D
var center := Vector2.ZERO
var units: Array[Dictionary] = []
var flecks: Array[Dictionary] = []
var age := 0.0
var duration := 0.0
var _active := false
var _fountain_tint := AMBER

## This uses isolated RNG, preserving both the encounter deck and enemy loot RNG.
static func plan_rewards(origin: Vector2, material_ids: Array[String], seed: int) -> Array[Dictionary]:
	var random := RandomNumberGenerator.new()
	random.seed = seed
	var base_angle := random.randf_range(0.0, TAU)
	var planned: Array[Dictionary] = []
	for i in material_ids.size():
		var angle := base_angle + float(i) * TAU / maxf(3.0, float(material_ids.size()))
		angle += random.randf_range(-0.14, 0.14)
		var radius := random.randf_range(68.0, 80.0) + float(i) * 12.0
		var launch_delay := 0.045 + float(i) * 0.135
		var airtime := 0.60 + float(i) * 0.055
		var peak := 80.0 + float(i) * 20.0
		planned.append({"material_id": material_ids[i], "landing": origin + Vector2.from_angle(angle) * radius,
			"delay": launch_delay, "airtime": airtime, "peak_height": peak, "bearing": angle})
	return planned

func _ready() -> void:
	name = "WorldEventLootFountain"
	z_index = 7
	process_priority = 21
	set_process(false)
	hide()

## Start one reward fountain. Runtime advances it only on playable field ticks
## so visual landings and real uncollectable-to-collectable transitions agree.
func play(origin: Vector2, rewards: Array[Dictionary], seed: int) -> void:
	center = origin
	units = rewards.duplicate(true)
	_fountain_tint = _reward_tint(String(units.back().material_id)) if not units.is_empty() else AMBER
	flecks.clear()
	age = 0.0
	duration = 1.21
	var random := RandomNumberGenerator.new()
	random.seed = seed ^ 0x3C504B
	# A broad trophy burst plus thin material-tinted streamers from each unit.
	# Cosmetic fragments are deliberately smaller and shaped differently than loot.
	var base := random.randf_range(0.0, TAU)
	for i in 22:
		var angle := base + TAU * float(i) / 22.0 + random.randf_range(-0.13, 0.13)
		var tint := BONE.lerp(_fountain_tint, random.randf_range(0.14, 0.84))
		_add_fleck(random, angle, random.randf_range(26.0, 120.0), i % 7 * 0.036,
			random.randf_range(0.38, 0.77), random.randf_range(30.0, 129.0), tint, i % 4 == 0)
	for reward: Dictionary in units:
		var tint := _reward_tint(String(reward.material_id))
		duration = maxf(duration, float(reward.delay) + float(reward.airtime) + 0.36)
		for i in 4:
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
		var elevated: Vector3 = world.world_at(at) + Vector3.UP * (height * world.UNITS_PER_PIXEL)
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
	if age < 0.56:
		_ground_wave(center, age / 0.56)
	if age < 0.47:
		_launch_flash()
	for mote: Dictionary in flecks:
		_draw_fleck(mote)
	for unit: Dictionary in units:
		_draw_reward_trace(unit)
		var touchdown := age - (float(unit.delay) + float(unit.airtime))
		if touchdown >= 0.0 and touchdown <= 0.32:
			_landing_mark(unit.landing, touchdown / 0.32, _reward_tint(String(unit.material_id)), float(unit.bearing))

func _ground_wave(at: Vector2, ratio: float) -> void:
	var path := PackedVector2Array()
	var radius := 9.0 + 56.0 * (1.0 - pow(1.0 - ratio, 2.0))
	for i in range(CORNERS + 1):
		var vertex := _project(at + Vector2.from_angle(TAU * float(i) / CORNERS) * radius)
		if not vertex.is_finite():
			return
		path.append(vertex)
	var strength := pow(1.0 - ratio, 1.18)
	draw_polyline(path, Color(INK.lerp(_fountain_tint, 0.13), strength * 0.85), 4.8, true)
	draw_polyline(path, Color(_fountain_tint, strength * 0.91), 2.15, true)

func _launch_flash() -> void:
	var phase := minf(1.0, age / 0.47)
	var root := _project(center, 3.0)
	var tip := _project(center, 15.0 + 91.0 * smoothstep(0.0, 0.44, phase))
	if not root.is_finite() or not tip.is_finite() or root.is_equal_approx(tip):
		return
	var opacity := (0.66 + 0.34 * smoothstep(0.0, 0.12, phase)) * (1.0 - smoothstep(0.36, 1.0, phase))
	var across := (tip - root).normalized().orthogonal()
	# The tall foil kite is local to the event column. Its umber cut edge
	# keeps the launch legible on the yellow paths without brightening the scene.
	var foil := PackedVector2Array([root - across * 14.0, tip - across * 3.5,
		tip + across * 3.5, root + across * 14.0])
	draw_colored_polygon(foil, Color(_fountain_tint, 0.50 * opacity))
	foil.append(foil[0])
	draw_polyline(foil, Color(INK, opacity * 0.56), 1.9, true)
	draw_line(root, tip, Color(BONE, 0.94 * opacity), 4.45, true)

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
	var length := 0.43
	var tip := clampf(t - 0.025, 0.0, 1.0)
	var tail := maxf(0.0, tip - length)
	var strength := 1.0 - smoothstep(0.89, 1.10, t)
	var tint := _reward_tint(String(unit.material_id))
	var old := _reward_point(unit, tail)
	for i in range(1, 9):
		var fraction := float(i) / 8.0
		var point := _reward_point(unit, lerpf(tail, tip, fraction))
		if old.is_finite() and point.is_finite():
			draw_line(old, point, Color(INK.lerp(tint, 0.21), fraction * strength * 0.56), 5.4 * fraction + 1.1, true)
			draw_line(old, point, Color(tint, fraction * strength * 0.94), 3.8 * fraction + 0.55, true)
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

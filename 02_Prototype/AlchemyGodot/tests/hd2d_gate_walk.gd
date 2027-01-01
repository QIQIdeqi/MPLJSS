extends SceneTree
## Use an isolated user directory. -- --migration-test
## HD_FRAMES saves gameplay PNGs when a display is present. --live-sample
## additionally restores normal encounter processing and times 120 draws.
const STAGE := "res://scenes/levels/greyford_wilds.tscn"
const KEY := Vector2i(4, 0)
const GATE := preload("res://scripts/hd2d/threshold.gd")
const HERO := preload("res://scripts/lilita.gd")
const DT := 1.0 / 60.0
var field
var hero: HERO
var gate: GATE
var center: Vector2
var folder := ""
var errors := 0
var checks := 0
var shown := false
var sample := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	shown = DisplayServer.get_name() != "headless"
	sample = "--live-sample" in args
	if "--migration-test" not in args or (sample and (not shown or "--fixed-fps" in OS.get_cmdline_args())):
		push_error("Use -- --migration-test. Live timing also needs a display and no fixed FPS.")
		quit(2)
		return
	if shown:
		folder = OS.get_environment("HD_FRAMES")
		if not folder.is_empty() and (not folder.is_absolute_path()
				or DirAccess.make_dir_recursive_absolute(folder) != OK):
			push_error("HD_FRAMES must be a writable absolute folder")
			quit(2)
			return
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("GATE WALK " + label)


func _run() -> void:
	seed(26)
	var load_start := Time.get_ticks_usec()
	field = (load(STAGE) as PackedScene).instantiate()
	field.field_seed = 26
	field.save_path = "user://gate_walk_%d.cfg" % OS.get_process_id()
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	hero = field.player
	hero.set_physics_process(false)
	check(field.startup_complete, "real stage initialized")
	var chunk: Dictionary = field._load_chunk(KEY)
	field.level = 21
	hero.position = chunk.seams[Vector2i.LEFT].position + Vector2(3, 0)
	field._enter_wilds_chunk()
	check(field.boss_gates.has(KEY), "seed 26, rank 21, chamber (4,0)")
	if not field.boss_gates.has(KEY):
		_finish()
		return
	center = field.boss_gates[KEY].position
	hero.position = center + Vector2(0, 72)
	field._sync_gate_art()
	field.activate_stage()
	field.set_physics_process(false)
	hero.set_physics_process(false)
	field.update_camera(0.0)
	check(field.active_thresholds.size() == 1, "exactly one entrance")
	if field.active_thresholds.size() != 1:
		_finish()
		return
	gate = field.active_thresholds.front()
	await physics_frame
	await process_frame
	if shown:
		await RenderingServer.frame_post_draw
		check(is_instance_valid(gate.arch) and gate.arch.is_visible_in_tree(), "rendered threshold")
	print("GATE WALK startup_ms=", (Time.get_ticks_usec() - load_start) * .001,
			" path=", STAGE, " key=", KEY, " at=", center, " renderer=", DisplayServer.get_name())
	await _shot("start")
	await _walk(false)
	await _dash(0.0, 1.0, false)
	await _dash(0.0, -1.0, false)
	hero.position = center + Vector2(0, 72)
	gate.advance(.53)
	await physics_frame
	await _shot("partway")
	gate.advance(.57)
	await physics_frame
	await _walk(true)
	for side: float in [1.0, -1.0]:
		await _dash(0.0, side, true)
		for x: float in [-47.0, 47.0]:
			await _dash(x, side, false)
	if sample:
		await _live_sample()
	_finish()


func _place(x: float, side: float, span: float) -> void:
	hero.position = center + Vector2(x, side * span)
	hero.direction = Vector2.UP * side
	hero.velocity = Vector2.ZERO
	hero.locked = false
	hero.dodge = 0.0
	hero._phase_endpoint = Vector2.INF
	hero.restore_dash_stamina(0.0, [])
	field.update_camera(0.0)
	await physics_frame
	check(hero._dodge_feet_clear(hero.position), "start free at " + str(hero.position - center))


func _walk(open: bool) -> void:
	await _place(0, 1.0, 57)
	Input.action_press(&"move_up")
	var denied := false
	var radius := (hero.get_node("Feet").shape as CircleShape2D).radius
	for i in 34:
		await physics_frame
		hero._physics_process(DT)
		field.update_camera(DT)
		denied = denied or _gate_gap(radius) < 0.0
	Input.action_release(&"move_up")
	var y := hero.position.y - center.y
	check(not denied and (y < -39.0 if open else y > 14.0), "walk open=%s y=%s" % [open, y])
	await _shot("walk-through" if open else "walk-blocked")


# Measure the actual circle against each oriented rectangle. The field
# rejects a prospective phase endpoint with 0.15 px of extra clearance.
# A blocked dash falls back to ordinary move_and_slide contact instead.
func _gate_gap(radius: float) -> float:
	var nearest := INF
	for part: CollisionShape2D in gate.get_children():
		var local := part.to_local(hero.get_node("Feet").global_position)
		var half := (part.shape as RectangleShape2D).size * .5
		nearest = minf(nearest, local.distance_to(local.clamp(-half, half)) - radius)
	return nearest


func _dash(x: float, side: float, cross: bool) -> void:
	# Start outside the leaf tip, even when approaching it from behind.
	await _place(x, side, 60.0 if side < 0 else 44.0)
	var initial := hero.position
	var serial := hero.dash_use_id
	await process_frame
	var action := &"move_up" if side > 0 else &"move_down"
	Input.action_press(action)
	var space := InputEventKey.new()
	space.pressed = true
	space.keycode = KEY_SPACE
	space.physical_keycode = KEY_SPACE
	Input.parse_input_event(space)
	Input.flush_buffered_events()
	for i in 4:
		await physics_frame
		if Input.is_action_just_pressed(&"dodge"):
			break
	hero._physics_process(DT)
	Input.action_release(action)
	var release := InputEventKey.new()
	release.keycode = KEY_SPACE
	release.physical_keycode = KEY_SPACE
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	var phased := hero._phase_endpoint.is_finite()
	var feet := hero.get_node("Feet") as CollisionShape2D
	var radius := (feet.shape as CircleShape2D).radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = feet.shape
	query.collision_mask = hero.collision_mask
	query.exclude = [hero.get_rid()]
	query.margin = 0.0
	var world := hero.get_world_2d().direct_space_state
	var previous := initial
	var min_gap := INF
	var invalid_tick := -1
	for i in 14:
		if i > 0:
			await physics_frame
			hero._physics_process(DT)
			field.update_camera(DT)
		query.transform = feet.global_transform
		var gap := _gate_gap(radius)
		min_gap = minf(min_gap, gap)
		var clear := world.intersect_shape(query, 1).is_empty()
		var swept := previous == hero.position or gate.allows_sweep(previous, hero.position, radius)
		if (not clear or not swept or gap < 0.0) and invalid_tick < 0:
			invalid_tick = i
		previous = hero.position
	var delta := hero.position - center
	var label := "dash-%s-%d-%d" % ["open" if gate.door.fraction == 1.0 else "closed", int(x), int(side)]
	check(hero.dash_use_id == serial + 1 and hero.dodge == 0.0, label + " pressed and landed")
	var phase_clear := hero._dodge_feet_clear(hero.position)
	var contract := phase_clear if phased else (phase_clear or _gate_gap(radius) <= .15)
	check(invalid_tick < 0 and contract and phased == cross,
			label + " feet, continuous sweep and phase clearance, first invalid tick=%d" % invalid_tick)
	check((delta.y * side < -10) == cross, label + " correct side")
	print("GATE WALK ", label, " from=", initial - center, " to=", delta,
			" crossed=", delta.y * side < -10, " phased=", phased, " clearance_015=", phase_clear,
			" min_gap_px=", min_gap, " first_invalid_tick=", invalid_tick)
	await _shot(label)


func _shot(label: String) -> void:
	if not shown or folder.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var file := folder.path_join("player-" + label + ".png")
	var frame := root.get_texture().get_image()
	check(not frame.is_empty() and frame.save_png(file) == OK, "save " + file)
	print("GATE FRAME ", file, " player=", hero.position, " fraction=", gate.door.fraction)


func _live_sample() -> void:
	await _place(0.0, 1.0, 76.0)
	field.set_physics_process(true)
	hero.set_physics_process(true)
	for i in 30:
		await RenderingServer.frame_post_draw
	var interval: Array[int] = []
	var start := Time.get_ticks_usec()
	var previous := start
	var time_before: float = field.run_time
	for i in 120:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		interval.append(now - previous)
		previous = now
	interval.sort()
	var report := {"scene":STAGE, "engine":Engine.get_version_info().string,
			"device":RenderingServer.get_video_adapter_name(), "renderer":RenderingServer.get_current_rendering_method(),
			"resolution":str(root.size), "fps_limit":Engine.max_fps, "vsync":DisplayServer.window_get_vsync_mode(),
			"draws":interval.size(), "seconds":(previous - start) * .000001,
			"fps":120000000.0 / maxf(1.0, previous - start),
			"p50_ms":interval[59] * .001, "p95_ms":interval[113] * .001,
			"max_ms":interval[-1] * .001, "game_seconds":field.run_time - time_before,
			"enemies":field.enemies.size(), "world_position":str(hero.position)}
	check(field.run_time > time_before and not field.ended, "live encounter clock advanced during frame sample")
	print("GATE LIVE ", JSON.stringify(report))
	if not folder.is_empty():
		var stream := FileAccess.open(folder.path_join("gate-live.json"), FileAccess.WRITE)
		check(stream != null, "write timing report")
		if stream:
			stream.store_string(JSON.stringify(report, "  "))
	await _shot("encounter")


func _finish() -> void:
	current_scene = null
	field.queue_free()
	await process_frame
	await process_frame
	print("GATE WALK ", checks - errors, "/", checks, " passed")
	quit(int(errors > 0))

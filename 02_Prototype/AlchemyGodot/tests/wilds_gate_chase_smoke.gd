extends SceneTree
## --headless --fixed-fps 60 --script res://tests/wilds_gate_chase_smoke.gd -- --migration-test
## Seed 26, rank 21, chamber (4,0). Use the actual terrain, released enemy
## bodies and normal chase/line-of-sight code. No replacement physics map.
const SCENE := "res://scenes/levels/greyford_wilds.tscn"
const ENEMY := preload("res://scripts/field_enemy.gd")
const ELITE := preload("res://scripts/expedition_rebuild/event_elite_v5.gd")
const GATE := preload("res://scripts/hd2d/threshold.gd")
const KEY := Vector2i(4, 0)
const DT := 1.0 / 60.0
var field
var errors := 0
var checks := 0
var center := Vector2.ZERO
var gate: GATE


func _initialize() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("WILDS GATE " + label)


func _stage(state: Dictionary = {}) -> void:
	if is_instance_valid(field):
		field.free()
	# Load after the project's autoloads have entered the live tree.
	field = (load(SCENE) as PackedScene).instantiate()
	field.stage_active = false
	field.field_seed = 26
	field.save_path = "user://gate_chase_%d.cfg" % OS.get_process_id()
	field.incoming_run = state
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	check(field.startup_complete and field.startup_error.is_empty(), "field ready")


func _run() -> void:
	_stage()
	var chunk: Dictionary = field._load_chunk(KEY)
	field.player.position = chunk.seams[Vector2i.LEFT].position + Vector2(3, 0)
	field.level = 21
	field._physics_process(DT)
	await physics_frame
	check(field.boss_gates.has(KEY), "owner was discovered at rank 21")
	if not field.boss_gates.has(KEY):
		_finish()
		return
	center = field.boss_gates[KEY].position
	field._sync_gate_art()
	check(field.active_thresholds.size() == 1, "one threshold on first discovery")
	if field.active_thresholds.is_empty():
		_finish()
		return
	gate = field.active_thresholds.front()
	check(gate.door.fraction == 0.0 and gate.blocks_feet(center, 14.0), "discovery starts closed")
	gate.advance(.5)
	var partway := gate.door.fraction
	paused = true
	await process_frame
	await process_frame
	check(partway > 0.0 and partway < 1.0 and gate.door.fraction == partway, "pause freezes both leaves")
	paused = false
	gate.advance(.6)
	await physics_frame
	check(gate.door.fraction == 1.0 and field.lab_can_walk(center, 27.0)
			and not field.lab_can_walk(center, 33.0), "true opening, no full-pad clearance")
	# Reuse the same grid and enemy pool across the centre and both piers.
	# An ordinary actor must get within melee reach, with no penetration.
	for x: float in [0.0, -44.0, 44.0]:
		await _chase(x, false, false, false)
	for sign_x: float in [-1.0, 1.0]:
		var pier := sign_x * .57 * GATE.SCALE * GATE.PIXELS
		await _chase(pier, true, false, false)
		await _chase(pier, false, false, true)
	# Hold one opening closed, then release another during a chase. Route
	# markings must vanish before the next actor uses the cached finder.
	gate.seek(0)
	await physics_frame
	await _chase(0.0, false, false, false)
	await _chase(0.0, false, true, false)
	check(gate.door.fraction == 1.0 and field.lab_can_walk(center, 14.0), "late opening restores passage")
	var state: Dictionary = field.capture_run()
	field._retire_chunk(KEY)
	await physics_frame
	check(field.active_thresholds.is_empty() and not is_instance_valid(gate), "unload removes both leaves and piers")
	_stage(state)
	field._load_chunk(KEY)
	field._sync_gate_art()
	await physics_frame
	check(field.active_thresholds.size() == 1 and field.boss_gates.has(KEY), "one saved gate on remount")
	if field.active_thresholds.size() == 1 and field.boss_gates.has(KEY):
		gate = field.active_thresholds.front()
		check(center == field.boss_gates[KEY].position and gate.door.fraction == 1.0
				and not gate.blocks_feet(center, 14), "restore at identical open pose")
		await _chase(-44.0, false, false, false)
		await _chase(44.0, false, false, false)
	_finish()


func _chase(x: float, reverse: bool, animated: bool, wide: bool) -> void:
	var side := -1.0 if reverse else 1.0
	var start := center + Vector2(x, side * 82.0)
	var goal := center + Vector2(x, -side * 82.0)
	var label := "x=%.2f reverse=%s animated=%s wide=%s" % [x, reverse, animated, wide]
	var radius := ENEMY.FOOT_RADIUS * (ELITE.FOOTPRINT_SCALE if wide else 1.0)
	var legal: bool = field.lab_can_walk(start, radius) and field.lab_can_walk(goal, 14.0)
	check(legal, label + " legal start and target")
	if not legal:
		return
	field.player.position = goal
	var row = field.enemy_config.row_for_kind(ENEMY.Kind.SKELETON)
	var entry: Dictionary = field.add_enemy_at(row, start, 1.0, not wide, wide)
	var body: ENEMY = entry.body
	if wide:
		body.configure_event_elite(ELITE.FOOTPRINT_SCALE, ELITE.ATTACK_FACTOR)
		entry.event_foot_radius = body.footprint_radius()
	check(is_equal_approx(body.footprint_radius(), radius), label + " production foot size")
	var lateral := 0.0
	var crossed := false
	var penetration := false
	var attack_frame := 0
	for frame in range(1, 361):
		await physics_frame
		if animated and frame > 16:
			gate.advance(DT)
		var step: Vector2 = field._terrain_enemy_goal(entry, goal)
		body.advance(DT, goal, func(_amount, _direction): pass, func(_a, _b, _c, _d, _e): pass,
				1.0, step, field._step_enemy_motion.bind(entry), func(): return true)
		lateral = maxf(lateral, absf(body.position.x - start.x))
		crossed = crossed or side * (body.position.y - center.y) < 0
		penetration = penetration or gate.blocks_feet(body.position, radius - .2)
		if body.committing_attack():
			attack_frame = frame
			break
	check(not penetration, label + " no contact penetration")
	check(attack_frame > 0 and body.clear_path(goal), label + " unobstructed attack within 360 ticks")
	if not wide:
		check(crossed and body.position.distance_to(goal) <= ENEMY.RANGES[ENEMY.Kind.SKELETON] + 1.0,
				label + " crossed to melee range")
	if x != 0.0:
		check(lateral > 5.0, label + " detoured around the pier")
	print("WILDS GATE ", label, " attack_frame=", attack_frame, " lateral_px=", snappedf(lateral, .1),
			" final=", body.position - center, " radius=", radius)
	field.retire_enemy(entry)
	await physics_frame


func _finish() -> void:
	if is_instance_valid(field):
		field.free()
	print("WILDS GATE ", checks - errors, "/", checks, " passed")
	quit(int(errors > 0))

extends SceneTree
## --headless --fixed-fps 60 --script res://tests/finite_arch_chase_smoke.gd -- --migration-test
## For the historical movement control, run the same script on 2b3ca367
## with --main-baseline. The candidate cannot run in that mode.
const HOLLOW := "res://scenes/expedition_rebuild/greyford_hollows.tscn"
const REACH := "res://scenes/expedition_rebuild/greyford_reaches.tscn"
const DT := 1.0 / 60.0
# The targets occupy the narrow strip between the foot of a pier and the bank.
# Coordinates are pixels relative to the actual generated gate, never a mock map.
const CASES := [
	[3, 27, "boss_crypt", Vector2(-44, -86), Vector2(-44, 22)],
	[3, 26, "boss_crypt", Vector2(44, -86), Vector2(44, 22)],
	[3, 26, "boss_hall", Vector2(44, -86), Vector2(44, 22)],
	[4, 26, "reverse_dungeon_mill_entry", Vector2(36, 66), Vector2(30, -42)],
]
var enemy_script
var field
var controls := false
var failures := 0
var checks := 0
var chases := 0
var samples := 0
var recovered := 0


func _initialize() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	controls = "--main-baseline" in OS.get_cmdline_user_args()
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FINITE ARCH " + label)


func _run() -> void:
	enemy_script = load("res://scripts/field_enemy.gd")
	for edition: int in [3, 4]:
		for seed_value: int in [26, 27, 28]:
			field = (load(HOLLOW if edition == 3 else REACH) as PackedScene).instantiate()
			field.stage_active = false
			field._seed_prepared = true
			field.field_seed = seed_value
			field.save_path = "user://arch_chase_%d_%d_%d.cfg" % [OS.get_process_id(), edition, seed_value]
			root.add_child(field)
			current_scene = field
			field.set_physics_process(false)
			field.player.set_physics_process(false)
			await physics_frame
			var label := "V%d seed=%d" % [edition, seed_value]
			var valid: bool = field.startup_complete and field.terrain_seed == seed_value
			check(valid, label + " entered exact procedural layout")
			if controls == field.has_method("_bind_stone_posts"):
				check(false, label + " wrong checkout for requested control")
				valid = false
			if valid:
				if not controls:
					_scan(label)
				for row: Array in CASES:
					if row[0] == edition and row[1] == seed_value:
						await _chase(row, label)
			current_scene = null
			field.free()
			await physics_frame
	check(chases == CASES.size(), "all four pursuit cases ran")
	if not controls:
		check(samples > 0 and recovered > 0, "exercised displaced endpoints")
	print("FINITE_ARCH_CHASE ", "main control" if controls else "candidate",
			" checks=", checks - failures, "/", checks, " chases=", chases,
			" legal_samples=", samples, " recovered=", recovered)
	quit(int(failures > 0))


# Independent b4ea lookup. Do not remove the posts, mutate the live graph
# or use the new recovery function to decide which samples used to fail.
func _old_cell(nav: AStarGrid2D, at: Vector2) -> Vector2i:
	var pivot := Vector2i(((at - nav.offset) / nav.cell_size).round())
	var best := Vector2i(-1, -1)
	var cost := INF
	for y in range(pivot.y - 1, pivot.y + 2):
		for x in range(pivot.x - 1, pivot.x + 2):
			var cell := Vector2i(x, y)
			if nav.is_in_boundsv(cell) and not nav.is_point_solid(cell):
				var d := at.distance_squared_to(nav.get_point_position(cell))
				if d < cost:
					best = cell
					cost = d
	return best


func _scan(label: String) -> void:
	var raw: AStarGrid2D = field._gen.build_navigation(field.layout)
	var live: AStarGrid2D = field.nav
	var total := 0
	var original_misses := 0
	var exposed := 0
	var fixed := 0
	var bad := 0
	var changed := 0
	var first := Vector2.INF
	var touched := {}
	var side := roundi(live.cell_size.x)
	var half := side >> 1
	var space = field.v3_space
	check(field._stone_posts.size() == field.layout.gates.size() * 2, label + " all stone piers present")
	for box: Rect2 in field._stone_posts:
		check(not field.lab_can_walk(box.get_center(), 9.0), label + " physical pier remains solid")
		var center: Vector2i = space.point_cell(box.get_center())
		for y in range(center.y - 3, center.y + 4):
			for x in range(center.x - 3, center.x + 4):
				touched[Vector2i(x, y)] = true
	# Existence of a 3x3 candidate is constant throughout a 24 px cell.
	# Visit all open cells on both maps. Sample all legal integer pixels in
	# every newly exposed cell, 2 px around posts, 12 px elsewhere.
	for y in live.region.size.y:
		for x in live.region.size.x:
			if not space.is_open(x, y):
				continue
			var cell := Vector2i(x, y)
			var center := live.get_point_position(cell)
			var had_endpoint := _old_cell(raw, center).x >= 0
			var lost := had_endpoint and _old_cell(live, center).x < 0
			var stride := 1 if lost else (2 if touched.has(cell) else half)
			for dy in range(-half, half, stride):
				for dx in range(-half, half, stride):
					var point := center + Vector2(dx, dy)
					if not field.lab_can_walk(point, 14.0):
						continue
					total += 1
					var actual: Vector2i = field._gen._route_cell(live, point)
					if not had_endpoint:
						original_misses += 1
						changed += int(actual.x >= 0)
						continue
					if not lost:
						changed += int(actual != _old_cell(live, point))
						continue
					exposed += 1
					if actual.x < 0 or live.is_point_solid(actual) or not field._can_join_arch(point, actual):
						bad += 1
						if not first.is_finite():
							first = point
					else:
						fixed += 1
	samples += total
	recovered += fixed
	print("ARCH_ENDPOINTS ", label, " legal=", total, " original_misses=", original_misses,
			" b4ea_extra=", exposed, " fixed=", fixed, " remaining=", bad,
			" other_changes=", changed, " first_bad=", first)
	check(total > 0 and bad == 0 and fixed == exposed, label + " no new unreachable legal target")
	check(changed == 0, label + " preserves all other endpoints and baseline exclusions")
	# Normal world navigation still cannot substitute a route for a portal.
	var gate: Dictionary = field.layout.gates.front()
	check(field._gen.find_path(live, gate.position, gate.arrival).is_empty(), label + " no cross-section shortcut")


func _chase(row: Array, prefix: String) -> void:
	var gate: Dictionary = {}
	for member: Dictionary in field.layout.gates:
		if member.id == row[2]:
			gate = member
			break
	var label := prefix + " " + str(row[2]) + " " + str(row[4])
	check(not gate.is_empty(), label + " gate exists")
	if gate.is_empty():
		return
	var start: Vector2 = gate.position + row[3]
	var target: Vector2 = gate.position + row[4]
	var legal: bool = field.lab_can_walk(start, enemy_script.FOOT_RADIUS) and field.lab_can_walk(target, 14.0)
	check(legal, label + " legal starts and goals")
	if not legal:
		return
	var previous := _old_cell(field.nav, target)
	if not controls:
		check(previous.x < 0, label + " b4ea originally lost this target")
		var route: PackedVector2Array = field._gen.find_path(field.nav, start, target)
		check(not route.is_empty(), label + " target connects to the attacker's component")
	field.player.position = target
	field.path_cache.clear()
	var enemy_row = field.enemy_config.row_for_kind(enemy_script.Kind.SKELETON)
	var entry: Dictionary = field.add_enemy_at(enemy_row, start, 1.0, true)
	check(not entry.is_empty(), label + " spawned skeleton")
	if entry.is_empty():
		return
	var body = entry.body
	await physics_frame
	check(body.clear_path(target) == controls, label + " initial line of sight follows real geometry")
	var attack := 0
	var lateral := 0.0
	var overlap := false
	var crossed := false
	for tick in range(1, 361):
		await physics_frame
		field.run_time += DT
		var before: Vector2 = body.position
		var step: Vector2 = field._terrain_enemy_goal(entry, target)
		body.advance(DT, target, func(_amount, _direction): pass, func(_a, _b, _c, _d, _e): pass,
				1.0, step, field._step_enemy_motion.bind(entry), func(): return true)
		lateral = maxf(lateral, absf(body.position.x - start.x))
		overlap = overlap or not field.lab_can_walk(body.position, body.footprint_radius() - .1)
		if not controls:
			crossed = crossed or not field._stone_path_clear(before, body.position, body.footprint_radius() - .1)
		if body.committing_attack():
			attack = tick
			break
	chases += 1
	check(attack > 0 and body.clear_path(target) and body.position.distance_to(target) <= enemy_script.RANGES[enemy_script.Kind.SKELETON] + 1.0,
			label + " unobstructed melee within 360 ticks")
	check(not overlap and not crossed, label + " no wall or post penetration")
	if not controls:
		check(lateral > 5.0, label + " real detour")
	print("ARCH_CHASE ", label, " start=", start, " target=", target, " old_cell=", previous,
			" attack_frame=", attack, " lateral_px=", snappedf(lateral, .1), " end=", body.position)
	field.retire_enemy(entry)
	await physics_frame

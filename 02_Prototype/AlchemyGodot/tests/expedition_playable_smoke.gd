extends SceneTree
## Uses the real field scene with input, monsters, physics walls and boss scripts.
## Optional --expedition-captures=/tmp/folder captures the live renderer.

const STAGE := "res://scenes/expedition_lab/greyford_expedition.tscn"
const GRAPH := preload("res://scripts/expedition_lab/topology.gd")
const DROPS := preload("res://data/materials/drop_table.gd")
var checks := 0
var errors := 0
var capture_dir := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--expedition-captures="):
			capture_dir = arg.get_slice("=", 1)
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	var field = (load(STAGE) as PackedScene).instantiate()
	root.add_child(field)
	current_scene = field
	await _frames(4)
	_check(field.startup_complete and field.combat and field.stage_active and not field.level_id in [&"greyford_01", &"greyford_01_boss"], "Actual isolated scene starts")
	_check(field.layout.areas.size() == 11 and field.layout.gates.size() == 6, "Eight ground regions and three logical arena pairs")
	_check(field.profile_path().is_empty(), "Cannot write production profile")
	var entry: Dictionary = field.area_index.entry
	var entry_edge: Dictionary = {}
	for road: Dictionary in field.layout.roads:
		if road.a == "entry" or road.b == "entry":
			entry_edge = road
			break
	var next_id := String(entry_edge.b if entry_edge.a == "entry" else entry_edge.a)
	var next_area: Dictionary = field.area_index[next_id]
	var path := GRAPH.find_path(field.nav, field.player.position, next_area.center)
	_check(path.size() > 2, "Named region route found")
	var saw_warning := false
	var saw_enemy := false
	for i in 95:
		await physics_frame
		saw_warning = saw_warning or not field.encounter.warning_points.is_empty()
		saw_enemy = saw_enemy or not field.enemies.is_empty()
	_check(saw_warning and saw_enemy, "Live encounter warns, then spawns existing enemies")
	await _capture("01-field")
	var saw_live_damage := false
	for i in 180:
		await physics_frame
		if field.skill_alchemy_open():
			field.skill_alchemy_panel.close_immediately()
		saw_live_damage = saw_live_damage or field.kills > 0 or field.enemies.any(func(e: Dictionary) -> bool: return e.hp < e.max_hp)
		if saw_live_damage:
			break
	_check(saw_live_damage, "Production skill or normal bolt actually damages an expedition enemy")
	# First region traversal uses ordinary WASD movement, not portal/teleport.
	var visited_road := false
	for waypoint in path:
		if field.player.position.distance_to(waypoint) < 18.0:
			continue
		var reached := await _walk(field, waypoint)
		visited_road = visited_road or (entry_edge.rect as Rect2).has_point(field.player.position)
		if not reached:
			break
	_check(visited_road and field.current_area == next_id and field.discovered.has(next_id), "WASD crosses one continuous physical road and records the next region")
	# Validate physics wall, not just query geometry.
	field.enemies.clear()
	var rect: Rect2 = entry.rect
	field.player.position = Vector2(rect.position.x + 47.0, entry.center.y + 152.0)
	await _frames(2)
	Input.action_press("move_left")
	for i in 36:
		await physics_frame
	Input.action_release("move_left")
	_check(field.player.position.x >= rect.position.x + 3.0 and field.player.position.x < rect.position.x + 42.0,
		"WASD cannot cross the corridor region's solid boundary")
	_check(not field._valid_dodge_destination(field.player.position, field.player.position - Vector2(68, 0)), "Dash cannot escape playable topology")
	var routes := {}
	for gate: Dictionary in field.layout.gates:
		routes[gate.id] = gate
	var styles := {}
	var persistent_kills: int = field.kills
	var original_runtime: SkillRuntime = field.alchemy_system.skills.runtime_for(&"sk_thunder_salt")
	for gate: Dictionary in field.layout.gates:
		if gate.kind != "boss":
			continue
		field.player.position = gate.position + Vector2(10, 6)
		field.hp = 76.0
		await _frames(3)
		_key(KEY_F)
		await _frames(4)
		_check(field.current_area == String(gate.target) and field.boss != null and field.arena_gate.id == gate.id, "F enters correct isolated Boss pocket " + gate.id)
		if not is_instance_valid(field.boss):
			continue
		styles[field.boss.boss_style] = true
		_check(field.boss.body.position.distance_to(field.player.position) > 120.0 and field.boss.travel_bounds.has_point(field.boss.body.position), "Boss stands inside its own arena away from arrival")
		if styles.size() == 1:
			for i in 187:
				await physics_frame
			_check(field.boss.preparation == 0.0 and field.boss.attack_token >= 1, "Existing Boss AI advances on actual physics ticks")
			await _capture("02-boss")
		# Fast finish to exercise portal lifecycle without asserting player's skill.
		var boss_entry: Dictionary = field.boss.entry
		var units_before: int = field.material_drops.size() + field.run_manager.ledger.total()
		_check(field.damage_enemy(boss_entry, 99999.0) > 0.0, "Existing damage pipeline defeats arena Boss")
		_check(field.damage_enemy(boss_entry, 99999.0) == 0.0, "second hit cannot claim the defeated pocket Boss")
		for i in 70:
			await physics_frame
			if field.boss == null:
				break
		_check(field.boss == null and field.cleared_bosses.has(String(gate.id)) and not field.ended, "Clearing a pocket does not terminate the topology test")
		if DROPS.TEST_ALL_MATERIALS:
			_check(field.material_drops.size() + field.run_manager.ledger.total() == units_before + 1,
				"clearing this pocket Boss adds a single test material")
		var back: Dictionary = routes[gate.pair_id]
		field.player.position = back.position
		await _frames(2)
		_key(KEY_F)
		await _frames(3)
		_check(field.current_area == String(gate.area) and field.player.position.distance_to(back.arrival) < 30.0,
			"Paired gate returns to its own anchor; other regions remain reachable")
	_check(styles.size() == 3 and field.kills >= persistent_kills + 3 and field.alchemy_system.skills.runtime_for(&"sk_thunder_salt") == original_runtime,
		"Three existing boss styles, shared field skills and progress")
	_key(KEY_M)
	await _frames(3)
	_check(field.topology_ui.atlas and field.world_controls_blocked(), "M shows a frozen full topology map")
	await _capture("03-atlas")
	_key(KEY_M)
	await _frames(3)
	_check(not field.topology_ui.atlas, "M closes atlas")
	var old_seed: int = field.field_seed
	var old_variant: String = field.layout.variant
	_key(KEY_F7)
	await _frames(10)
	field = current_scene
	_check(field.field_seed == old_seed + 1 and field.layout.variant != old_variant and field.cleared_bosses.is_empty(),
		"F7 re-rolls topology only on a fresh expedition")
	_key(KEY_M)
	await _frames(3)
	await _capture("04-atlas-new-seed")
	print("expedition_playable_smoke: %d/%d checks" % [checks-errors, checks])
	quit(0 if errors == 0 else 1)

func _walk(field: Node2D, goal: Vector2) -> bool:
	for i in 35:
		if field.skill_alchemy_open():
			field.skill_alchemy_panel.close_immediately()
		if field.hp < 45.0:
			field.hp = 76.0
		var diff: Vector2 = goal - field.player.position
		if diff.length() < 12.0:
			_release()
			return true
		_release()
		if absf(diff.x) >= 7.0:
			Input.action_press("move_right" if diff.x > 0.0 else "move_left")
		if absf(diff.y) >= 7.0:
			Input.action_press("move_down" if diff.y > 0.0 else "move_up")
		await physics_frame
	_release()
	return false

func _release() -> void:
	for action in ["move_right", "move_left", "move_up", "move_down"]:
		Input.action_release(action)

func _key(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.keycode = code
		key.pressed = down
		root.push_input(key)

func _frames(count: int) -> void:
	for i in count:
		await physics_frame

func _capture(file: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(capture_dir)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(capture_dir.path_join(file + ".png"))

func _check(ok: bool, name_: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(name_)

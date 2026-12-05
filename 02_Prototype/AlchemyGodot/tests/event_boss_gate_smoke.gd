extends SceneTree
const PROGRESS := preload("res://scripts/world_events/gate_progress.gd")
const FIXTURE := preload("res://tests/event_gate_fixture.gd")
const TYPES := preload("res://scripts/world_events/catalog.gd")
const CATALOG := preload("res://levels/catalog.tres")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, copy: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("EVENT_GATE_FAIL ", copy)

func action() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	return event

func field_for(seed: int, checkpoint := {}) -> Node2D:
	var field := (load(CATALOG.find_level(&"greyford_01").scene_path) as PackedScene).instantiate()
	field.field_seed = seed
	field.incoming_run = checkpoint
	field.stage_active = false
	field.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(field)
	current_scene = field
	field.stage_active = true
	field.until_spawn = 999.0
	for mob in field.enemies:
		mob.body.queue_free()
	field.enemies.clear()
	return field

func probability() -> int:
	var distribution := [0, 0, 0, 0, 0, 0]
	var late_seed := -1
	for seed in 2500:
		var logic := PROGRESS.new()
		logic.setup(seed, &"greyford_01")
		for n in range(1, 6):
			if logic.complete(Vector2i(n, 0), Vector2(n * 1700, 700)):
				distribution[n] += 1
				if n == 5 and late_seed < 0:
					late_seed = seed
				break
	expect(PROGRESS.ODDS == [0, 0, 20, 45, 75, 100], "balanced curve matches design")
	expect(distribution[1] == 0 and distribution.reduce(func(a: int, b: int) -> int: return a + b, 0) == 2500,
		"all seeded runs open on successes 2 through 5, not before or later")
	for n in range(2, 6):
		expect(distribution[n] > 0, "possible to open on completion %d" % n)
	print("EVENT_GATE_DISTRIBUTION ", distribution)
	return late_seed

func interact_event(field: Node2D, center: Vector2, result: bool) -> void:
	var live = field.world_events
	field.player.position = center
	live.offer(center)
	live.kind = TYPES.Kind.INTERACT
	field._unhandled_input(action())
	expect(live.state == live.State.ACTIVE, "a real F starts the encounter")
	if not result:
		live.finish(false, "fixture failure")
		return
	for point: Vector2 in live.targets:
		field.player.position = point
		field._unhandled_input(action())
	expect(live.state == live.State.RESULT, "all three interactions complete the encounter")

func run() -> void:
	var seed := probability()
	if not OS.get_cmdline_user_args().has("--migration-test") or seed < 0:
		quit(1)
		return
	var field := field_for(seed)
	expect(field.startup_complete, "production Greyford initializes")
	field.run_time = 3600.0
	field._physics_process(0.0)
	expect(not field.portal_ready and field.boss_gate_progress.completed.is_empty(), "combat time alone cannot open the gate")
	expect(field.field_events.points.size() == 1 and field.field_events.points.has(field.FIELD_EVENTS.QUICK_POINT), "only quick alchemy replaced old branch runtime")
	var failed := FIXTURE.clear_center(field, Vector2i(0, 1))
	if not failed.is_finite():
		failed = FIXTURE.clear_center(field, Vector2i(-1, 0))
	expect(failed.is_finite(), "fixture finds a site for failed encounter")
	if not failed.is_finite():
		quit(1)
		return
	interact_event(field, failed, false)
	expect(field.boss_gate_progress.completed.is_empty() and not field.portal_ready, "failed event contributes nothing")
	var at := Vector2.ZERO
	var x := 0
	for n in range(1, 6):
		at = Vector2.INF
		while not at.is_finite() and x < 20:
			x += 1
			at = FIXTURE.clear_center(field, Vector2i(x, 0))
		expect(at.is_finite(), "placement is a valid production chunk site")
		if not at.is_finite():
			quit(1)
			return
		interact_event(field, at, true)
		expect(field.portal_ready == (n == 5), "seeded first four fails then fifth guaranteed")
		if n < 5:
			expect(not field.on_world_event_completed(field.chunk_at(at), at) and field.boss_gate_progress.completed.size() == n,
				"duplicate success cannot advance or reroll")
		if n == 3:
			var saved: Dictionary = field.quick_alchemy.checkpoint()
			field.free()
			await process_frame
			field = field_for(seed, saved)
			expect(field.boss_gate_progress.completed.size() == 3 and not field.portal_ready,
				"quick alchemy checkpoint restores hidden progress without reroll")
			expect(field.world_events.used.size() == 4, "checkpoint retains completed and failed chunks")
	expect(field.portal_position.is_equal_approx(at) and Vector2(field.portal.position).is_equal_approx(at)
		and not field.stage_is_boss, "gate uses fifth event center and keeps the player in the field")
	var extra := FIXTURE.clear_center(field, Vector2i(x + 1, 1))
	expect(not field.on_world_event_completed(field.chunk_at(extra), extra) and field.portal_position == at,
		"later successes do not move or duplicate the gate")
	var resume: Dictionary = field.quick_alchemy.checkpoint()
	field.free()
	await process_frame
	field = field_for(seed, resume)
	expect(field.portal_ready and field.portal_position == at and field.boss_gate_progress.completed.size() == 5,
		"restoring an open gate keeps its original world position")
	field.player.position = at + Vector2(6000, 2000)
	field.stream_field()
	expect(field.portal_ready and field.portal.position == at and not field.can_interact_with_boss_gate(),
		"leaving the entire streamed area does not move or erase the gate")
	field.player.position = at + Vector2(59,0)
	field.stream_field()
	field._unhandled_input(action())
	expect(field.portal_dialog.visible, "after returning near the same gate F opens the confirmation")
	field.portal_dialog.hide()
	expect(not field.stage_is_boss and field.portal_ready, "cancel does not consume gate")
	field._unhandled_input(action())
	field.portal_dialog.get_ok_button().pressed.emit()
	expect(current_scene != field and current_scene.stage_is_boss and current_scene.world_events == null,
		"confirmed voluntary entry swaps to the existing Boss scene")
	if is_instance_valid(current_scene):
		current_scene.free()
	await process_frame
	print("EVENT_GATE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

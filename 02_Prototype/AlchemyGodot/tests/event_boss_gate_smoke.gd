extends SceneTree
const PLACEMENT := preload("res://scripts/world_events/placement.gd")
const PROGRESS := preload("res://scripts/world_events/gate_progress.gd")
const FIXTURE := preload("res://tests/event_gate_fixture.gd")
const TYPES := preload("res://scripts/world_events/catalog.gd")
const POINTER := preload("res://ui/story_ui/quest_direction.gd")
const LEGACY := preload("res://tests/legacy_battle_fixture.gd")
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
	var field := LEGACY.make_legacy()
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
	expect(live.state == live.State.ACTIVE and live.interaction.is_empty(), "a real F starts the encounter immediately")
	if not result:
		live.finish(false, "fixture failure")
		return
	for point: Vector2 in live.targets:
		field.player.position = point
		field._unhandled_input(action())
		live.tick(live.INTERACTION_SECONDS)
	expect(live.state == live.State.RESULT, "all three interactions complete the encounter")

func run() -> void:
	var seed := probability()
	if not OS.get_cmdline_user_args().has("--migration-test") or seed < 0:
		quit(1)
		return
	var field := field_for(seed)
	expect(field.startup_complete, "production Greyford initializes")
	field.run_time = 899.0 # Still on the field, before the 15-minute extraction.
	field._physics_process(0.0)
	expect(not field.portal_ready and field.boss_gate_progress.completed.is_empty(), "combat time alone cannot open the gate")
	expect(field.field_events.points.size() == 1 and field.field_events.points.has(field.FIELD_EVENTS.QUICK_POINT), "only quick alchemy replaced old branch runtime")
	var failed := FIXTURE.clear_center(field, Vector2i(0, 1), PLACEMENT.INTERACT_ARENA)
	if not failed.is_finite():
		failed = FIXTURE.clear_center(field, Vector2i(-1, 0), PLACEMENT.INTERACT_ARENA)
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
			at = FIXTURE.clear_center(field, Vector2i(x, 0), PLACEMENT.INTERACT_ARENA)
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
	var hud: Control = field.boss_gate_hud
	field.player.position = at + Vector2(91, 0)
	field.update_camera(0.0)
	if is_instance_valid(field.hd_view):
		field.hd_view.world_view.update_view(0.0)
	hud._process(0.0)
	expect(hud.prompt.visible and hud.prompt.text == "挑战 Boss" and not field.can_interact_with_boss_gate(),
		"door text shows on screen outside interaction distance")
	expect(not hud.orbit.visible, "a gate in the central half hides only the orbit arrow")
	var combat_hud := field.get_node("Interface/CombatHUD")
	var map_size: Vector2 = combat_hud.minimap.size
	combat_hud.map_bounds = Rect2(at - Vector2(640, 360), Vector2(1280, 720))
	var gate_pin: Dictionary = combat_hud.boss_gate_minimap_marker()
	expect(not gate_pin.is_empty() and not gate_pin.pinned and gate_pin.target.is_equal_approx(map_size * 0.5)
		and gate_pin.displaced, "near player keeps badge visible with a tether to the actual location")
	field._unhandled_input(action())
	expect(not field.portal_dialog.visible, "faraway prompt does not enable remote entry")
	expect(hud.arrival.visible and field.boss_gate_reveal_age == 0.0
		and field.level_camera_shake().length() > 18.0, "actual event opening kicks camera and fullscreen wash")
	paused = true
	hud._process(0.0)
	expect(not hud.arrival.visible and not hud.prompt.visible and field.level_camera_shake() == Vector2.ZERO,
		"pause hides arrival and reticle without taking over the menu")
	paused = false
	field.boss_gate_reveal_age = 0.81
	hud._process(0.0)
	expect(hud.arrival.visible and field.level_camera_shake() == Vector2.ZERO, "shake settles before the finish of the reveal")
	field.boss_gate_reveal_age = field.BOSS_GATE_REVEAL_SECONDS
	hud._process(0.0)
	expect(not hud.arrival.visible and hud.prompt.visible, "wash ends without fading out the guidance")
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
	field.update_camera(0.0)
	if is_instance_valid(field.hd_view):
		field.hd_view.world_view.update_view(0.0)
	hud = field.boss_gate_hud
	hud._process(0.0)
	expect(hud.prompt.visible and hud.door_marker.is_finite() and hud.prompt.text == "挑战 Boss",
		"restored gate stays labeled and directional even well out of view")
	expect(not hud.arrival.visible and field.level_camera_shake() == Vector2.ZERO, "restoring an already open gate does not replay the entrance")
	expect(hud.orbit.visible, "walking far away makes the portal arrow return")
	var player_point: Vector2 = field.player.position
	var center: Vector2 = hud.project_point(player_point, 0.43)
	var same_heading: Vector2 = Vector2.from_angle(hud.orbit._arrow_angle)
	var quest := POINTER.new()
	field.get_node("Interface").add_child(quest)
	quest.present(center, center + same_heading, 1.0, POINTER.lane_radius(POINTER.Lane.QUEST))
	expect(quest.visible and hud.orbit.visible and quest._arrow_point.distance_to(hud.orbit._arrow_point) > 29.0,
		"independent arrow types never overwrite each other, even on identical headings")
	expect(center.direction_to(hud.orbit._arrow_point).dot(same_heading) > 0.99,
		"pointer tip and position follow the outward radial heading")
	quest.free()
	combat_hud = field.get_node("Interface/CombatHUD")
	combat_hud.map_bounds = Rect2(player_point - Vector2(640, 360), Vector2(1280, 720))
	gate_pin = combat_hud.boss_gate_minimap_marker()
	expect(not gate_pin.is_empty() and gate_pin.pinned and gate_pin.heading.dot(player_point.direction_to(at)) > 0.98,
		"gate outside minimap keeps a persistent directional boundary marker")
	expect(field.portal_ready and field.portal.position == at and not field.can_interact_with_boss_gate(),
		"leaving the entire streamed area does not move or erase the gate")
	field.player.position = at + Vector2(59,0)
	field.stream_field()
	field.update_camera(0.0)
	field.camera.force_update_scroll()
	if is_instance_valid(field.hd_view):
		field.hd_view.world_view.update_view(0.0)
	hud._process(0.0)
	expect(hud.guide.button.visible and hud.guide.button.key_view.text == "F" and hud.guide.button.action_text == "挑战 Boss",
		"in range shows the shared interaction key and label")
	hud.guide.button.pressed.emit()
	expect(field.portal_dialog.visible, "the shared button opens the same in-range confirmation")
	field.portal_dialog.hide()
	expect(not field.stage_is_boss and field.portal_ready, "cancel does not consume gate")
	field._unhandled_input(action())
	field.portal_dialog.get_ok_button().pressed.emit()
	var arena := current_scene as Node2D
	expect(arena != field and arena.stage_is_boss and arena.world_events == null,
		"confirmed voluntary entry swaps to the existing Boss scene")
	if arena != field and arena.stage_is_boss:
		arena.set_physics_process(false)
		arena.player.set_physics_process(false)
		arena.finish(true)
		expect(arena.victory_return_gate and not arena.victory_summary_open(),
			"late exit gate appears without opening its modal")
		arena.player.position = arena.portal_position + Vector2(-40, 20)
		arena.update_camera(0.0)
		arena.camera.force_update_scroll()
		if is_instance_valid(arena.hd_view):
			arena.hd_view.world_view.update_view(0.0)
		hud = arena.boss_gate_hud
		hud._process(0.0)
		expect(hud.guide.button.visible and hud.guide.button.action_text == "返回村庄",
			"victory portal takes the same button with a return action, never the Boss-entry copy")
		hud.guide.button.pressed.emit()
		expect(arena.victory_summary_open(), "shared victory portal action opens the summary")
		arena.battle_summary.cancel_requested.emit()
		expect(not arena.victory_summary_open() and arena.victory_return_gate, "cancel restores the late portal")
	if is_instance_valid(current_scene):
		current_scene.free()
	await process_frame
	print("EVENT_GATE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

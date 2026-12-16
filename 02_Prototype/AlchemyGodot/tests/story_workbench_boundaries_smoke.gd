extends SceneTree
## Integration of the authored queues with real field scene transitions.
## Run: godot --headless --path . --script res://tests/story_workbench_boundaries_smoke.gd

const PLAN = preload("res://scripts/story_workbench/plan.gd")
const RUNTIME = preload("res://scripts/story_workbench/quest_runtime.gd")
const PROFILE = preload("res://scripts/run/profile_store.gd")
const SAMPLE := "res://picture_books/demo/sample.tres"
const TOWN := &"village_greyford"
const FIELD := &"greyford_01"
const BOSS := &"greyford_01_boss"

var _plan: PLAN
var _directory := ""
var _path := ""
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> bool:
	_checks += 1
	if ok:
		print("PASS ", message)
	else:
		_failures += 1
		push_error("FAIL " + message)
	return ok


func _action() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	return event


func _clip(id: String, boundary: String) -> Dictionary:
	return {"uid": id, "kind": "enqueue_book", "id": id, "boundary": boundary}


func _build_plan() -> PLAN:
	var plan := PLAN.new()
	for id in ["pre_a", "pre_b", "pre_next", "post_a", "post_b", "post_clear", "post_return"]:
		# The actual overlay plays a checked-in book. IDs are distinct so each
		# frozen head and persisted FIFO position can be asserted independently.
		plan.books[id] = SAMPLE
	plan.npcs = [{"id": "tutorial_qa", "name": "验收对象", "availability": "resident"}]
	plan.avgs = [{"id": "tutorial_gate", "steps": [
		{"id": "V01", "npc_id": "tutorial_qa", "speakers": ["验收对象"], "lines": ["开场"]},
		{"id": "V02", "npc_id": "tutorial_qa", "speakers": ["验收对象"], "lines": ["开雾门"],
			"after_actions": [_clip("pre_a", "pre"), _clip("post_a", "post")]},
	]}]
	plan.chapters = [{"id": "boundary_qa", "steps": [
		{"id": "tutorial", "actions": [{"kind": "start_avg", "id": "tutorial_gate"}]},
		{"id": "setup", "when": {"kind": "immediate"}, "actions": [_clip("pre_b", "pre"), _clip("post_b", "post")]},
		{"id": "departure", "when": {"kind": "departure", "id": String(FIELD)},
			"actions": [_clip("pre_next", "pre")]},
		{"id": "boss_clear", "when": {"kind": "level_clear", "id": String(BOSS)},
			"actions": [_clip("post_clear", "post")]},
		{"id": "return", "when": {"kind": "return", "id": String(BOSS)},
			"actions": [_clip("post_return", "post")]},
	]}]
	return plan


func _durable_state() -> RUNTIME:
	var data := ConfigFile.new()
	_check(PROFILE.load_save(data, _path) == OK, "read isolated profile from disk")
	var state := RUNTIME.new()
	state.setup(_plan, data)
	return state


func _queue(side: String, expected: Array, message: String) -> void:
	var ids := _durable_state().queue_snapshot(side).map(func(row: Dictionary) -> String: return row.book_id)
	_check(ids == expected, "%s: %s" % [message, ids])


func _overlay(host: Node) -> Node:
	if not is_instance_valid(host):
		return null
	var layer := host.get_node_or_null("StoryQueueOverlay")
	return layer.get_child(0) if layer != null and layer.get_child_count() != 0 else null


func _finish_book(host: Node, label: String) -> bool:
	var actual := _overlay(host)
	if not _check(actual != null, label + " mounts actual picture-book player"):
		return false
	_check(actual.book != null and actual.book.resource_path == SAMPLE and actual.player.is_playing,
		label + " is playing the selected real book")
	actual.player.fade_out_and_finish()
	actual.player._process(actual.player.BOOK_FADE_OUT)
	_check(actual.player.book_black.visible and actual.player.book_black.modulate.a == 1.0,
		label + " reaches pure black before releasing gameplay")
	for _attempt in 8:
		await process_frame
		if not is_instance_valid(host) or current_scene != host or _overlay(host) != actual:
			return true
	return _check(false, label + " failed to settle and advance the frozen batch")


func _quiesce_field() -> void:
	current_scene.set_physics_process(false)
	current_scene.player.set_physics_process(false)


func _starts_at(id: StringName, label: String) -> bool:
	var field := current_scene
	if not _check(field != null and field.level_id == id, label):
		return false
	_quiesce_field()
	return _check(field.save_path == _path and field.story_plan == _plan, label + " keeps same profile and plan")


func _verify_reveal(side: String) -> void:
	var cover := root.get_node_or_null("StoryBookHandoff/Black") as ColorRect
	if not _check(cover != null and is_equal_approx(cover.color.a, 1.0), side + " changes scene under continuous black"):
		return
	var intermediate := false
	var deadline := Time.get_ticks_msec() + 3000
	while is_instance_valid(cover) and Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(cover):
			intermediate = intermediate or (cover.color.a > 0.1 and cover.color.a < 0.9)
	_check(intermediate and not is_instance_valid(cover), side + " fades through intermediate alpha and clears")


func _departure(village: Node) -> bool:
	village.player.position = village.GATE
	village.update_town(0.12)
	village._unhandled_input(_action())
	if not _check(village.entry_select_ui.visible, "actual fog gate F opens entry preparation"):
		return false
	village.entry_select_ui.select_level(FIELD)
	village.entry_select_ui.confirm_button.pressed.emit()
	if not _check(current_scene == village and not village.entry_busy and village.entry_select_ui.skill_page.visible, "selecting a destination cannot start the pre-battle story"):
		return false
	village.entry_select_ui.confirm_button.pressed.emit()
	return _check(current_scene == village and village.entry_busy, "entry waits on pre-battle player before changing scene")


func _exercise() -> void:
	if not _check(_plan.validate().is_empty(), "authored boundary fixture validates"):
		return
	var fixture := ConfigFile.new()
	fixture.set_value("village", "coins", 10)
	var runtime := RUNTIME.new()
	runtime.setup(_plan, fixture)
	runtime.refresh()
	var tutorial_ready := runtime.complete_avg_step("V01") and runtime.complete_avg_step("V02")
	if not _check(tutorial_ready and PROFILE.write_save(fixture, _path) == OK, "save test-only profile with new AVG progress"):
		return
	_queue("pre", ["pre_a", "pre_b"], "AVG end and task completion append to the same before-battle FIFO")
	_queue("post", ["post_a", "post_b"], "same configured action uses an after-battle boundary parameter")
	var village = load("res://scenes/levels/village_greyford.tscn").instantiate()
	village.story_plan = _plan
	village.save_path = _path
	root.add_child(village)
	current_scene = village
	if not _starts_at(TOWN, "real village started"):
		return
	if not _departure(village):
		return
	_queue("pre", ["pre_a", "pre_b", "pre_next"], "departure appends pre_next after freezing pre_a and pre_b")
	if not await _finish_book(village, "first departure / pre_a"):
		return
	_check(current_scene == village and root.get_node_or_null("StoryBookHandoff") == null,
		"second pre-book keeps village behind the queue with no gameplay reveal")
	_queue("pre", ["pre_b", "pre_next"], "first book is acknowledged exactly once")
	if not await _finish_book(village, "first departure / pre_b"):
		return
	if not _starts_at(FIELD, "only the original two books finish before first battle"):
		return
	await _verify_reveal("pre-battle")
	_queue("pre", ["pre_next"], "departure-generated pre-book survives to the next departure")
	var field := current_scene

	field.portal_ready = true
	field.player.position = field.portal_position
	field._unhandled_input(_action())
	if not _check(field.portal_dialog.visible, "real field opens the Boss gate"):
		return
	field.portal_dialog.get_ok_button().pressed.emit()
	if not _starts_at(BOSS, "first battle advances to registered Boss scene"):
		return
	var boss := current_scene
	boss.coins = 7
	boss.finish(true)
	var victory_run_id: String = boss.run_manager.run_id
	_check(boss.run_rewards_saved, "Boss victory uses real durable settlement")
	_queue("post", ["post_a", "post_b", "post_clear"], "winning Boss appends post_clear after freezing old post batch")
	_check(boss.victory_return_gate and not boss.victory_summary_open(), "victory opens a gate, not an automatic dialog")
	boss.player.position = boss.portal_position
	boss._unhandled_input(_action())
	if not _check(boss.victory_summary_open() and not boss.story_leave_busy, "F opens the return confirmation, not the story queue"):
		return
	boss.battle_summary.return_requested.emit()
	_check(current_scene == boss and boss.story_leave_busy and not boss.victory_summary_open(),
		"confirm hides the summary and waits on the post-battle player before changing scene")
	_queue("post", ["post_a", "post_b", "post_clear", "post_return"], "return event adds post_return after the old frozen batch")
	if not await _finish_book(boss, "first return / post_a"):
		return
	_check(current_scene == boss, "second post-book keeps return pending")
	_queue("post", ["post_b", "post_clear", "post_return"], "FIFO orders both new items behind post_b")
	if not await _finish_book(boss, "first return / post_b"):
		return
	if not _starts_at(TOWN, "old post batch ends and returns to real village"):
		return
	await _verify_reveal("post-battle")
	_queue("post", ["post_clear", "post_return"], "new clear and return books are saved for a later battle return")
	var saved := ConfigFile.new()
	_check(PROFILE.load_save(saved, _path) == OK and saved.get_value("village", "coins", 0) == 17
		and victory_run_id in saved.get_value("settled_runs", "ids", []),
		"queued cutscenes do not redirect profile or alter accepted battle rewards")

	village = current_scene
	if not _departure(village) or not await _finish_book(village, "second departure / pre_next"):
		return
	if not _starts_at(FIELD, "deferred pre-book plays at second battle departure"):
		return
	await _verify_reveal("second pre-battle")
	_queue("pre", [], "deferred pre-book is consumed once")
	field = current_scene
	field.finish(false)
	field._unhandled_input(_action())
	if not await _finish_book(field, "second return / post_clear"):
		return
	_queue("post", ["post_return"], "second return consumes deferred books in insertion order")
	if not await _finish_book(field, "second return / post_return"):
		return
	if not _starts_at(TOWN, "second battle returns to the same village and same plan"):
		return
	await _verify_reveal("second post-battle")
	_queue("post", [], "all post books acknowledged durably")
	var progress := _durable_state()
	_check(progress.quest_done("departure") and progress.quest_done("boss_clear") and progress.quest_done("return"),
		"later repeat transitions do not reset previously completed boundary actions")


func _run() -> void:
	_directory = ProjectSettings.globalize_path("user://story_boundaries_qa_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_path = _directory.path_join("profile.cfg")
	if _check(DirAccess.make_dir_recursive_absolute(_directory) == OK, "create isolated profile directory"):
		_plan = _build_plan()
		await _exercise()
	if is_instance_valid(current_scene):
		current_scene.queue_free()
		await process_frame
	for filename in DirAccess.get_files_at(_directory):
		DirAccess.remove_absolute(_directory.path_join(filename))
	DirAccess.remove_absolute(_directory)
	print("STORY_WORKBENCH_BOUNDARIES_SMOKE: %d checks, %d failed" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)

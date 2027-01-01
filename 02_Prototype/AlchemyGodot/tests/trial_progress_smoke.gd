extends SceneTree
## godot --headless --path . --script res://tests/trial_progress_smoke.gd
## Use an isolated post-herb fixture. Drive the real menu, gate, Boss and
## settlement. Only the preliminary pickup and the long walk are omitted.
const TRIAL := preload("res://scripts/run/trial_rules.gd")
const PROFILE := preload("res://scripts/run/profile_store.gd")
const QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
const FINISH := preload("res://tests/support/manor_finish.gd")
const VILLAGE := &"village_greyford"
var path := ""
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
	return ok


func _run() -> void:
	path = "user://trial_check_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	_check_recovery(path + ".recovery")
	await _campaign()
	if is_instance_valid(current_scene):
		current_scene.free()
	for name in [path, path + ".recovery"]:
		for suffix in ["", ".bak", ".tmp"]:
			if FileAccess.file_exists(name + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(name + suffix))
	print("TRIAL_PROGRESS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check_recovery(file: String) -> void:
	var backup := ConfigFile.new()
	backup.set_value("quality_skills", "version", PROFILE.QUALITY_SAVE_VERSION)
	backup.set_value("village", "coins", 147)
	check(PROFILE.write_save(backup, file + ".bak") == OK, "real backup")
	var target := ConfigFile.new()
	target.set_value("stale", "coins", 999)
	FileAccess.open(file, FileAccess.WRITE).close()
	check(PROFILE.load_save(target, file) == OK and target.get_value("village", "coins", -1) == 147
		and not target.has_section("stale"), "zero-byte save recovers backup, not stale memory")
	check(FileAccess.get_sha256(file) == FileAccess.get_sha256(file + ".bak"), "backup restored byte-for-byte")
	FileAccess.open(file, FileAccess.WRITE).close()
	FileAccess.open(file + ".bak", FileAccess.WRITE).close()
	check(PROFILE.load_save(target, file) == ERR_FILE_CORRUPT, "empty files cannot replace a profile")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	check(PROFILE.load_save(target, file) == ERR_FILE_CORRUPT and not FileAccess.file_exists(file),
		"missing file + empty backup is not a fresh game")
	backup.set_value("profile", "schema_version", 999)
	backup.save(file + ".bak")
	check(PROFILE.load_save(target, file) == ERR_FILE_UNRECOGNIZED and not FileAccess.file_exists(file),
		"never install a future backup")


func _campaign() -> void:
	var save := ConfigFile.new()
	var profile := PROFILE.new()
	profile.setup(save, path)
	var quest := QUEST.new()
	quest.setup(load("res://stories/town_quest_plan.tres"), save)
	quest.set_opening_completed()
	quest.refresh()
	check(quest.complete_avg_step("V01") and quest.complete_avg_step("V02"), "pre-Boss story")
	save.set_value("trial", "starter", "sk_soul_needle")
	save.set_value("trial", "foraged", true)
	save.set_value("trial", "seal", true)
	var old := {"entry_level":"trade_road_02", "scene_level":"trade_road_02_boss", "run_id":"old",
		"state":{"run_id":"old", "talent_run":{"ranks":{"w1":1}}}}
	save.set_value("quality_run", "active", old)
	save.set_value("entry", "last_id", "old")
	save.set_value("entry", "level_id", "trade_road_02")
	check(profile.save_profile(), "fixture saved")
	var menu = load("res://scenes/menu.tscn").instantiate()
	menu.save_path = path
	root.add_child(menu)
	current_scene = menu
	menu.get_node("Actions/Continue").pressed.emit()
	for i in 600:
		if current_scene != menu:
			break
		await process_frame
	var town = current_scene
	if not check(town != menu and town.level_id == VILLAGE, "menu continue -> village"):
		return
	check(not TRIAL.is_complete(town.save), "not complete before first clear")
	check(town.quality_resume_record().is_empty() and town.profile_store.pending_star_return().is_empty(),
		"later-map receipt cannot force a return or block a valid departure")
	var before: Dictionary = town.profile_store.snapshot()
	for id in ["patrol_c02", "trade_road_02", "manor_03", "pilgrimage_04", "capital_05", "greyford_01_boss", "unknown"]:
		check(not town.profile_store.commit_entry_items([], id, "blocked") and town.profile_store.snapshot() == before,
			"illegal departure is non-consuming: " + id)
	town.entry_select_ui.open()
	var ui = town.entry_select_ui
	ui.select_level(&"greyford_01")
	ui.confirm_button.pressed.emit()
	if current_scene == town:
		ui.confirm_button.pressed.emit()
	var field = current_scene
	if not check(field != town and field.level_id == &"greyford_01", "fog gate -> outskirts"):
		return
	check(TRIAL.allows_resume(field.save.get_value("quality_run","active",{})), "real departure is resumable")
	field._open_event_gate(field.player.position, false)
	field.player.position = field.portal_position
	if not check(field.request_boss_gate(), "outskirts -> portal"):
		return
	field.portal_dialog.get_ok_button().pressed.emit()
	var arena = current_scene
	if not check(arena != field and arena.level_id == TRIAL.MANOR, "portal -> manor"):
		return
	arena.set_physics_process(false)
	arena._save_quality_checkpoint()
	var checkpoint: Dictionary = arena.save.get_value("quality_run", "active", {})
	check(TRIAL.allows_resume(checkpoint), "manor is a valid outskirts checkpoint")
	var spoof := checkpoint.duplicate(true)
	spoof.scene_level = "manor_03_boss"
	check(not TRIAL.allows_resume(spoof), "forged later Boss cannot be resumed")
	FINISH.finish(arena, 999999.0)
	if not check(arena.boss_death != null, "actual final blow after all three threshold casts"):
		return
	await arena.boss_death.finished
	check(not TRIAL.is_complete(arena.save) and not arena.settle_run(), "no partial reward during ceremony")
	arena._advance_boss_victory(5.0)
	var disk := ConfigFile.new()
	check(PROFILE.load_save(disk, path) == OK and TRIAL.is_complete(disk) and arena.run_rewards_saved,
		"completion persisted with rewards before return")
	check(arena.story_quest.quest_done("town_c01_gate") and arena.story_quest.active_step().is_empty(),
		"first-clear grant completes without activating the next storyline")
	check(not arena.story_quest.complete_avg_step("V03"), "V03 cannot be acknowledged")
	var after: Dictionary = arena.profile_store.snapshot()
	check(arena.settle_run() and arena.profile_store.snapshot() == after, "settlement is idempotent")
	arena.player.position = arena.portal_position
	arena.request_victory_return()
	if not check(arena.victory_summary_open(), "victory return summary"):
		return
	arena.battle_summary.return_requested.emit()
	town = current_scene
	if not check(town != arena and town.level_id == VILLAGE, "return -> village"):
		return
	check(town._town_task_definition().get("title") == "试玩已结束，请期待正式版"
		and town.story_quest.active_avg_step().is_empty(), "clear state after reload")
	check(town.town_soldier_hint() == TRIAL.END_TEXT, "guard no longer directs player to V03")
	town.entry_select_ui.open()
	var buttons: Dictionary = town.entry_select_ui.level_buttons
	check(buttons.size() == 2 and buttons.has(&"greyford_01") and buttons.has(&"greyford_wilds"),
		"exactly two playable destinations after campaign end")

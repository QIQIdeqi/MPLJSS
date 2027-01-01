extends SceneTree
## Run with -- --loading-test on headless Godot. Real gate saves and real
## failure/return transitions; no shared profile and no fixed loading timer.
const RELEASE := preload("res://tests/support/release_fixture.gd")
const PROFILE := preload("res://scripts/run/profile_store.gd")
const QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
const ROOT := "user://qa/load_field_%d"
var path := (ROOT % Time.get_ticks_usec()) + "/progress.cfg"
var checks := 0
var failures := 0


func _initialize() -> void:
	run_tests.call_deferred()


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
	return ok


func _wait_for_cover() -> bool:
	if not check(root.has_node("LoadingCover"), "Cover presented before replacing scene"):
		return false
	var deadline := Time.get_ticks_msec() + 24000
	while root.has_node("LoadingCover") and Time.get_ticks_msec() < deadline:
		await process_frame
		# Fixed-fps tests can spin faster than the actual loading thread.
		OS.delay_usec(500)
	return check(not root.has_node("LoadingCover"), "Cover retired")


func _check_worker() -> void:
	# Same seed/region/route mask must not alter terrain or collision cells.
	const CHUNK := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
	for level in [&"greyford_01", &"trade_road_02", &"manor_03", &"pilgrimage_04", &"capital_05", &"greyford_wilds"]:
		var next = load("res://scenes/levels/%s.tscn" % level).instantiate()
		next.field_seed = 1234701
		var story_start: bool = level == &"greyford_01"
		check(await next.prepare_departure_ground(self, story_start), "Worker completed: " + level)
		var reference := CHUNK.generate(next.field_seed, Vector2i.ZERO, false, next.campaign_region(), not story_start)
		check(next._departure_ground != null and next._departure_ground.payload == reference,
				"Same-seed entry matches synchronous generation: " + level)
		next.free()
	var resume = load("res://scenes/levels/greyford_01.tscn").instantiate()
	resume.incoming_run = {"resume_position":Vector2(532,523)}
	check(await resume.prepare_departure_ground(self, false) and resume._departure_ground == null,
			"Existing expeditions never speculate over a restored seed")
	resume.free()


func flow() -> void:
	var save := ConfigFile.new()
	var story := QUEST.new()
	story.setup(load("res://stories/town_quest_plan.tres"), save)
	story.set_opening_completed()
	story.refresh()
	if not check(story.complete_avg_step("V01") and story.complete_avg_step("V02"), "Unlocked gate"):
		return
	story.set_fact("c01_cleared")
	save.set_value("trial", "starter", "sk_fireball")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	if not check(PROFILE.write_save(save, path) == OK, "Isolated profile"):
		return
	var town = load("res://scenes/levels/village_greyford.tscn").instantiate()
	town.save_path = path
	root.add_child(town)
	current_scene = town
	town.player.position = town.GATE
	town.entry_select_ui.open()
	var rack = town.entry_select_ui
	var before := FileAccess.get_sha256(path)
	rack.select_level(&"greyford_01")
	town.update_town(.1)
	rack.close()
	town.update_town(.1)
	check(FileAccess.get_sha256(path) == before and not root.has_node("LoadingCover"),
			"Cancelling selection does not debit or cover the village")
	rack.open()
	rack.select_level(&"greyford_01")
	town.update_town(.1)
	# A malformed destination must not consume anything and must restore input.
	var original = town.level_catalog
	town.level_catalog = original.duplicate(true)
	town.level_catalog.find_level(&"greyford_01").scene_path = "res://scenes/lilita.tscn"
	town.on_entry_confirmed(&"greyford_01", [])
	if not await _wait_for_cover():
		return
	check(current_scene == town and not town.entry_busy and not rack.busy and town.can_process(),
			"Failed launch returns to an actionable rack")
	check(before == FileAccess.get_sha256(path), "Failed launch does not debit inventory")
	town.level_catalog.find_level(&"trade_road_02").scene_path = "res://scenes/levels/greyford_01.tscn"
	town.level_catalog.find_level(&"greyford_01").scene_path = "res://scenes/levels/trade_road_02.tscn"
	town.on_entry_confirmed(&"greyford_01", [])
	if not await _wait_for_cover():
		return
	check(current_scene == town and not town.entry_busy and town.can_process() and before == FileAccess.get_sha256(path),
			"A valid but different outdoor scene cannot consume the entry")
	town.level_catalog = original
	# Fail the staged first-frame probe while the original is still usable.
	town.on_entry_confirmed(&"greyford_01", [])
	var staged
	var deadline := Time.get_ticks_msec() + 20000
	while root.has_node("LoadingCover") and Time.get_ticks_msec() < deadline:
		for child in root.get_children():
			if child != town and "stage_active" in child and not child.is_queued_for_deletion():
				staged = child
				break
		if staged:
			break
		await process_frame
	if not check(is_instance_valid(staged), "Found staged world before activation"):
		return
	check(not staged.stage_active and not staged.can_process() and staged.run_time == 0.0
			and before == FileAccess.get_sha256(path), "No pre-roll and no debit during loading")
	staged.get_node("Actors/Lilita/Feet").disabled = true
	if not await _wait_for_cover():
		return
	check(current_scene == town and not town.entry_busy and town.can_process() and before == FileAccess.get_sha256(path),
			"Missing feet at handoff keeps the old scene and profile")
	town.on_entry_confirmed(&"greyford_01", [])
	town.on_entry_confirmed(&"greyford_01", [])
	if not await _wait_for_cover():
		return
	var battle = current_scene
	if not check(battle.level_id == &"greyford_01" and battle.startup_complete and battle.stage_active,
			"Correct level after rapid selection changes and duplicate confirmation"):
		return
	var run_id: String = battle.run_manager.run_id
	var coins := int(battle.save.get_value("village", "coins", 0))
	battle.coins = 17
	battle.finish(false)
	await process_frame
	# Returning to a valid but incorrect scene must leave the settlement
	# actionable and the reward already recorded exactly once.
	var catalog = battle.level_catalog
	battle.level_catalog = catalog.duplicate(true)
	battle.level_catalog.find_level(&"village_greyford").scene_path = "res://scenes/lilita.tscn"
	battle.leave_run()
	if not await _wait_for_cover():
		return
	if not check(current_scene == battle and battle.can_process() and not battle.story_leave_busy
			and battle.run_rewards_saved, "Bad return can retry without losing settlement"):
		return
	battle.level_catalog = catalog
	battle.leave_run()
	battle.leave_run()
	if not await _wait_for_cover():
		return
	var home = current_scene
	if not check(home.level_id == &"village_greyford" and home.startup_complete and home.stage_active, "Fresh village"):
		return
	check(home.profile_store.has_settled(run_id) and home.save.get_value("village", "coins", 0) == coins + 17,
			"Double return settles exactly once")
	check(home.village_view.world_view.scenery.voxel_village.garden.crops.size() == 35, "Return scenery bound")


func run_tests() -> void:
	if OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	if DisplayServer.get_name() == "headless" and not OS.get_cmdline_user_args().has("--loading-test"):
		print("Use -- --loading-test for the asynchronous loading path.")
		quit(2)
		return
	await _check_worker()
	await flow()
	await RELEASE.finish(self)
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	print("FIELD_LOADING checks=", checks, " failures=", failures)
	quit(int(failures > 0))

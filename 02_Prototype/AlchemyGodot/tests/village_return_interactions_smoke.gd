extends SceneTree
## Isolated disk profile; run without --migration-test. Exercise the registered
## village, not a mock reset function. One visit survives UI changes, not a run.
## Move directly between prompts to leave all the vignettes in flight at exit.
## The same profile is used for four departures, including a return via title.
const RELEASE := preload("res://tests/support/release_fixture.gd")
const GATE := preload("res://tests/event_gate_fixture.gd")
const MANOR := preload("res://tests/support/manor_finish.gd")
const PROFILE := preload("res://scripts/run/profile_store.gd")
const QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
var path := "user://village_visit_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
	return ok


func _tap(key := KEY_F) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		root.push_input(event, true)


func _press_at(town, point: Vector2) -> void:
	town.player.position = point
	town.update_town(.2)
	_tap()


func _fresh_visit(town) -> void:
	var rig = town.village_view.world_view
	var garden = rig.scenery.voxel_village.garden
	var watch = garden.watch
	check(town.save_path == path and town.town_done(&"V02"), "Profile and quest progress retained")
	check(garden.crops.size() == 35 and garden.crops.all(func(c): return not c.picked), "Crops restored")
	check(not watch.reacted and watch.hat.transform == watch.body.transform
			and watch.head.transform == watch.body.transform, "Scarecrow upright and ready")
	check(rig.road_lamps.posts.size() == 12 and rig.road_lamps.posts.all(func(p):
		return p.lit == (rig.night_amount >= .56) and (p.surface.get_shader_parameter("road_glass") >= 0) == p.lit
	), "All lamps follow current daylight, including their glass")
	check(rig.curios.spots.size() == 6 and rig.curios.get_child_count() == 0 and
			rig.curios.spots.all(func(s): return not is_instance_valid(s.active)), "Minor acts restored")
	check(rig.surprises.sites.size() == 3 and rig.surprises.sites.values().all(func(s):
		return not s.busy and not s.host.has_node("FleetingVisitor")
	) and rig.scenery.projected_scenery.interaction_focus.is_empty(), "No visitors, cooldown or occlusion override")
	check(rig.weather.interval_seconds == 300.0, "Weather interval preserved")


func _use_props(town) -> void:
	var rig = town.village_view.world_view
	var before: Dictionary = town.profile_store.snapshot()
	var garden = rig.scenery.voxel_village.garden
	for crop in garden.crops:
		_press_at(town, rig.mapping.to_pixel(crop.origin))
	check(garden.crops.all(func(c): return c.picked) and garden.watch.reacted, "F clears the bed and triggers the watcher")
	# Approach from the south to avoid activating the fog gate by the first lamp.
	for post in rig.road_lamps.posts:
		_press_at(town, post.foot + Vector2.DOWN * 12.0)
	check(rig.road_lamps.posts.all(func(p): return p.lit != (rig.night_amount >= .56)), "Manual lamp switches")
	for spot in rig.curios.spots:
		_press_at(town, spot.position)
		check(is_instance_valid(spot.active), "Triggered " + spot.type)
	for site in rig.surprises.sites.values():
		_press_at(town, site.position)
		check(site.busy, "Triggered visitor at " + str(site.position))
	check(town.profile_store.snapshot() == before, "No rewards or story mutations")
	# Cancel departure and close a town menu. Neither starts a new visit.
	_press_at(town, town.GATE)
	check(town.entry_select_ui.visible, "Open gate")
	town.entry_select_ui.back_button.pressed.emit()
	town.open_town_workbench()
	check(town.workbench_ui.visible, "Open workshop after cancelling departure")
	town.workbench_ui.close()
	await process_frame
	town._ask_return_to_menu()
	if check(is_instance_valid(town.menu_confirm_dialog) and town.menu_confirm_dialog.visible, "Open town menu"):
		town.menu_confirm_dialog.get_cancel_button().pressed.emit()
		await process_frame
		await process_frame
	check(garden.crops.all(func(c): return c.picked) and garden.watch.reacted and
			rig.road_lamps.posts.all(func(p): return p.lit != (rig.night_amount >= .56)), "UI preserves this visit")


func _continue_game() -> bool:
	var menu = current_scene
	menu.get_node("Actions/Continue").pressed.emit()
	var until := Time.get_ticks_msec() + 60000
	while current_scene == menu and Time.get_ticks_msec() < until:
		await process_frame
	return check(current_scene != menu and current_scene.startup_complete, "Continue to village")


func _visit(route: String) -> bool:
	var town = current_scene
	await _use_props(town)
	if failures:
		return false
	_press_at(town, town.GATE)
	var entry = town.entry_select_ui
	entry.select_level(&"greyford_01")
	entry.confirm_button.pressed.emit()
	entry.confirm_button.pressed.emit()
	var battle = current_scene
	if not check(battle != town and battle.level_id == &"greyford_01", "Enter from fog gate"):
		return false
	await process_frame
	await process_frame
	var run_id: String = battle.run_manager.run_id
	battle.coins = 7
	var expected: int = battle.save.get_value("village", "coins", 0) + battle.coins
	match route:
		"retreat":
			battle.leave_run()
		"death":
			battle.hurt(99999.0)
			if not check(battle.ended and battle.hp <= 0.0, "Lethal hit opens settlement"):
				return false
			_tap()
		"menu":
			_tap(KEY_ESCAPE)
			await process_frame
			var hud = battle.get_node("Interface/CombatHUD")
			if not check(hud.panel == "pause", "Pause"):
				return false
			hud.actions.get_child(2).pressed.emit()
			await process_frame
			hud._leave_confirm.get_ok_button().pressed.emit()
			if not check(current_scene != battle, "Confirm departure to title"):
				return false
			if not await _continue_game():
				return false
		"victory":
			if not check(GATE.open(battle), "Event gate open"):
				return false
			battle.player.position = battle.portal_position
			_tap()
			battle.portal_dialog.get_ok_button().pressed.emit()
			battle = current_scene
			if not check(battle.stage_is_boss and MANOR.finish(battle, 99999.0) > 0, "Manor defeated"):
				return false
			for tick in 600:
				if battle.ended:
					break
				await physics_frame
			battle.player.position = battle.portal_position
			_tap()
			if not check(battle.victory_summary_open(), "Victory return confirmation"):
				return false
			battle.battle_summary.return_requested.emit()
	await process_frame
	await process_frame
	if not check(current_scene.level_id == &"village_greyford", route + " returned home"):
		return false
	check(current_scene.profile_store.has_settled(run_id) and current_scene.save.get_value("village", "coins", 0) == expected,
			route + " keeps settlement and run id")
	_fresh_visit(current_scene)
	print("VILLAGE_VISIT route=", route, " failures=", failures)
	return failures == 0


func _run() -> void:
	if OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var save := ConfigFile.new()
	var quest = QUEST.new()
	quest.setup(load("res://stories/town_quest_plan.tres"), save)
	quest.set_opening_completed()
	quest.refresh()
	check(quest.complete_avg_step("V01") and quest.complete_avg_step("V02"), "Unlock gate on isolated profile")
	quest.set_fact("c01_cleared")
	save.set_value("trial", "starter", "sk_soul_needle")
	check(PROFILE.write_save(save, path) == OK, "Write isolated profile")
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	menu.save_path = path
	root.add_child(menu)
	current_scene = menu
	if await _continue_game():
		_fresh_visit(current_scene)
		for route in ["retreat", "death", "menu", "victory"]:
			if not await _visit(route):
				break
	if not failures:
		await create_timer(2.6).timeout
		_fresh_visit(current_scene)
	await RELEASE.finish(self)
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("VILLAGE_VISIT checks=", checks, " failures=", failures)
	quit(int(failures > 0))

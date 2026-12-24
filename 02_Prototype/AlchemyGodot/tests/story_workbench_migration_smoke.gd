extends SceneTree
## Real village / Boss acceptance. No user profile or resource file is modified.
## Run: godot --headless --path . --script res://tests/story_workbench_migration_smoke.gd

const PLAN_PATH := "res://stories/town_quest_plan.tres"
const VILLAGE_PATH := "res://scenes/levels/village_greyford.tscn"
const BOSS_PATH := "res://scenes/levels/greyford_01_boss.tscn"
const PLAN = preload("res://scripts/story_workbench/plan.gd")
const RUNTIME = preload("res://scripts/story_workbench/quest_runtime.gd")
const ACTION = preload("res://scripts/story_workbench/action_executor.gd")
const PROFILE = preload("res://scripts/run/profile_store.gd")
const VILLAGE_VIEW = preload("res://scripts/hd_village_view.gd")

var _profile_dir := ""
var _profile := ""
var _plan: PLAN
var _field: Node
var _passes := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> bool:
	if ok:
		_passes += 1
		print("PASS ", message)
	else:
		_failures += 1
		push_error("FAIL " + message)
	return ok


func _finish() -> void:
	for file in DirAccess.get_files_at(_profile_dir):
		DirAccess.remove_absolute(_profile_dir.path_join(file))
	for directory in DirAccess.get_directories_at(_profile_dir):
		DirAccess.remove_absolute(_profile_dir.path_join(directory))
	DirAccess.remove_absolute(_profile_dir)
	print("STORY_WORKBENCH_MIGRATION_SMOKE: %d passed, %d failed" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _open(path: String, override_plan: PLAN = null) -> bool:
	var scene := load(path) as PackedScene
	if not _check(scene != null, "load production scene " + path.get_file()):
		return false
	_field = scene.instantiate()
	_field.save_path = _profile
	if override_plan != null:
		_field.story_plan = override_plan
	if path == BOSS_PATH:
		_field.field_seed = 204808
	root.add_child(_field)
	current_scene = _field
	_field.set_physics_process(false)
	_field.player.set_physics_process(false)
	return _check(_field.startup_complete and _field.startup_error.is_empty(), "real scene starts with isolated profile")


func _close() -> void:
	if is_instance_valid(_field):
		current_scene = null
		_field.queue_free()
		_field = null
		await process_frame


func _action(id: StringName) -> void:
	var event := InputEventAction.new()
	event.action = id
	event.pressed = true
	root.push_input(event)


func _left_click() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event)


func _at(location: Vector2, elapsed := 0.12) -> void:
	_field.player.position = location
	_field.update_town(elapsed)


func _task(expected: String, expected_avg: String, message: String) -> void:
	var runtime: RUNTIME = _field.story_quest
	if not _check(runtime != null, message + " (runtime attached)"):
		return
	_check(str(runtime.active_step().get("id", "")) == expected and runtime.active_avg_id() == expected_avg, message)


func _disk() -> ConfigFile:
	var profile := ConfigFile.new()
	_check(PROFILE.load_save(profile, _profile) == OK, "isolated durable profile reloads from disk")
	return profile


func _saved_runtime(data: ConfigFile = null) -> RUNTIME:
	var runtime := RUNTIME.new()
	runtime.setup(_plan, data if data != null else _disk())
	return runtime


func _start_avg(id: String, expected_override := "") -> bool:
	var row := _plan.find_avg_step(id)
	if not _check(not row.is_empty(), "%s exists in the official editable plan" % id):
		return false
	var position: Vector2 = row["position"]
	if not expected_override.is_empty():
		position = _field.story_plan.find_avg_step(id)["position"]
	_at(position)
	_action(&"interact")
	if _field._town_menu_open():
		var choices: PopupMenu = _field.town_interaction_menu
		for index in choices.item_count:
			if choices.get_item_text(index) == "剧情对话":
				choices.hide()
				choices.id_pressed.emit(choices.get_item_id(index))
				break
	if not _check(_field.active_dialogue != null and str(_field.active_dialogue.id) == id and _field.town_page == 0,
			id + " starts at its configured NPC using F"):
		return false
	var line := str(row["lines"][0]) if expected_override.is_empty() else expected_override
	_check(_field.town_panel.visible and _field.player.locked and _field.town_panel.line.text == line
		and _field.town_panel.speaker.text == str(row["speakers"][0]), id + " shows configured speaker and text, and locks movement")
	return true


func _end_avg(id: String, skip: bool, expected_saved := true) -> void:
	if skip:
		_action(&"ui_cancel")
		_action(&"ui_cancel")
	else:
		var row := _plan.find_avg_step(id)
		_left_click()
		_check(_field.town_page == 0 and _field.active_dialogue != null and not _field.town_done(StringName(id)),
			id + " first click completes the current line without settling the step")
		_left_click()
		_check(_field.town_page == 1 and _field.town_panel.line.text == str(row["lines"][1]), id + " advances using left click")
		for page in range(1, row["lines"].size()):
			_action(&"interact")
			_check(_field.town_page == page and _field.active_dialogue != null, id + " reveals each new line before continuing")
			_action(&"interact")
	_check(_field.active_dialogue == null and not _field.town_panel.visible, id + " closes its dialogue")
	_check(_field.town_done(StringName(id)) == expected_saved, id + " reflects accepted save only")


func _villager_report(id: StringName, saved_flag: String) -> void:
	var task: String = _field.story_quest.active_avg_step_id()
	_at(_plan.find_avg_step("V02")["position"])
	_action(&"interact")
	if not _check(_field.active_dialogue != null and _field.active_dialogue.id == id, String(id) + " starts at the villager"):
		return
	_check(not _field.town_avg_playing and _field.player.locked and _field.town_panel.cast.has_node("lilita"),
		String(id) + " shares the portrait scene while keeping its own completion logic")
	_left_click()
	_check(_field.town_page == 0 and _field.town_panel.line.visible_characters == -1,
		String(id) + " first click reveals without committing the report")
	_left_click()
	_check(_field.town_page == 1 and _field.town_panel.cast.has_node("villager"), String(id) + " second click brings in the villager")
	if id == &"spring_report":
		_left_click()
		_left_click()
	elif id == &"herb_delivery":
		_field.town_panel.skip.pressed.emit()
	else:
		_action(&"ui_cancel")
	_check(_field.active_dialogue == null and _field.story_quest.active_avg_step_id() == task
		and _disk().get_value("trial", saved_flag, false), String(id) + " commits its own receipt and leaves the AVG alone")


func _writable_block(enabled: bool) -> bool:
	var temp_path := _profile + ".tmp"
	var result := DirAccess.make_dir_absolute(temp_path) if enabled else DirAccess.remove_absolute(temp_path)
	return _check(result == OK, "temporary save-write blocker " + ("created" if enabled else "removed"))


func _actual_flow() -> void:
	_task("V01", "avg_v01", "fresh village starts at V01")
	_at(_plan.find_avg_step("V02")["position"])
	_action(&"interact")
	_check(_field.active_dialogue != null and not _field.town_avg_playing and _field.town_panel.speaker.text == "村民",
		"out-of-order F at resident villager opens a reply only")
	_action(&"ui_cancel")
	_task("V01", "avg_v01", "closing the villager reply cannot skip V01")

	if _field.village_view == null:
		_field.village_view = VILLAGE_VIEW.new()
		_field.add_child(_field.village_view)
		_field.village_view.attach(_field)
	_field.village_view.set_process(false)
	var world: Node3D = _field.village_view.world_view
	_at(Vector2(341, 220), 0.25)
	world.update_town_markers(0.0)
	var captain := world.town_markers.get(&"V01") as Sprite3D
	_check(world.town_markers.size() == 4 and captain != null and captain.visible,
		"resident guard, villager, book and single captain are instantiated in the village")
	if _start_avg("V01"):
		_end_avg("V01", false)
	_task("V02", "avg_v02", "V01 completion activates V02")
	_at(Vector2(341, 280), 0.25)
	world.update_town_markers(0.0)
	if captain != null:
		var east: Vector2 = _plan.find_avg_step("V03")["position"]
		_check(world.town_markers.size() == 4 and world.town_markers.get(&"V01") == captain
			and _field.town_captain_post == &"V03" and captain.visible
			and captain.position.is_equal_approx(world.mapping.world_at(east)),
			"same captain moves to configured east post without a duplicate actor")

	if _start_avg("V02"):
		if _writable_block(true):
			_end_avg("V02", true, false)
			_task("V02", "avg_v02", "failed AVG save rolls back task and allows retry")
			_check(not _saved_runtime().avg_step_done("V02"), "failed V02 is not persisted")
			_writable_block(false)
			if _start_avg("V02"):
				_end_avg("V02", true)
	_task("town_c01_gate", "", "V02 starts waiting on durable C01 fact")
	var snapshot: Dictionary = _field.profile_store.snapshot()
	_at(_plan.find_avg_step("V02")["position"])
	_action(&"interact")
	_check(_field.active_dialogue != null and _field.town_panel.line.text == _plan.find_avg_step("V02").repeat_hint,
		"repeat V02 gives the configured hint in the dialogue panel")
	_action(&"ui_cancel")
	_check(_field.profile_store.snapshot() == snapshot, "closing V02 repeat leaves progress untouched")
	_field.save.set_value("trial", "bundle", true)
	_villager_report(&"herb_delivery", "seal")
	_field.save.set_value("trial", "spring", "pure")
	_villager_report(&"spring_report", "reported")
	_at(_plan.find_avg_step("V03")["position"])
	_action(&"interact")
	_check(_field.active_dialogue != null and not _field.town_avg_playing and _field.town_panel.speaker.text == "队长",
		"captain gives a reply before C01 victory")
	_action(&"ui_cancel")
	_check(not _field.town_done(&"V03"), "closing the reply leaves the report pending")
	await _close()

	if not _open(BOSS_PATH):
		return
	_field.finish(false)
	_check(not _saved_runtime().fact("c01_cleared"), "actual Boss defeat settlement does not clear C01")
	await _close()

	if not _open(BOSS_PATH):
		return
	if _writable_block(true):
		_field.finish(true)
		_check(not _field.run_rewards_saved and not _field.town_done(&"c01_cleared")
			and _field.profile_store.material_count("dew") == 0, "failed Boss victory save rolls back the fact and teaching materials")
		_check(not _saved_runtime().fact("c01_cleared"), "rejected Boss victory is not durable")
		_writable_block(false)
		_check(_field.settle_run(), "same Boss settlement can be retried")
	else:
		_field.finish(true)
	var run_id: String = _field.run_manager.run_id
	var accepted := _disk()
	_check(_saved_runtime(accepted).fact("c01_cleared")
		and run_id in accepted.get_value("settled_runs", "ids", [])
		and accepted.get_value("material_inventory", "dew", 0) == 1
		and accepted.get_value("material_inventory", "fire_powder", 0) == 1,
		"accepted Boss victory durably settles C01 and both one-time materials")
	_check(_field.settle_run() and _disk().get_value("material_inventory", "dew", 0) == 1,
		"retried Boss settlement never duplicates the clear grant")
	await _close()

	if not _open(BOSS_PATH):
		return
	_field.finish(true)
	var replay := _disk()
	_check(_field.run_manager.run_id != run_id and _field.run_manager.run_id in replay.get_value("settled_runs", "ids", [])
		and replay.get_value("material_inventory", "dew", 0) == 1 and replay.get_value("material_inventory", "fire_powder", 0) == 1,
		"a separate replayed Boss victory settles without regranting one-time story materials")
	await _close()

	if not _open(VILLAGE_PATH):
		return
	_task("V03", "avg_v03", "new village instance reads C01 fact and activates V03")
	if _start_avg("V03"):
		_end_avg("V03", true)
	_task("V04", "avg_v04", "V03 hands off to the next AVG")
	_at(Vector2(341, 220), 0.25)
	_check(_field.town_captain_post.is_empty(), "captain relinquishes his post when player re-enters pharmacy")
	if _start_avg("V04") and _writable_block(true):
		_end_avg("V04", false, false)
		await process_frame
		_check(not _field.workbench_ui.visible and _field.profile_store.recipe_state("recipe_burst") != "found",
			"failed natural V04 neither opens the workshop nor grants the recipe")
		_check(not _saved_runtime().avg_step_done("V04"), "failed save never records V04 as complete")
		_task("V04", "avg_v04", "failed V04 retains the current playable AVG")
		_writable_block(false)
	if _start_avg("V04"):
		_end_avg("V04", false)
	await process_frame
	_check(_field.workbench_ui.visible and not _field.profile_store.has_crafted_skill("sk_thunder_salt"),
		"normal V04 opens the furnace and leaves the result for the player to discover")
	_task("town_c02_gate", "", "V04 leaves the next expedition pending")
	var durable := _disk()
	var runtime := _saved_runtime(durable)
	for id in ["V01", "V02", "V03", "V04"]:
		_check(not runtime.fact(id) and runtime.avg_step_done(id) and runtime.quest_done(id)
			and runtime.avg_done("avg_" + id.to_lower()),
			id + " persists independently as both task and AVG completion, not as a story fact")
	_check(runtime.quest_done("town_c01_gate") and durable.has_section("story_workbench")
		and not durable.has_section("town_story"), "runtime persists only the new story state")
	_field.workbench_ui.close()
	_field.story_quest.set_fact("c02_cleared")
	_field.story_quest.refresh()
	_at(Vector2(341, 280), 0.25)
	_task("V05", "avg_v05", "a C02 clear activates the group conversation")
	if _start_avg("V05"):
		_end_avg("V05", false)
		_check(_saved_runtime().avg_step_done("V05"), "the final line of the group conversation is durably settled")
		_field.save.set_value("trial", "road_sample", true)
		_villager_report(&"road_report", "road_report")
	await _close()


func _old_flags_ignored() -> void:
	_profile = _profile_dir.path_join("old_flags.cfg")
	var fixture := ConfigFile.new()
	# Isolate obsolete story flags from the unrelated first-visit talent migration.
	fixture.set_value("talents", "star_version", preload("res://scripts/talents/talent_service.gd").VERSION)
	for id in ["V01", "V02", "c01_cleared", "V03", "V04"]:
		fixture.set_value("town_story", id, true)
	fixture.set_value("story_workbench", "progress", {
		"quests": {"V01": true, "V02": true, "V03": true, "V04": true},
		"avg_steps": {"V01": true, "V02": true, "V03": true, "V04": true},
	})
	fixture.set_value("village", "coins", 41)
	fixture.set_value("material_inventory", "dew", 3)
	if not _check(fixture.save(_profile) == OK, "seed profile with obsolete story flags and unrelated inventory"):
		return
	var bytes := FileAccess.get_file_as_string(_profile)
	if not _open(VILLAGE_PATH):
		return
	_task("V01", "avg_v01", "obsolete story flags do not advance the new story")
	_check(not _field.story_quest.fact("c01_cleared") and _field.profile_store.recipe_state("recipe_burst") != "found",
		"obsolete flags grant neither a new story fact nor a teaching unlock")
	_check(FileAccess.get_file_as_string(_profile) == bytes and _field.profile_store.material_count("dew") == 3
		and _field.save.get_value("village", "coins", 0) == 41, "ignoring obsolete flags does not rewrite profile or affect its unrelated data")
	await _close()


func _partial_resume() -> void:
	_profile = _profile_dir.path_join("current_partial.cfg")
	var fixture := ConfigFile.new()
	fixture.set_value("village", "coins", 41)
	fixture.set_value("material_inventory", "dew", 3)
	var runtime := _saved_runtime(fixture)
	# We seed a point already after the actual Boss transaction here. The live
	# reward is exercised through Boss settlement in _actual_flow, not regranted.
	runtime.configure_actions({"grant_materials": func(_action: Dictionary, _context: Dictionary) -> Dictionary:
		return ACTION.result(ACTION.DONE)})
	runtime.refresh()
	var seeded := runtime.complete_avg_step("V01") and runtime.complete_avg_step("V02")
	runtime.set_fact("c01_cleared")
	runtime.refresh()
	seeded = runtime.complete_avg_step("V03") and seeded
	if not _check(seeded and fixture.save(_profile) == OK, "seed valid new-format progress through V03"):
		return
	if not _open(VILLAGE_PATH):
		return
	_task("V04", "avg_v04", "new progress resumes at V04 without replaying prior dialogue")
	_check(_field.town_captain_post.is_empty(), "new post-V03 save does not respawn the captain")
	_at(Vector2(341, 220), 0.25)
	if _start_avg("V04"):
		_end_avg("V04", true)
	await process_frame
	_check(not _field.workbench_ui.visible and not _field.profile_store.has_crafted_skill("sk_thunder_salt")
		and _field.town_notice.line.text.contains("Q"), "skipped V04 shows the configured Q hint without recording a brew")
	_action(&"alchemy")
	_check(_field.workbench_ui.visible, "Q still opens the shared workbench after V04 skip")
	var durable := _disk()
	_check(durable.get_value("village", "coins", 0) == 41 and durable.get_value("material_inventory", "dew", 0) == 3,
		"new progress and V04 skip preserve existing coins and inventory")
	await _close()
	if not _open(VILLAGE_PATH):
		return
	_task("town_c02_gate", "", "reopening the profile after skipping V04 preserves the next expedition")
	_check(not _field.profile_store.has_crafted_skill("sk_thunder_salt") and _field.profile_store.recipe_state("recipe_burst") != "found", "skipping and reloading cannot grant a skill discovery or a retired recipe")
	await _close()

	var preview := _plan.duplicate(true) as PLAN
	preview.interaction_buttons.append({"id": "qa_open_workshop_button", "label": "工房验收",
		"action": {"kind": "workshop"}})
	var configured_npc := preview.find_npc("npc_raziel_bench")
	configured_npc["interaction_button_ids"] = ["qa_open_workshop_button"]
	if not _check(preview.validate().is_empty(), "configure the same workshop action on an independent button"):
		return
	if not _open(VILLAGE_PATH, preview):
		return
	_at(Vector2(341, 220), 0.25)
	_at(_plan.find_avg_step("V04")["position"])
	_action(&"interact")
	_check(_field.workbench_ui.visible and _field.active_dialogue == null,
		"configured NPC button opens the same workshop as normal V04 without dialogue hardcoding")
	_check(not _plan.find_npc("npc_raziel_bench").get("interaction_button_ids", []).has("qa_open_workshop_button"),
		"configured button exists only on the isolated plan")
	await _close()


func _edited_plan_flow() -> void:
	_profile = _profile_dir.path_join("edited_preview.cfg")
	var preview := _plan.duplicate() as PLAN
	preview.avgs = _plan.avgs.duplicate(true)
	var row := preview.find_avg_step("V01")
	var original := _plan.find_avg_step("V01")
	var text := "隔离验收：这一句只在策划编辑的资源里。"
	var position := Vector2(322, 145)
	row["position"] = position
	row["lines"][0] = text
	_check(original["position"] != position and original["lines"][0] != text,
		"editing preview copy leaves official production data untouched")
	var edited_path := _profile_dir.path_join("edited_preview.tres")
	if not _check(ResourceSaver.save(preview, edited_path) == OK, "serialize edited Workbench plan to temp .tres"):
		return
	var reload := ResourceLoader.load(edited_path, "", ResourceLoader.CACHE_MODE_IGNORE) as PLAN
	if not _check(reload != null, "reload actual edited Workbench resource"):
		return
	if not _open(VILLAGE_PATH, reload):
		return
	_at(Vector2(341, 220), 0.25)
	_at(original["position"])
	_action(&"interact")
	_check(_field.active_dialogue == null, "obsolete coordinate cannot start edited dialogue")
	_start_avg("V01", text)
	await _close()


func _npc(id: String) -> Dictionary:
	for row: Dictionary in _field.story_npc_views():
		if str(row.get("id", "")) == id:
			return row
	return {}


func _custom_npc_flow() -> void:
	_profile = _profile_dir.path_join("custom_npcs.cfg")
	var preview := PLAN.new()
	var guest_home := Vector2(750, 405)
	var shop_home := Vector2(600, 395)
	var shop_avg_at := Vector2(630, 395)
	var smith_home := Vector2(810, 460)
	var smith_intro_at := Vector2(800, 410)
	var icon_path := "res://picture_books/demo/morning.svg"
	preview.interaction_buttons = [{"id": "qa_shop", "label": "验收商店", "icon": icon_path,
		"action": {"kind": "shop", "id": "qa_store"}}]
	preview.npcs = [
		{"id": "qa_guest", "name": "客人", "availability": "guest", "position": guest_home},
		{"id": "qa_merchant", "name": "商人", "availability": "later", "fact": "qa_merchant_arrived",
			"position": shop_home, "interaction_button_ids": ["qa_shop"]},
		{"id": "qa_smith", "name": "铁匠", "availability": "later", "fact": "qa_smith_arrived",
			"position": smith_home},
	]
	preview.avgs = [{"id": "qa_two_npcs", "steps": [
		{"id": "qa_guest_line", "npc_id": "qa_guest", "position": guest_home, "entry": "spawn",
			"exit": "fade", "direction": Vector2.RIGHT,
			"speakers": ["客人"], "lines": ["商人将来到村口。"],
			"after_actions": [{"kind": "set_fact", "id": "qa_merchant_arrived"}]},
		{"id": "qa_merchant_line", "npc_id": "qa_merchant", "position": shop_avg_at, "entry": "reuse",
			"exit": "release", "speakers": ["商人"], "lines": ["商店开门了。"]},
		{"id": "qa_smith_line", "npc_id": "qa_smith", "position": smith_intro_at, "entry": "spawn",
			"exit": "release", "speakers": ["铁匠"], "lines": ["我会留下来。"],
			"after_actions": [{"kind":"set_fact", "id":"qa_smith_arrived"}]},
	]}]
	preview.chapters = [{"id": "qa_chapter", "steps": [
		{"id": "qa_talk_to_both", "actions": [{"kind": "start_avg", "id": "qa_two_npcs"}]},
	]}]
	if not _check(preview.validate().is_empty(), "test plan accepts guest and later shared merchant"):
		return
	if not _open(VILLAGE_PATH, preview):
		return
	_at(shop_home)
	_action(&"interact")
	_check(_field.active_dialogue == null and not _npc("qa_merchant").get("visible", true),
		"later merchant is absent and not interactable before its arrival fact")
	_at(guest_home)
	_action(&"interact")
	if not _check(_field.active_dialogue != null and _field.active_dialogue.id == &"qa_guest_line",
			"guest spawns at the authored location for the current interaction"):
		return
	_action(&"ui_cancel")
	_at(guest_home, 0.5)
	var half := _npc("qa_guest")
	_check(half.get("departing", false) and half.get("visible", false)
		and is_equal_approx(float(half.get("alpha", -1)), 0.5)
		and (half.get("position", Vector2.ZERO) as Vector2).x > guest_home.x,
		"guest walks in the selected direction and is at half opacity after 0.5s")
	_check(_npc("qa_merchant").get("visible", false) and _npc("qa_merchant").get("position") == shop_avg_at,
		"arrival fact enables the late NPC and the next AVG borrows that same identity")
	_at(guest_home, 0.5)
	var departed := _npc("qa_guest")
	_check(not departed.get("visible", true) and is_zero_approx(float(departed.get("alpha", -1))),
		"guest reaches zero opacity and is hidden after 1.0s")
	_action(&"interact")
	_check(_field.active_dialogue == null, "departed guest cannot be interacted with again")
	_at(shop_avg_at)
	_action(&"interact")
	if _check(_field.town_interaction_menu != null and _field.town_interaction_menu.item_count == 2,
			"one NPC provides both active AVG dialogue and its shop"):
		_check(_field.town_interaction_menu.get_item_text(1) == "验收商店", "player sees the authored button label")
		var icon: Texture2D = _field.town_interaction_menu.get_item_icon(1)
		_check(icon != null and icon.resource_path == icon_path, "player sees the authored button icon")
		_field.town_interaction_menu.hide()
		_field.town_interaction_menu.id_pressed.emit(_field.town_interaction_menu.get_item_id(0))
		if _check(_field.active_dialogue != null and _field.active_dialogue.id == &"qa_merchant_line",
				"the menu Dialogue choice routes to the active AVG step"):
			_left_click()
			_check(_field.active_dialogue != null, "a single-line AVG still needs a separate click to finish")
			_left_click()
	var returned := _npc("qa_merchant")
	_check(_field.story_npc_views().size() == 3 and returned.get("visible", false)
		and returned.get("position") == shop_home, "releasing the shop NPC restores its resident station without duplication")
	var requests: Array = []
	_field.story_shop_requested.connect(func(npc: String, shop: String) -> void: requests.append([npc, shop]))
	_at(shop_home)
	for frame in 14:
		_field.village_view.world_view.update_view(0.1)
	_field.refresh_town_interaction_prompt()
	_check(_field.town_prompt.action_text.contains("验收商店") and _field.town_prompt.icon_view.visible
		and _field.town_prompt.icon_view.texture.resource_path == icon_path, "single interaction shows authored label and icon directly in the world prompt")
	_action(&"interact")
	_check(requests == [["qa_merchant", "qa_store"]] and not _field.town_interaction_menu.visible,
		"resident's single shop opens directly without a redundant menu after AVG finishes")
	_at(smith_intro_at)
	_check(not _field.story_quest.fact("qa_smith_arrived") and _npc("qa_smith").get("ready", false),
		"late NPC can introduce itself before its own authored after-action sets the residency fact")
	_action(&"interact")
	if _check(_field.active_dialogue != null and _field.active_dialogue.id == &"qa_smith_line", "late NPC's authored introduction plays"):
		_left_click()
		_left_click()
		_at(smith_home)
		_check(_field.story_quest.fact("qa_smith_arrived") and _npc("qa_smith").get("visible", false)
			and _npc("qa_smith").get("position") == smith_home, "finishing introduction brings the same unique NPC to daily residency")
	await _close()


func _authored_reward_flow() -> void:
	_profile = _profile_dir.path_join("edited_reward.cfg")
	var preview := _plan.duplicate(true) as PLAN
	var c01 := preview.find_task("town_c01_gate")
	var configured := false
	for action: Dictionary in c01.get("actions", []):
		if action.get("kind") == "grant_materials":
			action["materials"] = {"dew": 3, "fire_powder": 2}
			configured = true
			break
	if not _check(configured and not preview.find_avg_step("V04").has("first_clear_materials"),
			"production first-clear reward is a task action, not V04 dialogue metadata"):
		return
	var fixture := ConfigFile.new()
	var runtime := RUNTIME.new()
	runtime.setup(preview, fixture)
	runtime.refresh()
	var seeded := runtime.complete_avg_step("V01") and runtime.complete_avg_step("V02")
	if not _check(seeded and PROFILE.write_save(fixture, _profile) == OK, "seed separate authored-reward QA profile"):
		return
	if not _open(BOSS_PATH, preview):
		return
	_field.finish(true)
	var durable := _disk()
	_check(durable.get_value("material_inventory", "dew", 0) == 3
		and durable.get_value("material_inventory", "fire_powder", 0) == 2,
		"editing the generic task action alone changes actual Boss settlement quantities")
	var official := _plan.find_task("town_c01_gate")
	var official_unchanged := false
	for action: Dictionary in official.get("actions", []):
		if action.get("kind") == "grant_materials":
			official_unchanged = action.get("materials") == {"dew": 1, "fire_powder": 1}
	_check(official_unchanged, "isolated reward configuration never changes production resource values")
	await _close()


func _run() -> void:
	_profile_dir = ProjectSettings.globalize_path("user://story_workbench_qa_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_profile = _profile_dir.path_join("current.cfg")
	if not _check(DirAccess.make_dir_recursive_absolute(_profile_dir) == OK, "create isolated test profile directory"):
		_finish()
		return
	_plan = load(PLAN_PATH) as PLAN
	if not _check(_plan != null, "production Story Workbench resource loads"):
		_finish()
		return
	var errors := _plan.validate()
	if not _check(errors.is_empty(), "official editable plan validates: " + "; ".join(errors)):
		_finish()
		return
	if _open(VILLAGE_PATH):
		await _actual_flow()
	await _close()
	await _old_flags_ignored()
	await _close()
	await _partial_resume()
	await _close()
	await _edited_plan_flow()
	await _close()
	await _custom_npc_flow()
	await _close()
	await _authored_reward_flow()
	await _close()
	_finish()

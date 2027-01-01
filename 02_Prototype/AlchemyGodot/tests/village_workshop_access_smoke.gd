extends SceneTree
## Exercises the real menu, village, Q, physical bench and skill forge on an isolated profile.

const MENU := "res://scenes/menu.tscn"
const COTTAGE := preload("res://scripts/cottage_interior.gd")
const FIREBALL := "sk_fireball"
var path := "user://village_workshop_access_%d.cfg" % OS.get_process_id()
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
	return ok

func _menu():
	var menu = load(MENU).instantiate()
	menu.save_path = path
	root.add_child(menu)
	current_scene = menu
	return menu

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _at(village, at: Vector2) -> void:
	village.player.position = at
	village.update_town(0.20)
	village.update_town(0.20)
	for frame in 14:
		village.village_view.world_view.update_view(0.1)
	village.refresh_town_interaction_prompt()

func _pick_fireball(furnace) -> void:
	furnace.material_rows["dew"].button.pressed.emit()
	furnace.material_rows["fire_powder"].button.pressed.emit()

func _story(village) -> Dictionary:
	return village.save.get_value("story_workbench", "progress", {}).duplicate(true)

# Run once without flags (the direct path) and once with -- --loading-test
# to exercise the staged furnace, codex and first usable frame together.
func _wait_for_reveal() -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while root.has_node("LoadingCover") or root.has_node("StoryBookHandoff"):
		if Time.get_ticks_msec() >= deadline:
			return _check(false, "The workshop route must hand control back")
		await process_frame
		OS.delay_usec(500)
	return true

func _run() -> void:
	if not _check(not OS.get_cmdline_user_args().has("--migration-test"), "This check needs isolated, writable saves"):
		_finish()
		return
	var menu = _menu()
	menu.get_node("Actions/Start").pressed.emit()
	if not await _wait_for_reveal() or not _check(is_instance_valid(menu.prologue), "New Game still plays the opening book"):
		_finish()
		return
	menu.prologue.finish_prologue()
	if not await _wait_for_reveal():
		_finish()
		return
	var village = current_scene
	if not _check(village != menu and village.startup_complete and village.story_quest.active_step().id == "V01", "New Game enters the real village with V01 active"):
		_finish()
		return
	_key(KEY_Q)
	_check(not village.workbench_ui.visible, "Q does not interrupt the village opening")
	if not _check(await preload("res://tests/support/release_fixture.gd").finish_opening(self, village),
			"the village opening returns control before the first recipe"):
		_finish()
		return
	var progress := _story(village)
	var profile = village.profile_store
	var before: Dictionary = profile.snapshot()
	_key(KEY_Q)
	if not _check(village.workbench_ui.visible, "Q opens the skill forge on the first free village frame"):
		_finish()
		return
	var furnace = village.workbench_ui
	var page = furnace.skill_page
	_check(not page.visible and not furnace.get_node("%Codex").is_visible_in_tree(), "the furnace is the first page in a fresh village")
	furnace.get_node("%Codex").pressed.emit()
	_check(page.visible and page.list.item_count == page.SKILLS.ids().size() and page.list.get_item_text(0).contains("？？？"), "a fresh codex shows anonymous entries")
	page.back_requested.emit()
	var initial: Dictionary = furnace.FORGE.preview(profile, FIREBALL)
	_check(furnace.material_rows.values().all(func(row): return not row.button.visible), "empty stock hides every ingredient")
	_check(furnace.get_node("%Brew").disabled and not initial.teaching and initial.rate == 90, "empty stock cannot brew or claim the first-clear guarantee")
	_check(profile.snapshot() == before, "opening the forge does not change the story, stock or discoveries")
	# The last skip is guarded against a matching Escape release.
	for frame in 60:
		if village.town_escape_guard <= 0.0:
			break
		await process_frame
	_key(KEY_ESCAPE)
	_check(not village.workbench_ui.visible, "Escape returns to the village")
	_at(village, COTTAGE.DOOR - Vector2(0, 35))
	_at(village, COTTAGE.WORKBENCH)
	_check(village.town_candidate == &"V04" and not village.town_prompt.is_visible_in_tree(), "the bench stays usable without displaying an indoor shortcut")
	_key(KEY_F)
	_check(village.workbench_ui.visible and village.active_dialogue == null and _story(village) == progress, "F at the bench opens alchemy without starting a future quest")
	village.workbench_ui.close()
	_at(village, COTTAGE.CAPTAIN)
	_key(KEY_F)
	if not _check(village.active_dialogue != null and village.active_dialogue.id == &"V01", "the captain's original quest is still available"):
		_finish()
		return
	_key(KEY_Q)
	_check(not village.workbench_ui.visible, "Q respects the active dialogue")
	_key(KEY_ESCAPE)
	_check(village.town_done(&"V01") and not village.town_done(&"V02"), "the player can continue V01 and stop before the gathering quest")
	# Simulate earned, existing warehouse stock via the settlement API. No quest items or story flags are granted.
	profile.commit_run_materials("qa_return", {"fire_powder":4, "dew":1})
	_check(profile.save_profile(), "earned stock is persisted for Continue")
	progress = _story(village)
	village.queue_free()
	await process_frame
	menu = _menu()
	menu.get_node("Actions/Continue").pressed.emit()
	if not await _wait_for_reveal():
		_finish()
		return
	village = current_scene
	if not _check(village != menu and village.startup_complete and _story(village) == progress, "Continue opens the in-progress village without completing any new tasks"):
		_finish()
		return
	_key(KEY_Q)
	furnace = village.workbench_ui
	profile = village.profile_store
	_pick_fireball(furnace)
	if not _check(furnace.visible and not furnace.get_node("%Brew").disabled, "an in-progress save can immediately use its warehouse stock"):
		_finish()
		return
	var attempts := 0
	while attempts < 4 and not profile.quality_skill_stock().has(FIREBALL):
		furnace._process(0.4)
		furnace.get_node("%Brew").pressed.emit()
		furnace._process(1.0)
		furnace._skip()
		furnace._process(2.4)
		furnace._process(1.8)
		furnace._return_to_recipe()
		attempts += 1
	_check(profile.quality_skill_stock().get(FIREBALL) == 1 and profile.material_count("fire_powder") == 4 - attempts and profile.material_count("dew") == 0, "the real button crafts one Fireball and consumes exactly the normal recipe cost")
	_check(profile.has_crafted_skill(FIREBALL), "successful physical brew reveals the codex entry")
	_check(_story(village) == progress and not village.town_done(&"c01_cleared") and not village.town_done(&"V04"), "actual brewing never awards a quest or first-clear flag")
	var regular_hash := FileAccess.get_sha256(path)
	village.queue_free()
	await process_frame
	menu = _menu()
	if ProjectSettings.get_setting("application/config/custom_user_dir_name") == "AlchemyTrial_V032a":
		# The two-map edition deliberately has no separate pre-stocked workshop.
		_check(not menu.has_node("Actions/Workshop") and not menu.has_method("open_workshop_trial"),
				"Only the campaign workshop is reachable")
		_check(not FileAccess.file_exists(path.get_basename() + ".workshop-demo.cfg"),
				"No standalone demo save is created")
		_check(FileAccess.get_sha256(path) == regular_hash, "Returning to the menu preserves the campaign")
		await preload("res://tests/support/release_fixture.gd").finish(self)
		_finish()
		return
	menu.get_node("Actions/Workshop").pressed.emit()
	village = current_scene
	_check(village != menu and village.workbench_ui.visible and village.save_path == path.get_basename() + ".workshop-demo.cfg", "the menu demo opens a separate pre-stocked profile")
	_check(village.profile_store.MATERIALS.ids().all(func(id): return village.profile_store.material_count(id) > 0), "the trial provides every base ingredient")
	_check(village.profile_store.MATERIALS.MANOR.keys().all(func(id): return village.profile_store.material_count(id) == 0), "the trial does not grant boss drops")
	# A pre-upgrade trial keeps the player's stock and receives the newer reagents only once.
	var demo = village.profile_store
	demo.save.erase_section_key("workshop_trial", "skill_supplies_seeded")
	demo.material_inventory["fire_powder"] = 3
	demo.material_inventory["copper_filings"] = 0
	_check(demo.save_profile(), "older trial stock can be persisted")
	village.queue_free()
	await process_frame
	menu = _menu()
	menu.get_node("Actions/Workshop").pressed.emit()
	village = current_scene
	demo = village.profile_store
	_check(demo.material_count("fire_powder") == 3 and demo.material_count("copper_filings") == 16, "only newer reagents are replenished on trial migration")
	demo.material_inventory["copper_filings"] = 1
	_check(demo.save_profile(), "spent trial stock is saved")
	village.queue_free()
	await process_frame
	menu = _menu()
	menu.get_node("Actions/Workshop").pressed.emit()
	village = current_scene
	_check(village.profile_store.material_count("copper_filings") == 1, "returning to the trial does not refill ingredients")
	_check(FileAccess.get_sha256(path) == regular_hash, "the demo leaves the normal campaign save byte-identical")
	village.queue_free()
	await create_timer(0.3).timeout
	_finish()

func _finish() -> void:
	for target in [path, path.get_basename() + ".workshop-demo.cfg"]:
		for extension in ["", ".tmp", ".bak"]:
			if FileAccess.file_exists(target + extension):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(target + extension))
	print("VILLAGE_WORKSHOP_ACCESS checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

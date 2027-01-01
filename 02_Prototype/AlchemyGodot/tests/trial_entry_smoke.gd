extends SceneTree
## Run from source: godot --headless --path . -s res://tests/trial_entry_smoke.gd -- --migration-test --workshop-demo --ai-alchemy
## Exercises the trial title, direct launches and actual Control geometry. It
## does not claim physical display / graphics-driver coverage on headless.
const RELEASE := preload("res://tests/support/release_fixture.gd")
const MENU := "res://scenes/menu.tscn"
const END_TEXT := "试玩已结束，请期待正式版"
const SIZES := [Vector2i(960,540), Vector2i(1024,768), Vector2i(1280,720), Vector2i(3440,1440)]
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
	return ok


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event, true)


func _title() -> void:
	var menu = load(MENU).instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	await process_frame
	if not check(current_scene == menu and not menu.has_node("AlchemyModes"), "No launch-argument shortcut"):
		return
	var actions: Control = menu.get_node("Actions")
	check(actions.get_child_count() == 4, "Four actions only")
	for id in ["SkillTest","Workshop"]:
		check(not actions.has_node(id), "No trial side mode: " + id)
	check(not menu.has_node("ArtDirection/Bookmark/WorkshopNote") and not menu.has_method("open_workshop_trial")
		and not menu.has_method("open_skill_test"), "No retired notes or handlers")
	await process_frame
	check(current_scene == menu and not root.has_node("LoadingCover"), "No hidden handlers")
	for dims in SIZES:
		root.size = dims
		await process_frame
		check(root.size == dims, "Actual window dimensions " + str(dims))
		var box := actions.get_global_rect()
		for id in ["Continue","Start","Settings","Quit"]:
			var button: Button = actions.get_node(id)
			check(button.is_visible_in_tree() and box.encloses(button.get_global_rect()), "Visible button " + id)
		check(actions.get_child(0).name == "Start" and actions.get_child(0).has_focus(), "New game first")
		check(actions.get_node("Continue").disabled and actions.get_node("Continue").focus_mode == Control.FOCUS_NONE,
			"No unavailable focus target")
		check(root.get_visible_rect().encloses(box) and not box.intersects(menu.get_node("ArtDirection/Wordmark").get_global_rect()),
			"Wordmark and four buttons fit the title at " + str(dims))
		for pair in [[KEY_DOWN,"Settings"],[KEY_RIGHT,"Quit"],[KEY_UP,"Start"]]:
			_key(pair[0])
			check(actions.get_node(pair[1]).has_focus(), "Navigation to " + pair[1])
	unload_current_scene()
	await process_frame


func _direct_launch() -> void:
	var paths := PackedStringArray()
	for row in load("res://levels/catalog.tres").entries:
		if row.level_id not in [&"greyford_01",&"greyford_01_boss",&"greyford_wilds",&"village_greyford"]:
			paths.append(row.scene_path)
	paths.append("res://scenes/expedition_rebuild/greyford_wilds.tscn")
	for path in paths:
		check(change_scene_to_file(path) == OK, "Scene exists: " + path)
		for i in 12:
			await process_frame
			if current_scene and current_scene.scene_file_path == MENU:
				break
			if current_scene:
				check(not current_scene.startup_complete and not current_scene.stage_active, "Never playable: " + path)
		check(current_scene != null and current_scene.scene_file_path == MENU, "Rejected to title: " + path)
		unload_current_scene()
		await process_frame


func _village() -> void:
	var town = load("res://scenes/levels/village_greyford.tscn").instantiate()
	root.add_child(town)
	current_scene = town
	await process_frame
	if not check(town.startup_complete, "Village started"):
		return
	check(town.town_objective() != END_TEXT, "Fresh game not complete")
	# Progress and the boss encounter have separate end-to-end trials.
	town.story_quest.set_fact("c01_cleared")
	town.update_town(.1)
	await create_timer(1.2).timeout
	var hud: Control = town.quest_hud_view
	var title: Label = hud.get_node("TaskTitle")
	check(town.town_objective() == END_TEXT and title.text == END_TEXT, "Exact completion text")
	check(title.is_visible_in_tree() and title.modulate.a > .95, "Completion is drawn")
	check(not hud.get_node("TaskDiamond").visible and not town.quest_arrow_view.visible
		and town.town_task_target().is_empty(), "No phantom destination")
	for dims in SIZES:
		root.size = dims
		await process_frame
		var rect := title.get_global_rect()
		var natural: float = hud._text_width(title, title.get_theme_font_size("font_size"))
		check(root.size == dims and root.get_visible_rect().encloses(rect) and rect.end.x <= hud.size.x * 0.5
			and rect.end.y < hud.size.y * 0.25 and rect.size.x >= natural, "Uncropped upper-left label " + str(dims))
		print("TRIAL_HUD ", dims, " rect=", rect, " text_width=", natural)
	_key(KEY_J)
	var journal = town.get_node("QuestJournal")
	if check(journal.reading and journal.page.book.has_node("CurrentQuest"), "Quest journal available"):
		_key(KEY_UP)
		check(journal._selected == 0 and END_TEXT in journal.page.book.get_node("CurrentQuest").text,
			"No out-of-scope diary selection")
		journal.page.book.get_node("CurrentQuest").pressed.emit()
		check("报告队长" not in journal.page.book.get_node("QuestProgress").text, "No new assignment")
		journal.close()


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	await _title()
	await _direct_launch()
	await _village()
	await RELEASE.finish(self)
	print("TRIAL_ENTRY ", checks-failures, "/", checks)
	quit(int(failures != 0))

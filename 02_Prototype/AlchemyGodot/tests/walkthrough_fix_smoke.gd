extends SceneTree
## 走查修复回归：Esc 防抖与确认、主菜单「开始游戏」覆盖确认、出战准备无「5 分钟」、教学前可进工房。

var checks := 0
var failures := 0
var folder := "user://walkthrough_fix_smoke_%d" % OS.get_process_id()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok:
		print("PASS ", message)
	else:
		failures += 1
		printerr("FAIL ", message)

func tap_escape() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.physical_keycode = KEY_ESCAPE
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	await process_frame

func frames(n: int) -> void:
	for i in n:
		await process_frame

func in_village() -> bool:
	return current_scene != null and current_scene.scene_file_path.ends_with("village_greyford.tscn")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	await village_escape_checks()
	await skill_stage_escape_check()
	await menu_new_game_checks()
	await entry_prep_text_check()
	print("WALKTHROUGH_FIX checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)

func village_escape_checks() -> void:
	var village = load("res://scenes/levels/village_greyford.tscn").instantiate()
	village.save_path = folder + "/village.cfg"
	root.add_child(village)
	current_scene = village
	await frames(2)

	# V0.1 允许在 V04 教学前开炉，打开工房不推进剧情。
	check(not village.town_done(&"V04"), "fixture village has not finished V04")
	village._story_port_workshop({}, {"source":"system"})
	await frames(2)
	check(village.workbench_ui.visible and not village.town_done(&"V04"), "opening the workshop before V04 does not finish the tutorial")
	village.workbench_ui.close()
	await frames(2)
	village.update_town(0.3)
	check(not village.workbench_ui.visible, "workshop closes before the talent tree test")

	# 天赋树打开后 Esc 关闭；紧接着再按 Esc 不退出、不弹确认
	village._open_talent_tree()
	await process_frame
	check(village._talent_tree_open(), "talent tree opens")
	await tap_escape()
	check(not village._talent_tree_open() and in_village(), "first Esc closes the talent tree and stays in village")
	await tap_escape()
	check(in_village() and not (is_instance_valid(village.menu_confirm_dialog) and village.menu_confirm_dialog.visible), "Esc right after closing the talent tree neither quits nor asks")
	for i in 20:
		await process_frame
	village.update_town(0.3)

	# 工房同理
	village.open_town_workbench()
	await process_frame
	if village.workbench_ui.visible:
		await tap_escape()
		check(not village.workbench_ui.visible and in_village(), "Esc closes the workbench and stays in village")
		await tap_escape()
		check(in_village() and not (is_instance_valid(village.menu_confirm_dialog) and village.menu_confirm_dialog.visible), "Esc right after closing the workbench neither quits nor asks")
		for i in 20:
			await process_frame
		village.update_town(0.3)
	else:
		print("SKIP workbench is locked in this fixture")

	# 无面板 Esc 弹确认；取消后留在村庄
	await tap_escape()
	var dialog: ConfirmationDialog = village.menu_confirm_dialog
	check(in_village() and is_instance_valid(dialog) and dialog.visible, "Esc with no panel asks before returning to the menu")
	if is_instance_valid(dialog):
		dialog.get_cancel_button().pressed.emit()
		await frames(2)
	check(in_village() and not dialog.visible, "cancelling the confirmation stays in village")
	village.update_town(0.3)
	await tap_escape()
	check(in_village() and dialog.visible, "Esc asks again after the guard expires")
	dialog.get_ok_button().pressed.emit()
	await frames(3)
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn", "confirming returns to the main menu")
	if current_scene != village:
		current_scene.queue_free()
	await process_frame

func skill_stage_escape_check() -> void:
	var stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	current_scene = stage
	await frames(2)
	await tap_escape()
	var dialog = stage.get("menu_confirm_dialog")
	check(current_scene == stage and is_instance_valid(dialog) and dialog.visible, "skill test stage Esc asks before returning to the menu")
	if is_instance_valid(dialog):
		dialog.get_cancel_button().pressed.emit()
		await frames(2)
		check(current_scene == stage, "cancelling keeps the skill test stage")
		await tap_escape()
		dialog.get_ok_button().pressed.emit()
		await frames(3)
	check(current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn", "skill test stage confirm returns to the main menu")
	current_scene.queue_free()
	await process_frame

func menu_new_game_checks() -> void:
	# 无存档：不弹确认
	var fresh := folder + "/fresh.cfg"
	var menu = load("res://scenes/menu.tscn").instantiate()
	menu.save_path = fresh
	root.add_child(menu)
	current_scene = menu
	await process_frame
	menu.get_node("Actions/Start").pressed.emit()
	await process_frame
	check(menu.new_game_dialog == null and is_instance_valid(menu.prologue), "start with no save opens the prologue without asking")
	menu.queue_free()
	await process_frame

	# 有存档：弹确认，取消后存档不变
	var saved := folder + "/saved.cfg"
	var data := ConfigFile.new()
	data.set_value("village", "coins", 73)
	data.save(saved)
	var before := FileAccess.get_sha256(saved)
	menu = load("res://scenes/menu.tscn").instantiate()
	menu.save_path = saved
	root.add_child(menu)
	current_scene = menu
	await process_frame
	menu.get_node("Actions/Start").pressed.emit()
	await process_frame
	var dialog: ConfirmationDialog = menu.new_game_dialog
	check(is_instance_valid(dialog) and dialog.visible and dialog.dialog_text == "开始新游戏会覆盖当前进度", "start with a save asks about overwriting progress")
	check(not is_instance_valid(menu.prologue), "asking does not start the prologue")
	if is_instance_valid(dialog):
		dialog.get_cancel_button().pressed.emit()
		await frames(2)
	check(FileAccess.get_sha256(saved) == before and not FileAccess.file_exists(saved + ".before_new_game"), "cancelling leaves the save unchanged")
	menu.get_node("Actions/Start").pressed.emit()
	await process_frame
	dialog.get_ok_button().pressed.emit()
	await frames(2)
	check(is_instance_valid(menu.prologue) and FileAccess.file_exists(saved + ".before_new_game") and FileAccess.get_sha256(saved + ".before_new_game") == before, "confirming starts a new game and keeps the old save as backup")
	menu.queue_free()
	await process_frame

func entry_prep_text_check() -> void:
	var village = load("res://scenes/levels/village_greyford.tscn").instantiate()
	village.save_path = folder + "/entry.cfg"
	root.add_child(village)
	current_scene = village
	await frames(2)
	var ui = village.entry_select_ui
	ui.open()
	await process_frame
	var catalog = load("res://levels/catalog.tres")
	for entry in catalog.entries:
		if entry.kind != 1:
			continue
		if entry.level_id in ui.level_buttons:
			ui.level_buttons[entry.level_id].pressed.emit()
			await process_frame
		var shown: String = ui.destination_description.text
		check(not "5 分钟" in shown and not "5分钟" in shown, String(entry.level_id) + " preparation shows no 5-minute rule")
		if entry.level_id == &"greyford_wilds":
			check("任意首领" in shown and "结算" in shown, "Wilds explains the alternative boss objective")
		else:
			check("世界事件" in shown and "开启" in shown and "传送阵" in shown, String(entry.level_id) + " preparation explains the event and boss portal")
	village.queue_free()

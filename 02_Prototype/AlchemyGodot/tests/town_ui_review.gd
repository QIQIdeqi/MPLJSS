extends SceneTree
## 集中走查第六版。截图只写入显式提供的临时目录，全部进度保存在内存。
var dest := ""

func _initialize() -> void:
	run.call_deferred()

func capture(id: String, frames := 6) -> void:
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null or img.save_png(dest.path_join(id+".png")) != OK:
		push_error("Screenshot failed at " + id)
		quit(1)

func run() -> void:
	dest = OS.get_environment("HD_FRAMES")
	if not dest.is_absolute_path() or "--migration-test" not in OS.get_cmdline_user_args() or DisplayServer.get_name()=="headless":
		quit(2)
		return
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene=menu
	await capture("title",22)
	menu.get_node("Actions/Settings").pressed.emit()
	var panel = root.get_node("GameSettings/SettingsPanel")
	for key in ["graphics","audio","controls"]:
		panel._tab_button[key].pressed.emit()
		await capture(key)
	panel.close()
	menu.start_new()
	await capture("opening",82)
	menu.prologue.pause_playback()
	await capture("pause",18)
	menu.prologue.resume_playback()
	menu.prologue.finish_prologue()
	for step in 165:
		await process_frame
		if current_scene!=menu: break
	if not current_scene or is_instance_valid(menu) and current_scene==menu:
		quit(1)
		return
	var town=current_scene
	if town.has_node("StoryQueueOverlay"):
		var overlay=town.get_node("StoryQueueOverlay")
		await capture("village-title",36)
		overlay._process(12.75-overlay._time)
		await capture("balloon")
		overlay._process(39.6-overlay._time)
		await capture("memory")
		town.get_node("StoryQueueOverlay/Skip").pressed.emit()
	await capture("town",66)
	town._ask_return_to_menu()
	await capture("return")
	var resume := town.menu_confirm_dialog.gui_get_focus_owner() as Button
	if not resume or resume.text != "继续游戏":
		push_error("No resume focus")
		quit(1)
		return
	resume.pressed.emit()
	await process_frame
	var journal=town.get_node("QuestJournal")
	town.save.set_value("field_assays","seep0",true)
	journal.open()
	await capture("index")
	journal.page.book.get_node("Note00").pressed.emit()
	await capture("note")
	journal.close()
	town.add_child(load("res://scripts/starter_choice.gd").new())
	await capture("starter",42)
	paused=false
	unload_current_scene()
	await process_frame
	print("TOWN_UI_REVIEW_PASS")
	quit(0)

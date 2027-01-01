extends SceneTree

var checks := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, explanation: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("SETTINGS " + explanation)

func esc() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.physical_keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key, true)

func load_stage(path: String) -> Node:
	var scene := load(path) as PackedScene
	var node := scene.instantiate()
	node.save_path = "user://settings_smoke_%d.cfg" % OS.get_process_id()
	root.add_child(node)
	current_scene = node
	return node

func clear_stage() -> void:
	var scene := current_scene
	current_scene = null
	scene.queue_free()
	await process_frame

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var settings = root.get_node("GameSettings")
	check(settings.config_path.is_empty(), "migration does not read or write user settings")
	settings.write_value("graphics", "fps", "invalid")
	settings.write_value("graphics", "fps", 1)
	check(is_same(settings.read_value("graphics", "fps", null), 1), "frame limit replaces malformed legacy setting")
	settings.reset_section("graphics")
	settings.config_path = "user://settings_fixture_%d.cfg" % OS.get_process_id()
	var menu := load_stage("res://scenes/menu.tscn")
	await process_frame
	menu.get_node("Actions/Settings").pressed.emit()
	await process_frame
	var panel = settings.get_node("SettingsPanel")
	check(panel.visible and not paused, "start menu opens settings without pausing music preview")
	check(panel._root.theme == root.theme and panel._frame.get_theme_stylebox("panel") is StyleBoxEmpty,
			"settings use the shared theme and illustrated frame")
	for key in ["graphics", "controls", "audio"]:
		panel._tab_button[key].pressed.emit()
		await process_frame
		check(panel._section == key and panel._content.get_child_count() == 1 and not panel._content.get_child(0) is Label, "creates real tab " + key)
		if key == "graphics":
			var flash := panel._content.find_child("WorkshopFlash", true, false) as OptionButton
			check(flash != null and flash.selected == 0, "workshop defaults to full flash")
			if flash:
				flash.select(1)
				flash.item_selected.emit(1)
	settings.write_value("audio", "music", 40)
	check(settings.read_value("audio", "music", 100) == 40, "applies a real write")
	check(is_equal_approx(AudioServer.get_bus_volume_linear(AudioServer.get_bus_index("Music")), 0.4), "the music slider changes the actual bus")
	check(settings.flush() == OK, "settings stored outside the profile")
	var saved := ConfigFile.new()
	check(saved.load(settings.config_path) == OK and saved.get_value("audio", "music", -1) == 40, "persisted on disk")
	check(saved.get_value("graphics", "workshop_low_flash", false) == true, "workshop flash persisted with graphics")
	for section in saved.get_sections():
		check(settings.DOMAINS.has(section), "new settings contain only supported sections: " + section)
	panel._frame.find_child("ResetSection", true, false).pressed.emit()
	check(settings.read_value("audio", "music", 100) == 100, "reset affects selected category")
	esc()
	await process_frame
	check(not panel.visible and not paused, "Esc closes only settings on menu")
	await clear_stage()
	var village := load_stage("res://scenes/levels/village_greyford.tscn")
	await process_frame
	var workshop = village.workbench_ui
	workshop.open()
	check(workshop.visible and workshop.get_node_or_null("%LowFlash") == null and workshop.get_node("%Pot").reduced, "village furnace uses low flash without a local toggle")
	workshop.close()
	village._ask_return_to_menu()
	village.menu_confirm_dialog.custom_action.emit(&"settings")
	await process_frame
	check(panel.visible and not village.menu_confirm_dialog.visible, "existing village Esc dialog can open settings")
	panel._tab_button["graphics"].pressed.emit()
	var restored := panel._content.find_child("WorkshopFlash", true, false) as OptionButton
	check(restored != null and restored.selected == 1, "changing tabs and resetting audio preserves workshop low flash")
	panel._frame.find_child("ResetSection", true, false).pressed.emit()
	var reset := panel._content.find_child("WorkshopFlash", true, false) as OptionButton
	check(reset != null and reset.selected == 0, "graphics reset restores full flash")
	panel.close()
	workshop.open()
	check(workshop.visible and not workshop.get_node("%Pot").reduced, "reopening the same furnace reads the new setting")
	workshop.close()
	await clear_stage()
	var field := load_stage("res://scenes/levels/greyford_01.tscn")
	await process_frame
	var hud := field.get_node("Interface/CombatHUD")
	hud.open_panel("pause")
	var found := false
	for action in hud.actions.get_children():
		if action is Button and action.text == "设置":
			action.pressed.emit()
			found = panel.visible and paused
			break
	check(found, "actual combat pause menu opens settings")
	esc()
	await process_frame
	check(not panel.visible and paused and hud.panel == "pause", "Esc returns to pause without resuming combat")
	hud.close_panel()
	check(not paused, "continue unlocks simulation")
	await clear_stage()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.config_path))
	print("GAME SETTINGS FLOW %d/%d" % [checks-failed, checks])
	quit(1 if failed else 0)

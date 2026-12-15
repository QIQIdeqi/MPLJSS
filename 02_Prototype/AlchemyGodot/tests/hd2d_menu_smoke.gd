extends SceneTree
## Menu and presentation regression. Both command-line overrides must be inert
## with respect to the user's saved preference. A private fixture is mandatory.
const ART := preload("res://scripts/hd2d/art_direction.gd")
const VILLAGE := "res://scenes/levels/village_greyford.tscn"
var checks := 0
var failures := 0
var menu
var settings
var mode: Button
var art: Control
var actions: VBoxContainer
var music: AudioStreamPlayer


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("PRESENTATION " + detail)


func inspect(hd: bool) -> void:
	check(ART.enabled() == hd, "active art")
	check(menu.get_node("Cover").visible == not hd, "classic cover")
	check(art.has_node("Wordmark") == hd, "wordmark")
	check(art.has_node("Apothecary") == hd, "3D stage")
	check(art.get_child_count() == (5 if hd else 1), "one presentation only")
	check(mode.visible == not ART.forced(), "switch visibility")
	check(actions.get_child_count() == 6, "menu actions unchanged")
	var workshop: Button = actions.get_node("Workshop")
	check(workshop.tooltip_text.is_empty() == hd and "独立试玩档" in workshop.accessibility_description,
			"workshop help follows presentation")
	if is_instance_valid(menu.message) and menu.message.visible:
		check(menu.message.has_theme_stylebox_override("normal") == hd, "notice follows presentation")
		check(not mode.visible or not menu.message.get_global_rect().intersects(mode.get_global_rect()), "art switch clear of notice")
	check(menu.profile_path().is_empty(), "no profile access")
	check(music == menu.find_children("*","AudioStreamPlayer",false,false).front(), "original music node")
	var button_plate := root.theme.get_stylebox("normal", "Button") as StyleBoxFlat if root.theme else null
	check(button_plate != null and button_plate.bg_color == settings.FOLIO.INK, "workshop buttons in both art sets")


func stress_reentry() -> void:
	var village: GDScript = load("res://scripts/hd_village.gd")
	var data: ConfigFile = menu.pending_prologue
	for i in 12:
		var before: int = menu._village_prefetch_gen
		var start := Time.get_ticks_msec()
		actions.get_node("Continue").pressed.emit()
		var reached := false
		while Time.get_ticks_msec() - start < 12000:
			await process_frame
			match i % 3:
				0:
					reached = not menu._village_prefetch_path.is_empty()
				1:
					reached = menu._hd_prebuild_busy
				2:
					reached = is_instance_valid(village.prebuilt_scenery)
			if reached:
				break
		check(reached, "reached preload phase %d" % i)
		var elapsed := Time.get_ticks_msec() - start
		menu.cancel_prologue()
		var previous := ART.enabled()
		var busy: bool = menu._hd_prebuild_busy and not ART.forced()
		mode.pressed.emit()
		if busy:
			check(mode.disabled and ART.enabled() == previous, "hold title while cancelling")
			mode.pressed.emit()
		while (menu._hd_prebuild_busy or mode.disabled) and Time.get_ticks_msec() - start < 20000:
			await process_frame
		await process_frame
		check(not mode.disabled and (previous == ART.enabled()) == ART.forced(), "switch only once")
		check(not menu._hd_prebuild_busy and not menu._hd_prebuild_source
			and not is_instance_valid(village.prebuilt_scenery), "retired cancelled scenery")
		check(menu._village_prefetch_gen == before + 1 and not menu._village_prefetch_packed,
			"no late scene carried into next generation")
		check(menu.pending_prologue == data and not actions.get_node("Continue").disabled,
			"same book and progress after cancellation")
		print("HD2D_REENTRY cycle=", i, " point=", i % 3, " reached_ms=", elapsed,
				" nodes=", Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				" orphans=", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		if not reached or menu._hd_prebuild_busy:
			return


func _run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	settings = root.get_node("GameSettings")
	check(settings.config_path.is_empty(), "global settings isolated")
	var fixture := "user://art-choice-%d-%d.cfg" % [OS.get_process_id(),Time.get_ticks_usec()]
	settings.config_path = fixture
	menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	actions = menu.get_node("Actions")
	art = menu.get_node("ArtDirection")
	mode = art.get_node("SwitchArt")
	music = menu.find_children("*","AudioStreamPlayer",false,false).front()
	var start := ART.enabled()
	inspect(start)
	check(actions.get_node("Continue").disabled, "new profile")
	if start:
		var note := art.get_node("Bookmark/WorkshopNote") as Label
		actions.get_node("Workshop").grab_focus()
		await process_frame
		await process_frame
		check(note.is_visible_in_tree() and note.get_line_count() == 2, "keyboard workshop help")
		check(note.get_global_rect().position.y > actions.get_global_rect().end.y and
				note.get_global_rect().end.y < root.get_visible_rect().end.y - 35, "workshop strip below menu, above notices")
		actions.get_node("Settings").grab_focus()
		await process_frame
		await process_frame
		check(not note.visible, "workshop help retired")
	actions.get_node("Settings").pressed.emit()
	var first = settings._panel
	check(settings.panel_open(), "settings open")
	mode.pressed.emit()
	check(ART.enabled() == start, "no switching behind settings")
	first.close()
	await process_frame
	if ART.forced():
		mode.pressed.emit()
		settings.select_art(not start)
		check(not FileAccess.file_exists(fixture), "override leaves preference alone")
		inspect(start)
	else:
		for i in 4:
			var hd := i % 2 != 0
			mode.pressed.emit()
			await process_frame
			inspect(hd)
			var cfg := ConfigFile.new()
			check(cfg.load(fixture) == OK and cfg.get_value("presentation","hd2d",null) == hd, "saved mode")
			check(not cfg.has_section("village") and not cfg.has_section("story"), "no game state")
			check(actions.get_node("Start").has_focus(), "keyboard focus")
		check(not is_instance_valid(first), "old settings view retired")
		ART.configure("unrecognised")
		check(ART.enabled(), "unrecognised preference chooses default HD")
	# Cancel after the first idle frames, switch and immediately resume the
	# pending P00 book. The second book still owns the original profile.
	actions.get_node("Start").pressed.emit()
	for i in 5:
		await process_frame
	check(is_instance_valid(menu.prologue), "book started")
	check(not art.is_visible_in_tree(), "menu covered by book")
	if start:
		check(art._vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "stage sleeps")
	mode.pressed.emit()
	check(ART.enabled() == start, "no switch during book")
	var pending: ConfigFile = menu.pending_prologue
	menu.cancel_prologue()
	check(not actions.get_node("Continue").disabled, "continue re-enabled")
	mode.pressed.emit()
	while mode.disabled:
		await process_frame
	var second := start if ART.forced() else not start
	inspect(second)
	check(menu.pending_prologue == pending, "retained pending book")
	actions.get_node("Continue").pressed.emit()
	await process_frame
	check(is_instance_valid(menu.prologue) and pending == menu.pending_prologue, "resumed same opening")
	menu.cancel_prologue()
	mode.pressed.emit()
	while mode.disabled:
		await process_frame
	inspect(start)
	if "--cancel-stress" in OS.get_cmdline_user_args():
		await stress_reentry()
		inspect(start)
	# No save write and no shortcut past the registered village.
	var ok: bool = await menu.enter_village()
	await process_frame
	check(ok and current_scene.scene_file_path == VILLAGE, "direct retry into production village")
	if ok:
		var field = current_scene
		check(field.startup_complete, "village startup")
		check(field.status.has_node("WeatherDial") == start, "town presentation")
		check((field.village_view.world_view.scenery.voxel_village != null) == start, "world presentation")
		check(field.town_panel.get_node("Background").visible == not start, "dialogue backing")
		for who: String in ["队长","莉莉塔","村民","旧书","拉结尔","客人"]:
			field.town_panel.show_page(who, "风吹过了药园。")
			await process_frame
			check(field.town_panel.speaker.text == who, "speaker identity")
			if start:
				check(field.status.visible == false and not field.talent_button.visible, "no competing town controls")
				check((field.town_panel._face >= 0) == (who != "客人"), "custom speaker fallback")
				check(root.get_visible_rect().encloses(field.town_panel.get_global_rect()), "dialogue inside viewport")
			field.town_panel.hide()
		check(field.status.visible and field.talent_button.visible, "status restored")
	unload_current_scene()
	settings.config_path = ""
	if FileAccess.file_exists(fixture):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture))
	# Allow the cancelled preload and final music playback to drain.
	var end := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < end:
		OS.delay_msec(4)
		await process_frame
	print("HD2D_MENU checks=",checks," failures=",failures," active=",start," forced=",ART.forced())
	quit(int(failures != 0))

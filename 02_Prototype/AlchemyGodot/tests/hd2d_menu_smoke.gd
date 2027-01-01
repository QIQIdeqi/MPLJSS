extends SceneTree
## The title, settings, prologue and village share a single presentation.
const VILLAGE := "res://scenes/levels/village_greyford.tscn"
var checks := 0
var failures := 0
var menu
var settings
var art: Control
var actions: Control
var music: AudioStreamPlayer


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("PRESENTATION " + detail)


func inspect() -> void:
	check(not menu.has_node("Cover") and art.has_node("Wordmark"), "the title has a single wordmark")
	check(art.has_node("Apothecary") and art.is_visible_in_tree(), "the 3D stage is visible")
	check(art.find_children("*", "Button", true, false).is_empty(), "no extra buttons in the title artwork")
	check(actions.get_child_count() == 6, "menu actions unchanged")
	var workshop: Button = actions.get_node("Workshop")
	var resume := actions.get_node("Continue") as Button
	var start := actions.get_node("Start") as Button
	var practice := actions.get_node("SkillTest") as Button
	var options := actions.get_node("Settings") as Button
	var leave := actions.get_node("Quit") as Button
	check(resume.get_index() == 0 and start.get_index() == 1 and resume.get_rect().end.y < start.position.y,
			"continue always above new game, including when disabled")
	check(start.get_rect().end.y < practice.position.y and practice.get_rect().end.y < workshop.position.y
			and workshop.get_rect().end.y < options.position.y, "two games above two trials and utilities")
	check(options.position.y == leave.position.y and options.get_rect().end.x < leave.position.x,
			"settings and exit occupy separate halves")
	for b: Button in actions.get_children():
		check(actions.get_global_rect().encloses(b.get_global_rect()) and b.size.y >= 44, "action hit area " + b.name)
	check(workshop.tooltip_text.is_empty() and "独立试玩档" in workshop.accessibility_description,
			"workshop help remains accessible")
	if is_instance_valid(menu.message) and menu.message.visible:
		check(menu.message.has_theme_stylebox_override("normal"), "notice uses the title theme")
		check(is_equal_approx(menu.message.size.x, menu.size.x), "notice spans the full menu")
	check(menu.profile_path().is_empty(), "no profile access")
	check(music == menu.find_children("*","AudioStreamPlayer",false,false).front(), "original music node")
	var button_plate := root.theme.get_stylebox("normal", "Button") as StyleBoxFlat if root.theme else null
	check(button_plate != null and button_plate.bg_color == settings.FOLIO.INK, "workshop button theme")


func navigate(key: Key, target: String) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = pressed
		root.push_input(event, true)
	check(actions.get_node(target).has_focus(), "focus navigates to " + target)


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
		while menu._hd_prebuild_busy and Time.get_ticks_msec() - start < 20000:
			await process_frame
		await process_frame
		inspect()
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
	menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await process_frame
	actions = menu.get_node("Actions")
	art = menu.get_node("ArtDirection")
	music = menu.find_children("*","AudioStreamPlayer",false,false).front()
	var title := music.stream as AudioStreamWAV
	check(title != null and title.stereo and title.mix_rate == 48000 and title.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and title.loop_begin == 0 and title.loop_end == 96 * title.mix_rate - 1, "Sky Letter loops on its last valid sample")
	inspect()
	check(actions.get_node("Continue").disabled, "new profile")
	check(actions.get_node("Start").has_focus(), "new profile starts on the second row")
	navigate(KEY_DOWN, "SkillTest")
	navigate(KEY_DOWN, "Workshop")
	navigate(KEY_DOWN, "Settings")
	navigate(KEY_RIGHT, "Quit")
	navigate(KEY_LEFT, "Settings")
	navigate(KEY_UP, "Workshop")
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
	check(settings.panel_open(), "settings open")
	settings._panel.close()
	await process_frame
	check(not settings.panel_open() and actions.get_node("Settings").has_focus(), "settings restore focus")
	inspect()
	# Cancel and immediately resume the same pending P00 book.
	actions.get_node("Start").pressed.emit()
	for i in 5:
		await process_frame
	check(is_instance_valid(menu.prologue), "book started")
	check(not art.is_visible_in_tree(), "menu covered by book")
	check(art._vp.render_target_update_mode == SubViewport.UPDATE_DISABLED, "stage sleeps")
	await create_timer(.4).timeout
	check(not music.playing and music.volume_linear < .001, "title fades to silence during the book")
	var pending: ConfigFile = menu.pending_prologue
	menu.cancel_prologue()
	check(music.playing and music.volume_linear < .001, "cancel resumes the same player quietly")
	check(not actions.get_node("Continue").disabled, "continue re-enabled")
	check(art._vp.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE, "stage resumes")
	inspect()
	check(menu.pending_prologue == pending, "retained pending book")
	actions.get_node("Continue").pressed.emit()
	await process_frame
	check(is_instance_valid(menu.prologue) and pending == menu.pending_prologue, "resumed same opening")
	menu.cancel_prologue()
	await create_timer(.5).timeout
	check(music.playing and is_equal_approx(music.volume_db, -14.), "rapid re-entry cannot stop the restored title")
	inspect()
	if "--cancel-stress" in OS.get_cmdline_user_args():
		await stress_reentry()
		inspect()
	# No save write and no shortcut past the registered village.
	var ok: bool = await menu.enter_village()
	await process_frame
	check(ok and current_scene.scene_file_path == VILLAGE, "direct retry into production village")
	if ok:
		var field = current_scene
		check(field.startup_complete, "village startup")
		var score: AudioStreamPlayer = field.get_node("Music")
		check(is_zero_approx(score.volume_linear), "village loads under the silent cover")
		var heard_ramp := false
		var deadline := Time.get_ticks_msec() + 4000
		while Time.get_ticks_msec() < deadline and not is_equal_approx(score.volume_db, -15.):
			await process_frame
			if score.volume_linear > .001 and score.volume_db < -15.1:
				heard_ramp = true
		check(heard_ramp and is_equal_approx(score.volume_db, -15.), "village fades up to the scene's original gain")
		check(field.status.has_node("VillageStatus"), "village name and coin display")
		check(field.village_view.world_view.scenery.voxel_village != null, "volumetric village")
		check(not field.town_panel.has_node("Background") and not field.town_panel.has_node("Lines"),
				"no duplicate dialogue controls")
		for who: String in ["队长","莉莉塔","村民","旧书","拉结尔","客人"]:
			field.town_panel.begin_story(PackedStringArray([who]))
			field.town_panel.show_page(who, "风吹过了药园。")
			await process_frame
			check(field.town_panel.speaker.text == who, "speaker identity")
			check(not field.status.visible and not field.talent_button.visible, "no competing town controls")
			check(field.town_panel.story.is_visible_in_tree(), "story panel shows the dialogue")
			check(root.get_visible_rect().encloses(field.town_panel.story.get_global_rect()), "dialogue inside viewport")
			field.town_panel.hide()
		check(field.status.visible and not field.talent_button.visible and field.talent_button.disabled,
				"status restored with talents suspended")
	unload_current_scene()
	# Allow the cancelled preload and final music playback to drain.
	var end := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < end:
		OS.delay_msec(4)
		await process_frame
	print("HD2D_MENU checks=",checks," failures=",failures)
	quit(int(failures != 0))

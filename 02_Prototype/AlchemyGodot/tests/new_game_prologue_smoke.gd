extends SceneTree
## Production menu/overlay objects with isolated SSD saves. Do not run with --migration-test.

const MENU_PATH := "res://scenes/menu.tscn"
const PROFILE := preload("res://scripts/run/profile_store.gd")
const STORY_PATH := "res://stories/town_quest_plan.tres"
const STORY_QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
const FIXTURES := "user://qa/new_game_prologue"

var checks := 0
var failures := 0
var fixture_dir := ""
var menu_scene: PackedScene
var stub_script: GDScript

func _initialize() -> void:
	run_checks.call_deferred()

func check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error("NEW_GAME_PROLOGUE: " + message)
	return condition

func stop_audio(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
		node.stop()
		node.stream = null
	for child in node.get_children():
		stop_audio(child)

func make_menu(path: String, stub := true, override_script: GDScript = null) -> Control:
	var menu := menu_scene.instantiate() as Control
	if override_script != null:
		menu.set_script(override_script)
	elif stub:
		menu.set_script(stub_script)
	menu.save_path = path
	menu.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(menu)
	current_scene = menu
	stop_audio(menu)
	return menu

func dispose(node: Node) -> void:
	if is_instance_valid(node):
		if current_scene == node:
			current_scene = null
		if node.get_parent() != null:
			node.get_parent().remove_child(node)
		node.queue_free()
	await process_frame

func check_scene_reveal(route: String) -> void:
	var full_path := "StoryBookHandoff/Black"
	var black := root.get_node_or_null(full_path) as ColorRect
	if not check(black != null and black.color == Color.BLACK and black.size.is_equal_approx(root.get_visible_rect().size),
			route + " covers the whole destination at the moment of the scene swap"):
		return
	await process_frame
	check(black.color.a == 1.0, route + " waits for the new scene to draw beneath black")
	var intermediate := false
	var previous := 1.0
	var monotonic := true
	var deadline := Time.get_ticks_msec() + 3000
	while is_instance_valid(black) and Time.get_ticks_msec() < deadline:
		await process_frame
		if is_instance_valid(black):
			intermediate = intermediate or (black.color.a > 0.1 and black.color.a < 0.9)
			monotonic = monotonic and black.color.a <= previous
			previous = black.color.a
	check(intermediate and monotonic, route + " reveals gameplay progressively without a brightness jump")
	check(root.get_node_or_null(full_path) == null, route + " releases the temporary screen cover and its hitbox")

func read_save(path: String) -> ConfigFile:
	var data := ConfigFile.new()
	check(PROFILE.load_save(data, path) == OK, "isolated real save reloads: " + path.get_file())
	return data

func seed_save(path: String, completed: Variant = null, old_story_flags := false) -> void:
	var data := ConfigFile.new()
	data.set_value("village", "coins", 73)
	data.set_value("material_inventory", "dew", 7)
	data.set_value("material_inventory", "fire_powder", 5)
	data.set_value("ability_inventory", "burst", 3)
	if completed != null:
		var progress := STORY_QUEST.new()
		progress.setup(load(STORY_PATH), data)
		progress.set_opening_completed(bool(completed))
	if old_story_flags:
		data.set_value("story", "prologue_completed", true)
		data.set_value("town_story", "V04", true)
	check(PROFILE.write_save(data, path) == OK, "isolated known inventory is saved")

func opening_completed(data: ConfigFile) -> bool:
	var progress := STORY_QUEST.new()
	progress.setup(load(STORY_PATH), data)
	return progress.opening_completed()

func has_overlay(menu: Control) -> bool:
	return is_instance_valid(menu.prologue) and menu.prologue.visible

func read_illustration(overlay: Control, index: int) -> void:
	var player: Control = overlay.player
	var page: Resource = overlay.book.pages[index]
	check(player.index == index and player.phase == "enter", "illustration %d begins its own entrance" % (index + 1))
	overlay.next_page()
	check(player.phase == "hold" and player.text_current.text == page.text and player.text_current.visible_characters == -1, "first click completes only the first sentence")
	for cue: String in page.subtitle_cues:
		overlay.next_page()
		check(player.index == index and player.phase == "hold" and player.text_current.text == cue and player.text_current.visible_characters == 0, "second click begins the next sentence on the same picture")
		overlay.next_page()
		check(player.text_current.text == cue and player.text_current.visible_characters == -1, "click completes the current sentence without advancing")

func has_error(menu: Control) -> bool:
	if is_instance_valid(menu.message) and menu.message.visible and not menu.message.text.is_empty():
		return true
	var overlay_error: Label = menu.prologue.get_node_or_null("Error") if has_overlay(menu) else null
	return overlay_error != null and overlay_error.visible and not overlay_error.text.is_empty()

func block_write(path: String) -> void:
	check(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(path + ".tmp")) == OK, "temporary-file directory forces a real save failure")

func unblock_write(path: String) -> void:
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".tmp")) == OK, "only this test's empty write-failure directory is removed")

func run_checks() -> void:
	if not check(not OS.get_cmdline_user_args().has("--migration-test"), "production file persistence is enabled for isolated fixtures"):
		quit(1)
		return
	# Parse Menu only after the SceneTree has initialized configured autoloads.
	# A static inner class extends Menu too early under --script, before RunConfig is registered.
	await process_frame
	if root.get_node_or_null("RunConfig") == null:
		var config: Node = load("res://scripts/run/run_config.gd").new()
		config.name = "RunConfig"
		root.add_child(config)
	menu_scene = load(MENU_PATH) as PackedScene
	stub_script = GDScript.new()
	stub_script.source_code = "extends \"res://scripts/menu.gd\"\nvar village_entries := 0\nfunc enter_village(_profile_override := \"\", _open_workshop := false) -> bool:\n\tvillage_entries += 1\n\treturn true\n"
	if not check(stub_script.reload() == OK and menu_scene != null, "runtime menu stub compiles after autoload initialization"):
		quit(1)
		return
	fixture_dir = FIXTURES + "/run_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(fixture_dir)) == OK, "unique fixture directory exists on project SSD")
	var source_hash := FileAccess.get_sha256(STORY_PATH)
	var book_hash := FileAccess.get_sha256("res://picture_books/prologue/prologue.tres")
	var pending_path := fixture_dir + "/pending.cfg"
	var menu := make_menu(pending_path)
	check(menu.get_node("Actions/Continue").disabled, "first launch has no continue action")
	menu.get_node("Actions/Start").pressed.emit()
	if not check(has_overlay(menu), "new-game button opens the actual prologue overlay"):
		await dispose(menu)
		quit(1)
		return
	check(menu.village_entries == 0 and menu.prologue.player.index == 0, "first launch shows the first illustration before entering village")
	var short:Control=menu.prologue
	check(short.whole_book!=null and short.whole_book.pages.size()==10 and short.book.pages.size()==1 and "妈妈" in short.player.text_current.text and "草药" in short.book.pages[0].subtitle_cues[0],"guided start uses the personal note and retains the complete P00")
	check(short.note.has_node("FullBook") and short.note.has_node("ToVillage") and not short.get_node("QuickSkip").visible,"the note supports the full book or leaving without a teaching modal")
	short.note.get_node("FullBook").pressed.emit()
	check(short.whole_book==null and short.book.pages.size()==10,"opening the whole book uses the original pages")
	var opening_text: Label = menu.prologue.player.text_current
	check(opening_text.text == "很久很久以前，在一片连月亮都会迷路的森林里，\n住着一位强大的炼金魔女。", "the actual menu opens The Ultimate Elixir")
	check(opening_text.get_theme_color("font_color") == menu.prologue.book.pages[0].text_color and opening_text.get_theme_color("font_outline_color").get_luminance() < 0.1, "the actual opening uses light lettering over a dark outline")
	check(not opening_text.has_node("InkReserve") and not menu.prologue.player.has_node("SlideCanvas/BookBinding"), "the opening keeps its own artwork in both graphics modes")
	check(opening_text.get_theme_stylebox("normal").bg_color.a == 0.0, "actual opening overlay leaves the caption without a box")
	for path: String in ["Caption", "CaptionBacking", "ControlBacking", "Controls/Hint", "Controls/Previous", "Controls/Next", "Controls/Back"]:
		check(not menu.prologue.has_node(path), "manual page controls removed: " + path)
	check(not menu.prologue.get_node("Controls/Skip").is_visible_in_tree() and menu.prologue.get_node("QuickSkip").is_visible_in_tree(), "only the top-right skip shortcut is visible")
	check(not menu.prologue.get_node("Error").visible, "normal playback has no error or instruction overlay")
	var data := read_save(pending_path)
	check(int(data.get_value("village", "coins", -1)) == 0 and not opening_completed(data), "brand new profile records zero coins and an unfinished prologue")
	check(data.get_value("entry", "guided_start", false) and not data.has_section_key("entry", "last_id"), "New Game starts with a pending guided departure")
	check(data.has_section_key(STORY_QUEST.SAVE_SECTION, STORY_QUEST.STATE_KEY) and not data.has_section_key("story", "prologue_completed"), "new save initializes only the canonical workbench story state")
	read_illustration(menu.prologue, 0)
	menu.prologue.next_page()
	check(menu.prologue.player.index == 0 and menu.prologue.player.phase == "exit", "all three sentences precede the turn")
	menu.prologue.player._process(menu.prologue.book.pages[0].exit_duration)
	check(menu.prologue.player.index == 1 and menu.prologue.player.phase == "enter", "automatic turn leads into illustration two")
	var overlay_id: int = menu.prologue.get_instance_id()
	var pending_hash := FileAccess.get_sha256(pending_path)
	menu.start_new()
	check(has_overlay(menu) and menu.prologue.get_instance_id() == overlay_id and menu.prologue.player.index == 1, "duplicate new-game request cannot reset the running prologue")
	check(FileAccess.get_sha256(pending_path) == pending_hash, "duplicate start does not rewrite or reset the pending save")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	menu.prologue._unhandled_key_input(escape)
	check(has_overlay(menu) and menu.prologue.modal == "pause", "Escape pauses instead of abandoning the pending prologue")
	menu.prologue.return_to_menu()
	check(not has_overlay(menu) and menu.village_entries == 0, "return-to-menu closes prologue without entering village")
	check(not opening_completed(read_save(pending_path)), "cancelling keeps the on-disk prologue unfinished")
	await dispose(menu)
	menu = make_menu(pending_path)
	check(not menu.get_node("Actions/Continue").disabled, "a pending save is available after menu recreation")
	menu.get_node("Actions/Continue").pressed.emit()
	check(has_overlay(menu) and menu.prologue.player.index == 0 and menu.village_entries == 0, "continue after restart replays the unfinished prologue from the first illustration")
	if has_overlay(menu):
		var player: Control = menu.prologue.player
		for i in 24:
			player._process(100.0)
	check(menu.village_entries == 1, "natural final-page completion enters village once")
	check(opening_completed(read_save(pending_path)), "natural completion persists the finished flag before village entry")
	await dispose(menu)
	var skip_path := fixture_dir + "/skip.cfg"
	menu = make_menu(skip_path)
	menu.start_new()
	if check(has_overlay(menu), "skip case starts a real prologue"):
		menu.prologue.request_skip()
		check(menu.village_entries == 0 and menu.prologue.modal == "confirm", "skip waits for explicit confirmation")
		menu.prologue.confirm_skip()
		check(menu.village_entries == 0 and not menu.prologue.player.input_enabled, "confirmed skip holds input barrier until UI exit completes")
		menu.prologue._process(0.5)
		check(menu.village_entries == 0 and menu.prologue.player.phase == "black_finish", "skip does not save or load the village before the black fade")
		menu.prologue.player._process(menu.prologue.player.BOOK_FADE_OUT)
		menu.prologue.next_page()
	check(menu.village_entries == 1 and opening_completed(read_save(skip_path)), "explicit skip uses the same successful saved completion path")
	await dispose(menu)
	var old_path := fixture_dir + "/old.cfg"
	seed_save(old_path, null, true)
	var old_hash := FileAccess.get_sha256(old_path)
	menu = make_menu(old_path)
	menu.continue_game()
	check(menu.village_entries == 0 and has_overlay(menu) and menu.prologue.player.index == 0, "old completion markers are ignored; Continue opens initial P00")
	data = read_save(old_path)
	check(int(data.get_value("village", "coins", 0)) == 73 and int(data.get_value("material_inventory", "dew", 0)) == 7 and int(data.get_value("ability_inventory", "burst", 0)) == 3, "legacy continue keeps coins, materials and abilities")
	check(FileAccess.get_sha256(old_path) == old_hash, "fresh story Continue does not immediately rewrite the profile")
	check(not data.has_section_key("entry", "guided_start"), "continuing an old profile does not opt in to guided spawns")
	if has_overlay(menu):
		menu.prologue.finish_prologue()
	data = read_save(old_path)
	check(opening_completed(data) and int(data.get_value("village", "coins", 0)) == 73 and int(data.get_value("material_inventory", "dew", 0)) == 7, "fresh story completion preserves unrelated prior inventory and coins")
	var completed_old_hash := FileAccess.get_sha256(old_path)
	await dispose(menu)
	menu = make_menu(old_path)
	menu.start_new()
	check(has_overlay(menu) and FileAccess.get_sha256(old_path + ".before_new_game") == completed_old_hash, "new game keeps an exact separate copy of the previous profile")
	data = read_save(old_path)
	check(not opening_completed(data) and int(data.get_value("village", "coins", -1)) == 0 and int(data.get_value("material_inventory", "dew", 0)) == 0, "explicit New Game writes fresh story and gameplay after preserving previous profile")
	if has_overlay(menu):
		menu.prologue.return_to_menu()
	var first_pending_hash := FileAccess.get_sha256(old_path)
	menu.start_new()
	check(has_overlay(menu) and FileAccess.get_sha256(old_path + ".before_new_game") == completed_old_hash, "starting again after cancelling cannot overwrite original profile A")
	check(FileAccess.file_exists(old_path + ".before_new_game.2") and FileAccess.get_sha256(old_path + ".before_new_game.2") == first_pending_hash, "second new game keeps its prior pending profile as a separate numbered snapshot")
	if has_overlay(menu):
		menu.prologue.return_to_menu()
	var second_pending_hash := FileAccess.get_sha256(old_path)
	block_write(old_path)
	menu.start_new()
	check(not has_overlay(menu) and has_error(menu) and FileAccess.get_sha256(old_path) == second_pending_hash, "a later failed new-game write keeps the active pending profile intact")
	check(FileAccess.get_sha256(old_path + ".before_new_game") == completed_old_hash and FileAccess.get_sha256(old_path + ".before_new_game.2") == first_pending_hash, "failed later start preserves both original and numbered backups")
	unblock_write(old_path)
	menu.start_new()
	if has_overlay(menu):
		menu.prologue.finish_prologue()
	check(FileAccess.get_sha256(old_path + ".before_new_game") == completed_old_hash, "prologue completion cannot replace the previous-game backup")
	await dispose(menu)
	var memory_stub := GDScript.new()
	memory_stub.source_code = stub_script.source_code + "func profile_path() -> String:\n\treturn \"\"\n"
	if check(memory_stub.reload() == OK, "in-memory profile-mode menu stub compiles"):
		var completed_hash := FileAccess.get_sha256(old_path)
		menu = make_menu(old_path, true, memory_stub)
		menu.continue_game()
		check(menu.village_entries == 0 and not has_overlay(menu) and has_error(menu), "empty profile path without a pending in-memory save cannot continue a disk profile")
		check(FileAccess.get_sha256(old_path) == completed_hash, "in-memory continue leaves the isolated disk profile untouched")
		await dispose(menu)
	var failure_path := fixture_dir + "/failure.cfg"
	menu = make_menu(failure_path)
	menu.start_new()
	var before_failure := FileAccess.get_sha256(failure_path)
	block_write(failure_path)
	if check(has_overlay(menu), "write-failure case keeps the actual overlay"):
		menu.prologue.finish_prologue()
	check(menu.village_entries == 0 and has_overlay(menu) and has_error(menu), "failed completion displays an error and keeps prologue available for retry")
	check(FileAccess.get_sha256(failure_path) == before_failure and not opening_completed(read_save(failure_path)), "failed completion preserves the exact unfinished disk save")
	var retry := InputEventKey.new()
	retry.keycode = KEY_SPACE
	retry.pressed = true
	menu.prologue._unhandled_key_input(retry)
	check(menu.village_entries == 0 and has_error(menu), "space retry while storage is blocked keeps the recoverable error")
	unblock_write(failure_path)
	retry.keycode = KEY_ENTER
	retry.echo = true
	menu.prologue._unhandled_key_input(retry)
	check(menu.village_entries == 0, "held retry key does not retrigger completion")
	retry.echo = false
	menu.prologue._unhandled_key_input(retry)
	menu.prologue.finish_prologue()
	check(menu.village_entries == 1 and opening_completed(read_save(failure_path)), "retry saves completion successfully before entering village")
	await dispose(menu)
	var bad_path := fixture_dir + "/bad_story_save.cfg"
	seed_save(bad_path, true)
	var bad_hash := FileAccess.get_sha256(bad_path)
	menu = make_menu(bad_path)
	var invalid: Resource = ResourceLoader.load(STORY_PATH, "", ResourceLoader.CACHE_MODE_IGNORE).duplicate(true)
	invalid.books["P00"] = "res://picture_books/prologue/not_a_real_book.tres"
	var invalid_path := fixture_dir + "/invalid_story.tres"
	check(ResourceSaver.save(invalid, invalid_path) == OK, "invalid reference fixture is saved outside production resources")
	menu.story_plan_path = invalid_path
	menu.start_new()
	check(menu.village_entries == 0 and not has_overlay(menu) and has_error(menu), "invalid bound book is rejected before starting a new game")
	check(FileAccess.get_sha256(bad_path) == bad_hash, "bad story cannot overwrite the existing inventory save")
	menu.story_plan_path = "res://stories/no_such_story.tres"
	menu.start_new()
	check(FileAccess.get_sha256(bad_path) == bad_hash and not has_overlay(menu), "missing story is also rejected without resetting old progress")
	menu.story_plan_path = STORY_PATH
	block_write(bad_path)
	menu.start_new()
	check(menu.village_entries == 0 and not has_overlay(menu) and FileAccess.get_sha256(bad_path) == bad_hash, "failed new-save write never replaces old progress or opens prologue")
	unblock_write(bad_path)
	await dispose(menu)
	# This final case uses the original menu method and the real registered village, not the stub.
	var village_path := fixture_dir + "/actual_village.cfg"
	seed_save(village_path, true)
	menu = make_menu(village_path, false)
	menu.continue_game()
	var village := current_scene
	if check(village != menu and village != null and village.scene_file_path == "res://scenes/levels/village_greyford.tscn", "finished save enters the actual registered village scene"):
		village.process_mode = Node.PROCESS_MODE_DISABLED
		stop_audio(village)
		check(village.save_path == village_path and village.startup_complete, "real village initializes with the isolated save path")
		check(int(village.save.get_value("village", "coins", 0)) == 73 and village.profile_store.material_count("dew") == 7 and village.profile_store.ability_count("burst") == 3, "real village loads existing coins and inventory")
		check(village.profile_store.save_profile(), "real village profile saves through the production writer")
		data = read_save(village_path)
		check(opening_completed(data) and int(data.get_value("village", "coins", 0)) == 73 and int(data.get_value("ability_inventory", "burst", 0)) == 3, "village profile saving retains completed story flag and inventory")
		var saved_hash := FileAccess.get_sha256(village_path)
		var cancel := InputEventAction.new()
		cancel.action = "ui_cancel"
		cancel.pressed = true
		village._unhandled_input(cancel)
		var quit_dialog: ConfirmationDialog = village.menu_confirm_dialog
		check(current_scene == village and is_instance_valid(quit_dialog) and quit_dialog.visible, "real village ui_cancel asks before returning to the menu")
		if is_instance_valid(quit_dialog):
			quit_dialog.get_ok_button().pressed.emit()
		var returned := current_scene as Control
		if check(returned != village and returned != null and returned.scene_file_path == MENU_PATH, "real village ui_cancel input returns to the production menu"):
			returned.process_mode = Node.PROCESS_MODE_DISABLED
			stop_audio(returned)
			check(returned.save_path == village_path, "village return passes the fixture profile path before menu initialization")
			check(not returned.get_node("Actions/Continue").disabled and not has_overlay(returned), "returned menu offers continue without starting prologue")
			check(FileAccess.get_sha256(village_path) == saved_hash, "village return performs no combat settlement or profile reset")
			returned.continue_game()
			var resumed := current_scene
			if check(resumed != returned and resumed != null and resumed.scene_file_path == "res://scenes/levels/village_greyford.tscn", "continue after village return re-enters village without replaying prologue"):
				resumed.process_mode = Node.PROCESS_MODE_DISABLED
				stop_audio(resumed)
				check(resumed.save_path == village_path and resumed.startup_complete, "continued village still uses the fixture path")
				check(opening_completed(resumed.save) and int(resumed.save.get_value("village", "coins", 0)) == 73 and resumed.profile_store.material_count("dew") == 7 and resumed.profile_store.ability_count("burst") == 3, "ui_cancel and continue preserve story completion, coins and all stock")
				check(FileAccess.get_sha256(village_path) == saved_hash, "full village-menu-village round trip leaves the saved profile unchanged")
				await dispose(resumed)
			else:
				await dispose(returned)
		else:
			await dispose(village)
	else:
		await dispose(menu)
	# Exercise final-page input with the original menu, so the finished signal really detaches the player.
	for route: String in ["enter", "space", "root_click"]:
		var input_path := fixture_dir + "/last_page_" + route + ".cfg"
		menu = make_menu(input_path, false)
		menu.start_new()
		if not check(has_overlay(menu), "last-page %s case opens production prologue" % route):
			await dispose(menu)
			continue
		var overlay: Control = menu.prologue
		overlay.read_whole_book()
		var player: Control = overlay.player
		var last_index: int = overlay.book.pages.size() - 1
		player.play(overlay.book, last_index - 1)
		read_illustration(overlay, last_index - 1)
		check(player.text_current.text == "于是，一辆辆装满秘药的马车\n从宫殿驶向了王都的每一个角落。", "the penultimate picture ends with delivery of the elixir")
		player.advance()
		player._process(overlay.book.pages[last_index - 1].exit_duration)
		read_illustration(overlay, last_index)
		check(player.index == last_index and player.phase == "hold" and player.text_current.text == "王都也恢复了往日的繁华。", "last-page caption is not skipped on manual advance")
		player.advance()
		check(player.index == last_index and player.phase == "exit", "last-page %s requires a distinct exit before completion" % route)
		if route == "root_click":
			var click := InputEventMouseButton.new()
			click.pressed = true
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = Vector2(800, 350)
			overlay._gui_input(click)
		else:
			var confirm := InputEventKey.new()
			confirm.pressed = true
			confirm.keycode = KEY_ENTER if route == "enter" else KEY_SPACE
			player._unhandled_input(confirm)
		check(current_scene == menu and player.phase == "exit", "last-page input cannot cut through the bookend fade")
		player._process(player.BOOK_FADE_OUT)
		var destination := current_scene
		if check(destination != menu and destination != null and destination.scene_file_path == "res://scenes/levels/village_greyford.tscn", "last-page %s input finishes into the actual village" % route):
			destination.process_mode = Node.PROCESS_MODE_DISABLED
			stop_audio(destination)
			check(destination.save_path == input_path and destination.startup_complete, "last-page %s input preserves the fixture path through synchronous scene removal" % route)
			check(opening_completed(read_save(input_path)), "last-page %s input persists completion before village entry" % route)
			await check_scene_reveal(route)
			await dispose(destination)
		else:
			await dispose(menu)
	var actual_skip_path := fixture_dir + "/actual_skip.cfg"
	menu = make_menu(actual_skip_path, false)
	menu.start_new()
	if check(has_overlay(menu), "actual skip route opens the prologue"):
		var overlay: Control = menu.prologue
		overlay.read_whole_book()
		overlay.player._process(overlay.player.BOOK_FADE_IN)
		overlay.request_skip()
		overlay.confirm_skip()
		overlay._process(0.5)
		overlay.player._process(overlay.player.BOOK_FADE_OUT * 0.5)
		check(current_scene == menu and overlay.player.book_black.modulate.a < 1.0,
			"confirmed skip leaves the disappearing book in place until full black")
		overlay.player._process(overlay.player.BOOK_FADE_OUT)
		var destination := current_scene
		if check(destination != menu and destination.scene_file_path == "res://scenes/levels/village_greyford.tscn",
				"confirmed skip reaches the actual village"):
			destination.process_mode = Node.PROCESS_MODE_DISABLED
			stop_audio(destination)
			await check_scene_reveal("confirmed skip")
	await dispose(current_scene)
	# The separate workshop shortcut seeds canonical finish state, not old flag sections.
	var base := fixture_dir + "/workshop.cfg"
	var trial := fixture_dir + "/workshop.workshop-demo.cfg"
	menu = make_menu(base)
	menu.open_workshop_trial()
	if check(menu.village_entries == 1 and FileAccess.file_exists(trial), "workshop shortcut still reaches village using its own isolated trial profile"):
		var trial_data := read_save(trial)
		var trial_story := STORY_QUEST.new()
		trial_story.setup(load(STORY_PATH), trial_data)
		check(trial_story.opening_completed() and trial_story.avg_step_done("V04") and trial_story.fact("c01_cleared"), "workshop shortcut seeds new story structure through canonical progression")
		check(not trial_data.has_section("town_story") and not trial_data.has_section("story") and not FileAccess.file_exists(base), "workshop trial uses no old story flags and cannot overwrite regular profile")
	await dispose(menu)
	check(FileAccess.get_sha256(STORY_PATH) == source_hash and FileAccess.get_sha256("res://picture_books/prologue/prologue.tres") == book_hash, "all scenarios leave production story and book files unchanged")
	# Let the dummy audio driver release queued playbacks before SceneTree cleanup.
	await create_timer(0.12).timeout
	if failures == 0:
		print("NEW_GAME_PROLOGUE_PASS checks=%d first_start pending_restart manual natural skip old_flags_ignored profile_preserved real_village write_retry invalid_plan fixture=%s" % [checks, fixture_dir])
	quit(0 if failures == 0 else 1)

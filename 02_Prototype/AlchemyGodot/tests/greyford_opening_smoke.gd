extends SceneTree
## 用独立存档从正式菜单走入村庄。传 -- --play-through 时按每帧实际步进跑完演出。
const MENU := "res://scenes/menu.tscn"
const SCREENS := [4.6, 9.7, 12.8, 15.0, 17.83, 23.73, 29.0, 31.2, 34.84, 39.8, 43.0, 48.8, 52.78, 55.1, 58.7]
var _failures := 0
var _path: String
var _play := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		push_error("GREYFORD_OPENING: " + label)


func _frame(index: int) -> void:
	var folder := OS.get_environment("GREYFORD_SHOTS")
	if not _play or folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(folder.path_join("%d.jpg" % index), 0.95)


func _enter(resume: bool) -> Node:
	var menu := (load(MENU) as PackedScene).instantiate()
	menu.save_path = _path
	root.add_child(menu)
	current_scene = menu
	if resume:
		menu.continue_game()
	else:
		menu.start_new()
		await process_frame
		await process_frame
		menu.prologue.finish_prologue()
	var deadline := Time.get_ticks_msec() + 25000
	while current_scene == menu and Time.get_ticks_msec() < deadline:
		await process_frame
	if not current_scene or current_scene == menu:
		return null
	return current_scene


func _dispose() -> void:
	current_scene.queue_free()
	await process_frame
	await process_frame


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event, true)


func _visit(route: String) -> void:
	var skip := route != "full"
	var village := await _enter(false)
	if not village:
		_check(false, "village did not start")
		return
	var overlay := village.get_node_or_null("StoryQueueOverlay")
	if not overlay:
		_check(false, "no opening after P00")
		await _dispose()
		return
	var world: Node = village.village_view.world_view
	var pos: Vector2 = village.player.position
	var sky_material: Material = world.sky_material
	var progress := FileAccess.get_sha256(_path)
	var stage: Node = overlay._stage
	_check(overlay.get_node("Skip").visible and not village.stage_active and village.player.locked, "input lock and Skip")
	_check(stage.get_parent() == world and not world.walker_card.visible, "mounted in playable world")
	_check(not village.get_node("Interface").visible and village.quest_ui_suppressed(), "no HUD")
	var tick := 0
	for at: float in SCREENS:
		if route == "immediate":
			_check(root.has_node("StoryBookHandoff"), "early skip during book fade")
			break
		if not _play or skip:
			overlay._process(at - overlay._time)
		else:
			while is_instance_valid(overlay) and overlay._time < at:
				await process_frame
		var memory := at >= 32.5 and at < 56.5
		_check(world.cottage_art.voxel_room.visible == memory and not world.cottage_art.exit_beacon.visible, "room at %.2f" % at)
		_check(village.cottage.interior_t == 0.0 and not village.town_done(&"V01"), "no real doorway or quest change")
		if at == 52.78 or at == 55.1:
			var bottle := stage.get_node("MorningElixir") as MeshInstance3D
			_check(bottle != null and bottle.visible and bottle.get_aabb().size.z > .07
					and is_equal_approx(bottle.get_aabb().size.y, .13), "hand-held 3D bottle at %.2f" % at)
		if at == 39.8:
			_press(&"alchemy")
			_press(&"journal")
			_press(&"interact")
			_press(&"talent_tree")
			Input.action_press(&"move_up")
			await physics_frame
			await physics_frame
			Input.action_release(&"move_up")
			_check(village.player.position == pos and not paused and not village.workbench_ui.visible and village.active_dialogue == null and not village._talent_tree_open(), "no input leak")
			if skip:
				break
		if not skip:
			await _frame(tick)
		tick += 1
	if route == "escape":
		_press(&"ui_cancel")
		_check(overlay._finishing, "cancel requests a skip")
	elif skip:
		var center: Vector2 = overlay.get_node("Skip").get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.position = center
		root.push_input(motion, true)
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = center
			click.pressed = pressed
			root.push_input(click, true)
		_check(overlay._finishing, "real Skip hit area")
	elif not _play:
		overlay._process(60.0 - overlay._time)
	var deadline := Time.get_ticks_msec() + 7000
	while is_instance_valid(overlay) and Time.get_ticks_msec() < deadline:
		await process_frame
	await physics_frame
	await process_frame
	_check(not is_instance_valid(overlay) and not is_instance_valid(stage), "stage released")
	_check(village.stage_active and not village.player.locked and village.get_node("Interface").visible, "controls and HUD restored")
	_check(world.atmosphere.sky.sky_material == sky_material and world.walker_card.visible and not world.cottage_art.voxel_room.visible, "outdoor world restored")
	_check(village.player.position == village.COTTAGE.DOOR + Vector2.DOWN * 66.0, "outside the door")
	_check(village._town_task_definition().id == "V01" and not village.town_done(&"V01") and FileAccess.get_sha256(_path) == progress, "task and save preserved")
	if not skip:
		await _frame(SCREENS.size())
	Input.action_press(&"move_up")
	for i in 120:
		await physics_frame
		if village.player.position.y <= 176.0:
			break
	Input.action_release(&"move_up")
	for i in 26:
		await physics_frame
	_check(village.cottage.interior_t == 1.0 and village.town_candidate == &"V01", "walk to captain from doorstep")
	_press(&"interact")
	_check(village.active_dialogue != null and village.active_dialogue.id == &"V01", "player initiates V01")
	if not skip:
		await _frame(SCREENS.size() + 1)
	print("OPENING_ROUTE ", route, " player=", village.player.position, " candidate=", village.town_candidate)
	await _dispose()


func _run() -> void:
	await process_frame
	if OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Run without --migration-test to use isolated QA profiles.")
		quit(1)
		return
	_play = OS.get_cmdline_user_args().has("--play-through")
	var folder := "user://qa/greyford_opening_%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(folder)
	for route: String in ["full", "immediate", "memory", "escape"]:
		_path = folder.path_join(route + ".cfg")
		await _visit(route)
	var resumed := await _enter(true)
	_check(resumed != null and not resumed.has_node("StoryQueueOverlay") and resumed.stage_active, "continue goes straight to gameplay")
	if resumed:
		var door: Vector2 = resumed.COTTAGE.DOORSTEP
		_check(resumed.player.position == door and resumed.spawn_position == door and resumed.get_node("EntrySpawn").position == door, "Continue starts at the pharmacy door")
		_check(resumed.cottage.interior_t == 0.0 and resumed.player.facing == resumed.player.Facing.UP and not resumed.player.locked, "outside, facing the pharmacy and free to move")
		await _dispose()
	print("GREYFORD_OPENING failures=", _failures)
	quit(0 if _failures == 0 else 1)

extends SceneTree
## Closed loop: injected wedge → latch + self-relaunch → sync enter → clear.
## Parent launched with --force-village-stuck; child sees latch only.

const DEMOTE := "user://village_load_demote.cfg"

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait_until(pred: Callable, limit: int) -> bool:
	for i in limit:
		if pred.call():
			return true
		await process_frame
	return false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("needs --migration-test")
		quit(2)
		return
	create_timer(180.0).timeout.connect(func(): push_error("timeout"); quit(1))
	var demoted: bool = FileAccess.file_exists(DEMOTE)
	var force: bool = OS.get_cmdline_user_args().has("--force-village-stuck")
	print("demote_loop_boot demoted=", demoted, " force=", force)
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames(4)
	menu.get_node("Actions/Start").pressed.emit()
	var ok := await wait_until(func(): return is_instance_valid(menu.prologue), 120)
	if not ok:
		push_error("no prologue")
		quit(1)
		return
	if demoted:
		await frames(60)
		if not menu._village_prefetch_path.is_empty():
			push_error("demoted child still prefetched")
			quit(1)
			return
	elif force:
		await frames(4)
	else:
		var deadline := Time.get_ticks_msec() + 15000
		while Time.get_ticks_msec() < deadline:
			if menu._village_prefetch_packed != null:
				break
			await process_frame
	var origin: int = menu.get_instance_id()
	menu.prologue.get_node("QuickSkip").pressed.emit()
	await frames(2)
	menu.prologue.get_node("Modal/Confirm/Accept").pressed.emit()
	ok = await wait_until(func(): return not is_instance_id_valid(origin) or (current_scene and current_scene.get_instance_id() != origin), 1200)
	if force and not demoted:
		# Parent should quit via create_instance; if still here, check latch then exit.
		print("demote_loop_parent_after_force latch=", FileAccess.file_exists(DEMOTE))
		quit(0 if FileAccess.file_exists(DEMOTE) else 1)
		return
	if not ok:
		push_error("village never replaced menu")
		quit(1)
		return
	var village = current_scene
	ok = await wait_until(func(): return is_instance_valid(village) and village.startup_complete, 300)
	var wasd: bool = ok and await preload("res://tests/support/release_fixture.gd").finish_opening(self, village)
	if not wasd:
		push_error("wasd not ready")
		quit(1)
		return
	if FileAccess.file_exists(DEMOTE):
		push_error("latch survived success")
		quit(1)
		return
	print("demote_loop_ok demoted=", demoted)
	await preload("res://tests/support/release_fixture.gd").finish(self)
	quit(0)

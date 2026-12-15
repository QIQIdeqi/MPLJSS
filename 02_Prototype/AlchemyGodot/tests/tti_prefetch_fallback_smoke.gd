extends SceneTree
## Sync fallback (no claimed packed) and cancel/Continue enter.

func _initialize() -> void:
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("needs --migration-test")
		quit(2)
		return
	create_timer(90.0).timeout.connect(func(): push_error("timeout"); quit(1))
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames(4)
	menu.get_node("Actions/Start").pressed.emit()
	for i in 120:
		if is_instance_valid(menu.prologue):
			break
		await process_frame
	if not is_instance_valid(menu.prologue):
		push_error("no prologue")
		quit(1)
		return
	await frames(8)
	menu.cancel_prologue()
	await frames(4)
	menu._village_prefetch_packed = null
	menu._village_prefetch_path = ""
	menu.enter_village()
	for i in 900:
		if not is_instance_valid(menu) or current_scene != menu:
			break
		await process_frame
	var village = current_scene
	if not is_instance_valid(village) or not ("startup_complete" in village) or not village.startup_complete:
		push_error("fallback enter failed")
		quit(1)
		return
	print("fallback_smoke_ok")
	await preload("res://tests/support/release_fixture.gd").finish(self)
	quit(0)

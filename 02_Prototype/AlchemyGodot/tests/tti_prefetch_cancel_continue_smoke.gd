extends SceneTree
## cancel clears prefetch gen; Continue/no-cover enter_village must not crash.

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
	var gen0: int = menu._village_prefetch_gen
	await frames(8)
	menu.cancel_prologue()
	await frames(4)
	if menu._village_prefetch_gen <= gen0:
		push_error("cancel did not bump prefetch gen")
		quit(1)
		return
	menu.enter_village()
	for i in 600:
		if not is_instance_valid(menu) or current_scene != menu:
			break
		await process_frame
	var village = current_scene
	if not is_instance_valid(village) or not ("startup_complete" in village) or not village.startup_complete:
		push_error("no-cover enter_village failed")
		quit(1)
		return
	print("cancel_continue_ok")
	await preload("res://tests/support/release_fixture.gd").finish(self)
	quit(0)

extends SceneTree
## Direct enter_village with no prefetch → must sync-fallback and enter.

func _initialize() -> void:
	run.call_deferred()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2); return
	create_timer(60.0).timeout.connect(func(): push_error("timeout"); quit(1))
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames(4)
	menu.enter_village()
	for i in 900:
		if not is_instance_valid(menu) or current_scene != menu:
			break
		await process_frame
	var village = current_scene
	if not is_instance_valid(village) or not village.startup_complete:
		push_error("direct fallback failed")
		quit(1); return
	if village.player != null and village.player.locked:
		push_error("player still locked")
		quit(1); return
	print("sync_fallback_direct_ok")
	await preload("res://tests/support/release_fixture.gd").finish(self)
	quit(0)

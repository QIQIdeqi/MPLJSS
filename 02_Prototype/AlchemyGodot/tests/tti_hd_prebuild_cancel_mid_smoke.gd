extends SceneTree
## cancel_prologue while GreyfordV2 worker prebuild is mid-build, then Continue-like enter.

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
	create_timer(120.0).timeout.connect(func(): push_error("timeout"); quit(1))
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu)
	current_scene = menu
	await frames(4)
	menu.get_node("Actions/Start").pressed.emit()
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and not menu._hd_prebuild_busy:
		await process_frame
	if not menu._hd_prebuild_busy:
		push_error("prebuild never started"); quit(1); return
	var source := weakref(menu._village_prefetch_packed) as WeakRef
	menu.cancel_prologue()
	if menu._village_prefetch_packed or not source.get_ref() or not ResourceLoader.has_cached("res://art/village_v2/placement_textures.tres"):
		push_error("Cancel must clear the menu selection while preserving in-use artwork")
		quit(1); return
	while menu._hd_prebuild_busy:
		await process_frame
	await frames(2)
	if is_instance_valid(menu._hd_prebuild_scenery) or menu._hd_prebuild_source:
		push_error("prebuild scenery still held after cancel settle")
		quit(1); return
	var ok: bool = await menu.enter_village()
	await preload("res://tests/support/release_fixture.gd").finish(self)
	print("hd_prebuild_cancel_mid_ok=", ok)
	quit(0 if ok else 1)

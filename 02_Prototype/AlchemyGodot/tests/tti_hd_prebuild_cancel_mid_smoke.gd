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
	var initial_auto_close := auto_accept_quit
	await frames(4)
	menu.get_node("Actions/Start").pressed.emit()
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline and not menu._hd_prebuild_busy:
		await process_frame
	if not menu._hd_prebuild_busy:
		push_error("prebuild never started"); quit(1); return
	if OS.get_cmdline_user_args().has("--close-during-prebuild"):
		if not initial_auto_close or auto_accept_quit:
			push_error("menu did not take ownership of close during prebuild")
			quit(1)
			return
		var generation: int = menu._village_prefetch_gen
		menu.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		menu.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		while menu._hd_prebuild_busy:
			await process_frame
		var retired: bool = menu._quitting and menu._village_prefetch_gen == generation + 1 \
			and not is_instance_valid(menu._hd_prebuild_scenery) and not menu._hd_prebuild_source \
			and not is_instance_valid(load(menu.HD_WORLD_PATH).prebuilt_scenery)
		if not retired:
			push_error("close did not retire exactly one scenery generation")
			quit(1)
		print("hd_prebuild_close_mid_ok=", retired)
		# The real close handler owns the successful exit.
		return
	var source := weakref(menu._village_prefetch_packed) as WeakRef
	menu.cancel_prologue()
	if menu._village_prefetch_packed or not source.get_ref() or not ResourceLoader.has_cached("res://levels/village_models.tres"):
		push_error("Cancel must clear the menu selection while preserving in-use artwork")
		quit(1); return
	# A cache hit alone can come from the prebuild worker racing the loader.
	# The source pack itself must keep these dependencies alive through cancel.
	var pack := load("res://levels/village_models.tres")
	var tiles: Array = pack.get_meta("_surfaces")
	for path in ["tile_dirt_road", "tile_grass", "tile_soil_furrow"]:
		if not tiles.any(func(texture): return texture.resource_path == "res://art/village_v2/block1_sw/" + path + ".png"):
			push_error("Placement list is missing " + path)
			quit(1)
			return
	var meshes: Array = pack.get_meta("_models")
	for id in ["apothecary", "rotor", "mill_mount", "staked_tomato"]:
		if not meshes.any(func(mesh): return mesh is ArrayMesh and mesh.resource_path == "res://art/hd2d/models/village/" + id + ".res"):
			push_error("Placement list is missing " + id)
			quit(1)
			return
	while menu._hd_prebuild_busy:
		await process_frame
	await frames(2)
	if is_instance_valid(menu._hd_prebuild_scenery) or menu._hd_prebuild_source:
		push_error("prebuild scenery still held after cancel settle")
		quit(1); return
	var ok: bool = await menu.enter_village()
	ok = ok and auto_accept_quit == initial_auto_close
	await preload("res://tests/support/release_fixture.gd").finish(self)
	print("hd_prebuild_cancel_mid_ok=", ok)
	quit(0 if ok else 1)

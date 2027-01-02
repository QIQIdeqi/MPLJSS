extends SceneTree
## godot --headless --path . -s res://tests/loading_menu_smoke.gd -- --loading-test
## Exercise the same animated route used by windowed play, with a separate save.
const RELEASE := preload("res://tests/support/release_fixture.gd")
const PROFILE := preload("res://scripts/run/profile_store.gd")
const QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
const MENU := "res://scenes/menu.tscn"
var path := "user://qa/loader_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var checks := 0
var failures := 0
var saw_spawn_fault := false
var saw_cancel := false

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, detail: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)
	return ok

func wait_until(done: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while not done.call() and Time.get_ticks_msec() < deadline:
		await process_frame
		OS.delay_usec(500)
	return done.call()

func _break_spawn(candidate: Node) -> void:
	if candidate.scene_file_path == "res://scenes/levels/village_greyford.tscn":
		candidate.ready.connect(func():
			check(not candidate.startup_complete and not candidate.can_process() and root.has_node("LoadingCover/Art"),
					"Village while assembling is frozen and cannot pass the startup gate")
		, CONNECT_ONE_SHOT)
		candidate.village_assembled.connect(func():
			saw_spawn_fault = candidate.startup_complete and root.has_node("LoadingCover/Art") and not candidate.can_process()
			candidate.player.position += Vector2(10000, 10000)
		, CONNECT_ONE_SHOT)

func _cancel_assembly(candidate: Node) -> void:
	if candidate.scene_file_path != "res://scenes/levels/village_greyford.tscn":
		return
	candidate.ready.connect(func():
		saw_cancel = candidate.slice_village and not candidate.startup_complete and not candidate.can_process() \
				and root.has_node("LoadingCover/Art") and is_instance_valid(candidate.entry_select_ui)
		candidate.call_deferred("queue_free")
	, CONNECT_ONE_SHOT)


func _visit() -> void:
	var menu = load(MENU).instantiate()
	menu.save_path = path
	root.add_child(menu)
	current_scene = menu
	var catalog := load("res://levels/catalog.tres")
	var village = catalog.find_level(&"village_greyford")
	var original: String = village.scene_path
	# The cached pack must not outlive a failed attempt at a different scene.
	if not check(await wait_until(func(): return menu._village_prefetch_packed != null), "Completed profile warms the village"):
		return
	check(not menu._hd_prebuild_busy and not is_instance_valid(load(menu.HD_WORLD_PATH).prebuilt_scenery),
		"The title has not created a playable town")
	var old_hash := FileAccess.get_sha256(path)
	village.scene_path = "res://scenes/lilita.tscn"
	menu.get_node("Actions/Continue").pressed.emit()
	var overlay := root.get_node_or_null("LoadingCover/Art")
	menu.get_node("Actions/Continue").pressed.emit()
	check(is_instance_valid(overlay) and root.get_node_or_null("LoadingCover/Art") == overlay,
		"Only one cover on duplicate confirmation")
	var recovered := await wait_until(func(): return not root.has_node("LoadingCover"))
	village.scene_path = original
	if not check(recovered and is_instance_valid(menu) and current_scene == menu, "Incorrect catalog entry returns to menu"):
		return
	check(not menu._entering_village and not menu._village_prefetch_packed and menu.message.visible,
		"Failure releases inputs and stale resource")
	check(FileAccess.get_sha256(path) == old_hash, "Failed entry did not touch the save")
	# Dropping the staged Node must not suspend the owner forever, charge
	# items, expose a half-mounted world or poison the next scenery handoff.
	root.child_entered_tree.connect(_cancel_assembly)
	menu.get_node("Actions/Continue").pressed.emit()
	recovered = await wait_until(func(): return not root.has_node("LoadingCover"))
	root.child_entered_tree.disconnect(_cancel_assembly)
	if not check(saw_cancel and recovered and is_instance_valid(menu) and current_scene == menu
			and not menu._entering_village and menu.message.visible and menu.can_process(), "Cancelled mount can retry from live menu"):
		return
	check(FileAccess.get_sha256(path) == old_hash, "Interrupted mount leaves profile intact")
	check(not is_instance_valid(load(menu.HD_WORLD_PATH).prebuilt_scenery), "Interrupted mount drops unclaimed scenery")
	# A valid PackedScene and startup_complete are insufficient: a broken
	# spawn must not expose a world or dispose of the title's retry controls.
	root.child_entered_tree.connect(_break_spawn)
	menu.get_node("Actions/Continue").pressed.emit()
	recovered = await wait_until(func(): return not root.has_node("LoadingCover"))
	root.child_entered_tree.disconnect(_break_spawn)
	if not check(saw_spawn_fault and recovered and is_instance_valid(menu) and current_scene == menu,
			"Invalid spawn rolls back under cover"):
		return
	check(not menu._entering_village and menu.message.visible, "Player can retry after invalid spawn")
	check(FileAccess.get_sha256(path) == old_hash, "Invalid spawn did not replace save")
	menu.get_node("Actions/Continue").pressed.emit()
	check(root.has_node("LoadingCover/Art"), "Retry covered")
	var menu_id: int = menu.get_instance_id()
	if not check(await wait_until(func(): return current_scene != null and current_scene.get_instance_id() != menu_id and not root.has_node("LoadingCover")), "Corrected catalog can retry"):
		return
	check(current_scene.startup_complete and current_scene.level_id == &"village_greyford", "Playable village")
	var gate := preload("res://scripts/loading/village_gate.gd")
	var player_feet := current_scene.get_node("Actors/Lilita/Feet") as CollisionShape2D
	player_feet.disabled = true
	check(not gate.ready(current_scene), "No disabled player collider")
	player_feet.disabled = false
	var world = current_scene.village_view.world_view
	var camera: Camera3D = world.camera
	world.camera = null
	check(not gate.ready(current_scene), "No unbound camera")
	world.camera = camera
	var pose: Texture2D = world.walker_card.texture
	world.walker_card.texture = null
	check(not gate.ready(current_scene), "No untextured player")
	world.walker_card.texture = pose
	var codex = current_scene.workbench_ui.skill_page
	current_scene.workbench_ui.skill_page = null
	check(not gate.ready(current_scene), "No incomplete workshop codex")
	current_scene.workbench_ui.skill_page = codex
	check(gate.ready(current_scene), "Ready after critical dependencies restored")
	check(current_scene.save.get_value("village", "coins", 0) == 47, "Same profile used on retry")
	check(not is_instance_valid(load("res://scripts/hd_village.gd").prebuilt_scenery), "Scenery consumed once")
	check(await wait_until(func(): return not root.has_node("StoryBookHandoff")), "Input mask retires after reveal")

func _run() -> void:
	if "--migration-test" in OS.get_cmdline_user_args() or ("--loading-test" not in OS.get_cmdline_user_args() and DisplayServer.get_name() == "headless"):
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var data := ConfigFile.new()
	data.set_value("village", "coins", 47)
	var quest := QUEST.new()
	quest.setup(load("res://stories/town_quest_plan.tres"), data)
	quest.set_opening_completed()
	if check(PROFILE.write_save(data, path) == OK, "Writable isolated fixture"):
		await _visit()
	await RELEASE.finish(self)
	print("LOADING_MENU ", checks - failures, "/", checks)
	quit(int(failures > 0))

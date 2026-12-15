extends SceneTree
## Real-time frame intervals. Run with an uncapped presentation rate, no
## --fixed-fps, -- --migration-test, and one of --classic-art / --hd2d-art.
## This is a reproducible stationary camera sample, not a gameplay replay.
const ART := preload("res://scripts/hd2d/art_direction.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const LEVELS := preload("res://levels/catalog.tres")
const WARM := 84
const COUNT := 240
var options
var preset := 2
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless" or "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	preset = clampi(int(OS.get_environment("HD_QUALITY")), 0, 2) if OS.has_environment("HD_QUALITY") else 2
	options = root.get_node("GameSettings")
	options.write_value("graphics", "vsync", 0)
	options.write_value("graphics", "quality", QUALITY.encode(QUALITY.PRESETS.values()[preset]))
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if "--full-hd" in OS.get_cmdline_user_args():
		root.size = Vector2i(1920,1080)
	await process_frame
	print("HD2D_FRAME_DEVICE ",RenderingServer.get_video_adapter_name()," ",RenderingServer.get_current_rendering_method(),
		" ",root.size," vsync=", DisplayServer.window_get_vsync_mode()," hd=",ART.enabled()," tier=",preset," samples=",COUNT)
	seed(6182)
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await _measure("menu")
	var then := Time.get_ticks_usec()
	if not await menu.enter_village():
		push_error("Cannot enter registered village")
		quit(1)
		return
	print("HD2D_DIRECT_MS ",(Time.get_ticks_usec() - then) / 1000.0)
	var village = current_scene
	var sky = village.village_view.world_view
	sky.cycle_time = 0.0
	sky.weather.elapsed = 0.0
	await _measure("village")
	sky.weather.upcoming.clear()
	sky.weather.upcoming.append(sky.WEATHER.Kind.RAIN)
	sky.preview_next_weather()
	sky.weather.advance(1.5, sky.walker_card.position)
	sky.weather.elapsed = 0.0
	await _measure("rain")
	await _drop()
	for id: StringName in [&"greyford_01",&"capital_05_boss",&"greyford_wilds"]:
		seed(6199)
		var info = LEVELS.find_level(id)
		if not info:
			push_error("Missing level " + id)
			failures += 1
			continue
		var stage = load(info.scene_path).instantiate()
		stage.field_seed = 26 if id == &"greyford_wilds" else 4096
		root.add_child(stage)
		current_scene = stage
		await process_frame
		if not stage.startup_complete or not is_instance_valid(stage.hd_view):
			push_error("Failed stage " + id)
			failures += 1
		else:
			await _measure(id)
		await _drop()
	print("HD2D_FRAME_END failures=",failures)
	var end := Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < end:
		OS.delay_msec(4)
		await process_frame
	quit(int(failures != 0))


func _drop() -> void:
	unload_current_scene()
	for i in 6:
		await process_frame


func _measure(label: String) -> void:
	for i in WARM:
		await process_frame
	var pixels := Vector2i.ZERO
	var viewport := current_scene.find_children("*","SubViewportContainer",true,false)
	for container: SubViewportContainer in viewport:
		if container.get_child_count() and container.get_child(0) is SubViewport:
			pixels = container.get_child(0).size
			break
	var intervals := PackedFloat64Array()
	var tri := PackedInt32Array()
	var calls := PackedInt32Array()
	var start := Time.get_ticks_usec()
	var last := start
	for i in COUNT:
		await process_frame
		var now := Time.get_ticks_usec()
		intervals.append((now - last) / 1000.0)
		last = now
		tri.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		calls.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	intervals.sort()
	tri.sort()
	calls.sort()
	print("HD2D_FRAME ", JSON.stringify({"scene":label, "surface":str(pixels), "scale":QUALITY.current().render_scale,
		"ms50": intervals[COUNT / 2], "ms95":intervals[ceil(COUNT * .95) - 1],
		"ms99":intervals[ceil(COUNT * .99) - 1],"worst":intervals[-1],"fps":snappedf(1000000.0 * COUNT / (last-start),.1),
		"draws":calls[COUNT / 2],"primitives":tri[COUNT / 2],"nodes": get_node_count(),
		"video_mib":snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.,.1)}))

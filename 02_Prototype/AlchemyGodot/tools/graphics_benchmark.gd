extends SceneTree
## Visual benchmark, not a gameplay balance test. See graphics_benchmark.md.
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const EVENTS := preload("res://scripts/world_events/catalog.gd")
const TIERS := ["low", "medium", "high"]
const SEED := 26
const LEVEL := "res://scenes/levels/greyford_wilds.tscn"
const ROUTES := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const STREAM_KEY := Vector2i.RIGHT
const STREAM_SPEED := 240.0
var route := PackedVector2Array()
var route_index := 0
var crossed := false
var mounted := false
var measuring := false
var round_id := 0
var field
var center: Vector2
var ticks := 0
var seconds := 20.0
var warmup := 5.0
var results := []
var expected_count := -1
const PRESSURE := preload("res://scripts/world_events/pressure.gd")
var first_wave_size := 0
var second_wave_size := 0

func _initialize() -> void:
	run.call_deferred()

func option(key: String, fallback: String) -> String:
	var prefix := "--" + key + "="
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback

func run() -> void:
	var preset := option("preset", "all")
	var rounds := option("rounds", "1").to_int()
	var suite := option("suite", "all")
	seconds = option("seconds","20").to_float()
	warmup = option("warmup","5").to_float()
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("--migration-test") \
			or (preset != "all" and not preset in TIERS) or seconds < 1 or warmup < 1 \
			or not suite in ["all", "combat", "stream"] or rounds not in [1, 2, 3] \
			or seconds + warmup > 75 or Engine.physics_ticks_per_second != 60 or "--fixed-fps" in OS.get_cmdline_args():
		printerr("Requires rendering, --migration-test, preset all/low/medium/high suite all/combat/stream, 1..3 rounds and 1..75s incl. warmup; no fixed FPS")
		quit(2)
		return
	var service := root.get_node("GameSettings")
	service.write_value("graphics","fps",0)
	service.write_value("graphics","vsync",0)
	var adapter := RenderingServer.get_video_adapter_name()
	var software := false
	for impl in ["llvmpipe","lavapipe","swiftshader","microsoft basic","software","warp","virtualbox"]:
		software = software or adapter.to_lower().contains(impl)
	var report := {
		"physics_hz":Engine.physics_ticks_per_second, "audio":AudioServer.get_driver_name(),
		"godot":Engine.get_version_info().string, "os":OS.get_name()+" "+OS.get_version(),
		"cpu":OS.get_processor_name(), "threads":OS.get_processor_count(),
		"ram_bytes":OS.get_memory_info().get("physical",-1),
		"gpu":adapter, "vendor":RenderingServer.get_video_adapter_vendor(),
		"api":RenderingServer.get_video_adapter_api_version(),
		"renderer":RenderingServer.get_current_rendering_method(),
		"driver":RenderingServer.get_current_rendering_driver_name(),
		"software_detected":software,
		"seed":SEED, "level":LEVEL, "rounds":rounds, "suite":suite, "warmup_s":warmup, "requested_s":seconds,"results":results,
	}
	physics_frame.connect(move_hero)
	for turn in rounds:
		round_id = turn + 1
		for position in TIERS.size():
			var idx := (position + turn) % TIERS.size()
			if preset != "all" and preset != TIERS[idx]:
				continue
			service.write_value("graphics","quality",QUALITY.encode(QUALITY.PRESETS.values()[idx]))
			Engine.max_fps = 0
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			for part in ["combat","stream"]:
				if suite != "all" and part != suite:
					continue
				if not await trial(idx, part == "stream"):
					printerr("Invalid fixture: ", TIERS[idx], "/", part, "; no report written")
					quit(1)
					return
				field.queue_free()
				field = null
				await process_frame
				await process_frame
	report["target_60fps"] = assess(report)
	var path := option("output","user://graphics_benchmark.json")
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file:
		printerr("Cannot open ", path)
		quit(1)
		return
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("BENCHMARK ",ProjectSettings.globalize_path(path))
	quit()

func assess(report: Dictionary) -> Dictionary:
	var gate_rows: Array = report.results.filter(func(row: Dictionary) -> bool: return row.preset == "low")
	var eligible: bool = OS.get_name() == "Windows" and not report.software_detected \
		and not report.gpu.is_empty() and report.suite == "all" and report.requested_s >= 20.0 \
		and gate_rows.size() == 3 * report.rounds
	var passes := true
	for row: Dictionary in gate_rows:
		if row.samples < 1000 or row.elapsed_s < 20.0 or row.vsync_mode != 0 or row.max_fps != 0 \
				or not row.target_resolution or not is_equal_approx(row.scale_3d, row.profile.render_scale):
			eligible = false
		if row.avg_fps < 60.0 or row.frame_ms.p95 > 1000.0/60.0 or row.low_1pct_fps < 50.0:
			passes = false
	var gate := "待目标硬件实测"
	if eligible:
		gate = "未达标"
		if passes:
			gate = "三轮基准通过，仍需核对目标硬件和真人场景" if report.rounds == 3 else "本轮通过，仍需三轮及场景验收"
	return {"assessment":gate, "min_avg_fps":60.0, "max_p95_ms":1000.0/60.0,
		"min_1pct_low":50.0, "min_frames_per_scene":1000,
		"scope":"Windows 1280x720 | low | outdoor, dense waves and streaming"}

func move_hero() -> void:
	if field == null or not field.is_physics_processing():
		return
	field.hurt_cooldown = 10.0
	if route.is_empty():
		field.player.position = center + Vector2(48 * sin(TAU * ticks / (4.0 * Engine.physics_ticks_per_second)), 0)
	elif measuring:
		var step := STREAM_SPEED / Engine.physics_ticks_per_second
		field.player.position = field.player.position.move_toward(route[route_index], step)
		if field.player.position.is_equal_approx(route[route_index]):
			route_index += 1
			if route_index == route.size() and not mounted:
				route_index -= 1 # A slow renderer must finish painting the new bank before returning.
			elif route_index == route.size():
				route.reverse()
				route_index = 1
		crossed = crossed or field.chunk_at(field.player.position) == STREAM_KEY
	ticks += 1

func trial(idx: int, stream: bool) -> bool:
	route.clear()
	route_index = 0
	crossed = false
	mounted = false
	measuring = false
	seed(SEED)
	root.get_node("RunConfig").entry_id = "graphics-%d-%s" % [SEED,"stream" if stream else "combat"]
	field = load(LEVEL).instantiate()
	field.field_seed = SEED
	field._seed_prepared = true
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	if not field.startup_complete or not field.stage_active:
		return false
	field.player.set_physics_process(false)
	field.level = 10
	var cfg = field.enemy_config
	field.enemy_config = null
	var event = field.world_events
	center = field.chunks[Vector2i.ZERO].sites.front().position
	field.place_player_for_gate(center)
	event.set_chunk_sites(Vector2i.ZERO,[{"id":"bench","position":center,"radius":335.0,"profile":"open","kind":EVENTS.Kind.WAVES}])
	RenderingServer.render_loop_enabled = false
	for i in 300:
		field._stream()
		event.tick(0.0)
		await process_frame
		if i > 5 and field._art_painters.is_empty() and field._chunk_art.has(Vector2i.ZERO) \
				and field._terrain_jobs.is_empty() and field._route_jobs.is_empty():
			break
		if i == 299:
			RenderingServer.render_loop_enabled = true
			return false
	RenderingServer.render_loop_enabled = true
	print("READY ", TIERS[idx], " ",center," ",event.state," ",event.kind)
	if event.kind != EVENTS.Kind.WAVES or event.state != event.State.OFFERED:
		return false
	if stream:
		# Traverse the real walkable mask. Do not mount the neighbour by hand.
		var grid = field._chunk_space[Vector2i.ZERO]
		var seam: Dictionary = field.chunks[Vector2i.ZERO].seams[STREAM_KEY]
		var nav := ROUTES.build(grid, 16.0)
		route = nav.get_point_path(grid.point_cell(center), seam.cell - STREAM_KEY * 3)
		if route.is_empty() or field.chunks.has(STREAM_KEY):
			return false
		for i in range(-3,4):
			route.append(seam.position + Vector2(STREAM_KEY) * grid.cell * (i + .5))
		return await sample(idx,"stream",0)
	if not await sample(idx,"outdoor",0):
		return false
	field.enemy_config = cfg
	field.rng.seed = SEED
	field.player.position = center
	if not event.interact():
		return false
	# V0.2.20 has eight enemies in the first wave at level 10. Keep
	# the >=16 stress requirement, and check the *real* first wave before
	# overlaying the full second group for the synthetic density test.
	first_wave_size = PRESSURE.wave_size(0, event.pressure_budget)
	second_wave_size = 0
	print("EVENT first=", event.mobs().size(), " expected=", first_wave_size)
	if event.waves != 1 or event.mobs().size() != first_wave_size:
		return false
	if first_wave_size < 16:
		second_wave_size = PRESSURE.wave_size(1, event.pressure_budget)
		if event.spawn_group(center, second_wave_size, "wave", -1, 0.86) != second_wave_size:
			return false
	var count: int = event.mobs().size()
	if count < 16 or count != first_wave_size + second_wave_size or (expected_count != -1 and count != expected_count):
		return false
	expected_count = count
	for mob in event.mobs():
		mob.hp = 1e8
		mob.max_hp = mob.hp
	field.enemy_config = null
	return await sample(idx,"dense_waves",count)

func sample(idx: int, scenario: String, count: int) -> bool:
	ticks = 0
	field.set_physics_process(true)
	var rig = field.hd_view.world_view
	rig.weather.current = rig.weather.Kind.RAIN
	rig.weather.rain.emitting = true
	rig.weather.snow.emitting = false
	var frames := PackedFloat64Array()
	var draws := PackedFloat64Array()
	var physics := PackedFloat64Array()
	var process := PackedFloat64Array()
	var render_objects := PackedInt32Array()
	var render_primitives := PackedInt32Array()
	var render_vram := PackedInt64Array()
	var static_memory := PackedInt64Array()
	var nodes := PackedInt32Array()
	var objects := PackedInt32Array()
	var physics_ticks := PackedInt32Array()
	var texture_memory := PackedInt64Array()
	var buffer_memory := PackedInt64Array()
	var hero_x := PackedFloat32Array()
	var hero_y := PackedFloat32Array()
	var priming_ms := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	var priming_stamp := start
	var previous := 0
	var first_tick := 0
	var warm_frames := 0
	var is_stream := scenario == "stream"
	var mount_frame := -1
	var cross_frame := -1
	while true:
		rig.cycle_time = 2.0
		rig.weather.elapsed = 0.0
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		if field.ended or field.enemies.size() != count or paused:
			printerr("Drift: ",field.ended, " ",field.enemies.size(), " vs ",count," paused=",paused)
			return false
		if previous == 0:
			warm_frames += 1
			priming_ms.append((now - priming_stamp) * 0.001)
			priming_stamp = now
			# Slow software drivers may spend the whole warm-up compiling one frame.
			if now - start < warmup * 1e6 or warm_frames < 5 or ticks < 15:
				continue
			start = now
			previous = now
			first_tick = ticks
			measuring = true
			continue
		frames.append((now-previous)*0.001)
		previous = now
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000)
		process.append(Performance.get_monitor(Performance.TIME_PROCESS)*1000)
		render_objects.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)))
		render_primitives.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
		render_vram.append(int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
		static_memory.append(int(Performance.get_monitor(Performance.MEMORY_STATIC)))
		nodes.append(get_node_count())
		objects.append(int(Performance.get_monitor(Performance.OBJECT_COUNT)))
		physics_ticks.append(ticks - first_tick)
		texture_memory.append(int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)))
		buffer_memory.append(int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)))
		hero_x.append(field.player.position.x)
		hero_y.append(field.player.position.y)
		if is_stream:
			if mount_frame == -1 and field._chunk_art.has(STREAM_KEY):
				mount_frame = frames.size()
			if cross_frame == -1 and crossed:
				cross_frame = frames.size()
			mounted = mounted or (mount_frame > 0 and not field._art_painters.has(STREAM_KEY) \
				and field._chunk_art.has(STREAM_KEY))
			if now - start > (seconds + 90.0) * 1e6:
				printerr("Incomplete streaming route: mount=", mount_frame, ", crossed=", cross_frame)
				return false
		if now - start >= seconds * 1e6 and (not is_stream or (mounted and crossed)):
			break
	measuring = false
	field.set_physics_process(false)
	# Fixed-step simulations cannot be compared as wall-clock throughput.
	# This also catches an unexpectedly fast simulation after engine argument parsing.
	var simulated := (ticks - first_tick) / float(Engine.physics_ticks_per_second)
	if simulated > (previous - start) * 1e-6 + 0.25:
		printerr("Physics ahead of wall clock")
		return false
	if ticks == first_tick or distribution(draws).mean <= 0 or QUALITY.current().tier != idx:
		return false
	var view: Viewport = rig.get_viewport()
	var raw := {"frame_ms":frames.duplicate(),"calls":draws.duplicate(),"objects":objects,
		"primitives":render_primitives,"render_objects":render_objects,"video_bytes":render_vram,
		"nodes":nodes,"static_bytes":static_memory,"ticks":physics_ticks,
		"texture_bytes":texture_memory,"buffer_bytes":buffer_memory,"warmup_ms":priming_ms,
		"hero_x":hero_x,"hero_y":hero_y,
		"physics_monitor_ms":physics.duplicate(),"process_monitor_ms":process.duplicate()}
	var stats := distribution(frames)
	frames.sort()
	var tail := frames.slice(frames.size()-ceili(frames.size()*0.01))
	var row := {
		"warmup_frames":warm_frames, "warmup_ticks":first_tick,
		"round":round_id, "preset":TIERS[idx],"profile":QUALITY.current().duplicate(),"scenario":scenario,
		"enemies":count,"anchor":str(center),"physics_ticks":ticks-first_tick,
		"target_resolution":DisplayServer.window_get_size() == Vector2i(1280,720) and view.get_visible_rect().size == Vector2(1280,720),
		"window":str(DisplayServer.window_get_size()),"scene_view":str(view.get_visible_rect().size),
		"scale_3d":view.scaling_3d_scale, "vsync_mode":DisplayServer.window_get_vsync_mode(),
		"max_fps":Engine.max_fps,"samples":frames.size(),"elapsed_s":(previous-start)*1e-6,
		"avg_fps":1000.0/stats.mean,"low_1pct_fps":1000.0/distribution(tail).mean,
		"frame_ms":stats,"draw_calls":distribution(draws),"physics_monitor_ms":distribution(physics),
		"process_monitor_ms":distribution(process),"short_sample":frames.size()<100,
	}
	if is_stream:
		row["stream"] = {"target":str(STREAM_KEY), "speed_px_s":STREAM_SPEED, "ground_frame":mount_frame,
			"cross_frame":cross_frame, "art_complete":mounted, "max_ms":frames[-1]}
	if scenario == "dense_waves":
		row["waves"] = {"first":first_wave_size, "overlap_fixture":second_wave_size}
	row["over_16_67"] = 0
	row["over_33_3"] = 0
	for dt in frames:
		row.over_16_67 += int(dt > 16.67)
		row.over_33_3 += int(dt > 33.3)
	print("SAMPLE ",row)
	row["raw"] = raw
	results.append(row)
	return true

func distribution(values: PackedFloat64Array) -> Dictionary:
	values.sort()
	var total := 0.0
	for value in values:
		total += value
	var result := {"mean":total/values.size()}
	for percentile in [50,95,99]:
		result["p%d"%percentile] = values[ceili(values.size()*percentile/100.0)-1]
	return result

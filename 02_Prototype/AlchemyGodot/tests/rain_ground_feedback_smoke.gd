extends SceneTree

const WEATHER := preload("res://scripts/hd_village_weather.gd")
const VILLAGE_MAP := preload("res://scripts/village_v2_gameplay_runtime.gd")
const STAGES := ["village_greyford", "greyford_01", "greyford_01_boss"]
const ACTIONS := [&"move_right", &"move_left", &"move_down", &"move_up"]

var checks := 0
var failures := 0
var rain_runs := 0
var reflection_runs := 0
var stage
var rig
var village := false
var directory := OS.get_environment("ALCHEMY_WEATHER_CAPTURE")
var played_steps: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
	else:
		print("PASS ", label)
	return ok

func draw_frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw

func shot(label: String, tex: Texture2D = null) -> void:
	if not directory.is_empty():
		var image := (root.get_texture() if tex == null else tex).get_image()
		check(image != null and image.save_png(directory.path_join(label + ".png")) == OK, "capture " + label)

func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless":
		printerr("Run with a GPU and -- --migration-test (isolated saves).")
		quit(2)
		return
	if not directory.is_empty() and DirAccess.make_dir_recursive_absolute(directory) != OK:
		quit(2)
		return
	for id: String in STAGES:
		village = id == STAGES[0]
		stage = load("res://scenes/levels/%s.tscn" % id).instantiate()
		if not village:
			stage.field_seed = 773
		root.add_child(stage)
		current_scene = stage
		await draw_frames(3)
		rig = stage.village_view.world_view if village else stage.hd_view.world_view
		stage.player.footstep.connect(record_step)
		if id == "greyford_01_boss":
			for tick in 180:
				if not stage.player.locked:
					break
				await physics_frame
			check(not stage.player.locked, "Boss preparation completes before walking")
		set_weather(WEATHER.Kind.CLEAR)
		if village:
			rig.puddles.invalidate_layout(773)
			stage.player.position = pixel(Vector2(-7.8, 3.45))
			rig.street_view = true
		rig.update_view(0.0)
		check_angles(id)
		if village:
			await test_dry_steps()
			stage.player.position = pixel(Vector2(-7.8, 3.45))
			rig.street_view = true
			rig.update_view(0.0)
			await compare_focus()
		await test_rain(id)
		stage.queue_free()
		await process_frame
		await process_frame
	check(rain_runs == STAGES.size() and reflection_runs == STAGES.size(), "all three rain and reflection checks completed")
	print("RAIN_GROUND_FEEDBACK checks=", checks, " failures=", failures)
	quit(1 if failures else 0)

func check_angles(id: String) -> void:
	for i in (2 if village else 3):
		if village:
			rig.street_view = i == 0
		else:
			rig.view_angle = i
		rig.update_view(0.0)
		var lens: CameraAttributesPractical = rig.camera.attributes
		var depth: float = -rig.camera.to_local(world_feet() + Vector3.UP * (0.4 if village else 0.39)).z
		check(lens.dof_blur_near_enabled and lens.dof_blur_far_enabled and lens.dof_blur_amount <= 0.05
				and lens.dof_blur_amount > 0.0 and lens.dof_blur_far_distance > depth + 2.5
				and lens.dof_blur_near_distance < depth - 1.5, "%s view %d gently focuses the playable ground" % [id, i])
	if not village:
		rig.view_angle = 1
		rig.update_view(0.0)

func compare_focus() -> void:
	if directory.is_empty():
		return
	paused = true
	await draw_frames(3)
	shot("village_focus_after")
	var lens: CameraAttributesPractical = rig.lens
	var depth: float = -rig.camera.to_local(world_feet() + Vector3.UP * 0.4).z
	# The preceding build's village lens, temporarily reapplied to the identical frame.
	lens.dof_blur_amount = 0.105
	lens.dof_blur_near_distance = depth - 1.12
	lens.dof_blur_far_distance = depth + 1.23
	lens.dof_blur_near_transition = 2.0
	lens.dof_blur_far_transition = 3.3
	await draw_frames(3)
	shot("village_focus_before")
	lens.dof_blur_amount = 0.04
	lens.dof_blur_near_transition = 3.0
	lens.dof_blur_far_transition = 4.5
	rig.update_view(0.0)
	paused = false

func world_feet() -> Vector3:
	return rig.mapping.world_at(stage.player.position) if village else rig.surface_at(stage.player.position)

func pixel(xz: Vector2) -> Vector2:
	return rig.mapping.to_pixel(Vector3(xz.x, 0, xz.y)) if village else xz / rig.UNITS_PER_PIXEL

func set_weather(kind: int) -> void:
	rig.weather.upcoming.assign([kind])
	rig.preview_next_weather()
	rig.weather.elapsed = 0.0

func record_step() -> void:
	var audio = stage.player.footsteps
	var voice: AudioStreamPlayer = audio.voices[1 - audio.next_voice]
	if voice.playing and voice.stream != null:
		var path := voice.stream.resource_path
		played_steps.append("snow" if path in preload("res://scripts/lilita_footsteps.gd").SNOW_MEDIA
				else path.get_file().get_basename().get_slice("_", 0))

func drive(direction: Vector2) -> void:
	var strengths := [direction.x, -direction.x, direction.y, -direction.y]
	for i in ACTIONS.size():
		if strengths[i] > 0.0:
			Input.action_press(ACTIONS[i], strengths[i])
		else:
			Input.action_release(ACTIONS[i])

func clear_walk(start: Vector2, travel: Vector2) -> bool:
	var initial: Transform2D = stage.player.global_transform
	initial.origin = pixel(start)
	return not stage.player.test_move(initial, pixel(start + travel) - initial.origin, null, 0.08, true)

func walk_step(start: Vector2, direction: Vector2, sound: String) -> bool:
	stage.player.position = pixel(start)
	rig.update_view(0.0)
	await physics_frame
	await physics_frame
	var origin: Vector2 = stage.player.position
	played_steps.clear()
	drive(direction)
	for frame in 20:
		await physics_frame
		if not played_steps.is_empty():
			break
	drive(Vector2.ZERO)
	return check(stage.player.position.distance_to(origin) >= 16.0 and played_steps.has(sound),
			"walk plays %s stream, travelled %.1f px, heard %s" % [sound, origin.distance_to(stage.player.position), played_steps])

func test_dry_steps() -> void:
	# Use the actual farm, riverbank and plaza; for each material select a walkable
	# stretch with the same surface at both the approach and the foot strike.
	var found := {}
	for z in range(-6, 16):
		for x in range(-21, 10):
			var p := Vector2(x, z) * 0.5
			var surface: StringName = rig.dry_surface_at(p)
			if surface not in [&"grass", &"dirt", &"wood", &"stone"] or found.has(surface):
				continue
			if surface == &"dirt" and not is_finite(rig.puddle_ground_height(p)):
				continue
			for d: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
				if rig.dry_surface_at(p + d * 0.32) == surface and clear_walk(p, d * 0.34):
					found[surface] = true
					await walk_step(p, d, String(surface))
					break
			if found.size() == 4:
				break
		if found.size() == 4:
			break
	check(found.size() == 4, "grass/dirt/stone/wood paths available: %s" % str(found.keys()))
	for bridge: Dictionary in rig.mapping.layout.bridges:
		var middle: Vector3 = (VILLAGE_MAP.vec(bridge.a) + VILLAGE_MAP.vec(bridge.b)) * 0.5
		var xz := Vector2(middle.x, middle.z)
		check(rig.dry_surface_at(xz) == &"wood" and not is_finite(rig.puddle_ground_height(xz)),
				"%s has wood underfoot and excludes standing water" % bridge.id)
	var well: Vector3 = rig.mapping.anchors["Well"]
	check(not is_finite(rig.puddle_ground_height(Vector2(well.x, well.z))), "solid village well excludes puddles")
	played_steps.clear()
	for i in 24:
		await physics_frame
	check(played_steps.is_empty(), "standing still plays no footsteps")

func test_rain(id: String) -> void:
	var pools = rig.puddles
	for kind: int in [WEATHER.Kind.CLEAR, WEATHER.Kind.THUNDER]:
		set_weather(kind)
		rig.update_view(0.25)
		check(is_zero_approx(pools.wetness), "%s weather %d leaves dry ground dry" % [id,kind])
	set_weather(WEATHER.Kind.RAIN if village else WEATHER.Kind.STORM)
	for i in 7:
		rig.update_view(1.0)
	var patches: Array = pools.find_children("Puddle_*", "MeshInstance3D", false, false)
	if not check(pools.wetness >= 0.8 and not patches.is_empty(), "%s rain formed real puddles" % id):
		return
	var foot := world_feet()
	patches.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(foot) < b.global_position.distance_squared_to(foot))
	var blocked := 0
	for patch: MeshInstance3D in patches:
		if not is_finite(rig.puddle_ground_height(Vector2(patch.global_position.x, patch.global_position.z))):
			blocked += 1
	check(blocked == 0, "%s all %d pool centres belong to allowed ground" % [id,patches.size()])
	var crossed := false
	for candidate in patches:
		if not is_instance_valid(candidate):
			continue
		var p := candidate as MeshInstance3D
		var centre := Vector2(p.global_position.x, p.global_position.z)
		var mat := p.material_override as ShaderMaterial
		for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.DOWN, Vector2.UP]:
			var outside := centre
			for i in 55:
				outside += d * 0.023
				if not pools.contains_point(Vector3(outside.x, p.global_position.y, outside.y)):
					break
			outside += d * 0.025
			var inside := outside - d * 0.2
			if not pools.contains_point(Vector3(inside.x, p.global_position.y, inside.y)) or not clear_walk(outside, -d * 0.28):
				continue
			crossed = await walk_step(outside, -d, "water")
			if crossed:
				var wave: Vector3 = mat.get_shader_parameter("latest_step")
				check(Vector2(wave.x, wave.y).distance_to(Vector2(world_feet().x, world_feet().z)) < 0.14
						and wave.z > 0.0, "%s footfall places a wave at the water contact" % id)
			break
		if crossed:
			break
	check(crossed, "%s walks across a naturally generated shoreline" % id)
	await draw_frames(5)
	await check_reflection(id)
	set_weather(WEATHER.Kind.THUNDER)
	var old_wetness: float = pools.wetness
	rig.update_view(0.5)
	check(pools.wetness > 0.0 and pools.wetness < old_wetness, "%s standing water recedes after rain" % id)
	for i in 20:
		set_weather(WEATHER.Kind.CLEAR)
		rig.update_view(1.0)
	await process_frame
	check(is_zero_approx(pools.wetness) and not pools.contains_point(world_feet()), "%s dry puddles stop accepting footsteps" % id)
	if village:
		set_weather(WEATHER.Kind.SNOW)
		for i in 6:
			rig.update_view(1.0)
		var bridge: Dictionary = rig.mapping.layout.bridges[0]
		var a: Vector2 = VILLAGE_MAP.xz(VILLAGE_MAP.vec(bridge.a))
		var b: Vector2 = VILLAGE_MAP.xz(VILLAGE_MAP.vec(bridge.b))
		await walk_step((a + b) * 0.5, a.direction_to(b), "snow")
	rain_runs += 1

func check_reflection(id: String) -> void:
	paused = true
	await draw_frames(3)
	shot(id + "_wet_step")
	var view := rig.puddles.get_node_or_null("PuddleReflection") as SubViewport
	if check(view != null and view.render_target_update_mode != SubViewport.UPDATE_DISABLED, id + " reflection viewport is live"):
		var mirror := view.get_camera_3d()
		var mask := mirror.cull_mask
		shot(id + "_mirror", view.get_texture())
		var reflected := view.get_texture().get_image()
		var main_view: Texture2D = rig.camera.get_viewport().get_texture()
		var wet_image := main_view.get_image() if village else null
		mirror.cull_mask = 0
		await draw_frames(5)
		var sky := view.get_texture().get_image()
		var sky_image := main_view.get_image() if village else null
		mirror.cull_mask = mask
		var count := 0
		for y in range(0, reflected.get_height(), 3):
			for x in range(0, reflected.get_width(), 3):
				var diff := sky.get_pixel(x, y) - reflected.get_pixel(x, y)
				if maxf(absf(diff.r), maxf(absf(diff.g), absf(diff.b))) > 0.035:
					count += 1
		check(count > 10, "%s mirror renders live geometry (%d samples differ from sky-only)" % [id,count])
		if village:
			await draw_frames(5)
			check_pool_pixels(wet_image, sky_image, main_view.get_image())
	paused = false
	reflection_runs += 1

func check_pool_pixels(wet: Image, sky: Image, restored: Image) -> void:
	var strongest := 0
	var box := Rect2i()
	for patch: MeshInstance3D in rig.puddles.find_children("Puddle_*", "MeshInstance3D", false, false):
		if rig.camera.is_position_behind(patch.global_position):
			continue
		var poly := PackedVector2Array()
		var area := Rect2(rig.camera.unproject_position(patch.global_position), Vector2.ZERO)
		for offset: Vector2 in patch.get_meta("outline"):
			var screen: Vector2 = rig.camera.unproject_position(patch.to_global(Vector3(offset.x, 0, offset.y)))
			area = area.expand(screen)
			poly.append(screen)
		var rect := Rect2i(area).intersection(Rect2i(Vector2i.ZERO, wet.get_size()))
		var changed := 0
		for y in range(rect.position.y, rect.end.y, 2):
			for x in range(rect.position.x, rect.end.x, 2):
				if not Geometry2D.is_point_in_polygon(Vector2(x, y), poly):
					continue
				var a := wet.get_pixel(x, y)
				var b := sky.get_pixel(x, y)
				var c := restored.get_pixel(x, y)
				var effect := maxf(absf(a.r-b.r), maxf(absf(a.g-b.g), absf(a.b-b.b)))
				var drift := maxf(absf(a.r-c.r), maxf(absf(a.g-c.g), absf(a.b-c.b)))
				if effect > 0.024 + drift * 2.0:
					changed += 1
		if changed > strongest:
			strongest = changed
			box = rect
	if check(strongest > 10, "reflected scenery is visible inside the rendered village puddle (%d stable samples)" % strongest) and not directory.is_empty():
		box = box.grow(18).intersection(Rect2i(Vector2i.ZERO, wet.get_size()))
		wet.get_region(box).save_png(directory.path_join("village_pool_reflection_on.png"))
		sky.get_region(box).save_png(directory.path_join("village_pool_reflection_sky_only.png"))

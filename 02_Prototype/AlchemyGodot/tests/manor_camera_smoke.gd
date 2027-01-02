extends SceneTree
## Actual C01 -> granary handoff; optionally save the rendered lens positions
## with HD_FRAMES=/absolute/path under a windowed rendering driver.
const VIEW := preload("res://scripts/hd_battle_view.gd")
const WORLD := preload("res://scripts/hd_battle_world.gd")
var failures := 0
var checks := 0
var frames := ""


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("MANOR CAMERA " + label)


func wheel(up: bool, steps: int) -> void:
	for i in steps:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		event.pressed = true
		event.factor = 1.0
		event.position = Vector2(450, 390)
		root.push_input(event, true)


func attach(field) -> WORLD:
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	if not field.hd_view:
		field.hd_view = VIEW.new()
		field.add_child(field.hd_view)
		field.hd_view.attach(field)
	field.hd_view.set_process(false)
	var world: WORLD = field.hd_view.world_view
	world.update_view(0.0)
	return world


func shot(label: String) -> void:
	if frames.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(frames.path_join(label + ".png")) == OK, label)


func sample(world: WORLD, label: String) -> Array:
	var results := []
	for angle in [WORLD.ViewAngle.LOW, WORLD.ViewAngle.MID, WORLD.ViewAngle.OVERHEAD]:
		world.view_angle = angle
		world.wheel_pose = 0.0
		world.update_view(0.0)
		var neutral := world.camera.position - world.battle_focus
		var base_fov := world.camera.fov
		for dial: int in [1, -1]:
			wheel(dial > 0, 10)
			check(world.wheel_pose == float(dial), label + " receives real wheel")
			check((world.camera.position - world.battle_focus).is_equal_approx(neutral if dial > 0 else results[-1]),
					label + " wheel does not snap")
			for i in 36:
				world.update_view(1.0 / 60.0)
			var lens := world.camera.position - world.battle_focus
			results.append(lens)
			check(is_equal_approx(base_fov, world.camera.fov), label + " fixed FOV")
			check(absf(lens.length() / neutral.length() - (0.70 if dial > 0 else 1.21)) < 0.001,
					label + " full road dolly")
			var turn := rad_to_deg(atan2(lens.y, lens.z) - atan2(neutral.y, neutral.z))
			check(absf(turn - (-10.0 if dial > 0 else 9.0)) < 0.05, label + " vertical pitch")
			print(label, " angle=", angle, " dial=", dial, " distance=", lens.length(), " pitch_delta=", turn)
			await shot("%s-%s-%s" % [label,angle,dial])
	return results


func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		frames = OS.get_environment("HD_FRAMES")
		if not frames.is_empty() and (not frames.is_absolute_path() or DirAccess.make_dir_recursive_absolute(frames) != OK):
			quit(2)
			return
	var road = load("res://scenes/levels/greyford_01.tscn").instantiate()
	road.field_seed = 77
	root.add_child(road)
	current_scene = road
	var world := attach(road)
	await process_frame
	var reference: Array = await sample(world, "road")
	var scale: float = world.actor_cards[road.player.art.get_instance_id()].pixel_size
	wheel(true, 7)
	world.update_view(1.0)
	var handoff: Dictionary = road.capture_run()
	check(is_equal_approx(handoff.outdoor.wheel_pose, 0.4), "campaign captures dial")
	var field = road.prepare_stage(&"greyford_01_boss", handoff)
	if not is_instance_valid(field):
		push_error("Could not prepare C01 boss")
		quit(1)
		return
	road.publish_stage(field)
	if DisplayServer.get_name() == "headless":
		field._start_manor_intro(field.player.movement_bounds)
	world = attach(field)
	await process_frame
	check(field.manor_intro != null, "live intro starts")
	if field.manor_intro == null:
		quit(1)
		return
	# Headless tests explicitly attach after activate_stage; repeat its lens restore.
	if DisplayServer.get_name() == "headless":
		world.wheel_pose = handoff.outdoor.wheel_pose
		world.view_angle = handoff.outdoor.view_angle
	wheel(false, 10)
	check(is_equal_approx(world.wheel_pose, 0.4) and not world.world_zoom.wheel_enabled,
			"intro blocks wheel without resetting it")
	for stamp: float in [0.0, 1.38, 1.80, 2.83, 3.54, 4.71, 5.45, 6.95, 7.90, 8.32, 8.62, 8.72, 10.95, 11.79, 12.51, 13.12, 14.49]:
		field.manor_intro.advance(stamp - field.manor_intro.time)
		world.update_view(0.0)
		var pair = world.granary._opening.door
		var fraction := .21 * smoothstep(1.22, 1.80, stamp) + .79 * smoothstep(8.04, 8.62, stamp)
		check(is_equal_approx(pair.fraction, fraction), "barn opening uses the encounter clock")
		check(pair.leaves.size() == 2 and pair.leaves[0].mesh.get_aabb().size.z > .09,
				"solid timber leaves")
		var west: CollisionShape2D = field.get_node("GranaryDoors/WestLeaf")
		check(is_equal_approx(west.position.x * WORLD.UNITS_PER_PIXEL,
				pair.leaves[0].position.x + .45), "barn collider follows opening")
		await shot("intro-%05.2f" % stamp)
	var end_pose := world.camera.transform
	field.manor_intro.advance(0.02)
	world.update_view(1.0 / 60.0)
	check(end_pose.origin.distance_to(world.camera.position) < 0.01, "intro ends on saved player camera")
	check(world.world_zoom.wheel_enabled and is_equal_approx(world.wheel_pose, 0.4), "restored zoom")
	check(is_equal_approx(scale, world.actor_cards[field.player.art.get_instance_id()].pixel_size), "same actor scale")
	field.boss.body.position = field.player.position + Vector2.RIGHT * 170
	var yard: Array = await sample(world, "yard")
	for i in reference.size():
		check((reference[i] as Vector3).distance_to(yard[i]) < 0.001, "same wheel pose near boss " + str(i))
	var bounds: Rect2 = field.player.movement_bounds.grow(-20.0)
	for corner: Vector2 in [bounds.position, bounds.end, Vector2(bounds.end.x,bounds.position.y), Vector2(bounds.position.x,bounds.end.y)]:
		field.player.position = corner
		world.update_view(0.0)
		check(world.battle_focus.is_equal_approx(world.surface_at(corner) + Vector3.UP * 0.39), "player tracking")
		await shot("corner-%d-%d" % [corner.x,corner.y])
	field.queue_free()
	await process_frame
	print("MANOR CAMERA ", checks - failures, "/", checks, " checks passed")
	quit(1 if failures else 0)

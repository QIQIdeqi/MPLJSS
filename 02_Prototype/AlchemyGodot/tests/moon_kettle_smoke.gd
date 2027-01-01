extends SceneTree
## Production V5 scenes and HUD, synthetic positions and two local ingredients.
## Run with -- --migration-test. Also accepts the script outside an exported PCK.
const MODEL := "res://art/hd2d/models/quick_alchemy/moon.res"
var checks := 0
var failed := 0
var draws := 0
var field
var world
var runtime
var point: Vector2

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("MOON_KETTLE " + label)

func run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	var icon := preload("res://ui/combat/quick_alchemy_marker.gd").POTION_ICON
	check(icon.get_size() == Vector2(28,28) and icon.resource_path == "res://ui/combat/quick_potion.png",
		"dedicated corked flask at native resolution")
	check(preload("res://scripts/expedition_rebuild/atlas_v5.gd").map_event_art(0) == "event_interact",
		"ordinary atlas interaction retains its original symbol")
	for sample in [["greyford_01", 27711], ["greyford_01", 1001], ["trade_road_02", 4096], ["greyford_wilds", 26]]:
		var id: String = sample[0]
		field = load("res://scenes/levels/%s.tscn" % id).instantiate()
		field.save_path = "user://moon_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
		field.field_seed = sample[1]
		field.save.set_value("trial", "starter", "mist")
		root.add_child(field)
		current_scene = field
		# Production skips attaching a battle view only on the headless driver.
		if not field.hd_view:
			field.hd_view = field.HD_BATTLE.new()
			field.add_child(field.hd_view)
			field.hd_view.attach(field)
		# Entry restores INHERIT. Freeze after attachment so only explicit test ticks advance the charge.
		field.process_mode = Node.PROCESS_MODE_DISABLED
		world = field.hd_view.world_view
		world.preview_environment_paused = true
		runtime = field.field_events
		world.update_view(0.0)
		print("MOON_KETTLE ", id, " seed=", field.field_seed)
		check(field.startup_complete and field.startup_error.is_empty(), id + " starts")
		if id == "greyford_01":
			if check_model():
				if sample[1] == 27711:
					await check_scene()
				else:
					field.ended = true
					world.update_view(0.0)
					check(world.quick_kettle == null, "end of run removes an unused furnace")
		else:
			check(runtime == null and world.quick_kettle == null and not field.has_node("Interface/QuickAlchemyMarker"),
				id + " does not acquire the campaign furnace")
		unload_current_scene()
		await process_frame
		await process_frame
	print("MOON_KETTLE %d/%d passed, marker draws=%d" % [checks - failed, checks, draws])
	quit(int(failed > 0))

func check_model() -> bool:
	var mesh: MeshInstance3D = world.quick_kettle
	if not mesh or not runtime or not runtime.points.has(runtime.QUICK_POINT):
		check(false, "missing model or runtime anchor")
		return false
	point = runtime.points[runtime.QUICK_POINT]
	check(runtime.points.size() == 1 and field.chunk_at(point) == Vector2i.ZERO
		and field.lab_can_walk(point, 22.0) and field._clip_line(field.spawn_position, point, 14.0).distance_to(point) < 0.21,
		"one reachable point in the starting chunk")
	check(mesh.is_visible_in_tree() and mesh.name == &"QuickAlchemyKettle" and mesh.mesh == load(MODEL)
		and mesh.mesh.get_surface_count() == 1 and world.find_children("QuickAlchemyKettle*", "MeshInstance3D", true, false).size() == 1,
		"one visible approved mesh and one surface")
	check(mesh.global_position.is_equal_approx(world.surface_at(point) - Vector3.UP * 0.018)
		and mesh.scale.is_equal_approx(Vector3.ONE * 0.76), "model follows actual terrain and approved scale")
	var group := mesh.get_parent()
	check(group.find_children("*", "CollisionObject3D", true, false).is_empty()
		and group.find_children("*", "CollisionObject2D", true, false).is_empty(), "no gameplay colliders")
	return true

func place(offset: Vector2) -> void:
	field.player.position = point + offset
	world.update_view(0.0)

func marker(expected: String) -> void:
	var previous := draws
	runtime.quick_ink.queue_redraw()
	await process_frame
	await process_frame
	if draws == 0 and DisplayServer.get_name() == "headless":
		print("SKIP no canvas draw callback: ", expected)
		return
	var mark = runtime.marker
	check(draws > previous and mark.state == expected, "marker expected %s, got %s" % [expected, mark.state])
	if expected == "hidden":
		check(not mark.icon_rect.has_area() and not mark.card_rect.has_area(), "offscreen HUD clears both rectangles")
		return
	var hero: Vector2 = world.screen_at(field.player.position)
	var safe := Rect2(hero - Vector2(32, 92), Vector2(64, 120))
	var icon: Rect2 = mark.icon_rect
	var card: Rect2 = mark.card_rect
	check(icon.has_area() and root.get_visible_rect().encloses(icon) and not icon.intersects(safe)
		and not icon.intersects(card) and not card.intersects(safe), expected + " avoids player and card")

func check_scene() -> void:
	runtime.quick_ink.draw.connect(func(): draws += 1)
	var mesh: MeshInstance3D = world.quick_kettle
	var opaque := mesh.material_override
	place(Vector2(-215, -45))
	for i in 3:
		await marker("short")
		if draws:
			var top: Vector2 = world.screen_at(point, mesh.get_aabb().size.y * mesh.scale.y + 0.17)
			check(runtime.marker.icon_rect.get_center().distance_to(top + Vector2.UP * 37) < 1.0,
				"marker reprojects from the model, camera %d" % world.view_angle)
		world.cycle_view_angle()
		world.update_view(0.0)
	check(world.quick_kettle == mesh, "changing cameras never replaces the mesh")
	place(Vector2(2000, 0))
	await marker("hidden")
	# Test the 160 px detail threshold away from the cursor (hover can also open the card).
	var side := 1 if runtime.quick_ink.get_local_mouse_position().x > root.get_visible_rect().get_center().x else -1
	place(Vector2(side * 160.1, 0))
	await marker("short")
	if draws:
		check(not runtime.marker.card_rect.has_area(), "outside detail range only the icon remains")
	place(Vector2(side * 160.0, 0))
	await marker("short")
	if draws:
		check(runtime.marker.card_rect.has_area(), "160 px includes the information card")
	world.view_angle = world.ViewAngle.LOW
	# The tilted player card's head can intersect the pot at 45 px even in front.
	# Compare both sides at the same clear distance, still within interaction range.
	const PROBE_DISTANCE := 64
	place(Vector2(0, -PROBE_DISTANCE))
	world.update_view(0.2)
	check(mesh.material_override != opaque and mesh.material_override.get_shader_parameter("card_opacity") < 1.0,
		"pot between camera and player fades")
	place(Vector2(0, PROBE_DISTANCE))
	world.update_view(0.2)
	check(mesh.material_override == opaque, "same distance in front restores solid material")
	world.view_angle = world.ViewAngle.MID
	place(Vector2(80, 0))
	field.run_manager.collect_material("dew", 1)
	runtime.tick_charge(1.5, false)
	check(not runtime.charging and field.quick_alchemy.missing() == 1, "one local material cannot start")
	field.run_manager.collect_material("dew", 1)
	place(Vector2(80.1, 0))
	runtime.tick_charge(1.5, false)
	check(not runtime.charging and field.quick_alchemy.receipt.is_empty(), "outside 80 px does not charge")
	await marker("ready")
	place(Vector2(80, 0))
	runtime.tick_charge(0.75, false)
	check(runtime.charging and is_equal_approx(runtime.progress_s, 0.75), "80 px counts as in range")
	await marker("charging")
	if draws:
		check(runtime.marker.card_rect.has_area(), "nearby details are visible")
	runtime.tick_charge(0.75, true)
	check(not runtime.charging and field.quick_alchemy.receipt.is_empty(), "damage cancels even on the final frame")
	var events = field.world_events
	var prior := [events.state, events.kind]
	events.state = events.State.ACTIVE
	events.kind = events.C.Kind.INTERACT
	runtime.tick_charge(1.5, false)
	events.state = prior[0]
	events.kind = prior[1]
	check(runtime.wait_for_exit and not runtime.charging, "investigation defers the spend until departure")
	await marker("wait")
	place(Vector2(81, 0))
	runtime.tick_charge(0.01, false)
	place(Vector2(75, 0))
	runtime.tick_charge(0.5, false)
	check(runtime.charging and not runtime.wait_for_exit, "leaving and returning allows a fresh attempt")
	await stream_out_and_back(mesh)
	await settle_and_retire()

func stream_out_and_back(old: MeshInstance3D) -> void:
	field.player.position = Vector2(6400, 3600)
	field._physics_process(0.01)
	world.update_view(0.0)
	for i in 8:
		await process_frame
		field._stream()
		runtime.tick_charge(0.0, false)
		world.update_view(0.0)
		if not field.chunks.has(Vector2i.ZERO):
			break
	await process_frame
	check(not field.chunks.has(Vector2i.ZERO) and runtime.points.is_empty() and not runtime.charging
		and world.quick_kettle == null and not is_instance_valid(old), "streaming out retires the actor and charge")
	await physics_frame
	field.player.position = point + Vector2(90, 0)
	field._physics_process(0.01)
	runtime.tick_charge(0.0, false)
	world.update_view(0.0)
	check(runtime.points.get(runtime.QUICK_POINT) == point and is_zero_approx(runtime.progress_s),
		"same site on return, no inherited charge")
	check_model()

func settle_and_retire() -> void:
	place(Vector2(75, 0))
	runtime.tick_charge(1.49, false)
	check(runtime.charging and field.quick_alchemy.receipt.is_empty(), "no early reward")
	runtime.tick_charge(0.01, false)
	check(not runtime.charging and not field.quick_alchemy.receipt.is_empty()
		and field.quick_alchemy.receipt.get("cost") == {"dew": 2}, "automatic single settlement at 1.5 seconds")
	await marker("reveal")
	field.quick_alchemy.tick(field.quick_alchemy.REVEAL_SECONDS)
	await marker("result")
	if draws:
		check(runtime.result_hide_at_ms > 0 and process_frame.is_connected(runtime.update_result_visibility),
			"actual result starts the display timer")
	runtime.result_hide_at_ms = Time.get_ticks_msec() - 1
	runtime.update_result_visibility()
	check(world.quick_kettle == null and not runtime.quick_ink.visible and runtime.marker.state == "hidden"
		and not process_frame.is_connected(runtime.update_result_visibility), "deadline retires model and marker without a view tick")
	runtime.sync()
	world.update_view(0.0)
	check(runtime.points.is_empty() and world.quick_kettle == null, "spent point stays gone after streaming sync")

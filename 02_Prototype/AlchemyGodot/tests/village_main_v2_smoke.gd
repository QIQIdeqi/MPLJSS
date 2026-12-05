extends SceneTree

const WEATHER = preload("res://scripts/hd_village_weather.gd")
var village
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		push_error("FAIL " + label)
	return ok

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Run after -- with --migration-test to keep all progress in memory.")
		quit(2)
		return
	create_timer(90.0).timeout.connect(func(): quit(1))
	var menu = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(menu)
	current_scene = menu
	menu.get_node("Actions/Start").pressed.emit()
	if not check(is_instance_valid(menu.prologue), "production Start opens the prologue"):
		quit(1)
		return
	# Exercise a resource failure without changing project files or the user's save.
	var catalog := load("res://levels/catalog.tres")
	var entry = catalog.find_level(&"village_greyford")
	var village_path: String = entry.scene_path
	entry.scene_path = "res://scenes/story/prologue.tscn"
	menu.prologue.get_node("Controls/Skip").pressed.emit()
	menu.prologue.get_node("Modal/Confirm/Accept").pressed.emit()
	var error_label = menu.prologue.get_node("Error")
	for i in 120:
		if error_label.visible:
			break
		await physics_frame
	entry.scene_path = village_path
	check(error_label.is_visible_in_tree() and error_label.text.contains("村庄资源") and
			not is_instance_valid(menu.message), "village load failure shows one retry message in the prologue")
	var retry := InputEventKey.new()
	retry.keycode = KEY_ENTER
	retry.pressed = true
	menu.prologue._unhandled_key_input(retry)
	for i in 240:
		if not is_instance_valid(menu) or current_scene != menu:
			break
		await physics_frame
	village = current_scene
	if not check(village.scene_file_path == "res://scenes/levels/village_greyford.tscn" and village.startup_complete,
			"prologue enters the catalog village"):
		quit(1)
		return
	if not check(village.profile_path().is_empty() and village.village_view != null, "isolated live village view"):
		quit(1)
		return
	await frames(3)
	var rig = village.village_view.world_view
	var scene = rig.get_node_or_null("GreyfordV2")
	if not check(scene != null and scene.has_node("FullVillage/FarmSample"), "default view renders the V2 scene"):
		quit(1)
		return
	check(rig.walker_card.is_visible_in_tree() and rig.walker_card.texture != null, "Lilita has live sprite art")
	check(rig.camera.current and rig.camera.projection == Camera3D.PROJECTION_PERSPECTIVE and
			rig.sun.shadow_enabled and rig.atmosphere == rig.get_world_3d().environment, "perspective camera, sky and shadow light are active")
	rig.cycle_time = 0.0
	rig.update_time_of_day(0.0)
	var daylight: float = rig.sun.light_energy
	rig.preview_next_time()
	check(rig.dusk_amount > 0.9 and rig.sun.light_energy < daylight, "dusk dims the village sun")
	rig.preview_next_time()
	check(rig.night_amount > 0.9 and not rig.local_lights.is_empty(), "night has village lamps")
	rig.weather.upcoming.assign([WEATHER.Kind.SNOW, WEATHER.Kind.CLEAR])
	rig.preview_next_weather()
	await frames(12)
	var covered: float = scene.snow_cover
	check(rig.weather.snow.emitting and covered > 0.0 and not scene.snow_receivers.is_empty(), "snow falls and accumulates on the V2 scenery")
	rig.preview_next_weather()
	await frames(12)
	check(not rig.weather.snow.emitting and scene.snow_cover < covered, "clear weather melts existing snow")
	rig.preview_next_time()
	var well: Vector3 = village.village_layout.anchors["Well"]
	var gate: Vector3 = village.village_layout.world_at(village.GATE)
	check(Vector2(well.x, well.z).distance_to(Vector2(2.39, 2.50)) < 0.02 and
			Vector2(gate.x, gate.z).distance_to(Vector2(5.64, -1.99)) < 0.5,
			"well and accessible fog gate align with reference landmarks")
	for id: StringName in [&"V02", &"soldier"]:
		var npc = rig.town_markers.get(id)
		var foot: Vector3 = village.village_layout.world_at(village.town_dialogue_at(&"npc_guard_stay" if id == &"soldier" else id).location)
		check(npc != null and npc.visible and npc.has_node("Nameplate") and
				Vector2(npc.global_position.x, npc.global_position.z).distance_to(Vector2(foot.x, foot.z)) < 0.12,
				"visible NPC and interaction share the same V2 footpoint: " + str(id))
	for bridge: Dictionary in scene.full_layout.layout.bridges:
		await cross_bridge(bridge)
	check_pines(scene.full_layout)
	await check_story()
	print("VILLAGE_MAIN_V2 failures=", failures)
	quit(1 if failures else 0)

func check_pines(full: Node3D) -> void:
	var body := village.get_node("WalkBoundaries/V2Collision") as StaticBody2D
	var space := body.get_world_2d().direct_space_state
	var rooted := {}
	var sample: CollisionShape2D
	for child in full.get_children():
		var card := child.get_node_or_null("Pine") as Sprite3D
		if card == null:
			continue
		var point := PhysicsPointQueryParameters2D.new()
		point.position = village.village_layout.to_pixel(card.global_position)
		point.collision_mask = village.player.collision_mask
		for hit in space.intersect_point(point):
			if hit.collider != body:
				continue
			var shape := body.shape_owner_get_owner(body.shape_find_owner(hit.shape)) as CollisionShape2D
			if shape != null and shape.shape is CircleShape2D and str(shape.name).begins_with("PineTrunk") and shape.global_position.distance_to(point.position) < 1.0:
				rooted[shape] = true
				if card.global_position.distance_to(Vector3(12.03, 0.0, -4.00)) < 0.05:
					sample = shape
	check(rooted.size() == 23 and body.find_children("PineTrunk*", "CollisionShape2D", false, false).size() == 23,
			"all 23 painted pine feet have distinct live trunk collisions")
	if not check(sample != null, "northeast pine is present for the player sweep"):
		return
	var start: Transform2D = village.player.global_transform
	start.origin = sample.global_position + Vector2.RIGHT * 46
	var hit := KinematicCollision2D.new()
	check(village.player.test_move(start, Vector2.LEFT * 46, hit) and hit.get_collider_shape() == sample,
			"Lilita runs into the trunk at the root")
	start.origin = sample.global_position + Vector2(-40, 38)
	check(not village.player.test_move(start, Vector2.RIGHT * 80), "Lilita can pass under the wider crown beside that trunk")

func cross_bridge(bridge: Dictionary) -> void:
	var layout = village.village_layout
	var a := Vector3(bridge.a[0], bridge.a[1], bridge.a[2])
	var b := Vector3(bridge.b[0], bridge.b[1], bridge.b[2])
	var middle := (a + b) * 0.5
	var side := Vector3(b.z - a.z, 0.0, a.x - b.x).normalized() * float(bridge.width)
	var origin: Transform2D = village.player.global_transform
	origin.origin = layout.to_pixel(middle)
	for sign_value in [-1.0, 1.0]:
		var toward: Vector2 = layout.to_pixel(middle + side * float(sign_value)) - origin.origin
		var collision := KinematicCollision2D.new()
		var hit: bool = village.player.test_move(origin, toward, collision)
		var shape = collision.get_collider_shape() if hit else null
		check(shape is CollisionPolygon2D and str(shape.name).begins_with("V2%sRails" % bridge.id) and
				collision.get_travel().length() < toward.length(), "%s blocks the side rail %s" % [bridge.id, sign_value])
	village.player.position = layout.to_pixel(a)
	var crossed: bool = await walk_to(layout.to_pixel(b))
	var returned: bool = await walk_to(layout.to_pixel(a))
	check(crossed and returned, "%s centerline walk both ways" % bridge.id)

func walk_to(goal: Vector2) -> bool:
	var controls := [&"move_right", &"move_left", &"move_down", &"move_up"]
	for i in 240:
		var delta: Vector2 = goal - village.player.position
		if delta.length() < 5.0:
			break
		var direction := delta.normalized()
		var strengths := [direction.x, -direction.x, direction.y, -direction.y]
		for j in controls.size():
			if strengths[j] > 0.0:
				Input.action_press(controls[j], strengths[j])
			else:
				Input.action_release(controls[j])
		await physics_frame
	for action in controls:
		Input.action_release(action)
	return village.player.position.distance_to(goal) < 5.0

func press(action: StringName) -> void:
	for down in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		root.push_input(event)

func complete_dialogue(id: StringName) -> void:
	village.player.position = village.town_dialogue_at(id).location
	await frames(14)
	press(&"interact")
	if check(village.active_dialogue != null and village.active_dialogue.id == id and village.town_panel.visible, "%s F opens the dialogue" % id):
		press(&"ui_cancel")
		check(village.town_done(id), "%s progress recorded" % id)

func check_story() -> void:
	village.player.position = village.GATE
	await frames(14)
	press(&"interact")
	check(village.town_candidate == &"gate" and not village.entry_select_ui.visible and village.town_notice_time > 0.0, "gate shows the early story objective")
	var door: Vector2 = village.cottage.DOOR
	village.player.position = door + Vector2.DOWN * 14
	check(await walk_to(door + Vector2.UP * 18), "walk through the medicine house door")
	await frames(24)
	check(village.cottage.interior_t == 1.0, "medicine house interior opens")
	await complete_dialogue(&"V01")
	village.player.position = door + Vector2.UP * 10
	check(await walk_to(door + Vector2.DOWN * 20), "walk out of the medicine house")
	await frames(24)
	check(village.cottage.interior_t == 0.0, "medicine house exterior returns")
	await complete_dialogue(&"V02")
	village.player.position = village.GATE
	await frames(16)
	press(&"interact")
	check(village.entry_select_ui.visible, "F at the V2 fog gate opens departure preparation")

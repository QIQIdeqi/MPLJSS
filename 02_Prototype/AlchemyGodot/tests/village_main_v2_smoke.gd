extends SceneTree

const WEATHER = preload("res://scripts/hd_village_weather.gd")
const STARTER := preload("res://scripts/starter_choice.gd")
const INITIAL_POTIONS := ["sk_fireball","sk_condensing_tube","sk_ground_spike","sk_soul_needle"]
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

func check_starter_grants(fresh: ConfigFile) -> void:
	for id in INITIAL_POTIONS:
		var save := ConfigFile.new()
		save.parse(fresh.encode_to_text())
		var profile := ProfileStore.new()
		profile.setup(save)
		check(profile.quality_skill_stock().is_empty(), "new game waits for a choice before granting " + id)
		check(STARTER.grant(profile, id) and STARTER.grant(profile, id), "repeat confirmation is safe for " + id)
		profile.load_profile()
		check(profile.quality_skill_stock() == {id:1} and profile.quality_loadout() == [id], "only one starter after reload " + id)
		check(not profile.has_crafted_skill(id) and save.get_value("star_workshop","state",{}).get("gifted",{}) == {id:1}, "gift is not a crafted potion " + id)
		check(profile.reserve_quality_skills([id]) and profile.quality_skill_stock().is_empty(), "departure consumes the one bottle " + id)
	var legacy := ProfileStore.new()
	legacy.setup(ConfigFile.new())
	check(STARTER.grant(legacy,"sk_soul_needle") and legacy.quality_skill_stock() == {"sk_soul_needle":1}, "reuse the legacy gifted needle")
	legacy.setup(ConfigFile.new())
	check(STARTER.grant(legacy,"sk_ground_spike") and legacy.quality_skill_stock() == {"sk_soul_needle":1,"sk_ground_spike":1}, "retain the legacy needle when picking another potion")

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
	check_starter_grants(menu.pending_prologue)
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
	var world: GDScript = load("res://scripts/hd_village.gd")
	check(not menu._hd_prebuild_busy and not is_instance_valid(world.prebuilt_scenery),
			"invalid catalog scene never publishes V2 art before retry")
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
	if village.has_node("StoryQueueOverlay"):
		village.get_node("StoryQueueOverlay/Skip").pressed.emit()
		await frames(40)
	await frames(3)
	var rig = village.village_view.world_view
	var scene = rig.get_node_or_null("GreyfordV2")
	if not check(scene != null and scene.has_node("FullVillage/FarmSample"), "default view renders the V2 scene"):
		quit(1)
		return
	check(rig.walker_card.is_visible_in_tree() and rig.walker_card.texture != null, "Lilita has live sprite art")
	check(rig.camera.current and rig.camera.projection == Camera3D.PROJECTION_PERSPECTIVE and
			rig.sun.shadow_enabled and rig.atmosphere == rig.get_world_3d().environment, "perspective camera, sky and shadow light are active")
	await check_world_coordinates()
	if scene.full_layout.layout.has("height_bands"):
		await check_high_gate_geometry(scene)
		check_riverside_materials(scene.full_layout)
	else:
		await check_alchemy_stairs(scene)
		await check_garden(scene.full_layout)
		await check_mill_garden(scene)
		await check_fishing_landing()
		check_riverside_materials(scene.full_layout)
	await check_watermill(scene.full_layout)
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
	var ref_well:=Vector2(2.39,2.50);var ref_gate:=Vector2(5.64,-1.99)
	if scene.full_layout.layout.has("height_bands"):
		ref_well=Vector2((618.-790.)/41.1,(417.-495.)/40.8)
		ref_gate=Vector2((570.-790.)/41.1,(86.-495.)/40.8)
	check(Vector2(well.x,well.z).distance_to(ref_well)<.02 and Vector2(gate.x,gate.z).distance_to(ref_gate)<.5,
			"well and accessible fog gate align with reference landmarks")
	for id: StringName in [&"V02", &"soldier"]:
		var npc = rig.town_markers.get(id)
		var foot: Vector3 = village.village_layout.world_at(village.town_dialogue_at(&"npc_guard_stay" if id == &"soldier" else id).location)
		check(npc != null and npc.visible and npc.has_node("Nameplate") and
				Vector2(npc.global_position.x, npc.global_position.z).distance_to(Vector2(foot.x, foot.z)) < 0.12,
				"visible NPC and interaction share the same V2 footpoint: " + str(id))
	for bridge: Dictionary in scene.full_layout.layout.bridges:
		await cross_bridge(bridge)
	if not scene.full_layout.layout.has("height_bands"):check_pines(scene.full_layout)
	await check_story()
	unload_current_scene()
	await frames(12)
	print("VILLAGE_MAIN_V2 failures=", failures)
	quit(1 if failures else 0)

func check_alchemy_stairs(scene: Node3D) -> void:
	var layout = village.village_layout
	var original: Vector2 = village.player.position
	for row: Dictionary in scene.full_layout.layout.stairs:
		var stair := scene.full_layout.get_node(NodePath(row.id)) as MeshInstance3D
		var line: PackedVector2Array = stair.get_meta(&"stair_centerline_xz")
		var halfway := line[line.size() / 2]
		var chord := Geometry2D.get_closest_point_to_segment(halfway, line[0], line[-1])
		check(halfway.distance_to(chord) > 0.10 and scene.grass_surface.dry_surface_at(halfway) == &"stone"
			and is_nan(scene.grass_surface.puddle_ground_height(halfway)), "%s bends around the terrace on dry stone" % row.id)
		village.player.position = layout.to_pixel(Vector3(line[0].x, 0, line[0].y))
		var traversed := true
		var issue := ""
		for direction in [1, -1]:
			var waypoints := line.duplicate()
			if direction == -1:
				waypoints.reverse()
			var previous_y: float = layout.world_at(village.player.position).y
			for point in waypoints:
				if not await walk_to(layout.to_pixel(Vector3(point.x, 0, point.y))):
					issue = " blocked on the way to %s at %s" % [point, layout.world_at(village.player.position)]
					traversed = false
					break
				var y: float = layout.world_at(village.player.position).y
				if (y - previous_y) * direction < -0.025 or absf(y - previous_y) > 0.20:
					issue = " height %.3f -> %.3f at %s" % [previous_y, y, point]
					traversed = false
					break
				previous_y = y
			if not traversed:
				break
			var endpoint_y: float = row.b[1] if direction == 1 else row.a[1]
			traversed = absf(previous_y - endpoint_y) < 0.09
			if not traversed:
				if issue.is_empty():
					issue = " landing height %.3f" % previous_y
				break
			if direction == 1:
				await check_stair_doorway(row.id, layout.to_pixel(Vector3(line[-1].x, 0, line[-1].y)))
		check(traversed, "%s walks up and down to its authored landings without a height jump%s" % [row.id, issue])
	village.player.position = original

func check_stair_doorway(stair_id: String, landing: Vector2) -> void:
	var exterior: Node3D = village.village_view.world_view.cottage_art.exterior
	var sill := exterior.get_node_or_null("DoorSill") as MeshInstance3D
	if not check(sill != null and sill.is_visible_in_tree(), "%s sees the exterior door sill" % stair_id):
		return
	var center: Vector2 = village.village_layout.to_pixel(sill.to_global(sill.get_aabb().get_center()))
	var approach := center + Vector2.DOWN * 26.0
	# Round the corner of the house first, before crossing in front of its door.
	var corner := Vector2(landing.x + signf(center.x - landing.x) * 9.0, approach.y)
	var saved: Dictionary = village.profile_store.snapshot()
	var reached: bool = await door_route([corner, approach, center + Vector2.UP * 24.0], ["landing to front walk", "front walk to sill", "through sill"])
	await frames(20)
	check(reached and village.cottage.interior_t == 1.0, "%s reaches and enters the visible doorway by walking (interior %.2f)" % [stair_id, village.cottage.interior_t])
	var outside: bool = await door_route([approach], ["sill to front walk"])
	await frames(20)
	var returned: bool = outside and village.cottage.interior_t == 0.0 and await door_route([corner, landing], ["front walk to stair", "return to landing"])
	check(returned and saved == village.profile_store.snapshot(), "%s returns from the room to its landing with the same story progress" % stair_id)

func door_route(points: Array[Vector2], labels: Array[String]) -> bool:
	for i in points.size():
		if await walk_to(points[i]):
			continue
		var actor: CharacterBody2D = village.player
		var hit := KinematicCollision2D.new()
		var obstruction := "no collision"
		if actor.test_move(actor.global_transform, points[i] - actor.position, hit):
			var obstacle := hit.get_collider_shape() as Node
			obstruction = String(obstacle.name)
		print("DOOR_ROUTE ", labels[i], " feet=", actor.position, " goal=", points[i], " ", obstruction)
		return false
	return true

func check_mill_garden(scene: Node3D) -> void:
	var layout = village.village_layout
	var player_start: Vector2 = village.player.position
	var surface = scene.grass_surface
	check(is_finite(surface.height_at(Vector2(-14.0, 7.0))), "open meadow accepts interactive grass")
	for bare: Vector2 in [Vector2(-8.0, 3.42), Vector2(-8.56, 4.38), Vector2(-5.60, 4.38),
			Vector2(-8.69, 0.85), Vector2(-2.68, 2.65), Vector2(-6.3, 1.65), Vector2(2.39, 2.50)]:
		check(is_nan(surface.height_at(bare)), "road, beds, bridge, deck, water or plaza excludes grass at %s" % bare)
	var road: Vector2 = layout.to_pixel(Vector3(-8.0, 0, 3.42))
	var mill_gate: Vector2 = layout.to_pixel(Vector3(-8.20, 0, 3.08))
	var garden_gate: Vector2 = layout.to_pixel(Vector3(-8.00, 0, 3.81))
	var aisle: Vector2 = layout.to_pixel(Vector3(-8.56, 0, 4.38))
	village.player.position = road
	check(await walk_to(mill_gate), "enter mill forecourt from the bridge road")
	check(await walk_to(road), "leave mill forecourt")
	check(await walk_to(garden_gate) and await walk_to(aisle), "enter the separate west garden and walk the aisle")
	check(await walk_to(garden_gate) and await walk_to(road), "leave the kitchen garden onto the bridge road")
	var fence: Vector2 = layout.to_pixel(Vector3(-8.74, 0.0, 3.53))
	check_dock_blocker(fence + Vector2(10, -28), fence, "GardenFenceBody", "west garden's fence blocks passage beside its open gate")
	village.player.position = player_start

func check_fishing_landing() -> void:
	var layout = village.village_layout
	var original: Vector2 = village.player.position
	# Approach the open side of the shed from the north, just west of the south bridge.
	var approach: Vector2 = layout.to_pixel(Vector3(-3.04, 0, 1.28))
	var on_deck: Vector2 = layout.to_pixel(Vector3(-3.59, 0, 2.89))
	var front_middle: Vector2 = layout.to_pixel(Vector3(-2.93, 0, 3.17))
	var front_water: Vector2 = layout.to_pixel(Vector3(-3.19, 0, 3.74))
	var west_water: Vector2 = layout.to_pixel(Vector3(-3.83, 0, 3.40))
	var south_bank: Vector2 = layout.to_pixel(Vector3(-4.24, 0, 4.29))
	var full = village.village_view.world_view.get_node("GreyfordV2/FullVillage")
	var deck := full.get_node("FishingHut/Landing") as StaticBody3D
	var tread := full.get_node("FishingHut/ShoreStep") as StaticBody3D
	var hut := full.get_node("FishingHut/VoxelLandmark/fishing") as MeshInstance3D
	var deck_top: float = deck.global_position.y + (deck.get_child(0).shape as BoxShape3D).size.y * 0.5
	check(is_equal_approx(layout.world_at(layout.to_pixel(tread.global_position)).y, 0.08) and
			is_equal_approx(layout.world_at(layout.to_pixel(hut.global_position)).y, deck_top) and
			is_equal_approx(hut.global_position.y, deck_top), "bank step, planks and hut match the walkable surfaces")
	var piles := deck.get_node("Wharf") as MeshInstance3D
	var pile_bounds := piles.global_transform * piles.get_aabb()
	check(pile_bounds.position.y < -0.13 and pile_bounds.end.y > deck_top,
			"timber piles cross the waterline and meet the fishing deck")
	var garden = full.get_node("FishingBankGarden")
	for label: String in ["BankOakTrunk", "BankFenceBody"]:
		var solid := garden.find_child(label, true, false) as StaticBody3D
		if label == "BankFenceBody":
			# The open eastern stretch is approachable from the village side.
			for fence in garden.find_children("BankFenceBody*", "StaticBody3D", true, false):
				if fence.global_position.x > -1.5:
					solid = fence
					break
		var center: Vector3 = solid.global_position
		var from: Vector3 = center + solid.global_basis.z * -0.33
		check_dock_blocker(layout.to_pixel(from), layout.to_pixel(center), label, "fishing bank obstacle stops Lilita at its visible base: " + label)
	village.player.position = approach
	var entered := await walk_to(on_deck)
	var foot: Vector3 = layout.world_at(village.player.position)
	check(entered and is_equal_approx(foot.y, deck_top), "Lilita boards the fishing deck from the north bank and stands on its planks")
	check(await walk_to(front_middle), "Lilita reaches the fishing deck's open center between the mooring posts")
	check_dock_blocker(village.player.position, front_water, "River", "open water stops Lilita in front of the fishing deck")
	check_dock_blocker(on_deck, west_water, "Pier", "west fishing deck post blocks Lilita")
	check(await walk_to(on_deck), "Lilita can return from the front opening to the west side of the fishing deck")
	check(await walk_to(approach), "Lilita can return from the fishing deck to the north bank")
	check_dock_blocker(south_bank, west_water, "River", "open water stops Lilita from the garden bank")
	village.player.position = original

func check_dock_blocker(start: Vector2, target: Vector2, expected: String, label: String) -> void:
	var pose: Transform2D = village.player.global_transform
	pose.origin = start
	var hit := KinematicCollision2D.new()
	var motion := target - start
	var blocked: bool = village.player.test_move(pose, motion, hit)
	var shape = hit.get_collider_shape() if blocked else null
	check(shape is CollisionPolygon2D and str(shape.name).begins_with(expected)
			and hit.get_travel().length() < motion.length(),
			"%s (hit %s)" % [label, shape.name if shape != null else "nothing"])

func check_watermill(full: Node3D) -> void:
	var mill := full.get_node_or_null("Watermill/WatermillFacets")
	if not check(mill != null and not full.has_node("Watermill/Card"), "working mill replaces the static painted waterwheel"):
		return
	var rotor := mill.get_node("Waterwheel/AxlePlane/Rotor") as Node3D
	var trestle := full.get_node("Watermill/VoxelLandmark/mill_mount") as MeshInstance3D
	var hub := rotor.global_position
	var angle := rotor.rotation.z
	var bearing := trestle.global_transform
	await frames(20)
	check(absf(angle_difference(angle, rotor.rotation.z)) > 0.05 and rotor.global_position.is_equal_approx(hub)
			and trestle.global_transform.is_equal_approx(bearing), "waterwheel turns around a stationary hub and support")
	var house := full.get_node("Watermill/VoxelLandmark/mill") as MeshInstance3D
	check(house.is_visible_in_tree() and trestle.is_visible_in_tree() and rotor.get_node("WheelCarpentry/rotor").is_visible_in_tree(),
		"voxel mill, bearing and rotating paddles are visible")

func check_riverside_materials(full: Node3D) -> void:
	var grass := (full.get_node("EastMeadow" if full.layout.has("height_bands") else "SouthBank") as MeshInstance3D).material_override as ShaderMaterial
	var road := (full.get_node("LowBankLoop" if full.layout.has("height_bands") else "FarmPaths") as MeshInstance3D).material_override as ShaderMaterial
	if check(grass != null and road != null, "playable south bank and garden paths have terrain shaders"):
		check(grass.get_shader_parameter("surface_id") == 0 and road.get_shader_parameter("surface_id") == 1
				and grass.get_shader_parameter("snow_retention") > road.get_shader_parameter("snow_retention"),
				"grass and traveled paths use different surfaces and snow retention")
	var hut := full.get_node("FishingHut/VoxelLandmark/fishing") as MeshInstance3D
	var exposure: PackedVector2Array = hut.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var sheltered := false
	var exposed := false
	for uv in exposure:
		sheltered = sheltered or uv.y < 0.1
		exposed = exposed or uv.y > 0.9
		if sheltered and exposed:
			break
	check(sheltered and exposed, "fishing hut has both exposed and sheltered faces")

func check_world_coordinates() -> void:
	var label := village.get_node_or_null("Interface/WorldCoordinates") as Label
	if not check(label != null and not label.is_visible_in_tree(), "the production village starts with a clear view"):
		return
	press_key(KEY_F3)
	check(label.is_visible_in_tree(), "F3 reveals the coordinate HUD")
	var start: Vector2 = village.player.position
	var physics_enabled: bool = village.player.is_physics_processing()
	village.player.set_physics_process(false) # Keep exact reference anchors, including the well's solid center.
	# Original 1880 x 837 illustration: south bridge, well, upper west stair, southwest garden.
	var references := {
		Vector3(0.1882, 0, 3.6173): Vector2i(959, 628),
		Vector3(2.3872, 0, 2.4990): Vector2i(1164, 553),
		Vector3(-11.4114, 0.7093, -2.3640): Vector2i(101, 276),
		Vector3(-6.26, 0, 4.95): Vector2i(245, 734),
	}
	if village.village_layout.layout.has("reference_projection"):
		references.clear()
		# Four independent points sampled from the approved 1536×1024 plan.
		for uv:Vector2i in [Vector2i(174,897),Vector2i(587,462),Vector2i(570,107),Vector2i(1210,543)]:
			var pos:=Vector3((uv.x-790)/41.1,0.,(uv.y-495)/40.8)
			pos.y=village.village_layout.world_at(village.village_layout.to_pixel(pos)).y
			references[pos]=uv
	for world: Vector3 in references:
		village.player.position = village.village_layout.to_pixel(world)
		await frames(12)
		var text := label.text.replace(" ", "").replace(":", "").replace("-0.00", "0.00")
		var axes := "X%.2fZ%.2fY%.2f" % [world.x, world.z, world.y]
		var pixel: Vector2i = references[world]
		check(text.contains(axes) and text.contains("原图px(%d,%d)" % [pixel.x, pixel.y]),
				"HUD matches marked world axes and reference pixel at %s: %s" % [world, label.text])
	var before := label.text
	var rig = village.village_view.world_view
	var street: bool = rig.street_view
	press_key(KEY_V)
	await frames(12)
	check(rig.street_view != street and label.text == before, "reference pixel and world coordinates stay fixed when the follow camera changes")
	var lens: CameraAttributesPractical = rig.camera.attributes
	var depth: float = -rig.camera.to_local(rig.walker_card.position + Vector3.UP * 0.4).z
	check(lens.dof_blur_near_enabled and lens.dof_blur_far_enabled and lens.dof_blur_amount > 0.0
			and lens.dof_blur_amount <= 0.05 and lens.dof_blur_near_distance <= depth - 1.6
			and lens.dof_blur_far_distance >= depth + 2.6, "camera angle change keeps a wide sharp area with gentle depth of field")
	press_key(KEY_V)
	press_key(KEY_F3)
	check(not label.is_visible_in_tree(), "F3 hides coordinate HUD")
	village.player.position = start
	village.player.set_physics_process(physics_enabled)

func press_key(keycode: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = down
		root.push_input(key)

func check_garden(full: Node3D) -> void:
	var layout = village.village_layout
	var start: Vector2 = village.player.position
	var reported := Vector3(-6.15, 0, 4.97)
	village.player.position = layout.to_pixel(reported)
	await frames(18)
	check(village.player.position.distance_to(layout.to_pixel(reported)) < 1.0, "player can stand at the reported garden spot")
	for facet in full.landmark_facets:
		if facet.get_parent().name == &"SWCornerHouse":
			check(not facet.building_occluded, "corner house leaves the player visible at the garden")
	for id: String in ["StoneTroughBody", "SouthTroughBody"]:
		var body := full.get_node("FarmProps/" + id) as StaticBody3D
		var center := body.global_position
		var approach: Vector3 = center + body.global_basis.z * 0.58
		var from: Transform2D = village.player.global_transform
		from.origin = layout.to_pixel(approach)
		var hit := KinematicCollision2D.new()
		var blocked: bool = village.player.test_move(from, layout.to_pixel(center) - from.origin, hit)
		var shape = hit.get_collider_shape() if blocked else null
		check(shape is CollisionPolygon2D and shape.name == id, id + " has a matching world and gameplay collision")
	var garden_exit := Vector3(-5.15, 0, 4.02)
	check(await walk_to(layout.to_pixel(garden_exit)), "player can walk from reported garden spot to the roadside")
	# Use the in-game 2D feet and collider mapping to traverse the visible gaps between beds.
	for i in range(full.layout.farm.size() - 1):
		var left: PackedVector3Array = full.points(full.layout.farm[i])
		var right: PackedVector3Array = full.points(full.layout.farm[i + 1])
		var front: Vector2 = layout.to_pixel((left[3] + right[0]) * 0.5)
		var back: Vector2 = layout.to_pixel((left[2] + right[1]) * 0.5)
		village.player.position = front
		var outbound := await walk_to(back)
		var inbound := await walk_to(front)
		check(outbound and inbound, "Lilita walks garden aisle %d both ways" % (i + 1))
	village.player.position = start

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
			"all 23 pine feet have distinct live trunk collisions")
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

func click_starter(confirm: Button) -> void:
	for held in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = confirm.get_global_rect().get_center()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = held
		root.push_input(click, true)

func check_story() -> void:
	village.player.position = village.GATE
	await frames(14)
	press(&"interact")
	check(village.town_candidate == &"gate" and not village.entry_select_ui.visible and not village.town_notice.visible
		and village.active_dialogue != null and village.active_dialogue.npc_id == "npc_guard_stay"
		and village.town_panel.visible and village.town_panel.line.text == "外面危险，现在千万别出去。", "locked gate opens the guard dialogue")
	press(&"ui_cancel")
	check(not village.player.locked and village.active_dialogue == null, "closing the guard restores movement")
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
	# First-time players choose their starter between the final line and departure.
	await frames(2)
	var choice: Node = village.get_node_or_null("StarterChoice")
	if check(choice != null and paused, "V02 hands off to first-time potion choice"):
		# Reproduce a cold UI frame. The dialogue timer can expire before
		# the first two frames of the starter reveal have become visible.
		var stalled := OS.get_cmdline_user_args().has("--slow-starter")
		if stalled:
			OS.delay_msec(230)
		var confirm: Button = choice.confirm
		click_starter(confirm)
		check(not choice.busy, "residual dialogue click cannot confirm a potion")
		check(choice.cards.size() == 4 and choice.options == INITIAL_POTIONS, "one starter for each family")
		press_key(KEY_1)
		press_key(KEY_LEFT)
		check(choice.selected == 3, "left wraps to soul needle")
		press_key(KEY_RIGHT)
		check(choice.selected == 0, "right wraps to fireball")
		press_key(KEY_2)
		check(choice.selected == 1 and "冷凝水滴" in confirm.text, "number two selects water")
		press_key(KEY_3)
		check(choice.selected == 2 and "地刺" in confirm.text, "number three selects earth")
		press_key(KEY_4)
		if stalled:
			await frames(20)
			click_starter(confirm)
		else:
			press_key(KEY_ENTER)
		await create_timer(0.36).timeout
		check(not paused and village.save.get_value("trial", "starter", "") == "sk_soul_needle",
			"explicit potion choice restores village control")
	village.player.position = village.GATE
	await frames(16)
	press(&"interact")
	check(village.entry_select_ui.visible, "F at the V2 fog gate opens departure preparation")

func check_high_gate_geometry(scene:Node3D)->void:
	var full=scene.full_layout;var m=village.village_layout
	check(full.layout.markers.size()==9 and full.layout.bridges.size()==1,"nine areas around one physical crossing")
	check(full.has_node("WellStairTreads") and full.has_node("GardenStairTreads") and full.has_node("MillStairTreads"),"each true grade change has physical stair treads")
	var low:Vector3=m.vec(full.layout.markers["07"]);var upper:Vector3=m.vec(full.layout.markers["05"])
	check(m.world_at(m.to_pixel(upper)).y-m.world_at(m.to_pixel(low)).y>1.5,"northern terrace sits physically over low-bank farms")
	for mesh in ["WestMeadow","EastMeadow","River","DepartureCourt","WellCourt","QuietGarden","YardSand","MarketStreet"]:
		check(full.get_node_or_null(mesh)!=null and full.get_node(mesh).mesh.get_faces().size()>=3,"actual ground subdivision "+mesh)
	var shore_w:=full.points(full.layout.paths.north_bank) as PackedVector3Array
	var shore_e:=full.points(full.layout.paths.south_bank) as PackedVector3Array
	for z in [-5.,5.8,8.7]:
		var mid:=Vector3((full._shore_x(shore_w,z)+full._shore_x(shore_e,z))*.5,0,z)
		var q:=PhysicsPointQueryParameters2D.new();q.position=m.to_pixel(mid);var found:=false
		for h in village.get_world_2d().direct_space_state.intersect_point(q):
			if h.collider==village.get_node("WalkBoundaries/V2Collision"):found=true
		check(found,"river really blocks away from crossing at "+str(z))
	var crops:=0
	for bed in full.get_children():
		if bed.has_method("get_crop_count"):
			crops+=bed.get_crop_count()
			check(bed.position.y>=low.y-.001 and bed.get_crop_count()==7,"seven planted crops rest on a raised soil bed")
	check(crops==35,"five distinct live vegetable rows")
	var solids:=0
	for prop:Node3D in scene.riverside.pieces:
		if prop.has_node("Footprint"):solids+=1
	check(solids>85 and scene.riverside.targets.size()==3 and scene.riverside.targets.all(func(x):return x.has_node("Footprint")),"new trees and footprints block; all three actual yard targets retained")
	check(scene.riverside_art._leaves.size()>0 and full.get_node("FishingHut/Landing").get_child_count()>0,"river planting and physical dock restored")
	var rng:=RandomNumberGenerator.new();rng.seed=20261224
	var equal:=true
	for i in 1024:
		var pt:=Vector2(rng.randf_range(-17.7,17.7),rng.randf_range(-11.7,11.7));var w:=Vector3(pt.x,0,pt.y)
		var brute:=-INF
		for face:Dictionary in m.floor_triangles:
			if face.bounds.has_point(pt) and Geometry2D.point_is_inside_triangle(pt,face.a,face.b,face.c):brute=maxf(brute,m.height_on_plane(face.plane,w))
		if not is_finite(brute):brute=0.
		if absf(brute-m.sample_rendered_floor(w))>.0001:equal=false;break
	check(equal,"1024 deterministic points: indexed terrain heights match all source triangles")
	await frames(1)

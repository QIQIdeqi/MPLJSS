extends "res://tests/village_v2_full_review.gd"

var model: MeshInstance3D
const HOUSE_FADE := preload("res://scripts/projected_object_fade.gd")
var fade: HOUSE_FADE
var house: Node3D
var output := ""
var lowest_coverage: Dictionary = {}
var max_sync_spread := 0.0
var contact_shadow_intact := true
var mid_fade_coverage := -1.0
var mid_fade_spread := 0.0
var mid_recovery_coverage := -1.0
var mid_recovery_spread := 0.0
var failures := 0

func run() -> void:
	create_timer(90.0).timeout.connect(func(): quit(1))
	var args := OS.get_cmdline_user_args()
	if args.has("--migration-test"):
		args.remove_at(args.find("--migration-test"))
	if not args.is_empty():
		output = args[0]
	village = load("res://scenes/village_v2_whitebox.tscn").instantiate()
	root.add_child(village)
	var full: Node3D = village.full_layout
	house = full.get_node("SWCornerHouse")
	model = house.get_node_or_null("corner") as MeshInstance3D
	for group in village.projection.mesh_groups:
		if group.anchor == house:
			fade = group.group_fade
	if model == null or fade == null or not full.has_node("FarmSample"):
		push_error("Integrated scene requires SWCornerHouse geometry and FarmSample")
		quit(1)
		return
	check(house.position.distance_to(Vector3(-6.44, 0, 5.96)) < 0.005, "corner doorstep at the southwest art anchor")
	# The illustration intentionally occupies an aisle. Use the playable
	# doorstep for the walking and occlusion part of this calibration.
	house.position = preload("res://scripts/village_v2_gameplay_runtime.gd").SOUTHWEST_DOOR
	check(house.has_node("Footprint") and house.has_node("ContactShadow"), "fixed foundation and contact shadow")
	check(model.mesh.has_meta("solid_cells") and fade._pieces.has(model), "corner house in the real fade group")
	await physics_frame
	await physics_frame
	var types := {}
	check(full.layout.farm.size() == 5, "five adjacent planting rows")
	for i in full.layout.farm.size():
		var plot = full.get_node("FarmPlot_%d" % i if i < 4 else "FarmSample")
		check(plot.get_crop_count() == 7, "seven plants in row %d" % i)
		var spans := 1 if i == 4 else 0
		check(plot.get_collider_count() == spans, "row %d solid outer fence spans %d" % [i, spans])
		for plant: Node3D in plot.get_node("Crops").get_children():
			var leaf := plant.get_child(0) as MeshInstance3D
			check(leaf != null and leaf.mesh != null and absf(leaf.global_basis.y.y) > 0.6 and plant.has_node("ContactShadow"), "upright rooted " + str(plant.name))
			if leaf != null and leaf.mesh != null:
				types[str(plant.name).split("_", true, 2)[2]] = true
		for segment: StaticBody3D in plot.get_node("Collision").get_children():
			var lateral := segment.global_basis.x * 0.12
			var center := segment.global_position
			var query := PhysicsRayQueryParameters3D.create(center - lateral, center + lateral, village.walker.collision_mask)
			var hit := segment.get_world_3d().direct_space_state.intersect_ray(query)
			check(hit.get("collider") == segment, "plot %d blocks across %s" % [i, segment.name])
	check(types.size() == 6, "six planted crop varieties across the garden")
	for prop_name in ["Scarecrow", "StoneTrough", "SouthTrough", "WaterBarrel", "YoungFirWest", "YoungFirEast"]:
		var prop := full.get_node_or_null("FarmProps/" + prop_name)
		check(prop != null and prop.is_visible_in_tree() and prop.has_node("ContactShadow"), "rooted farm prop " + prop_name)
	for body_path in ["StoneTrough/Footprint", "SouthTrough/Footprint", "WaterBarrel/Body"]:
		var body := full.get_node_or_null("FarmProps/" + body_path) as StaticBody3D
		check(body != null and not body.get_shape_owners().is_empty(), "solid farm prop " + body_path)
		if body != null:
			var point := PhysicsPointQueryParameters3D.new()
			point.position = body.global_position
			var outside_house := true
			for hit in body.get_world_3d().direct_space_state.intersect_point(point):
				if hit.collider == house.get_node("Footprint"):
					outside_house = false
			check(outside_house, "farm prop clear of house footprint " + body_path)
	physics_frame.connect(track_layers)

	# The reported garden spot is clear; only walking behind the relocated house should fade it.
	place(village, Vector3(-6.15, 0, 4.97))
	await settle()
	check(fade.coverage >= .99, "garden report position clear of house")
	await shot("reported_position")
	var behind: Vector3 = house.position + Vector3(0.25, 0, -1.30)
	# WestKitchenGarden fences the west side. Approach along the open
	# planting lane from the east and pass the trough at its outer end.
	var east_side: Vector3 = house.position + Vector3(1.65, 0, -1.30)
	place(village, east_side)
	await settle()
	if not await go_watch_mid(behind.x, behind.z, "behind_target", true, "corner_mid_fade"):
		return
	await settle()
	check(fade.coverage <= village.FADE_ALPHA + .001, "occluded directly behind the new corner house")
	await shot("behind_corner")
	if not await go_watch_mid(east_side.x, east_side.z, "around_east", false, "corner_mid_recovery"):
		return
	if not await go(-5.08, east_side.z, "pass_trough") or not await go(-5.08, 6.54, "clear_corner"):
		return
	await settle()
	var restored := true
	var all_faded := true
	for piece: MeshInstance3D in fade._pieces:
		restored = restored and opacity(piece) > .99
		all_faded = all_faded and float(lowest_coverage.get(piece.name, 1.0)) <= village.FADE_ALPHA + .01
	print("CORNER_MIN_COVERAGE ", lowest_coverage)
	check(all_faded and restored, "solid house and lintel crest fade and recover together")
	check(max_sync_spread <= .001, "zero per-frame spread between house and attached pieces")
	check(mid_fade_coverage >= 0.35 and mid_fade_coverage <= 0.80 and mid_fade_spread <= 0.001, "mid-fade frame captured in sync")
	check(mid_recovery_coverage >= 0.35 and mid_recovery_coverage <= 0.80 and mid_recovery_spread <= 0.001, "mid-recovery frame captured in sync")
	check(model.is_visible_in_tree() and contact_shadow_intact, "foundation tree active and contact shadow stays opaque")
	await shot("corner_recovered")

	# 2. After full recovery, sweep horizontally along Z 6.54 to confirm facade/roof parallax remains intact.
	if not await go(-8.15, 6.54, "report_start"):
		return
	await settle()
	var first_px := roof_offset()
	if not await go(-3.97, 6.54, "report_forward"):
		return
	await settle()
	var change := roof_offset() - first_px
	print("RIDGE_RELATIVE_SHIFT_PX ", change)
	check(absf(change) > 1.0, "ridge shift relative to front wall after recovery")
	await shot("report_street")
	if not await go(-3.42, 6.54, "east_limit") or not await go(-8.15, 6.54, "report_reverse"):
		return
	if not await go(-3.97, 6.54, "return_to_farm_start"):
		return
	var route := PackedVector2Array([
		Vector2(-3.97, 6.54), Vector2(-3.10, 6.54), Vector2(-2.76, 5.88),
		Vector2(-2.19, 5.10), Vector2(-1.3521, 5.1998), Vector2(0.1882, 3.6173),
		Vector2(0.96, 3.39)
	])
	for i in route.size():
		if not await go(route[i].x, route[i].y, "field_to_bridge_%d" % i):
			return
		if i in [1,5]:
			await shot("farm_edge" if i == 1 else "north_mouth")
	route.reverse()
	for i in range(1, route.size()):
		if not await go(route[i].x, route[i].y, "bridge_to_field_%d" % i):
			return
	# Walk the centers of all four aisles in both directions with the normal player capsule.
	for i in range(4):
		var left: PackedVector3Array = full.points(full.layout.farm[i])
		var right: PackedVector3Array = full.points(full.layout.farm[i + 1])
		var front := (left[3] + right[0]) * 0.5
		var back := (left[2] + right[1]) * 0.5
		place(village, front)
		if not await calibration_walk(village, PackedVector3Array([front, back, front]), "planting_aisle_%d" % i, root, ""):
			quit(1)
			return
	# The mill forecourt fence now extends past the straight diagonal.
	var west_route := PackedVector3Array([full.vec(full.layout.loop[1]), full.vec(full.layout.loop[0]),
		Vector3(-9.54, 0, 2.95), Vector3(-8.49, 0, 3.30), full.vec(full.layout.loop[-2])])
	place(village, west_route[0])
	var west_out := await calibration_walk(village, west_route, "west_bridge_to_farm", root, "")
	west_route.reverse()
	var west_back := await calibration_walk(village, west_route, "farm_to_west_bridge", root, "")
	check(west_out and west_back, "west bridge via first plot both directions")
	if not output.is_empty():
		var garden := Vector3(-5.05, 0, 4.87)
		var garden_camera := Camera3D.new()
		root.add_child(garden_camera)
		garden_camera.fov = 38
		garden_camera.position = garden + Vector3(0, 2.30, 3.28)
		garden_camera.look_at(garden)
		garden_camera.current = true
		await shot("garden_detail")
		garden_camera.position = garden + Vector3(0, 2.50, -4.30)
		garden_camera.look_at(garden)
		await shot("garden_troughs")
	print("SW_CORNER_FARM failures=", failures)
	quit(0 if failures == 0 else 1)

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func go(x: float, z: float, label: String) -> bool:
	var goal := Vector3(x, 0.0, z)
	var route := PackedVector3Array([village.walker.position, goal])
	var ok := await calibration_walk(village, route, label, root, "")
	if not ok:
		quit(1)
	return ok

func go_watch_mid(x: float, z: float, label: String, want_occluded: bool, shot_name: String) -> bool:
	var goal := Vector3(x, 0.0, z)
	var captured := false
	var reached := false
	for frame in range(300):
		var current: Vector3 = village.walker.position
		var delta := Vector2(goal.x - current.x, goal.z - current.z)
		if delta.length() < 0.09:
			reached = absf(goal.y - current.y) < 0.18
			break
		var direction := delta.normalized()
		axis("move_right", "move_left", direction.x)
		axis("move_down", "move_up", direction.y)
		await physics_frame
		if not captured and fade.coverage < 1.0:
			var cov: float = fade.coverage
			var in_band := (cov >= 0.40 and cov <= 0.72) if want_occluded else (cov >= 0.50 and cov <= 0.76)
			if in_band:
				var spread := current_layer_spread()
				if want_occluded:
					mid_fade_coverage = cov
					mid_fade_spread = spread
				else:
					mid_recovery_coverage = cov
					mid_recovery_spread = spread
				captured = true
				if not output.is_empty():
					await RenderingServer.frame_post_draw
					check(root.get_texture().get_image().save_png(output.path_join(shot_name + ".png")) == OK, "saved " + shot_name)
	axis("move_right", "move_left", 0)
	axis("move_down", "move_up", 0)
	if not reached:
		print("ROUTE_FAIL ", label, " got=", village.walker.position, " expected=", goal)
		quit(1)
		return false
	print("ROUTE_PASS ", label, " legs=1")
	return true

func opacity(piece: MeshInstance3D) -> float:
	var mat := piece.material_override as ShaderMaterial
	return float(mat.get_shader_parameter("card_opacity")) if mat.shader == preload("res://scripts/hd2d/voxel.gd").FADE else 1.


func current_layer_spread() -> float:
	var spread := 0.
	for piece: MeshInstance3D in fade._pieces:
		spread = maxf(spread, absf(opacity(piece) - float(fade.coverage)))
	return spread


func settle() -> void:
	for frame in 24:
		await physics_frame

func track_layers() -> void:
	for piece: MeshInstance3D in fade._pieces:
		lowest_coverage[piece.name] = minf(lowest_coverage.get(piece.name, 1.), opacity(piece))
	max_sync_spread = maxf(max_sync_spread, current_layer_spread())
	var shadow := house.get_node_or_null("ContactShadow") as MeshInstance3D
	if not shadow or not shadow.is_visible_in_tree() or shadow.material_override != null:
		contact_shadow_intact = false


func roof_offset() -> float:
	var camera := village.camera as Camera3D
	var top := model.get_aabb().get_center()
	top.y = model.get_aabb().end.y
	var ridge := camera.unproject_position(model.to_global(top))
	var front := camera.unproject_position(house.global_position)
	return ridge.x - front.x

func shot(name: String) -> void:
	if output.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(output.path_join(name + ".png")) == OK, "saved " + name)

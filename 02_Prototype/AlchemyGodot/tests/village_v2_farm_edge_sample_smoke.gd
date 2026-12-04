extends SceneTree

const VILLAGE_SCENE := preload("res://scenes/village_v2_whitebox.tscn")
const SAMPLE_SCENE := preload("res://scenes/village_v2_farm_edge_sample.tscn")
const ANCHORS_PATH := "res://art/village_v2/farm_crops/anchors.json"

var village: Node3D
var walker: CharacterBody3D
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(45.0).timeout.connect(_timed_out)
	var args := OS.get_cmdline_user_args()
	var output := args[0] if not args.is_empty() else ""

	var shot_view: Viewport = root
	if not output.is_empty():
		var offscreen := SubViewport.new()
		offscreen.size = Vector2i(1280, 720)
		offscreen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(offscreen)
		shot_view = offscreen

	village = VILLAGE_SCENE.instantiate()
	shot_view.add_child(village)
	await _frames(4)
	walker = village.get_node("Walker")
	var full: Node3D = village.full_layout
	_check(full != null, "FullVillage loaded")
	if full == null:
		quit(1)
		return

	# Hide old placeholder flat cabbages inside Plot 3 footprint before mounting the sample.
	var plot3: Array = full.layout.farm[3]
	var min_x := 999.0
	var max_x := -999.0
	var min_z := 999.0
	var max_z := -999.0
	for pt in plot3:
		min_x = minf(min_x, float(pt[0]))
		max_x = maxf(max_x, float(pt[0]))
		min_z = minf(min_z, float(pt[2]))
		max_z = maxf(max_z, float(pt[2]))
	for child in full.get_children():
		if child is Sprite3D and is_equal_approx(child.rotation_degrees.x, -90.0):
			var p := (child as Sprite3D).position
			if p.x >= min_x - 0.1 and p.x <= max_x + 0.1 and p.z >= min_z - 0.1 and p.z <= max_z + 0.1:
				child.visible = false

	# Mount the directly pluggable FarmEdgeSample scene onto FullVillage.
	var sample: Node3D = SAMPLE_SCENE.instantiate()
	sample.name = "FarmEdgeSamplePlot3"
	full.add_child(sample)
	await _frames(4)

	# 1. Structural & anchors.json contract checks
	var anchors: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ANCHORS_PATH))
	var items: Dictionary = anchors.get("items", {})
	var seen_species := {}
	var front_h: Array[float] = []
	var back_h: Array[float] = []
	var crops_node: Node = sample.get_node_or_null("CropStandees")
	_check(crops_node != null and sample.get_crop_count() == 12, "12 crop standees built")
	if crops_node != null:
		for holder in crops_node.get_children():
			var card := holder.get_node_or_null("Card") as Sprite3D
			_check(card != null and card.texture != null, "crop card loaded: " + holder.name)
			if card == null:
				continue
			var parts := String(holder.name).split("_", false, 2)
			var species := parts[2] if parts.size() >= 3 else ""
			seen_species[species] = true
			var info: Dictionary = items.get(species, {})
			var off: Array = info.get("godot_centered_offset_px", [0.0, 0.0])
			var expected_x := -float(off[0]) if card.flip_h else float(off[0])
			_check(is_equal_approx(card.pixel_size, 1.0 / 128.0)
				and is_equal_approx(card.rotation_degrees.x, -27.0)
				and is_zero_approx(card.rotation_degrees.y)
				and card.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD
				and is_equal_approx(card.alpha_scissor_threshold, 0.46)
				and is_equal_approx(card.offset.x, expected_x)
				and is_equal_approx(card.offset.y, float(off[1])),
				"anchors.json alignment & V2 guardrails: " + holder.name)
			var h_u := float(info.get("canvas_px", [0, 0])[1]) / 128.0
			var idx := int(parts[1])
			if idx < 4:
				front_h.append(h_u)
			elif idx >= 8:
				back_h.append(h_u)
	_check(seen_species.size() == 6, "all 6 seedling species from anchors.json placed")
	_check(_avg(front_h) < _avg(back_h) - 0.12, "front roadside row lower than back row (%.2fu vs %.2fu)" % [_avg(front_h), _avg(back_h)])

	# 2. 3D fence post grounding (~0.40u height, embedded foot <= 0) & colliders
	var fence_node: Node = sample.get_node_or_null("Fence3D")
	_check(fence_node != null and sample.get_fence_post_count() == 6, "6 grounded 3D fence posts built")
	if fence_node != null:
		for child in fence_node.get_children():
			if child is MeshInstance3D and child.name.begins_with("FencePost_"):
				var post := child as MeshInstance3D
				var box := post.mesh as BoxMesh
				var bottom_y: float = post.position.y - box.size.y * 0.5
				var top_y: float = post.position.y + box.size.y * 0.5
				_check(bottom_y <= 0.001 and top_y >= 0.37 and top_y <= 0.43,
					"fence post grounded & ~0.4u tall: %s [%.3f..%.3f]" % [child.name, bottom_y, top_y])
	_check(sample.get_collider_count() == 3, "three fence segments have collision")

	# 3. Physics check A: fence blocks direct walking from road into plot center
	_place(Vector3(-3.00, 0.05, 4.70))
	await _frames(4)
	var start_pos := walker.position
	await _drive_dir(Vector3(-0.44, 0.0, 0.90).normalized(), 45)
	var dist_to_center := Vector2(walker.position.x, walker.position.z).distance_to(Vector2(-3.52, 5.42))
	_check(dist_to_center > 0.45 and walker.position.z < 5.15,
		"fence collider blocks entry from road (stopped at %s from %s)" % [walker.position, start_pos])

	# 4. Physics check B: roadside passage + SouthBridge mouth + crossing
	_place(Vector3(-4.19, 0.05, 4.45))
	await _frames(3)
	var road_ok := await _walk_waypoints([
		Vector3(-2.57, 0.0, 4.81),
		Vector3(-1.35, 0.0, 5.20),
		Vector3(0.19, 0.0, 3.62),
		Vector3(-1.35, 0.0, 5.20),
	])
	_check(road_ok, "southern_road past sample and SouthBridge crossing unobstructed")

	# 5. Physics check C: walk around both east and west ends of the sample
	var loop_ok := await _walk_waypoints([
		Vector3(-1.95, 0.0, 5.05),
		Vector3(-2.05, 0.0, 5.90),
		Vector3(-3.55, 0.0, 6.32),
		Vector3(-4.95, 0.0, 5.70),
		Vector3(-4.45, 0.0, 4.55),
	])
	_check(loop_ok, "both east & west ends and south flank cleanly walkable")

	# Optional visual captures in Forward+ mode
	if not output.is_empty():
		DirAccess.make_dir_recursive_absolute(output)
		# Shot 1: Street camera with walker behind roadside fence on southern_road
		_place(Vector3(-3.12, 0.05, 4.72))
		village.street_mode = true
		village._apply_camera_immediate()
		await _frames(6)
		await RenderingServer.frame_post_draw
		shot_view.get_texture().get_image().save_png(output.path_join("farm_edge_street_behind.png"))

		# Shot 2: Close inspection of post feet, berm, 6 seedlings & SouthBridge clearance
		var cam := village.camera as Camera3D
		village.street_mode = false
		var focus := Vector3(-3.25, 0.22, 5.32)
		cam.fov = 40.0
		cam.position = focus + Vector3(0.35, 1.55, 2.85)
		cam.look_at(focus, Vector3.UP)
		await _frames(4)
		await RenderingServer.frame_post_draw
		shot_view.get_texture().get_image().save_png(output.path_join("farm_edge_closeup.png"))

	print("FARM_EDGE_SAMPLE_SMOKE: %d/%d passed" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)


func _place(pos: Vector3) -> void:
	walker.position = pos
	walker.velocity = Vector3.ZERO
	walker.reset_physics_interpolation()


func _walk_waypoints(points: Array) -> bool:
	for target in points:
		var dest: Vector3 = target
		var reached := false
		for _step in range(180):
			var delta := Vector3(dest.x - walker.position.x, 0.0, dest.z - walker.position.z)
			if delta.length() <= 0.16:
				reached = true
				break
			_set_heading(delta.normalized())
			await physics_frame
			await process_frame
		_set_heading(Vector3.ZERO)
		await _frames(2)
		if not reached:
			push_error("Failed to reach waypoint %s (stopped at %s)" % [dest, walker.position])
			return false
	return true


func _drive_dir(dir: Vector3, ticks: int) -> void:
	_set_heading(dir)
	for _i in range(ticks):
		await physics_frame
		await process_frame
	_set_heading(Vector3.ZERO)
	await _frames(2)


func _set_heading(world_heading: Vector3) -> void:
	var strengths := [-world_heading.x, world_heading.x, -world_heading.z, world_heading.z]
	var actions := ["move_left", "move_right", "move_up", "move_down"]
	for i in range(actions.size()):
		if strengths[i] > 0.0:
			Input.action_press(actions[i], strengths[i])
		else:
			Input.action_release(actions[i])


func _frames(count: int) -> void:
	for _i in range(count):
		await physics_frame
		await process_frame


func _avg(vals: Array[float]) -> float:
	if vals.is_empty():
		return 0.0
	var s := 0.0
	for v in vals:
		s += v
	return s / float(vals.size())


func _check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + description)


func _timed_out() -> void:
	push_error("Farm edge sample smoke timed out")
	quit(1)

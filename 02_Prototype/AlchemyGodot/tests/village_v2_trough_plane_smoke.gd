extends SceneTree


var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(pass_check: bool, message: String) -> void:
	checks += 1
	if not pass_check:
		failures += 1
		push_error(message)


func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	var field = load("res://scenes/levels/village_greyford.tscn").instantiate()
	root.add_child(field)
	await physics_frame
	var view: Node = field.village_view
	var layout: Node3D = view.world_view.scenery.full_layout
	if layout.layout.has("height_bands"):
		_check_voxel_troughs(view.world_view.scenery)
	else:
		_check_reference(layout)
	print("FARM_TROUGH rigid planes %d/%d" % [checks - failures, checks])
	quit(int(failures > 0))


func _check_voxel_troughs(scenery) -> void:
	var expected := {}
	for row: Dictionary in scenery.full_layout.layout.props:
		if row.model == "village/trough":
			expected[scenery.full_layout.vec(row.at)] = row
	check(expected.size() == 3, "High Gate has three surveyed troughs")
	for owner: Node3D in scenery.riverside.pieces:
		if owner.get_meta("design") != "village/trough":
			continue
		var spec: Dictionary = expected.get(owner.position, {})
		if spec.is_empty():
			check(false, "unexpected or duplicate trough")
			continue
		expected.erase(owner.position)
		var part := owner.get_node_or_null("trough") as MeshInstance3D
		if not part:
			check(false, "trough at %s lacks geometry" % owner.position)
			continue
		var blockers: Array = part.get_meta("movement_shapes", [])
		if not spec.get("solid", true):
			check(blockers.is_empty(), "decorative trough keeps its authored clearance")
		else:
			var footprint: Rect2 = preload("res://scripts/hd2d/model_footprint.gd").profile("village/trough", part.mesh)[0]
			var shape := blockers[0].shape as RectangleShape2D if blockers.size() == 1 else null
			check(shape and shape.size.is_equal_approx(footprint.size * float(spec.scale) * 100.), "basin footprint follows the scaled lower hull")
		check(is_equal_approx(owner.rotation.y, deg_to_rad(spec.yaw)), "trough orientation follows the survey")
		check(part.is_visible_in_tree() and part.mesh.has_meta("solid_cells")
				and part.scale.is_equal_approx(Vector3.ONE * float(spec.scale))
				and part.get_aabb().size.y > 0.3 and not owner.has_node("Card"), "solid voxel basin at the surveyed scale")
		check(scenery.projected_scenery.mesh_groups.any(func(g): return g.anchor == owner and g.has_voxels()),
				"trough is bound to one sightline group")
	check(expected.is_empty(), "all surveyed troughs present")


func _check_reference(layout: Node3D) -> void:
	var specs := {
		"StoneTrough": [Vector3(-5.88, 0.0, 5.49), 0.98],
		"SouthTrough": [Vector3(-3.83, 0.0, 6.04), 0.84],
	}
	for id: String in specs:
		var trough := layout.get_node("FarmProps/" + id) as Node3D
		var mesh := trough.get_node("trough") as MeshInstance3D
		var expected: Array = specs[id]
		var bounds := mesh.transform * mesh.get_aabb()
		check(trough.position.is_equal_approx(expected[0]) and is_equal_approx(bounds.size.x, expected[1]),
				"trough matches the edited position and span " + id)
		check(trough.get_node("Footprint") is StaticBody3D and mesh.mesh.has_meta("solid_cells")
				and trough.get_node("ContactShadow") is MeshInstance3D, "grounded voxel basin " + id)

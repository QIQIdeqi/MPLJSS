extends SceneTree

const STATE := preload("res://scripts/cottage_interior.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	print("PASS " if ok else "FAIL ", message)
	failures += int(not ok)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var scene = load("res://scenes/levels/village_greyford.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var rig = scene.village_view.world_view
	var cottage = rig.cottage_art
	var exterior = cottage.exterior
	check(exterior.layers.size() == 13, "authored roof, gable, walls and stairs are all present")
	check(not cottage.roof.visible and not cottage.front.visible, "the flat exterior originals cannot double-render")
	var west: MeshInstance3D = exterior.get_node("WestWall")
	var door: MeshInstance3D = exterior.get_node("DoorWall")
	var gable: MeshInstance3D = exterior.get_node("DoorGable")
	var slope: MeshInstance3D = exterior.get_node("VisibleRoofSlope")
	var rear: MeshInstance3D = exterior.get_node("FarRoofSlope")
	check(west.get_aabb().size.z > 0.7 and door.get_aabb().size.z > 0.7,
			"vertical elevations have a genuine corner in the XZ plane")
	var seam: Vector3 = exterior._lift(exterior.CENTER_EAVE, exterior.FRONT_CORNER_Z)
	check(contains_vertex(west, seam) and contains_vertex(door, seam) and contains_vertex(gable, seam)
			and contains_vertex(slope, seam), "roof, gable and two walls share the exact eave corner")
	var near_ridge: Vector3 = exterior._lift(exterior.RIDGE, exterior._wall_z(exterior.RIDGE.x, false))
	check(contains_vertex(gable, near_ridge) and contains_vertex(slope, near_ridge)
			and contains_vertex(rear, near_ridge), "both roof slopes and the gable share the ridge")
	for i in 3:
		var tread: MeshInstance3D = exterior.get_node("DoorTread%d" % i)
		var riser: MeshInstance3D = exterior.get_node("DoorRiser%d" % i)
		check(tread.get_aabb().size.y < 0.0001 and tread.get_aabb().size.z > 0.07,
				"door tread %d remains horizontal, with depth" % i)
		check(riser.get_aabb().size.y > 0.04, "door riser %d expresses its true vertical height" % i)
	var contact: Vector3 = cottage.to_local(rig.mapping.world_at(STATE.DOOR))
	var landing: MeshInstance3D = exterior.get_node("DoorTread0")
	check(landing.get_aabb().position.x < contact.x and landing.get_aabb().end.x > contact.x,
			"physical door centerline stays between the stairs' two edges")
	var project := Camera3D.new()
	root.add_child(project)
	project.fov = 47.0
	var corner_point: Vector3 = exterior.to_global(seam)
	var far_ridge_points: PackedVector3Array = rear.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var far_ridge_point := near_ridge
	for candidate in far_ridge_points:
		if candidate.z < far_ridge_point.z:
			far_ridge_point = candidate
	var ridge_point: Vector3 = exterior.to_global(far_ridge_point)
	project.position = exterior.global_position + Vector3(-1.4, 2.90, 6.24)
	project.look_at(exterior.global_position + Vector3(-1.4, 0.0, 0.0))
	var first := project.unproject_position(ridge_point) - project.unproject_position(corner_point)
	project.position = exterior.global_position + Vector3(1.4, 2.90, 6.24)
	project.look_at(exterior.global_position + Vector3(1.4, 0.0, 0.0))
	var second := project.unproject_position(ridge_point) - project.unproject_position(corner_point)
	check(absf(first.x - second.x) > 1.0,
			"sideways camera movement creates %.2f px of ridge/eave parallax" % absf(first.x - second.x))
	check(rig.snow_materials.has(cottage.roof_snow), "the exterior roof retains the shared weather binding")
	exterior.object_fade.update(true, 1.0)
	cottage.apply(0.5)
	check(exterior.layers.all(func(part: Dictionary) -> bool:
		return is_equal_approx(part.node.get_instance_shader_parameter("card_opacity"), 0.125)),
		"all faces share outdoor fade, multiplied by the independent cutaway")
	cottage.apply(1.0)
	check(exterior.layers.all(func(part: Dictionary) -> bool: return not part.node.visible)
		and cottage.base.visible and cottage.bench.visible and cottage.door_step.visible and cottage.lamp.visible,
		"full cutaway hides all exterior faces but retains the authored indoor set")
	exterior.object_fade.update(false, 1.0)
	cottage.apply(0.0)
	check(exterior.layers.all(func(part: Dictionary) -> bool:
		return part.node.visible and is_equal_approx(part.node.get_instance_shader_parameter("card_opacity"), 1.0))
		and not cottage.base.visible, "leaving restores the whole exterior, not the hidden reference cards")
	print("COTTAGE EXTERIOR %d/%d pass" % [checks - failures, checks])
	quit(1 if failures else 0)


func contains_vertex(part: MeshInstance3D, expected: Vector3) -> bool:
	for point: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if point.distance_to(expected) < 0.00001:
			return true
	return false

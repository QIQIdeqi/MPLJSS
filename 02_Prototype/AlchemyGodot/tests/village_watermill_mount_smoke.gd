extends SceneTree
## Checks the live village mill, not a duplicate setup.
const MILL := preload("res://scripts/village_v2_watermill.gd")
const VOX := preload("res://scripts/hd2d/voxel.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	print("PASS " if condition else "FAIL ", label)
	if not condition:
		failures += 1

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field = load("res://scenes/village.tscn").instantiate()
	field.save_path = "user://mill_mount_test_%d.cfg" % OS.get_process_id()
	root.add_child(field)
	await process_frame
	var rig = field.village_view.world_view
	var mill: MILL = rig.scenery.full_layout.get_node("Watermill/WatermillFacets")
	var wheel = mill.wheel
	var wall: Dictionary
	for layer in mill.layers:
		if layer.node.name == &"WheelWall":
			wall = layer
	var normal: Vector3 = wall.normal
	check(absf(normal.dot(wheel.basis.z)) > 0.999 and wheel.basis.y.is_equal_approx(Vector3.UP),
			"the vertical wheel's axle comes straight out of the real stone wall")
	var wall_point: Vector3 = wall.triangles[0][0]
	var mount: Vector3 = wheel.position
	check(absf((mount - wall_point).dot(normal)) < 0.001, "inboard bearing is seated on that same wall plane")
	var origin: Vector3 = wheel.to_local(MILL.TAILRACE_INLET)
	if rig.scenery.full_layout.layout.has("height_bands"):
		# The relocated mill now overhangs a meander. Intersect the actual
		# water surface below the drum, not the old painting's spill point.
		var river := rig.scenery.full_layout.get_node("River") as MeshInstance3D
		var faces := river.mesh.get_faces()
		var axle := wheel.to_global(Vector3(0, 0, (wheel.inner_rim_z + wheel.outer_rim_z) * .5))
		var top := river.to_local(axle)
		var bottom := river.to_local(axle + Vector3.DOWN * wheel.rim_radius)
		var hit: Variant
		for i in range(0, faces.size(), 3):
			hit = Geometry3D.segment_intersects_triangle(top, bottom, faces[i], faces[i+1], faces[i+2])
			if hit != null:
				break
		check(hit != null, "the axle projects into the river and the paddles reach the water")
		if hit == null:
			quit(1)
			return
		origin = wheel.to_local(river.to_global(hit))
	check(origin.z > wheel.inner_rim_z and origin.z < wheel.outer_rim_z
			and origin.y > -wheel.rim_radius and origin.y + wheel.rim_radius < 0.05,
			"the bottom paddles dip into the authored outflow instead of floating beside it")
	var shaft := wheel.get_node("ThroughAxle") as MeshInstance3D
	var length: float = (shaft.mesh as CylinderMesh).height
	check(shaft.position.z - length * 0.5 < 0.0 and shaft.position.z + length * 0.5 > wheel.support_z,
			"the solid shaft crosses the wall, rotor and outer bearing")
	var rotor := wheel.get_node("AxlePlane/Rotor") as Node3D
	var support := wheel.get_node("Trestle") as Node3D
	var stationary := support.global_transform
	var hub := rotor.global_position
	var phase := rotor.rotation.z
	for i in 20:
		await process_frame
	check(absf(angle_difference(phase, rotor.rotation.z)) > 0.05 and hub.is_equal_approx(rotor.global_position)
			and stationary.is_equal_approx(support.global_transform),
			"rim spins around one fixed hub while both supports remain stationary")
	var sample: Vector3 = wheel.to_global(Vector3(0, 0, wheel.outer_rim_z + 0.20))
	var behind: Vector3 = wheel.to_global(Vector3(0, 0, wheel.inner_rim_z - 0.20))
	check(wheel.blocks(sample, behind), "assembled wheel still participates in the mill occlusion group")
	var body := mill.get_parent().get_node("VoxelLandmark/mill") as MeshInstance3D
	var mount_mesh := mill.get_parent().get_node("VoxelLandmark/mill_mount") as MeshInstance3D
	var paddles := rotor.get_node("WheelCarpentry/rotor") as MeshInstance3D
	rig.scenery.projected_scenery.update(sample, behind - Vector3.UP * (0.7 * 0.84), 0.7, 0.2)
	for piece: MeshInstance3D in [body, mount_mesh, paddles]:
		var material := piece.material_override as ShaderMaterial
		check(piece.is_visible_in_tree() and material.shader == VOX.FADE
				and is_equal_approx(material.get_shader_parameter("card_opacity"), 0.25),
				"shared fade reaches " + piece.name)
	quit(1 if failures else 0)

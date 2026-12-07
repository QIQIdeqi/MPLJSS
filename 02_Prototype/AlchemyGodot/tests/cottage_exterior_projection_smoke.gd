extends SceneTree

const STATE := preload("res://scripts/cottage_interior.gd")
const OCCLUSION := preload("res://scripts/projected_object_fade.gd")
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
	var layout: Node3D = rig.scenery.full_layout
	check(not layout.get_node("Alchemy/Card").is_visible_in_tree(), "the flat marker cannot double-render")
	var slope: MeshInstance3D = exterior.get_node("TiledRoof")
	var rear: MeshInstance3D = exterior.get_node("RoofBack")
	var gable: MeshInstance3D = exterior.get_node("RightGable")
	check(shared_vertices(slope, rear) == 2 and shared_vertices(slope, gable) >= 2
			and shared_vertices(rear, gable) >= 2, "both roof slopes and the gable meet at real ridge and eave joints")
	check(slope.get_aabb().size.z > 0.7 and gable.get_aabb().size.z > 0.7, "pitched roof and gable have genuine depth")
	for name in ["AlchemyWestStair", "AlchemyEastStair"]:
		var stair: MeshInstance3D = layout.get_node(name)
		var triangles := stair.mesh.get_faces()
		var treads: Dictionary = {}
		var risers: Dictionary = {}
		for i in range(0, triangles.size(), 3):
			var a := triangles[i]
			var b := triangles[i + 1]
			var c := triangles[i + 2]
			var normal := (b - a).cross(c - a)
			if normal.length_squared() < 0.00000001:
				continue
			if absf(normal.normalized().y) > 0.999:
				treads[roundi(a.y * 1000.0)] = true
			elif absf(normal.normalized().y) < 0.001:
				risers[roundi(maxf(a.y, maxf(b.y, c.y)) * 1000.0)] = true
		check(treads.size() >= 7 and risers.size() >= 6, "%s has stepped stone treads and upright risers" % name)
	var sill: MeshInstance3D = exterior.get_node("DoorSill")
	var contact: Vector3 = sill.to_local(rig.mapping.world_at(STATE.DOOR))
	var bounds := sill.get_aabb()
	check(contact.x > bounds.position.x and contact.x < bounds.end.x
			and contact.z > bounds.position.z and contact.z < bounds.end.z
			and absf(contact.y) < 0.06, "the real walk-through doorway lands on the visible threshold")
	var project := Camera3D.new()
	root.add_child(project)
	project.fov = 47.0
	var counter: MeshInstance3D = exterior.get_node("StillCounter")
	var roof_center := slope.to_global(slope.get_aabb().get_center())
	var counter_center := counter.to_global(counter.get_aabb().get_center())
	project.position = exterior.global_position + Vector3(-1.4, 2.90, 6.24)
	project.look_at(exterior.global_position + Vector3(-1.4, 0, 0))
	var first := project.unproject_position(roof_center) - project.unproject_position(counter_center)
	project.position = exterior.global_position + Vector3(1.4, 2.90, 6.24)
	project.look_at(exterior.global_position + Vector3(1.4, 0, 0))
	var second := project.unproject_position(roof_center) - project.unproject_position(counter_center)
	check(absf(first.x - second.x) > 1.0, "sideways camera movement creates %.2f px of roof/counter parallax" % absf(first.x - second.x))
	check(rig.snow_materials.has(cottage.roof_snow) and slope.material_override == cottage.roof_snow
			and rear.material_override == cottage.roof_snow and gable.material_override != cottage.roof_snow
			and cottage.roof_snow.get_shader_parameter("snow_mask_texture") is Texture2D,
			"both roof slopes use the shared masked weather material and the gable stays separate")
	for coverage in [0.68, 0.19]:
		rig.weather.snow_cover = coverage
		rig.update_view(0.0)
		check(is_equal_approx(cottage.roof_snow.get_shader_parameter("snow_cover"), coverage),
				"roof follows the village snow level at %.2f" % coverage)
	cottage.apply(0.0)
	# Aim through a roof triangle at a standing character behind the house.
	var tri := slope.mesh.get_faces()
	var hit := slope.to_global((tri[0] + tri[1] + tri[2]) / 3.0)
	var feet: Vector3 = exterior.to_global(Vector3(exterior.to_local(hit).x, 0, -1.85))
	var target := feet + Vector3.UP * 0.49
	var eye := hit + (hit - target) * 3.0
	cottage.update_exterior_occlusion(eye, feet, 0.73, 1.0)
	check(faces_at(exterior.faces, OCCLUSION.OCCLUDED_COVERAGE), "a real roof intersection fades every exterior face together")
	cottage.apply(0.5)
	check(faces_at(exterior.faces, 0.5 * OCCLUSION.OCCLUDED_COVERAGE), "half cutaway multiplies the current outdoor coverage")
	cottage.apply(1.0)
	check(exterior.faces.all(func(part: MeshInstance3D) -> bool: return not part.visible)
			and cottage.base.visible and cottage.bench.visible and cottage.door_step.visible and cottage.lamp.visible,
			"full cutaway hides the exterior and shows the authored interior")
	cottage.apply(0.0)
	var clear_feet: Vector3 = exterior.to_global(Vector3(3.8, 0, 0.4))
	cottage.update_exterior_occlusion(clear_feet + Vector3(0, 1.5, 4), clear_feet, 0.73, 1.0)
	check(faces_at(exterior.faces, 1.0) and not cottage.base.visible
			and not layout.get_node("Alchemy/Card").is_visible_in_tree(),
			"exiting with a clear sightline restores the exterior while the flat marker stays hidden")
	print("COTTAGE EXTERIOR %d/%d pass" % [checks - failures, checks])
	quit(1 if failures else 0)

func shared_vertices(a: MeshInstance3D, b: MeshInstance3D) -> int:
	var shared := PackedVector3Array()
	var other := b.mesh.get_faces()
	for local: Vector3 in a.mesh.get_faces():
		var point := a.to_global(local)
		if shared.has(point):
			continue
		for candidate: Vector3 in other:
			if point.distance_squared_to(b.to_global(candidate)) < 0.00000001:
				shared.append(point)
				break
	return shared.size()

func faces_at(faces: Array, expected: float) -> bool:
	return not faces.is_empty() and faces.all(func(part: MeshInstance3D) -> bool:
		return part.visible and is_equal_approx(part.get_instance_shader_parameter("card_opacity"), expected))

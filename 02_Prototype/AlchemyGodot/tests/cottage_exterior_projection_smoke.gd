extends SceneTree

const VOX := preload("res://scripts/hd2d/voxel.gd")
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
	var shell := exterior.get_node("VoxelApothecary") as MeshInstance3D
	check(shell.is_visible_in_tree() and shell.mesh == VOX.mesh("village/apothecary")
			and shell.get_aabb().size.z > 0.7, "the visible pharmacy has a solid exterior")
	var exposure: PackedVector2Array = shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var sheltered := false
	var exposed := false
	for uv in exposure:
		sheltered = sheltered or uv.y < 0.1
		exposed = exposed or uv.y > 0.9
		if sheltered and exposed:
			break
	check(sheltered and exposed, "the exterior distinguishes sheltered surfaces from snow-bearing roofs")
	var flights := ["AlchemyWestStair", "AlchemyEastStair"]
	if layout.layout.has("height_bands"):
		flights = ["WestPilgrimWayTreads", "MillStairTreads", "WellStairTreads", "GardenStairTreads"]
	for name in flights:
		var stair := layout.get_node_or_null(name) as MeshInstance3D
		if not stair or not stair.mesh:
			check(false, "missing stair mesh " + name)
			continue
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
	# Check both jambs against the same opening used by the walk-through logic.
	var center := sill.to_global(bounds.get_center())
	var threshold: Vector2 = rig.mapping.to_pixel(center)
	var width: float = bounds.size.x * rig.mapping.PIXELS_PER_METER
	check(absf(threshold.x - width * 0.5 - STATE.DOOR_LEFT) < 0.1
			and absf(threshold.x + width * 0.5 - STATE.DOOR_RIGHT) < 0.1,
			"visible sill matches the full playable opening")
	cottage.apply(0.0)
	var feet: Vector3 = exterior.to_global(Vector3(0.0, 0.0, -1.85))
	var eye: Vector3 = exterior.to_global(Vector3(0.0, 2.9, 3.0))
	cottage.update_exterior_occlusion(eye, feet, 0.73, 1.0)
	check(faded(shell, sill, OCCLUSION.OCCLUDED_COVERAGE), "the house and sill fade together")
	cottage.apply(0.5)
	check(faded(shell, sill, 0.5 * OCCLUSION.OCCLUDED_COVERAGE)
			and cottage.voxel_room.material_override == cottage.room_transition,
			"the cutaway multiplies the current outdoor coverage")
	cottage.apply(1.0)
	check(not exterior.is_visible_in_tree() and cottage.voxel_room.is_visible_in_tree()
			and cottage.voxel_room.material_override == cottage.room_surface and cottage.lamp.visible,
			"full cutaway hides the exterior and reveals the lit room")
	cottage.apply(0.0)
	var clear_feet: Vector3 = exterior.to_global(Vector3(3.8, 0, 0.4))
	cottage.update_exterior_occlusion(clear_feet + Vector3(0, 1.5, 4), clear_feet, 0.73, 1.0)
	check(exterior.is_visible_in_tree() and shell.material_override == VOX.material()
			and sill.material_override == VOX.material() and not cottage.voxel_room.visible
			and not layout.get_node("Alchemy/Card").is_visible_in_tree(),
			"exiting on a clear sightline restores just the voxel exterior")
	print("COTTAGE EXTERIOR %d/%d pass" % [checks - failures, checks])
	quit(1 if failures else 0)

func faded(shell: MeshInstance3D, sill: MeshInstance3D, expected: float) -> bool:
	for mesh: MeshInstance3D in [shell, sill]:
		var material := mesh.material_override as ShaderMaterial
		if material.shader != VOX.FADE or not is_equal_approx(material.get_shader_parameter("card_opacity"), expected):
			return false
	return true

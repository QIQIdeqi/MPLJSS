extends SceneTree

const REGISTRY := preload("res://scripts/projected_scenery/world_projection.gd")
const PROPS := preload("res://scripts/hd2d/regions/props.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL " + label)

func run() -> void:
	var registry := REGISTRY.new()
	var stage := Node3D.new()
	root.add_child(stage)
	for id: String in ["village/trough", "common/rock", "common/fence", "common/lantern",
			"common/crates", "common/oak", "regions/urn", "regions/gate"]:
		var anchor := PROPS.mount(stage, registry, id, Vector3.ZERO, 1.0, .53)
		var model: MeshInstance3D = anchor.get_child(0)
		check(model.mesh is ArrayMesh and model.mesh.has_meta("solid_cells"), id + " is a volume")
		check(model.get_aabb().size.z > .025 and model.mesh.get_surface_count() == 1, id + " baked depth")
		check(registry.mesh_groups.size() == 1 and registry.mesh_groups[0].has_voxels(),
				id + " uses the shared visibility registry")
		check(anchor.find_children("*","Sprite3D",true,false).is_empty(), id + " has no source card")
		registry.remove_scope(anchor)
		anchor.free()
		check(registry.mesh_groups.is_empty(), id + " released")
	check(not registry.has_method("project"), "retired sprite adapter is unreachable")
	stage.free()
	print("REPRESENTATION POLICY %d/%d passed" % [checks - failures, checks])
	quit(1 if failures else 0)

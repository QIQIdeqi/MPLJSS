extends SceneTree
const PROJECTION := preload("res://scripts/projected_scenery/world_projection.gd")
const TRAIL := preload("res://scripts/hd2d/regions/wilds.gd")
const GATE := preload("res://scripts/hd2d/threshold.gd")
var checks := 0
var fails := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok:bool,label:String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error(label)


func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var projection := PROJECTION.new()
	var sizes := {"fence":Vector2(4.08,.24),"crate_stack":Vector2(1.2,.72),
			"wall":Vector2(.72,.24),"stump":Vector2(.24,.24),"logs":Vector2(.72,.48)}
	for kind:String in sizes:
		for vertical in [false,true]:
			var anchor := Node3D.new()
			root.add_child(anchor)
			anchor.rotation.y = -PI*.5 if vertical else 0.
			var made := TRAIL.trail(anchor, projection, kind, sizes[kind],
					func(x: float,z: float) -> float: return x*.035+z*.015, 26)
			check(made and projection.mesh_groups.size() == 1, kind + " one occlusion group")
			var group = projection.mesh_groups.back()
			var size: Vector2 = sizes[kind]
			var extents: AABB = group._bounds
			check(group.has_voxels() and not group._parts.is_empty(), kind + " occupied geometry")
			check(extents.size.x >= size.x * .86 and extents.size.z >= size.y * .33
					and extents.size.y > .12, kind + " volumes")
			check(extents.size.x <= size.x * 1.16 and extents.size.z <= size.y * 1.16, kind + " trim")
			var world_bounds := anchor.transform * extents
			check(is_equal_approx(world_bounds.size.x, extents.size.z if vertical else extents.size.x),
					kind + " sealed cells rotate with model")
			for model: MeshInstance3D in group._parts:
				check(model.mesh is ArrayMesh and model.mesh.get_surface_count() > 0
						and model.mesh.has_meta("solid_cells"), kind + " baked volume")
			group.group_fade.update(true, .5)
			for model: MeshInstance3D in group._parts:
				check(model.material_override.shader == TRAIL.PROPS.VOX.FADE, kind + " fade")
			group.group_fade.update(false, .5)
			for model: MeshInstance3D in group._parts:
				check(model.material_override == TRAIL.PROPS.VOX.material(), kind + " recovery")
			projection.remove_scope(anchor)
			anchor.free()
			check(projection.mesh_groups.is_empty(), kind + " unloaded")
	var source := Node2D.new()
	root.add_child(source)
	var stage := Node3D.new()
	root.add_child(stage)
	var gate := GATE.new()
	gate.build(source, 2.1, Vector2(120, 0))
	gate.project(stage, Vector3.ZERO)
	var frame = gate.projection.mesh_groups[0]
	var samples: Array[Vector3] = [Vector3(0, .4, -.7)]
	check(frame.has_voxels() and not frame.blocks(Vector3(0, .4, .7), samples),
			"open volume leaves centre clear")
	samples = [Vector3(-.46, .4, -.7)]
	check(frame.blocks(Vector3(-.46, .4, .7), samples), "stone jamb is visible")
	source.free()
	stage.free()
	print("TRAIL MODELS %d/%d" % [checks-fails, checks])
	quit(1 if fails else 0)

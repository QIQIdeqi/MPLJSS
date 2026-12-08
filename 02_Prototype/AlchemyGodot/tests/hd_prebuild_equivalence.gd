extends SceneTree
## GreyfordV2 in-tree vs off-tree worker prebuild — node-by-node equality.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var scenery_script: GDScript = load("res://scripts/hd_village.gd").V2_SCENERY
	var holder_a := Node3D.new(); root.add_child(holder_a)
	var holder_b := Node3D.new(); root.add_child(holder_b)
	# Freeze _process so animated parts (mill rotor) compare at the same phase.
	holder_a.process_mode = Node.PROCESS_MODE_DISABLED
	holder_b.process_mode = Node.PROCESS_MODE_DISABLED
	var a: Node3D = scenery_script.new(); a.name = "GreyfordV2"
	holder_a.add_child(a)
	var t0 := Time.get_ticks_msec()
	a.build()
	print("EQ in_tree_build_ms=", Time.get_ticks_msec() - t0)
	var b: Node3D = scenery_script.new(); b.name = "GreyfordV2"
	t0 = Time.get_ticks_msec()
	var task := WorkerThreadPool.add_task(b.build, true, "eq prebuild")
	while not WorkerThreadPool.is_task_completed(task):
		await process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	print("EQ worker_build_ms=", Time.get_ticks_msec() - t0)
	holder_b.add_child(b)
	await process_frame
	var bad: Array[String] = []
	var count := _cmp(a, b, "", bad)
	print("EQ nodes=", count, " mismatches=", bad.size())
	for i in mini(bad.size(), 25):
		print("EQ MISMATCH ", bad[i])
	quit(0 if bad.is_empty() else 1)

func _res_id(r: Resource) -> String:
	if r == null:
		return "null"
	return r.resource_path if r.resource_path != "" else r.get_class()

func _cmp(a: Node, b: Node, path: String, bad: Array[String]) -> int:
	if a.get_class() != b.get_class() or a.get_script() != b.get_script():
		bad.append("%s class %s vs %s" % [path, a.get_class(), b.get_class()]); return 1
	if a is Node3D:
		if not a.global_transform.is_equal_approx(b.global_transform):
			bad.append("%s (%s) xform %s vs %s" % [path, a.name, a.global_transform, b.global_transform])
		if a.visible != b.visible:
			bad.append("%s visible" % path)
	if a is GeometryInstance3D:
		if _res_id(a.material_override) != _res_id(b.material_override) or a.cast_shadow != b.cast_shadow or a.layers != b.layers:
			bad.append("%s geom props" % path)
	if a is MeshInstance3D and (a.mesh == null) != (b.mesh == null):
		bad.append("%s mesh null" % path)
	elif a is MeshInstance3D and a.mesh != null and (not a.mesh.get_aabb().is_equal_approx(b.mesh.get_aabb()) or a.mesh.get_surface_count() != b.mesh.get_surface_count()):
		bad.append("%s mesh aabb %s vs %s" % [path, a.mesh.get_aabb(), b.mesh.get_aabb()])
	if a is SpriteBase3D:
		if a.pixel_size != b.pixel_size or a.offset != b.offset or a.flip_h != b.flip_h or a.modulate != b.modulate:
			bad.append("%s sprite props" % path)
	if a is Sprite3D and (_res_id(a.texture) != _res_id(b.texture) or a.region_rect != b.region_rect):
		bad.append("%s texture %s vs %s" % [path, _res_id(a.texture), _res_id(b.texture)])
	if a.get_child_count() != b.get_child_count():
		bad.append("%s (%s) children %d vs %d" % [path, a.name, a.get_child_count(), b.get_child_count()]); return 1
	var n := 1
	for i in a.get_child_count():
		n += _cmp(a.get_child(i), b.get_child(i), "%s/%d" % [path, i], bad)
	return n

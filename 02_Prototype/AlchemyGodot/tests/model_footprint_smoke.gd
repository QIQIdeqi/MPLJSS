extends SceneTree
## Run in an isolated user directory with --headless --script res://tests/model_footprint_smoke.gd
const FOOT := preload("res://scripts/hd2d/model_footprint.gd")
const GATE := preload("res://scripts/hd2d/threshold.gd")
const DOOR := preload("res://scripts/hd2d/double_door.gd")
const V5 := preload("res://scripts/expedition_rebuild/field_v5.gd")
const ROUTES := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const VOX := preload("res://scripts/hd2d/voxel.gd")
var checks := 0
var failures := 0
var walker := CharacterBody2D.new()
var feet := CircleShape2D.new()


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("MODEL FOOTPRINT " + label)


func blocked(x: float, radius := 14.0) -> bool:
	feet.radius = radius
	return walker.test_move(Transform2D(0.0, Vector2(x, 115)), Vector2(0, -230))


func _run() -> void:
	if "--audit-models" in OS.get_cmdline_user_args():
		audit_models()
	var shape := CollisionShape2D.new()
	feet.radius = 14.0
	shape.shape = feet
	walker.add_child(shape)
	walker.collision_layer = 2
	walker.collision_mask = 1
	walker.position = Vector2(0, 150)
	root.add_child(walker)
	var stage := Node3D.new()
	root.add_child(stage)
	var source := Node2D.new()
	root.add_child(source)
	var gate := GATE.new()
	gate.build(source, 0.0, walker.position)
	gate.project(stage, Vector3.ZERO)
	await physics_frame
	check(gate.get_child_count() == 4, "one pair of jambs and two leaves")
	check(blocked(0.0) and blocked(-44.0), "closed gate cannot be crossed at speed")
	var west := gate.get_node("WestLeaf") as CollisionShape2D
	var previous := west.transform
	gate.seek(.53)
	check(not west.transform.is_equal_approx(previous), "half-open door moves the footprint")
	var leaf := gate.door.leaves[0]
	var centre := leaf.transform * Vector3(DOOR.WING * .5, 0, 0)
	check(west.position.is_equal_approx(Vector2(centre.x, centre.z) * 100.0),
			"collider follows the leaf instead of its pivot")
	var frozen := west.transform
	paused = true
	await process_frame
	check(west.transform.is_equal_approx(frozen), "no wall-time gate drift")
	paused = false
	gate.seek(1.2)
	await physics_frame
	check(not blocked(0.0, 8.0) and not blocked(0.0, 14.0) and not blocked(0.0, 25.0),
			"ordinary and wide actors can use the open centre")
	check(blocked(-44.0) and blocked(44.0) and blocked(0.0, 37.0),
			"piers still stop corners and over-wide actors")
	gate.seek(0.0)
	await physics_frame
	check(blocked(0.0), "reverse seek restores closed pose")
	test_gate_routes(gate)
	gate.seek(2.1)
	root.remove_child(source)
	await physics_frame
	check(not blocked(43.0) and not is_instance_valid(gate.arch), "detached chamber has no arch or collider")
	root.add_child(source)
	gate.project(stage, Vector3.ZERO)
	await physics_frame
	check(gate.get_child_count() == 4 and not blocked(0.0) and blocked(43.0), "resume without duplicate parts")
	source.free()
	await physics_frame
	check(not blocked(43.0), "retirement removes both piers")
	var body := StaticBody2D.new()
	var pair := DOOR.new()
	pair.build(1.8, 1.5, true)
	pair.bind_body(body, 100)
	root.add_child(body)
	await physics_frame
	check(blocked(0.0), "closed barn blocks the centre")
	pair.seek(1.0)
	await physics_frame
	check(not blocked(0.0) and blocked(125.0), "barn slides keep their own solids")
	body.free()
	await test_models()
	walker.free()
	stage.free()
	print("MODEL FOOTPRINT ", checks - failures, "/", checks, " passed")
	quit(1 if failures else 0)


func test_gate_routes(gate: GATE) -> void:
	var source := gate.get_parent() as Node2D
	source.position = Vector2(252, 252)
	var area := V5.new()
	var cells := PackedByteArray()
	cells.resize(21 * 21)
	cells.fill(1)
	var space := V5.V5_SPACE.new()
	space.setup({"grid": {"size": Vector2i(21, 21), "open": cells, "cell_size": 24.0}})
	area._chunk_space[Vector2i.ZERO] = space
	area.active_thresholds.append(gate)
	var a := source.position + Vector2(0, 96)
	var b := source.position - Vector2(0, 96)
	gate.seek(0.0)
	check(not area._valid_dodge_destination(a, b) and not gate.allows_sweep(a, b, 14.0),
			"closed door blocks both V5 and ordinary high-speed movement")
	var finder := ROUTES.build(space, 8.0)
	var before := finder.get_id_path(space.point_cell(a), space.point_cell(b))
	var step := area._route_detour(finder, space, a, b, 8.0)
	check(step != a and step != b and area._clip_line(a, step, 8.0).is_equal_approx(step),
			"enemy route takes a reachable step around the closed entrance")
	check(finder.get_id_path(space.point_cell(a), space.point_cell(b)) == before,
			"temporary route blockers leave the precomputed grid intact")
	gate.seek(2.1)
	check(area._valid_dodge_destination(a, b) and gate.allows_sweep(a, b, 14.0),
			"open passage permits both dashes")
	check(not area.lab_can_walk(source.position + Vector2(44, 0), 14.0)
			and area.lab_can_walk(source.position, 28.0), "exact pier and wide-actor clearance")
	area.active_thresholds.clear()
	area.free()
	source.position = Vector2.ZERO


func test_models() -> void:
	var body := StaticBody2D.new()
	var arch_mesh := VOX.mesh("village/gate")
	FOOT.mount(body, "village/gate", arch_mesh, Transform3D(Basis.from_scale(Vector3(1.72, 1.3, 1.22)),
			Vector3.ZERO), 100)
	root.add_child(body)
	await physics_frame
	check(body.get_child_count() == 2 and blocked(-213) and blocked(213)
			and blocked(-83) and not blocked(0, 42), "stone shoulders solid, surveyed centre clear")
	body.free()
	body = StaticBody2D.new()
	FOOT.mount(body, "common/lantern", VOX.mesh("common/lantern"), Transform3D.IDENTITY, 100)
	FOOT.mount(body, "greyford/mooring", VOX.mesh("greyford/mooring"),
			Transform3D(Basis.IDENTITY, Vector3(1, 0, 0)), 100)
	root.add_child(body)
	await physics_frame
	check(blocked(-12, 2) and not blocked(12, 2), "lamp foot blocks, hanging glass does not")
	check(blocked(100, 3) and not blocked(132, 3), "mooring peg blocks, rope tail is open")
	body.free()
	body = StaticBody2D.new()
	var oak := VOX.mesh("common/oak")
	FOOT.mount(body, "common/oak", oak, Transform3D.IDENTITY, 100)
	FOOT.mount(body, "common/flowers", VOX.mesh("common/flowers"), Transform3D.IDENTITY, 100)
	check(body.get_child_count() == 1 and body.get_child(0).shape is CircleShape2D,
			"oak trunk is round and flowers remain non-blocking")
	root.add_child(body)
	await physics_frame
	check(blocked(0) and not blocked(40.0), "trunk stops a crossing, canopy leaves a lane")
	var pose := Transform3D(Basis(Vector3.UP, PI * .5).scaled_local(Vector3(-2, 1, .6)),
			Vector3(1.8, 0, 0))
	FOOT.mount(body, "common/oak", oak, pose, 100)
	check(body.get_child(1).shape is ConvexPolygonShape2D, "anisotropic trunk is an ellipse hull")
	await physics_frame
	check(blocked(180.0) and not blocked(211.0), "mirrored, rotated, stretched instance")
	var before := FOOT.bounds(body)
	var mesh := VOX.mesh("common/crates")
	FOOT.mount(body, "common/crates", mesh, Transform3D(Basis(Vector3.UP, .69), Vector3(-2, 0, 0)), 100)
	var after := FOOT.bounds(body)
	check(after.position.x < before.position.x and after.end.x >= before.end.x - .001,
			"broad phase encloses all transformed parts")
	var box := BoxMesh.new()
	box.size = Vector3(2.4, 1, .45)
	var fallback: Rect2 = FOOT.profile("future/solid", box)[0]
	check(fallback.size.is_equal_approx(Vector2(2.4, .45)), "unknown solid uses local bounds")
	body.free()


# Source-checkout inspection only. Neither the inventory nor the unplaced
# models are enumerated during gameplay or exported as a second registry.
func audit_models() -> void:
	var rows := FileAccess.get_file_as_string("res://Docs/模型碰撞台账.tsv").split("\n", false)
	var pending := [VOX.DIR]
	var models := {}
	while not pending.is_empty():
		var path: String = pending.pop_back()
		for subdir in DirAccess.get_directories_at(path):
			pending.append(path.path_join(subdir))
		for filename in DirAccess.get_files_at(path):
			if filename.ends_with(".res"):
				models[path.path_join(filename).trim_prefix(VOX.DIR)] = true
	var bits := PackedByteArray()
	for number in 256:
		var occupied := 0
		for bit in 8:
			occupied += (number >> bit) & 1
		bits.append(occupied)
	var count := 0
	var voxels := 0
	var total_bytes := 0
	var started := Time.get_ticks_usec()
	for i in range(1, rows.size()):
		var cols := rows[i].split("\t")
		if cols.size() != 8:
			check(false, "incomplete inventory row %s" % i)
			continue
		var filename := cols[0].trim_prefix(VOX.DIR.trim_prefix("res://"))
		if not models.erase(filename):
			check(false, "duplicate or missing " + filename)
			continue
		var file := FileAccess.open(VOX.DIR + filename, FileAccess.READ)
		if file == null:
			check(false, "read " + filename)
			continue
		check(file.get_length() == int(cols[2]), "model bytes " + filename)
		total_bytes += file.get_length()
		file.close()
		var id := filename.trim_suffix(".res")
		var mesh := VOX.mesh(id)
		if not mesh or not mesh.has_meta(&"solid_cells"):
			check(false, "missing grid " + id)
			continue
		var cells: PackedByteArray = mesh.get_meta(&"solid_cells")
		var dims: Vector3i = mesh.get_meta(&"grid_size")
		var solid_count := 0
		for value in cells:
			solid_count += int(bits[value])
		check(mesh.get_aabb().has_volume() and solid_count > 0 and cells.size() == ((dims.x * dims.y * dims.z + 7) >> 3),
				"complete solid grid " + id)
		voxels += solid_count
		count += 1
		var shapes := FOOT.profile(id, mesh)
		check(shapes.is_empty() == (cols[6] == "开放"), "passability " + id)
		for part: Rect2 in shapes:
			check(part.has_area() and part.is_finite(), "finite local footprint " + id)
		print("MODEL_ROW ", id, " grid=", dims, " occupied=", solid_count, " box=", mesh.get_aabb(),
				" profile=", shapes, " use=", cols[4])
	check(models.is_empty() and count > 0, "models missing from inventory " + str(models.keys()))
	print("MODEL_AUDIT engine=", Engine.get_version_info().string, " models=", count,
			" bytes=", total_bytes, " occupied=", voxels, " audit_us=", Time.get_ticks_usec() - started)

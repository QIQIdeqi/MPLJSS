extends SceneTree
## Real selectable field on a fixed terrain seed. No wall-clock or FPS claims:
## engine stages are deterministic while worker scheduling can vary.
const SCENE := "res://scenes/levels/greyford_wilds.tscn"
const V5_ART := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
const TARGET := Vector2i(1, 0)
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var field = (load(SCENE) as PackedScene).instantiate()
	field.field_seed = 26
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	await physics_frame
	var host := Node3D.new()
	root.add_child(host)
	field.build_authored_scenery(host, .01)
	var start := field.player.position as Vector2
	check(has_ground(field._chunk_art.get(Vector2i.ZERO)), "entry starts with full ground")
	var seam_pos := _passable_east_seam(field.chunks[Vector2i.ZERO])
	check(seam_pos.is_finite(), "seed has a genuine eastern walkable seam")
	field.player.position = seam_pos - Vector2(850, 0)
	for _n in 240:
		field._stream()
		if field._prepared_chunks.has(TARGET):
			break
		await process_frame
	check(field._prepared_chunks.has(TARGET) and not field.chunks.has(TARGET)
		and not field._chunk_physics.has(TARGET) and not field._chunk_art.has(TARGET),
		"a far neighbour can preload backend data without mounting any scene")
	var tilted := Camera3D.new()
	host.add_child(tilted)
	var converted := seam_pos * .01
	tilted.position = Vector3(converted.x + 1.5, 5.0, converted.y + 5.0)
	tilted.look_at(Vector3(converted.x + 1.5, .39, converted.y))
	var floor: PackedVector2Array = field._camera_floor(tilted, .01)
	check(floor.size() == 4 and TARGET in field._resident_keys(field.player.position, floor)
		and Vector2i(2, 0) not in field._resident_keys(field.player.position, floor),
		"actual perspective overlap can pre-mount an adjoining chunk but not a distant layer")
	var corner := Vector2(350.0, 350.0)
	var keys: Array[Vector2i] = field._resident_keys(corner, PackedVector2Array())
	check(Vector2i(-1,0) in keys and Vector2i(0,-1) in keys and Vector2i(-1,-1) not in keys,
		"off-angle diagonal outside the real approach radius is neither physics nor view resident")
	tilted.free()
	field.player.position = seam_pos - Vector2(350, 0)
	var max_new := 0
	var staged_frame := false
	var old_count: int = field.chunks.size()
	for _n in 240:
		field._stream()
		max_new = maxi(max_new, field.chunks.size() - old_count)
		old_count = field.chunks.size()
		if field._art_painters.has(TARGET):
			staged_frame = true
			check(has_ground(field._chunk_art.get(TARGET)), "first incremental frame has the complete ground")
			break
		await process_frame
	check(max_new <= 1, "collider transactions attach at most one chunk per frame")
	check(staged_frame and field._chunk_nav.has(TARGET), "neighbor art and both nav grids prepared before crossing")
	check(field.lab_can_walk(seam_pos - Vector2(9,0), 8)
		and field.lab_can_walk(seam_pos + Vector2(9,0), 8),
		"opposite sides of the real seam share continuous collision geometry")
	if field._chunk_nav.has(TARGET):
		var space: RefCounted = field._chunk_space[TARGET]
		var nav: Dictionary = field._chunk_nav[TARGET]
		var same := true
		for y in int(space.dims.y):
			for x in int(space.dims.x):
				var p := Vector2i(x,y)
				var c: Vector2 = space.cell_center(p)
				if nav[8.0].is_point_solid(p) == space.clear_at(c, 10.0) \
					or nav[27.0].is_point_solid(p) == space.clear_at(c, 28.0):
					same = false
					break
		check(same, "both warm grids match exact original footprint masks cell-for-cell")
	for _n in 180:
		await process_frame
		field._stream()
		if not field._art_painters.has(TARGET):
			break
	check(not field._art_painters.has(TARGET) and has_ground(field._chunk_art.get(TARGET)), "all detailed art finishes during the approach")
	var west_ground := ground_bounds(field._chunk_art.get(Vector2i.ZERO))
	var east_ground := ground_bounds(field._chunk_art.get(TARGET))
	check(west_ground.has_area() and east_ground.has_area() and is_equal_approx(west_ground.end.x, east_ground.position.x)
		and is_equal_approx(west_ground.position.y, east_ground.position.y)
		and is_equal_approx(west_ground.size.y, east_ground.size.y),
		"neighbour ground meshes meet edge-to-edge instead of exposing a visual seam")
	var synchronous := V5_ART.build_chunk(host, field.chunks[TARGET], .01)
	check(signature(synchronous) == signature(field._chunk_art[TARGET]), "progressive art has exactly the synchronous scene geometry")
	var reference_mask := script_tex(synchronous)
	check(not reference_mask.is_empty() and reference_mask == script_tex(field._chunk_art[TARGET]), "progressive and synchronous ground mask bytes match")
	field.player.position = seam_pos + Vector2(32, 0)
	await physics_frame
	check(field.chunk_at(field.player.position) == TARGET and field.lab_can_walk(field.player.position, 8.0),
		"the player crosses without landing in missing terrain")
	# Reverse past the narrow loaded window, but stay within the broad data band.
	field.player.position = seam_pos - Vector2(850, 0)
	for _n in 20:
		await process_frame
		field._stream()
	check(not field.chunks.has(TARGET) and not field._chunk_nav.has(TARGET)
		and not field._chunk_physics.has(TARGET) and not field._chunk_art.has(TARGET),
		"reversing unloads the outdoor collider and art even when backend data remain eligible")
	field.player.position = start
	# A legal distant gate drives the real same-scene enter/retreat path.
	var gate := _distant_gate(field)
	if not gate.is_empty():
		var gate_pos: Vector2 = gate.position
		var home_key: Vector2i = gate.key
		field.player.position = gate_pos
		field._refresh_location()
		field.build_authored_scenery(host, .01)
		var home_art: Node3D = field._chunk_art[home_key]
		var home_collider: Node2D = field._chunk_physics[home_key]
		check(field.use_gate(gate), "real gate starts the isolated chamber")
		for _n in 18:
			await process_frame
			field._stream()
			if field._arena_outdoor_suspended:
				break
		check(field._arena_outdoor_suspended and not home_art.is_inside_tree() and not home_collider.is_inside_tree()
			and field.chunks.keys() == [home_key], "arena has no live outdoor collision/art; only exact retreat anchor metadata kept")
		field._leave_chamber()
		check(field.player.position == gate_pos and home_art.is_inside_tree() and home_collider.is_inside_tree()
			and field.lab_can_walk(gate_pos, 12.0), "retreat reattaches the same collision/art before restoring player control")
	else:
		check(false, "fixture has a legal distant boss gate")
	_verify_elevation(host)
	print("WILDS STREAM + ROUTE %d/%d" % [checks-failures,checks])
	quit(int(failures > 0))


func _distant_gate(field: Node2D) -> Dictionary:
	for x in range(7, 12):
		var key := Vector2i(x,0)
		field._load_chunk(key)
		if field.boss_gates.has(key):
			return field.boss_gates[key]
	return {}


func _passable_east_seam(chunk: Dictionary) -> Vector2:
	var grid: Dictionary = chunk.grid
	var w: int = grid.size.x
	var open: PackedByteArray = grid.open
	for row in range(12, grid.size.y - 12):
		if open[(row - 1) * w + w - 1] and open[row * w + w - 1] and open[(row + 1) * w + w - 1] and open[row * w + w - 2]:
			return Vector2(w * grid.cell_size, (row + .5) * grid.cell_size)
	return Vector2.INF


func _verify_elevation(host: Node3D) -> void:
	const CHUNK := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
	const ELEVATION := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
	var sample := CHUNK.generate(26, Vector2i(2,0))
	var prep := V5_ART.prepare_ground(sample,0.01)
	var painter := V5_ART.new()
	var painted: Node3D = painter.begin_chunk(host,sample,0.01,prep)
	painter.paint_next()
	var rect := ground_bounds(painted)
	check(rect.position.is_equal_approx(sample.grid.origin*0.01) and rect.size.is_equal_approx(sample.bounds.size*0.01),
		"elevated terrain retains the entire world footprint")
	var ground := painted.get_node("ContinuousWalkMaskGround") as MeshInstance3D
	check(ground.mesh is ArrayMesh and ground.mesh.get_aabb().size.y > 0.1,
		"rolling road mounts a non-flat painted surface")
	var points: PackedVector3Array = ground.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var ok := true
	for pos in points:
		var logical := (Vector2(pos.x,pos.z)+rect.size*0.5)*100.0
		var expected := ELEVATION.sample_grid(sample.grid,logical+sample.grid.origin)
		if absf(expected-pos.y*100.0) > 0.01:
			ok = false
			break
	check(ok, "mesh heights match gameplay samples at every vertex including flat seams")
	painted.free()


func has_ground(node: Node) -> bool:
	return ground_bounds(node).has_area()


func ground_bounds(node: Node) -> Rect2:
	if not is_instance_valid(node):
		return Rect2()
	var ground := node.get_node_or_null("ContinuousWalkMaskGround") as MeshInstance3D
	if not is_instance_valid(ground) or not is_instance_valid(ground.mesh):
		return Rect2()
	var box := ground.mesh.get_aabb()
	var size := Vector2(box.size.x,box.size.z)
	return Rect2(Vector2(ground.global_position.x, ground.global_position.z) - size * .5, size)


func signature(node: Node) -> Array:
	if not is_instance_valid(node):
		return []
	var children: Array = []
	for part in node.get_children():
		var geometry: Array = []
		if part is MeshInstance3D and part.mesh != null:
			for surface in part.mesh.get_surface_count():
				geometry.append(hash(part.mesh.surface_get_arrays(surface)))
		children.append([part.get_class(), part.transform if part is Node3D else null, geometry, signature(part)])
	return children


func script_tex(node: Node) -> PackedByteArray:
	if not is_instance_valid(node):
		return PackedByteArray()
	# Texture metadata from the ground surface's shader is intentionally
	# compared with the synchronous reference, independent of GPU backend.
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", false, false):
		if mesh.material_override is ShaderMaterial:
			var mask: Variant = mesh.material_override.get_shader_parameter("cartography")
			if mask is ImageTexture:
				var img: Image = mask.get_image()
				if img != null:
					return img.get_data()
	return PackedByteArray()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

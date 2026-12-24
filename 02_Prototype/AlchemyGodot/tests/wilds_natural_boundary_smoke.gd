extends SceneTree
## Check rendered triangles against the final navigation grid, including signed
## neighbours generated independently. No screenshot, shader or FPS claims.
const TERRAIN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const ART := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
const RELIEF := preload("res://scripts/expedition_rebuild/natural_boundary_v5.gd")
const UNIT := 0.01
const N := TERRAIN.W
const STEP := TERRAIN.CELL * UNIT
var count := 0
var errors := 0
var sampled := 0
var profiles := {}


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		errors += 1
		push_error(label)


func run() -> void:
	for seed_id in [26, 173]:
		var seen := {}
		for key in [Vector2i.ZERO,Vector2i(0,-1),Vector2i(2,2),Vector2i(-1,0),Vector2i(0,1),
				Vector2i(1,0),TERRAIN.major_key(seed_id,Vector2i.ZERO),TERRAIN.major_key(seed_id,Vector2i.LEFT)]:
			if seen.has(key):
				continue
			var chunk := TERRAIN.generate(seed_id, key)
			seen[key] = verify(chunk)
		for direction: Vector2i in TERRAIN.CARDINAL:
			verify_edge(seen[Vector2i.ZERO], seen[direction], direction)
	for x in range(1,30):
		if profiles.size() == RELIEF.PROFILES.size():
			break
		var chunk := TERRAIN.generate(26,Vector2i(x,1))
		if not profiles.has(chunk.biome) and not chunk.canyon:
			verify(chunk)
	check(profiles.size() == RELIEF.PROFILES.size(), "all profiles exercised")
	print("WILDS NATURAL BOUNDARIES %d/%d checks; %d triangle samples; profiles=" % [count-errors,count,sampled],profiles)
	quit(1 if errors else 0)


func verify(chunk: Dictionary) -> PackedFloat32Array:
	var id := str(chunk.seed, " ", chunk.key, " ", chunk.label)
	var key: String = "canyon" if chunk.canyon else chunk.biome
	profiles[key] = int(profiles.get(key,0)) + 1
	var original: PackedByteArray = chunk.grid.open.duplicate()
	var prep := ART.prepare_ground(chunk,UNIT)
	var data: Dictionary = prep.boundary
	var mask := RELIEF.voxel_mask(chunk, prep.wet, UNIT)
	var arrays: Array = data.surface
	var levels: PackedFloat32Array = data.levels
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var marked := PackedByteArray()
	marked.resize(original.size())
	var valid := true
	var deep := false
	for j in range(0, indices.size(), 3):
		var a := vertices[indices[j]]
		var b := vertices[indices[j + 1]]
		var c := vertices[indices[j + 2]]
		var normal := normals[indices[j]]
		if (b - a).cross(c - a).dot(normal) >= 0.0:
			valid = false
		sampled += 1
	# A single top quad may span multiple adjacent cells at equal height.
	for j in range(0, vertices.size(), 4):
		if normals[j] != Vector3.UP:
			continue
		var start := vertices[j] / STEP
		var end := vertices[j + 1] / STEP
		for x in range(roundi(start.x), roundi(end.x)):
			var i := x + roundi(start.z) * N
			if original[i] or marked[i] or not is_equal_approx(levels[i], vertices[j].y):
				valid = false
			if mask.art_types[i] == RELIEF.GORGE:
				deep = true
				if not chunk.grid.gorge[i] or levels[i] >= -1.0:
					valid = false
			marked[i] = 1
	check(valid, id + " correctly wound faces and one level cap per solid cell")
	check(deep == chunk.canyon, id + " deep cuts only in gorge")
	check(original == chunk.grid.open, id + " navigation unchanged")
	var complete := true
	for i in marked.size():
		if bool(marked[i]) != bool(mask.art_types[i]):
			complete = false
	check(complete, id + " relief covers exactly the classified terrain")
	check(data.groves == mask.groves, id + " deterministic grove anchors")
	var grove_ok := true
	for i in range(0,data.groves.size(),2):
		var foot: Vector3 = data.groves[i] / STEP + Vector3(0.5, 0, 0.5)
		var at := floori(foot.x) + N * floori(foot.z)
		if original[at] or chunk.grid.gorge[at] or prep.wet[at] >= 0.28:
			grove_ok = false
	check(grove_ok,id + " no tree roots on paths or in water / gorges")
	if chunk.canyon or chunk.key == Vector2i.ZERO:
		var host := Node3D.new()
		root.add_child(host)
		var painter := ART.new()
		var node := painter.begin_chunk(host,chunk,UNIT,prep)
		painter.paint_next()
		painter.paint_next()
		var real := node.get_node("VoxelEscarpment") as MeshInstance3D
		var shadow := real.get_node("StableShadow") as MeshInstance3D
		check(real.global_position.is_equal_approx(Vector3(chunk.grid.origin.x, 0, chunk.grid.origin.y) * UNIT)
				and real.mesh.get_faces().size() == indices.size(), id + " streamed transform and face count")
		check(shadow.mesh == real.mesh and shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
				id + " stable terrain shadow")
		check(node.has_node("HighBridgeTimbers") == chunk.canyon, id + " deck only at high bridges")
		host.free()
	return levels


func verify_edge(a: PackedFloat32Array, b: PackedFloat32Array, direction: Vector2i) -> void:
	var ok := true
	for i in N:
		var edge := N - 1
		var p := Vector2i(edge if direction.x > 0 else 0, i) if direction.x else Vector2i(i, edge if direction.y > 0 else 0)
		var q := p - direction * edge
		if not is_equal_approx(a[p.x + p.y * N], b[q.x + q.y * N]):
			ok = false
	check(ok, "edge heights agree " + str(direction))

extends SceneTree
## Check rendered triangles against the final navigation grid, including signed
## neighbours generated independently. No screenshot, shader or FPS claims.
const TERRAIN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const ART := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
const RELIEF := preload("res://scripts/expedition_rebuild/natural_boundary_v5.gd")
const SURFACE := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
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


func verify(chunk: Dictionary) -> PackedVector3Array:
	var id := str(chunk.seed, " ", chunk.key, " ", chunk.label)
	var key: String = "canyon" if chunk.canyon else chunk.biome
	profiles[key] = int(profiles.get(key,0)) + 1
	var original: PackedByteArray = chunk.grid.open.duplicate()
	var prep := ART.prepare_ground(chunk,UNIT)
	var data: Dictionary = prep.boundary
	var diagnostic := RELIEF.prepare(chunk, prep.wet, UNIT, true)
	var arrays: Array = diagnostic.arrays
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var marked := PackedByteArray()
	marked.resize(original.size())
	var valid := true
	var deep := false
	for j in range(0,indices.size(),3):
		var a := vertices[indices[j]]
		var b := vertices[indices[j+1]]
		var c := vertices[indices[j+2]]
		if (b-a).cross(c-a).y >= 0.0:
			valid = false
		var p := (a+b+c) / (3.0*STEP)
		var i := floori(p.x) + floori(p.z) * N
		# The physical shoreline, not world zero, is the datum on a tilted bank.
		var at: Vector2 = chunk.grid.origin + Vector2(p.x, p.z) * TERRAIN.CELL
		var relative_y := p.y * STEP - SURFACE.sample_grid(chunk.grid, at) * UNIT
		if original[i] != 0 or (chunk.grid.gorge[i] and relative_y >= 0.0):
			valid = false
		deep = deep or relative_y < -1.0
		marked[i] = 1
		sampled += 1
	check(valid, id + " all triangle centers on solid terrain and winding consistent")
	check(deep == chunk.canyon, id + " deep cuts only in gorge")
	check(original == chunk.grid.open, id + " navigation unchanged")
	for prop: Dictionary in chunk.dressing_props:
		var box: Rect2i = prop.cells
		for y in range(box.position.y,box.end.y):
			for x in range(box.position.x,box.end.x):
				marked[y*N+x] = 1
	var missing := 0
	for i in marked.size():
		if original[i] == 0 and prep.wet[i] < 0.28 and marked[i] == 0:
			missing += 1
	check(not missing, id + " no unmarked dry solids: " + str(missing))
	var cards: Array = data.paper
	var ink: PackedVector3Array = cards[Mesh.ARRAY_VERTEX]
	var tex: PackedVector2Array = cards[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = cards[Mesh.ARRAY_NORMAL]
	var elevations: PackedByteArray = chunk.grid.get("height_tags", PackedByteArray())
	var sealed := true
	var below := false
	var terrace_faces := 0
	var crags_safe := true
	var wash_safe := true
	for j in range(0, ink.size(), 4):
		var anchor := (ink[j]+ink[j+1])*0.5 / STEP
		var face_normal := Vector2(normals[j].x, normals[j].z).normalized()
		if tex[j].y > 1.02 and tex[j].y < 1.07:
			# The wash can color either grade while remaining a short,
			# non-occluding ground decal; never another wall or floor.
			for q in range(j,j+4):
				var at: Vector2 = chunk.grid.origin + Vector2(ink[q].x,ink[q].z) / UNIT
				var offset := ink[q].y - SURFACE.sample_grid(chunk.grid,at) * UNIT
				wash_safe = wash_safe and normals[q] == Vector3.UP and absf(offset - 0.008) < 0.0005
			continue
		if is_equal_approx(tex[j].y, 1.08):
			# The painted face's <1px low-side overlap against the real
			# grade break avoids z-fighting. Its backing must be a marked
			# non-walkable cliff; unlike the gorge it is above grade.
			terrace_faces += 1
			var back := Vector2i((Vector2(anchor.x,anchor.z) - face_normal * 0.12).floor())
			var front := Vector2i((Vector2(anchor.x,anchor.z) + face_normal * 0.14).floor())
			var high := back.x + back.y * N
			var low := front.x + front.y * N
			crags_safe = (crags_safe and elevations.size() == original.size()
				and back.x in range(N) and back.y in range(N) and front.x in range(N) and front.y in range(N)
				and elevations[high] == 3 and not original[high] and original[low] != 0
				and ink[j+2].y - ink[j+1].y > STEP * 0.12 and ink[j+3].y - ink[j].y > STEP * 0.12)
			continue
		var grid := Vector2i(floori(anchor.x), floori(anchor.z))
		var paper_kind := floori(tex[j].y*4.0)
		var on_grid := grid.x in range(N) and grid.y in range(N)
		if not on_grid or original[grid.x+grid.y*N]:
			sealed = false
		if paper_kind in [3, 4]:
			below = true
			# Cutouts fold slightly at the top; use the foot of each
			# corresponding side. The two ribbon rows share their inner edge.
			for q: int in [j+2, j+3]:
				var foot := j + (j+3-q)
				var sample_point := ink[foot] if paper_kind == 3 else ink[q]
				var at: Vector2 = chunk.grid.origin + Vector2(sample_point.x,sample_point.z) / UNIT
				var shore := SURFACE.sample_grid(chunk.grid,at) * UNIT
				if tex[j].y > 1.15:
					sealed = sealed and absf(shore - ink[q].y - 0.029) < 0.0005
				else:
					sealed = sealed and ink[q].y < shore
				sealed = sealed and ink[foot].y < ink[q].y
	check(not ink.is_empty() and sealed,id + " card feet inside blocked footprint; gorge cards all below walk plane")
	check(below == chunk.canyon, id + " only gorge has depth cards")
	if terrace_faces:
		check(crags_safe and wash_safe, id + " elevated cliff faces back onto a true cliff and only the footprint is tinted")
	check(not data.art_starts.is_empty() and data.art_starts.size() <= ink.size()/4,
		id + " physical-facing runs have one or more visual layers")
	var grove_ok := true
	for i in range(0,data.groves.size(),2):
		var foot: Vector3 = data.groves[i] / STEP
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
		var real := node.get_node("NaturalPaintedLayers") as MeshInstance3D
		var pigment := node.get_node_or_null("TerraceSoilPigment") as MeshInstance3D
		var pigment_faces := pigment.mesh.get_faces().size() if pigment else 0
		var pigment_ok := not pigment or (pigment.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and pigment.global_position.is_equal_approx(real.global_position))
		check(real.global_position.is_equal_approx(Vector3(chunk.grid.origin.x,0,chunk.grid.origin.y)*UNIT)
				and real.mesh.get_faces().size() + pigment_faces == cards[Mesh.ARRAY_INDEX].size()
				and pigment_ok,id + " local art cards and streamed transform")
		check(not node.has_node("NaturalBlockedRelief") and node.has_node("GorgeDepthPaper") == chunk.canyon,
			id + " removes solid filler; only gorge uses a bottom paper layer")
		check(node.has_node("HighBridgeTimbers") == chunk.canyon,id + " instanced deck only at high bridges")
		check(not data.has("arrays") and data.groves == diagnostic.groves
			and ink == diagnostic.paper[Mesh.ARRAY_VERTEX],id + " stable rebuild; production omits obsolete slope arrays")
		host.free()
	return vertices


func verify_edge(a: PackedVector3Array, b: PackedVector3Array, direction: Vector2i) -> void:
	var ok := true
	for i in N+1:
		var p := Vector2i(N if direction.x > 0 else 0,i) if direction.x else Vector2i(i,N if direction.y > 0 else 0)
		var q := p - direction * N
		var delta := a[p.x+p.y*(N+1)] - b[q.x+q.y*(N+1)]
		if not delta.is_equal_approx(Vector3(direction.x,0,direction.y) * N * STEP):
			ok = false
	check(ok,"edge XZ and height agree " + str(direction))

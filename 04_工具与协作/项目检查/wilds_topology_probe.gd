extends SceneTree
## Run from repo root: godot --headless --path 02_Prototype/AlchemyGodot --script "$PWD/04_工具与协作/项目检查/wilds_topology_probe.gd" -- --migration-test
## Read-only, outside the exported game. Freeze printed keys for future comparisons.
const Chunk := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const Space := preload("res://scripts/expedition_rebuild/grid_space.gd")
const Routes := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const SEEDS := [-931, 1, 17, 26, 77, 1388]
const W := Chunk.W
var failures := 0
var cache := {}
var rows := 0

func _initialize() -> void:
	for seed_value: int in SEEDS:
		cache.clear()
		# Stratify by ordinary biome, not by whether a route succeeds.
		var picked := {}
		for y in range(-4, 5):
			for x in range(-4, 5):
				var key := Vector2i(x, y)
				var kind := Chunk.biome_at(seed_value, key)
				if key != Vector2i.ZERO and kind in Chunk.TYPES and not picked.has(kind):
					picked[kind] = key
					_probe(seed_value, key)
			if picked.size() == Chunk.TYPES.size():
				break
		if picked.size() != Chunk.TYPES.size():
			failures += 1
			push_error("Incomplete biome sample: %d" % seed_value)
	if rows != SEEDS.size() * Chunk.TYPES.size():
		failures += 1
	print("Wilds topology probe failures: ", failures)
	quit(int(failures > 0))

func _get_chunk(seed_value: int, key: Vector2i) -> Dictionary:
	if not cache.has(key):
		cache[key] = Chunk.generate(seed_value, key)
	return cache[key]

func _probe(seed_value: int, key: Vector2i) -> void:
	var layout := _get_chunk(seed_value, key)
	var space := Space.new()
	space.setup(layout)
	var anchors: Array[Vector2i] = []
	var errors: Array[String] = []
	for d: Vector2i in Chunk.CARDINAL:
		var peer := _get_chunk(seed_value, key+d)
		var a: Dictionary = layout.seams[d]
		var b: Dictionary = peer.seams[-d]
		anchors.append(a.cell - d * Chunk.APERTURE_DEPTH)
		if a.position != b.position or a.width_cells != b.width_cells or a.surface != b.surface:
			errors.append("seam %s" % d)
		# Compare both actual masks with the contract, including the closed shoulders.
		var tangent := Vector2i(absi(d.y), absi(d.x))
		var base: Vector2i = a.cell - tangent * int(a.center)
		for t in W:
			var p := base + tangent * t
			var q := p - d * (W-1)
			var expected := int(absi(t - int(a.center)) <= (int(a.width_cells) >> 1))
			if space.cells[p.x+W*p.y] != expected or peer.grid.open[q.x+W*q.y] != expected:
				errors.append("aperture %s at %d" % [d,t])
				break
		# A straight 3-wide runway from the anchor to the matching peer anchor.
		for depth in range(-Chunk.APERTURE_DEPTH, Chunk.APERTURE_DEPTH + 2):
			for offset in [-1,0,1]:
				var u: Vector2i = a.cell + d * depth + tangent * offset
				if depth > 0:
					u -= d * W
				var mask: PackedByteArray = space.cells if depth <= 0 else peer.grid.open
				if not mask[u.x + W*u.y]:
					errors.append("runway %s" % d)
	var row := {"seed":seed_value, "key":[key.x,key.y], "type":layout.biome,
		"canyon":layout.canyon, "open":space.cells.count(1), "events":layout.sites.size(),
		"packs":layout.combat_sites.size(), "gates":layout.boss_candidates.size()}
	for radius in [16,28]:
		var grid := Routes.build(space, radius)
		grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
		var distances := []
		for i in anchors.size():
			for j in range(i+1,anchors.size()):
				var path := grid.get_id_path(anchors[i],anchors[j])
				distances.append(path.size()-1)
				if path.is_empty():
					errors.append("r%d %d-%d" % [radius,i,j])
		row[str(radius)] = distances
		if radius == 16:
			for p: Vector2 in [layout.start] + layout.boss_candidates:
				if grid.get_id_path(anchors[0],space.point_cell(p)).is_empty():
					errors.append("start/gate %s" % p)
			for site: Dictionary in layout.sites + layout.combat_sites:
				if grid.get_id_path(anchors[0],space.point_cell(site.position)).is_empty():
					errors.append("site %s" % site.id)
			# Counterfactual: close a 13x13 square of actor centers at path midpoint.
			# Never write to production grid.open. Not proof of two independent paths.
			var direct := grid.get_id_path(anchors[0],anchors[1])
			if not direct.is_empty():
				var mid: Vector2i = direct[direct.size() >> 1]
				grid.fill_solid_region(Rect2i(mid-Vector2i(6,6),Vector2i(13,13)).intersection(grid.region))
				row["block"] = [mid.x,mid.y]
				row["detour"] = grid.get_id_path(anchors[0],anchors[1]).size()-1
	row["errors"] = errors
	failures += errors.size()
	rows += 1
	print("PROBE ",JSON.stringify(row))

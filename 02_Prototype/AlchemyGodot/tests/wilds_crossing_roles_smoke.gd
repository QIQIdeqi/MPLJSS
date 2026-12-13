extends SceneTree
## Traversal contract for the two valley crossings, including rotated chunks.
const Terrain := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const Space := preload("res://scripts/expedition_rebuild/grid_space.gd")
const Routes := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var kinds := {}
	for seed_value: int in [-931, 1, 17, 26, 77, 1388]:
		var used := 0
		for y in range(-4, 5):
			for x in range(-4, 5):
				var key := Vector2i(x, y)
				if Terrain.biome_at(seed_value, key) != "valley":
					continue
				var chunk := Terrain.generate(seed_value,key)
				kinds[chunk.canyon] = true
				verify(chunk)
				used += 1
				if used == 4:
					break
			if used == 4:
				break
		check(used == 4, "both route roles measured on four chunks per seed")
	check(kinds.size() == 2,"shallow and canyon cases included")
	print("WILDS CROSSING ROLES %d/%d" % [checks-failures, checks])
	quit(1 if failures else 0)

func verify(chunk: Dictionary) -> void:
	var key := str(chunk.seed, "/", chunk.key)
	var space := Space.new()
	space.setup(chunk)
	var route := Routes.build(space, 28.0)
	var across: Vector2i = chunk.bridge_axis
	var tangent := Vector2i(absi(across.y),absi(across.x))
	var widths := {}
	var centers := {}
	for entry: Dictionary in chunk.landmarks:
		if not entry.has("crossing_role"):
			continue
		var center := space.point_cell(entry.center)
		centers[entry.crossing_role] = center
		var clear_rows := 0
		for offset in range(-8, 9):
			var all_open := true
			for delta in range(-7,8):
				var p := center + tangent * offset + across * delta
				all_open = all_open and not route.is_point_solid(p)
			clear_rows += int(all_open)
		widths[entry.crossing_role] = clear_rows
		var from := center - across * 8
		var to := center + across * 8
		var path := route.get_id_path(from,to)
		check(not path.is_empty() and path.has(center) and path.size() == 17,
			key+" direct crossing at mob width / "+str(entry.crossing_role))
	check(widths.get("pullback",0) >= widths.get("pinch",0) + 3 and widths.get("pinch",0) >= 2,
		key+" meaningful width difference: "+str(widths))
	if centers.size() != 2:
		return
	var narrow: Vector2i = centers.pinch
	var broad: Vector2i = centers.pullback
	var coast := tangent * signi((narrow.x-broad.x)*tangent.x+(narrow.y-broad.y)*tangent.y)
	for sign: int in [-1, 1]:
		var landing := broad + across * sign * 16
		var retreat := landing + across * sign * 8 + coast * 8
		var path := route.get_id_path(landing,retreat)
		check(path.size() >= 17 and path.size() <= 20, key+" broad bank has a short pullback route")
	for along in range(-7, 8):
		for side in range(-7, 8):
			route.set_point_solid(narrow + tangent*along + across*side)
	check(not route.get_id_path(narrow - across * 8, broad - across * 8).is_empty()
		and not route.get_id_path(narrow + across * 8, broad + across * 8).is_empty(),
		key+" still reaches alternate crossing from both banks")

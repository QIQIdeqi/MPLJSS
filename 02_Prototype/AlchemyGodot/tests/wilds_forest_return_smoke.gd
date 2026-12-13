extends SceneTree
## V2: two physical routes between the same knots. Measure actual free radius,
## not the painted trail widths, and require a real impassable divide.
const C := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const S := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
const Routes := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const Space := preload("res://scripts/expedition_rebuild/grid_space.gd")
var checks := 0
var failures := 0
var count := 0
var turns := {}
var trails := 0
var smallest_trail_drop := INF
var widened := 0
var smallest_drop := INF
var min_space_gain := INF

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 8:
			push_error(note)

func _initialize() -> void:
	for seed_: int in [-931, 1, 17, 26, 77, 1388]:
		var forests := 0
		var trades := 0
		for y in range(-4,5):
			for x in range(-4,5):
				var key := Vector2i(x,y)
				var biome := C.biome_at(seed_,key)
				if biome == "fishbone" and trades < 3:
					verify_trade(C.generate(seed_,key))
					trades += 1
				elif biome == "maze" and forests < 5:
					verify(C.generate(seed_,key))
					turns[posmod(hash([seed_,key,"wind"]),4)] = true
					forests += 1
				if forests == 5 and trades == 3:
					break
			if forests == 5 and trades == 3:
				break
	check(count == 30 and turns.size()==4,"not enough forest seeds or orientations")
	check(trails == 18 and widened == trails, "production pack trails must provide extra turning room")
	print("TRADE TRAILS ",trails," different seeds/keys, widened=",widened," min_drop_px=",smallest_trail_drop)
	print("WILDS FOREST ",checks-failures,"/",checks," chunks=",count," rotations=",turns.keys(),
		" smallest_drop_px=",smallest_drop," min_space_gain_px=",min_space_gain)
	quit(int(failures > 0))

func clearance(space: Space, pos: Vector2) -> float:
	var result := 0.0
	for i in range(1,25):
		if not space.clear_at(pos,i*C.CELL*.5):
			break
		result = i*C.CELL*.5
	return result

func verify(chunk: Dictionary) -> void:
	var label := str([chunk.seed,chunk.key])
	var space := Space.new()
	space.setup(chunk)
	var branches := {}
	var legacy := C.generate(chunk.seed,chunk.key,true)
	check(not legacy.paths.any(func(path): return path.kind in ["ridge_pass","basin_return"]),
		"legacy version must be a real pre-fork control "+label)
	verify_ports(chunk,legacy,label)
	for path: Dictionary in chunk.paths:
		if path.kind in ["ridge_pass","basin_return"]:
			branches[path.kind] = path.points
	if not branches.has("ridge_pass") or not branches.has("basin_return"):
		check(false,"missing fork "+label)
		return
	var high: PackedVector2Array = branches.ridge_pass
	var low: PackedVector2Array = branches.basin_return
	if high.size()!=7 or low.size()!=7:
		check(false,"unexpected number of route knots "+label)
		return
	count += 1
	check(high[0] == low[0] and high[-1] == low[-1], "separate endpoints "+label)
	check(not space.segment_clear(high[3],low[3],16.0), "no separating island "+label)
	for path: PackedVector2Array in [high,low]:
		for j in range(1,path.size()):
			check(space.segment_clear(path[j-1],path[j],28.0), "route blocked for pack "+label+str(j))
	var drop := S.sample_grid(chunk.grid,high[3])-S.sample_grid(chunk.grid,low[3])
	var gain := clearance(space,low[3])-clearance(space,high[3])
	check(tag_at(space,high[3]) == 2 and tag_at(space,low[3]) == 0, "crown and low tags "+label)
	smallest_drop=minf(smallest_drop,drop)
	min_space_gain=minf(min_space_gain,gain)
	check(drop >= C.CELL, "flat or inverted fork "+label+str(drop))
	check(gain >= C.CELL, "no wider turning room in basin "+label+str(gain))
	check(high[0].distance_to(high[-1]) > 0 and high[3].distance_to(low[3]) > C.CELL * 10,
		"branches do not meaningfully separate "+label)

func tag_at(space: Space, at: Vector2) -> int:
	var c := space.point_cell(at)
	return space.grid.height_tags[c.x + c.y * C.W]

func verify_ports(chunk: Dictionary, legacy: Dictionary, label: String) -> void:
	check(chunk.seams == legacy.seams, "route change moved exterior gates " + label)
	for layout: Dictionary in [chunk,legacy]:
		var space := Space.new()
		space.setup(layout)
		var nav := Routes.build(space,16.0)
		var start := space.point_cell(layout.start)
		for d: Vector2i in C.CARDINAL:
			check(not nav.get_id_path(start,layout.seams[d].cell-d*4).is_empty(), "primary exit lost " + label + str(d))

func verify_trade(chunk: Dictionary) -> void:
	trails += 1
	var label := str([chunk.seed,chunk.key])
	var legacy := C.generate(chunk.seed,chunk.key,true)
	verify_ports(chunk,legacy,label)
	var space := Space.new()
	space.setup(chunk)
	var prior := Space.new()
	prior.setup(legacy)
	var main: PackedVector2Array = chunk.paths[0].points
	var flank: PackedVector2Array = chunk.paths[-1].points
	check(main == legacy.paths[0].points and flank == legacy.paths[-1].points, "V2 changed trade route anchors " + label)
	for path: PackedVector2Array in [main,flank]:
		for j in range(1,path.size()):
			check(space.segment_clear(path[j-1],path[j],28.0) and prior.segment_clear(path[j-1],path[j],28.0),
				"trade route too narrow "+label + str(j))
	var added := 0.0
	for p in flank:
		added = maxf(added,clearance(space,p)-clearance(prior,p))
	widened += int(added >= C.CELL)
	var drop := S.sample_grid(chunk.grid,main[3])-S.sample_grid(chunk.grid,flank[8])
	smallest_trail_drop = minf(smallest_trail_drop, drop)
	check(drop > C.CELL and tag_at(space,main[3]) == 2 and tag_at(space,flank[8]) != 2,
		"trade ridge must differ from low side trail "+label + str([drop,tag_at(space,main[3]),tag_at(space,flank[8])]))

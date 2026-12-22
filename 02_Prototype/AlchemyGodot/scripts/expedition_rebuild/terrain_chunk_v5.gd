extends RefCounted
## One deterministic macro-chunk. Each type controls the ground *inside* its
## contracted boundary; the seam chooser is shared with its signed neighbor.
## Runtime state never lives here: walking away must not re-roll any features.

const W := 112
const CELL := 24.0
const SIZE := Vector2i(W, W)
const SPAN := W * CELL
const CARDINAL := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const APERTURE_DEPTH := 3
const STANDARD_EVENT_BUDGET := 2
const START_OFFSETS := [Vector2i(24, 83), Vector2i(33, 86), Vector2i(31, 75), Vector2i(56, 55)]
const TYPES := ["plain", "valley", "maze", "fishbone"]
const RELIEF := preload("res://scripts/expedition_rebuild/macro_relief_v5.gd")
const ELEVATION := preload("res://scripts/expedition_rebuild/surface_elevation_v5.gd")
const PLAIN_DRESSING := preload("res://scripts/expedition_rebuild/plain_dressing_v5.gd")
const ROUTE_SITES := preload("res://scripts/expedition_rebuild/route_sites_v5.gd")
const BIG_SPACE := preload("res://scripts/expedition_rebuild/major_territory_v5.gd")
const EVENT_KIND := preload("res://scripts/world_events/catalog.gd").Kind
const BIG_SECTORS := "three_yards"
const BIG_EMPOWERED := "reinforcement_keep"
const LABELS := {
	"plain":"巨树荒原", "valley":"寒溪河谷", "maze":"雾枝林障", "fishbone":"回骨商道",
	BIG_SECTORS:"三隘营地", BIG_EMPOWERED:"引援古垒",
}

var _gorge := PackedByteArray()
var _bridge := PackedByteArray()
var _floor := PackedByteArray()
var _rng := RandomNumberGenerator.new()
var _origin := Vector2.ZERO
var _ports: Dictionary
var _terrain: Array[Dictionary] = []
var _landmarks: Array[Dictionary] = []
var _paths: Array[Dictionary] = []
var _site_targets: Array = []
var _combat_targets: Array = []
var _major: Dictionary = {}
var _heights: PackedInt32Array
var _season := 0.0
var _landform: Dictionary = {}

# Region affects geographical rhythm, not just palette. Four authored landforms
# are reused; proportions and the first player-facing vista match each campaign.
# Legacy/free expedition's key and seed contract stays byte-for-byte unchanged.
const REGIONS := {
	&"greyford_01": ["格雷弗德外围","plain","plain","plain","maze","valley","fishbone"],
	&"trade_road_02": ["旧商路与受灾村庄","fishbone","fishbone","fishbone","valley","plain","maze"],
	&"manor_03": ["贵族庄园","maze","maze","plain","maze","fishbone","plain"],
	&"pilgrimage_04": ["朝圣路","valley","valley","fishbone","valley","maze","plain"],
	&"capital_05": ["王都下城","fishbone","fishbone","maze","fishbone","plain","maze"],
}

static func generate(seed: int, key: Vector2i, legacy_relief := false, region: StringName = &"", route_sites := true) -> Dictionary:
	return new()._generate(seed, key, legacy_relief, region, route_sites)

static func biome_at(seed: int, key: Vector2i, region: StringName = &"") -> String:
	var recipe: Array = REGIONS.get(region, [])
	if key == Vector2i.ZERO:
		return "plain" if recipe.is_empty() else String(recipe[1])
	# One seeded socket per 3×3 macro-cell. Its two-cell selection band
	# leaves a full ordinary buffer even when adjacent blocks roll close.
	var event_cell := Vector2i(floori(key.x/3.0),floori(key.y/3.0))
	if key==major_key(seed,event_cell):
		return BIG_SECTORS if posmod(event_cell.x+event_cell.y+seed,2)==0 else BIG_EMPOWERED
	# Both a large geographical patch and a local roll matter. Each motif can
	# recur, but it does not always sit in the same direction from camp.
	var district := Vector2i(floori(key.x / 3.0), floori(key.y / 3.0))
	var local := hash([seed, key.x, key.y, "terrain-v5"])
	if not recipe.is_empty():
		return String(recipe[1 + posmod(local + hash([seed, district, region]), recipe.size() - 1)])
	return TYPES[posmod(local + hash([seed, district, "country"]), TYPES.size())]

static func major_key(seed: int, event_cell: Vector2i) -> Vector2i:
	var pick := posmod(hash([seed,event_cell,"major-site-v5"]),4)
	var shift := Vector2i(pick&1,pick>>1)
	if event_cell==Vector2i.ZERO and shift==Vector2i.ZERO:
		shift=Vector2i.ONE
	return event_cell*3+shift

static func shared_seam(seed: int, key: Vector2i, direction: Vector2i, region: StringName = &"") -> Dictionary:
	var axis := 0 if direction.x != 0 else 1
	var canonical := key + direction if direction.x < 0 or direction.y < 0 else key
	var neighbor := key + direction
	# Skeleton depends only on the shared pair, not generation order.
	var token := hash([seed, canonical.x, canonical.y, axis, "v5-shared-seam"])
	var here := biome_at(seed, key, region)
	var other := biome_at(seed, neighbor, region)
	var widths := [49, 59, 69] if here == "plain" and other == "plain" else [11, 15, 21, 27]
	var width: int = widths[posmod(token, widths.size())]
	var half := width >> 1
	var low := half + 8
	var center := low + posmod(hash([token, "scatter"]), W - low * 2)
	var cell: Vector2i
	if axis == 0:
		cell = Vector2i(0 if direction == Vector2i.LEFT else W - 1, center)
	else:
		cell = Vector2i(center, 0 if direction == Vector2i.UP else W - 1)
	var outside := Vector2(cell) + Vector2.ONE * .5 + Vector2(direction) * .5
	return {
		"token":token, "cell":cell, "center":center, "width_cells":width,
		"height_px":RELIEF.edge_height(seed,canonical,axis,token),
		"position": Vector2(key) * SPAN + outside * CELL,
		"surface":"stepping_stone" if width <= 15 and (here == "valley" or other == "valley") else "grass",
	}

func _generate(seed: int, key: Vector2i, legacy_relief:bool, region: StringName, route_sites: bool) -> Dictionary:
	_origin = Vector2(key) * SPAN
	_rng.seed = hash([seed, key.x, key.y, "v5-local-geometry"])
	_season = _rng.randf_range(0.0, TAU)
	_floor.resize(W * W)
	_gorge.resize(W * W)
	_bridge.resize(W * W)
	_ports = {}
	for d: Vector2i in CARDINAL:
		_ports[d] = shared_seam(seed, key, d, region)
	var biome := biome_at(seed, key, region)
	var canyon := biome == "valley" and posmod(hash([seed,key,"high-bridge"]),2) == 0
	var actual_ports := _ports
	var turns := 0 if key==Vector2i.ZERO else posmod(hash([seed,key,"wind"]),4)
	if turns != 0:
		_ports = {}
		for d: Vector2i in CARDINAL:
			var edge: Dictionary = actual_ports[_turn_direction(d, turns)].duplicate()
			edge.cell = Vector2i(_turn_local(edge.cell, 4-turns))
			_ports[d] = edge
	match biome:
		"plain": _plain()
		"valley": _valley(canyon)
		"maze":
			_maze()
			if not legacy_relief:
				_forest_return()
		"fishbone": _fishbone(not legacy_relief)
		BIG_SECTORS: _major_yards(false)
		BIG_EMPOWERED: _major_yards(true)
	if turns != 0:
		_rotate_layout(turns)
	_ports = actual_ports
	_enforce_apertures()
	_heights = _closed_prefix()
	var wanted: Vector2i = START_OFFSETS[0] if biome == "plain" else START_OFFSETS[3]
	var spawn := _nearest_open(wanted, 2, 40)
	# A 1-cell lip is not wide enough for the player circle. Trim disconnected
	# dust after the generators and the deterministic aperture passes.
	var connected := _connected(spawn, false)
	for i in _floor.size():
		if connected[i] == 0:
			_floor[i] = 0
	_heights = _closed_prefix()
	var grid := {"gorge":_gorge,"bridge":_bridge,"size":SIZE,"cell_size":CELL,"open":_floor,"origin":_origin}
	var navigation := _connected(spawn, true)
	var options := _make_sites(key, _site_targets, navigation, 9 if biome != "fishbone" else 7, 4)
	var sites := _space_event_sites(seed,key,options)
	var combat_sites := _make_sites(key, _combat_targets, navigation, 4, 2, "pack")
	var boss_candidates: Array[Vector2] = []
	for t: Vector2i in [Vector2i(87, 22), Vector2i(90, 70), Vector2i(23, 22), Vector2i(73, 90), Vector2i(19, 76), Vector2i(48, 31)]:
		var at := _nearest_open(t, 4, 14, navigation)
		if at.x < 16 or at.y < 16 or at.x > W - 17 or at.y > W - 17:
			continue
		var world := _world(at)
		if not boss_candidates.has(world) and not _near_event_envelope(sites, world, 420.0):
			boss_candidates.append(world)
	if boss_candidates.is_empty():
		# Last resort only when authored alternatives overlap event reservations.
		for t: Vector2i in [Vector2i(87, 22), Vector2i(89, 78), Vector2i(20, 24)]:
			var at := _nearest_open(t, 2, 15, navigation)
			if at.x >= 16 and at.y >= 16 and at.x <= W - 17 and at.y <= W - 17 and not _near_event_envelope(sites,_world(at),220.0):
				boss_candidates.append(_world(at))
	if boss_candidates.is_empty():
		var best := -INF
		var safest := Vector2i(-1,-1)
		for y in range(17,W-17):
			for x in range(17,W-17):
				var p := Vector2i(x,y)
				if navigation[_i(x,y)]==0 or not _clear_square(p,2):
					continue
				var at := _world(p)
				var score := INF
				for site: Dictionary in sites:
					score=minf(score,at.distance_squared_to(site.position))
				if score>best:
					best=score
					safest=p
		if _inside(safest):
			var at := _world(safest)
			boss_candidates.append(at)
			for i in range(sites.size()-1,-1,-1):
				if at.distance_to(sites[i].position)<maxf(220.0, float(sites[i].radius)+110.0):
					sites.remove_at(i)
	if not _major.is_empty():
		var plan := _major_site(navigation)
		sites = [plan]
		combat_sites.clear()
		boss_candidates.clear()
		_fit_major_outskirts(key,plan,navigation,sites,combat_sites,boss_candidates)
	var dressing_props: Array = []
	var dressing_clusters: Array = []
	if biome == "plain":
		var dress := PLAIN_DRESSING.dress(seed,key,W,CELL,_floor,_ports,_landmarks[0].center,
			_world(spawn),sites,combat_sites,boss_candidates)
		_floor=dress.open
		grid.open=_floor
		_paths.append_array(dress.paths)
		dressing_props=dress.props
		dressing_clusters=dress.clusters
	var bounds := Rect2(_origin, Vector2.ONE * SPAN)
	var result := {
		"key": key, "seed":seed, "biome":biome, "label":"断谷高桥" if canyon else LABELS[biome], "bounds":bounds,
		"canyon":canyon, "bridge_axis":Vector2i.RIGHT if turns % 2 == 0 else Vector2i.DOWN,
		"grid":grid,
		"start":_world(spawn), "seams":_ports, "sites":sites, "combat_sites":combat_sites,
		"boss_candidates":boss_candidates, "terrain_marks":_terrain, "landmarks":_landmarks,
		"paths":_paths, "roads":_paths, "dressing_props":dressing_props, "dressing_clusters":dressing_clusters, "major_event": not _major.is_empty(),
	}
	if REGIONS.has(region):
		result.campaign_region = String(region)
		var geographic_label := {"plain":"开阔地","valley":"溪谷","maze":"环路","fishbone":"岔道","three_yards":"三处据点","reinforcement_keep":"增援据点"}
		result.label = "%s · %s" % [REGIONS[region][0], "峡口" if canyon else geographic_label[biome]]
	if route_sites and not legacy_relief and _major.is_empty():
		# Keep all old reservations, including the original event pad for fallback.
		# A plain has acquired solid set dressing since the first prefix was built.
		var major_edges: Array[Vector2i] = []
		for direction: Vector2i in CARDINAL:
			if biome_at(seed, key + direction, region) in [BIG_SECTORS, BIG_EMPOWERED]:
				major_edges.append(direction)
		ROUTE_SITES.new().arrange(result, options, _closed_prefix() if biome == "plain" else _heights, major_edges)
	if legacy_relief:
		ELEVATION.apply(result, turns)
	else:
		# Resolve the handoff after dressing. The final obstacle, event and
		# bridge masks feed one projection, never a second navigation grid.
		_landform.phase = _season
		RELIEF.apply(grid,biome,_landform,_ports,turns)
	return result

static func _turn_local(p: Vector2, turns: int) -> Vector2:
	var v := p
	for j in posmod(turns,4):
		v = Vector2(float(W-1)-v.y,v.x)
	return v

static func _turn_direction(d: Vector2i, turns: int) -> Vector2i:
	var v := d
	for j in posmod(turns,4):
		v = Vector2i(-v.y,v.x)
	return v

func _turn_world(p: Vector2, turns: int) -> Vector2:
	var local := (p-_origin)/CELL-Vector2.ONE*.5
	return _origin + (_turn_local(local,turns)+Vector2.ONE*.5)*CELL

func _rotate_mask(mask: PackedByteArray, turns: int) -> PackedByteArray:
	var next := PackedByteArray()
	next.resize(W*W)
	for i in mask.size():
		if mask[i] != 0:
			var p := Vector2i(_turn_local(Vector2(i%W,floori(float(i)/W)),turns))
			next[_i(p.x,p.y)] = 1
	return next

func _rotate_layout(turns: int) -> void:
	_floor = _rotate_mask(_floor, turns)
	if _bridge.has(1):
		_gorge = _rotate_mask(_gorge, turns)
		_bridge = _rotate_mask(_bridge, turns)
	if not _major.is_empty():
		_major.pivot = _turn_world(_major.pivot,turns)
		var pads: PackedVector2Array = _major.pads
		for i in pads.size():
			pads[i] = _turn_world(pads[i],turns)
		_major.pads=pads
		var rim: PackedVector2Array = _major.rim
		for i in rim.size():
			rim[i]=_turn_world(rim[i],turns)
		_major.rim=rim
	for spots: Array in [_site_targets,_combat_targets]:
		for spec: Array in spots:
			spec[0] = Vector2i(_turn_local(Vector2(spec[0]),turns))
	for specs: Array in [_terrain,_landmarks]:
		for mark: Dictionary in specs:
			var rect: Rect2 = mark.bounds
			var a := _turn_world(rect.position,turns)
			var b := _turn_world(rect.end,turns)
			mark.bounds = Rect2(a.min(b),(a-b).abs())
			mark.center = _turn_world(mark.center,turns)
	for route: Dictionary in _paths:
		var points: PackedVector2Array = route.points
		for i in points.size():
			points[i]=_turn_world(points[i],turns)
		route.points=points

func _major_yards(empowered: bool) -> void:
	# Place the encounter sockets first. No ordinary event/ambient pack
	# reservation competes with the single large event occupying this chunk.
	var roll := Vector2i(_rng.randi_range(-4,4),_rng.randi_range(-4,4))
	var pivot := Vector2i(56,55)
	var pads: Array[Vector2i] = [Vector2i(25,25)+roll,Vector2i(87,37)-roll,Vector2i(48,90)+roll]
	if empowered:
		pads = [Vector2i(22,42)+roll,Vector2i(88,39)-roll,Vector2i(58,89)+roll]
		_blob(Vector2(pivot),Vector2(23,19),.13)
	else:
		_blob(Vector2(pivot),Vector2(12,10),.14)
	# Keep three distinct arenas and the outer bypass, but don't spend a small
	# encounter's whole play budget walking between far corners.
	for i in pads.size():
		pads[i]=pivot+Vector2i((Vector2(pads[i]-pivot)*0.71).round())
	for cell in pads:
		_blob(Vector2(cell),Vector2(15,14) if empowered else Vector2(16,15),.16)
		_stroke([Vector2(pivot),Vector2(cell)],6.3 if empowered else 5.6,true)
	# Not three dead ends. The outer trail joins the lower and two forward
	# grounds and leaves enough space to disengage from a patrol.
	_stroke([Vector2(pads[0]),Vector2(20,67),Vector2(pads[2])],4.8,true)
	_stroke([Vector2(pads[1]),Vector2(89,68),Vector2(pads[2])],5.0,true)
	# The obstacle silhouettes are generated from exactly the same closed
	# islands that create the sheltered approach routes.
	_cut_island(Vector2i(55,24),Vector2(7.3,8.9),"ridge","断垒岩脊")
	_cut_island(Vector2i(24,82),Vector2(6.8,8.2),"woods","哨路林障")
	_cut_island(Vector2i(95,74),Vector2(5.6,7.6),"ridge","外垒石坡")
	# Open the external seam shoulders last so a blocked decorative landform
	# cannot sever a shared connector after it was agreed with the neighbor.
	var rim := [Vector2i(50,15),Vector2i(17,68),Vector2i(96,94)]
	for i in rim.size():
		if _rng.randf()<.82:
			_blob(Vector2(rim[i]),Vector2(12.6,11.0),.14)
	var heads := {Vector2i.UP:rim[0],Vector2i.LEFT:rim[1],Vector2i.DOWN:rim[2],Vector2i.RIGHT:pads[1]}
	for direction: Vector2i in CARDINAL:
		var head: Vector2i = heads[direction]
		var end := pads[0] if direction in [Vector2i.LEFT,Vector2i.UP] else (pads[1] if direction==Vector2i.RIGHT else pads[2])
		_approach(direction,head,8.0)
		_stroke([Vector2(head),Vector2(end)],5.9,false)
	_major = {"pivot":_world(pivot),"pads":PackedVector2Array(),
		"kind":EVENT_KIND.EMPOWERED if empowered else EVENT_KIND.SECTORS,
		"rim":PackedVector2Array([_world(rim[0]),_world(rim[1]),_world(rim[2])])}
	for pad in pads:
		_major.pads.append(_world(pad))

func _major_site(navigation: PackedByteArray) -> Dictionary:
	var pivot: Vector2 = _major.pivot
	var pads: Array[Vector2] = []
	for at: Vector2 in _major.pads:
		var local := Vector2i(((at-_origin)/CELL).floor())
		var best := _nearest_open(local, 6, 12, navigation)
		if _inside(best):
			pads.append(_world(best))
	return {"id":"major_encounter","position":pivot,"radius":1590.0,
		"profile":"major","kind":_major.kind,"major":true,"bounds":Rect2(_origin,Vector2.ONE*SPAN),
		"placements":pads,"hub_radius":360.0,"pad_radius":350.0}

func _fit_major_outskirts(key: Vector2i, plan: Dictionary, navigation: PackedByteArray,
		sites: Array, packs: Array, gate_pads: Array) -> void:
	var rim: PackedVector2Array = _major.rim
	var order := [0,1,2]
	if _rng.randf()<.5:
		order.reverse()
	var claimed: Array[Dictionary] = []
	for i: int in order:
		var local := Vector2i(((rim[i]-_origin)/CELL).floor())
		local = _nearest_open(local,2,9,navigation)
		if not _inside(local) or mini(local.x,local.y)<9 or maxi(local.x,local.y)>W-10:
			continue
		var point := _world(local)
		# Fit distinct peripheral attractions against real space, not against
		# the bounding box of the chunk-wide primary encounter.
		var recipe := posmod(hash([_rng.seed,key,i,"edge-use"]),5)
		if recipe==0:
			continue
		var role := "boss" if recipe==1 else ("side" if recipe in [2,3] else "elite")
		var extent := 115.0 if role=="boss" else (192.0 if role=="side" else 176.0)
		if not _clear_square(local,3 if role=="boss" else 8) or not BIG_SPACE.allows(plan,point,extent,205.0 if role=="boss" else 132.0):
			continue
		if claimed.any(func(other: Dictionary) -> bool: return point.distance_to(other.position)<extent+float(other.radius)+160.0):
			continue
		if role=="boss" and gate_pads.is_empty():
			gate_pads.append(point)
		elif role=="side" and sites.size()==1:
			sites.append({"id":"peripheral_event","profile":"ford","kind":-1,"position":point,"radius":extent})
		elif role=="elite" and packs.is_empty():
			packs.append({"id":"peripheral_elite","profile":"ruins","position":point,"radius":extent,"elite":true})
		else:
			continue
		claimed.append({"position":point,"radius":extent})


func _plain() -> void:
	# Start with a walkable expanse. A single tree island matters because the
	# player and monsters can pass it on *both* sides. Pivot and obstruction
	# counts shift between chunks, so rows of open maps are not repeated tiles.
	var field_center := Vector2(54.0,56.0)+Vector2(_rng.randi_range(-4,5),_rng.randi_range(-3,4))
	var radial := Vector2(_rng.randf_range(49.0,54.0),_rng.randf_range(48.0,55.0))
	for y in range(4, W-4):
		for x in range(4, W-4):
			var rel := Vector2(x,y)-field_center
			var nx := absf(rel.x) / radial.x
			var ny := absf(rel.y) / radial.y
			var angle := rel.angle()
			var wiggle := sin(angle*3.0 + _season) * .13 + sin(angle*7.0 - _season*.8) * .045
			if nx*nx*nx + ny*ny*ny < 1.0 + wiggle:
				_floor[_i(x,y)] = 1
	var oak := Vector2i(58,52)+ Vector2i(_rng.randi_range(-11,11),_rng.randi_range(-12,12))
	_landform.pivot=Vector2(oak)
	_landform.facing=1.0 if sin(_season) > 0.0 else -1.0
	_cut_island(oak, Vector2(14, 11), "giant_tree", "苍根巨木")
	var root := _world(oak)
	_landmarks.append({"id":"giant_oak","label":"苍根巨木","module":"giant_oak","kind":"landmark","center":root,
		"bounds": Rect2(root-Vector2.ONE*310.0, Vector2.ONE*620.0), "radius":310.0,"section":"surface","entrances":[]})
	var satellites := [Vector2i(25,28),Vector2i(85,79),Vector2i(89,33),Vector2i(32,68)]
	var n_others := _rng.randi_range(2,4)
	if _rng.randf() < .5:
		satellites.reverse()
	for i in n_others:
		var p: Vector2i = satellites[i] + Vector2i(_rng.randi_range(-8,6),_rng.randi_range(-7,8))
		if p.distance_to(oak) < 24.0 or p.distance_to(START_OFFSETS[0]) < 12.0:
			continue
		if i%3==1:
			_cut_island(p,Vector2(_rng.randf_range(5.5,9.0),_rng.randf_range(5.0,9.0)), "ridge","卧石")
		else:
			_cut_island(p,Vector2(_rng.randf_range(5.0,9.0),_rng.randf_range(5.5,10.0)), "woods","风剪林岛")
	_approach(Vector2i.LEFT, Vector2i(18, 55), 14.0)
	_approach(Vector2i.RIGHT, Vector2i(93, 54), 14.0)
	_approach(Vector2i.UP, Vector2i(52, 16), 14.0)
	_approach(Vector2i.DOWN, Vector2i(59, 97), 15.0)
	# Landmarks produce the actual shoulders for the playable sites. The same
	# seed deterministically reserves sockets; it does not re-roll on approach.
	var shoulder := Vector2i(_rng.randi_range(-5,5),_rng.randi_range(-6,6))
	_site_targets = [[Vector2i(31, 59)+shoulder,"defense"], [Vector2i(77, 25)-shoulder,"altar"],
		[Vector2i(83, 89)+shoulder,"open"], [Vector2i(43, 82)-shoulder,"open"]]
	_combat_targets = [[Vector2i(24, 77),"open"],[Vector2i(34, 37),"ruins"],[Vector2i(49, 25),"open"],
		[Vector2i(83, 54),"open"],[Vector2i(44, 84),"open"],[Vector2i(82, 96),"open"],[Vector2i(98, 67),"open"]]

func _valley(canyon: bool) -> void:
	var north_ford := _rng.randi_range(28, 34)
	var south_ford := _rng.randi_range(77, 85)
	# Two crossings contend for the same destination, but play differently.
	# The stock width is preserved at the pinch; its wider twin adds a place
	# to peel off the route and accumulate a pack on either landing.
	var pinch_north := _rng.randf() < 0.5
	var narrow := north_ford if pinch_north else south_ford
	var broad := south_ford if pinch_north else north_ford
	_landform.canyon=canyon
	_landform.pinch=float(narrow)
	_landform.pullback=float(broad)
	_landform.facing=1.0 if cos(_season) > 0.0 else -1.0
	var broad_half := 4 if canyon else 6
	var narrow_half := 2 if canyon else 3
	for y in range(4, W-4):
		var cur := _river_x(y)
		var water_width := 4.5 + (0.5 + sin(y*.087 + _season)*.5)*3.1
		for x in range(4, W-4):
			var flank := absf(float(x)-cur)
			var edge_rel := Vector2(float(x)-55.0, float(y)-54.0)
			var nx := absf(edge_rel.x) / 49.0
			var ny := absf(edge_rel.y) / 51.0
			if (canyon or flank > water_width or absi(y - narrow) <= narrow_half or absi(y - broad) <= broad_half) \
				and nx*nx*nx + ny*ny*ny < 1.02 + sin(edge_rel.angle()*7.0 + _season)*.07:
				_floor[_i(x,y)] = 1
	# River marks follow the actual channel in short strokes, allowing the
	# renderer to tint bends without coloring the complete valley as water.
	if not canyon:
		for y in range(6, 109, 11):
			_mark(Vector2(_river_x(y),float(y)), Vector2(8.6,10.4), "river", "寒溪")
	_cut_island(Vector2i(28, 61), Vector2(7.0, 14.0), "ridge", "冲蚀石墙")
	_cut_island(Vector2i(83, 54), Vector2(8.0, 11.0), "ridge", "断脊")
	_approach(Vector2i.LEFT,Vector2i(17,52),11.5)
	_approach(Vector2i.RIGHT,Vector2i(94,58),12.5)
	for d: Vector2i in [Vector2i.UP,Vector2i.DOWN]:
		var seam: Dictionary = _ports[d]
		var c: Vector2i = seam.cell
		var y := 15 if d.y < 0 else 95
		var x := 39 if c.x < _river_x(y) else 74
		_approach(d,Vector2i(x,y),10.0)
	# Pullback pockets are reachable before crossing, and connect past the
	# bridgehead instead of becoming dead-end nooks. Keep the bank's middle
	# unpainted here; the collision channel is carved last.
	var broad_x := _river_x(broad)
	var bank_before := _floor.duplicate() if not canyon else PackedByteArray()
	for side: float in [-1.0, 1.0]:
		var landing := Vector2(broad_x + 16.0 * side, broad)
		var retreat := landing + Vector2(8.0 * side, -8.0 if pinch_north else 8.0)
		_blob(landing, Vector2(10.0, 10.0), 0.10)
		_blob(retreat, Vector2(9.0, 8.0), 0.12)
		_ink_line([landing, retreat], 5.5, "trail")
	if not canyon:
		for row in range(broad - 20, broad + 21):
			var river_x := _river_x(row)
			var width := 4.5 + (0.5 + sin(row * .087 + _season) * .5) * 3.1
			for col in range(ceili(river_x - width), floori(river_x + width) + 1):
				var i := _i(col, row)
				_floor[i] = bank_before[i]
	# Keep the authored seams and ridge islands intact. Recess the middle
	# of the valley *after* blending its approaches so they cannot paint
	# a false third bridge. Both decks remain wide enough for a large mob.
	if canyon:
		for row in range(15, 98):
			var middle := _river_x(row)
			var half := (5.0 + 1.6 * sin(row * 0.16 + _season)) * smoothstep(14, 23, row) * (1.0 - smoothstep(88, 97, row))
			for ford: int in [north_ford,south_ford]:
				var blend := 1.0 - smoothstep(3, 9, absi(row - ford))
				middle = lerpf(middle, roundf(_river_x(ford)), blend)
				half = lerpf(half, 7.0, blend)
			var deck := absi(row - narrow) <= narrow_half or absi(row - broad) <= broad_half
			for col in range(ceili(middle-half),floori(middle+half)+1):
				var idx := _i(col,row)
				if deck:
					_bridge[idx] = 1
				else:
					_floor[idx] = 0
					_gorge[idx] = 1
	for y: int in [north_ford,south_ford]:
		var x := _river_x(y)
		var pos := _world(Vector2i(roundi(x),y))
		_landmarks.append({"id":"ford_%d"%y,"label":"断谷高桥" if canyon else "寒溪渡口","module":"ford","kind":"landmark",
			"center":pos,"bounds":Rect2(pos-Vector2(240,100),Vector2(480,200)),
			"radius":170.0,"section":"surface","entrances":[],
			"crossing_role":"pullback" if y == broad else "pinch"})
		var road_width := float(broad_half * 2 + 1 if y == broad else narrow_half * 2 + 1)
		_ink_line([Vector2(x-16.0,y),Vector2(x+16.0,y)], road_width, "causeway")
	_site_targets = [[Vector2i(35,25),"altar"],[Vector2i(76,64),"defense"],
		[Vector2i(35,93),"open"],[Vector2i(78,90),"ruins"]]
	_combat_targets = [[Vector2i(19,42),"open"],[Vector2i(34,64),"ruins"],[Vector2i(43,84),"open"],
		[Vector2i(71,32),"open"],[Vector2i(94,67),"open"],[Vector2i(69,86),"open"],[Vector2i(26,91),"open"]]

func _river_x(y: int) -> float:
	return 55.0 + sin(y*.072 + _season)*7.6 + sin(y*.16 + _season*.4)*2.3

func _maze() -> void:
	# Area-first carve: divided clearings instead of equal-width tunnels.
	# Two routes flank a continuous stand of trees; later stands create
	# shorter tactical detours around cover.
	for y in range(4,W-4):
		for x in range(4,W-4):
			var rel := Vector2(float(x)-55.5,float(y)-55.5)
			var nx := absf(rel.x) / 49.0
			var ny := absf(rel.y) / 49.0
			if nx*nx*nx + ny*ny*ny < 1.0 + sin(rel.angle()*8.0+_season)*.08:
				_floor[_i(x,y)] = 1
	var watershed := Vector2i(53+_rng.randi_range(-4,4),51+_rng.randi_range(-3,5))
	_landform.pivot=Vector2(watershed)
	_landform.facing=1.0 if cos(_season) > 0.0 else -1.0
	_cut_island(watershed,Vector2(_rng.randf_range(11.0,14.0),_rng.randf_range(22.0,30.0)),"woods","乌桦重林")
	_cut_island(Vector2i(24,34)+Vector2i(_rng.randi_range(-3,3),_rng.randi_range(-5,5)),Vector2(9.5,12.5),"ridge","断石垣")
	_cut_island(Vector2i(76,74),Vector2(14.5,8.8),"woods","倒木林岛")
	_cut_island(Vector2i(90,49),Vector2(7.0,11.0),"woods","雾棘")
	_cut_island(Vector2i(29,74),Vector2(8.0,10.0),"woods","刺林")
	_approach(Vector2i.LEFT,Vector2i(16,53),10.0)
	_approach(Vector2i.RIGHT,Vector2i(95,61),9.0)
	_approach(Vector2i.UP,Vector2i(57,15),8.0)
	_approach(Vector2i.DOWN,Vector2i(52,97),8.0)
	_site_targets = [[Vector2i(37,20),"altar"],[Vector2i(74,25),"defense"],
		[Vector2i(25,54),"ruins"],[Vector2i(73,90),"open"],[Vector2i(40,91),"defense"]]
	_combat_targets = [[Vector2i(21,21),"ruins"],[Vector2i(31,52),"open"],[Vector2i(34,86),"open"],
		[Vector2i(76,37),"open"],[Vector2i(76,65),"ruins"],[Vector2i(90,88),"open"]]

# Two actual, independently walkable passages wrap the same watershed.
# Both knots are shared. The dry inner lane hugs a rocky spur while the
# bottom trail flares into a clearing before climbing to the second knot.
# These strokes run BEFORE the clearance flood, event and gate placement.
func _forest_return() -> void:
	var tree: Vector2 = _landform.pivot
	var facing: float = _landform.facing
	var ridge := tree + Vector2(facing * 32.0, sin(_season) * 5.0)
	_ellipse(ridge, Vector2(7.3, 15.5), .19, false)
	var north := Vector2(tree.x - facing * 1.5, maxf(12.0,tree.y - 35.0))
	var south := Vector2(tree.x + facing * 2.5, minf(96.0,tree.y + 36.0))
	for upper: bool in [true, false]:
		var side := facing if upper else -facing
		var reach := 19.5 if upper else 26.0
		var shoulder := tree + Vector2(reach * side, sin(_season) * 5.0)
		var route := [north, tree + Vector2(side * 15.0,-25.0),
			tree + Vector2(side * (reach + 1.0),-13.0), shoulder,
			tree + Vector2(side * reach,14.0),tree + Vector2(side * 14.0,26.0),south]
		_stroke(route, 3.75 if upper else 6.25, false)
		if not upper:
			_blob(shoulder, Vector2(10.0,11.5),.18)
		_ink_line(route, 6.5 if upper else 9.0, "ridge_pass" if upper else "basin_return")


func _fishbone(with_relief: bool) -> void:
	# The main road is still the short route. Two flanking toll yards now
	# share a slower pack trail around the pair of central choke points.
	var flip := -1.0 if posmod(hash(str(_season)),2)==0 else 1.0
	var spine := [Vector2(10,56),Vector2(24,55-7*flip),Vector2(43,57+4*flip),
		Vector2(56,54),Vector2(70,58+6*flip),Vector2(88,54-5*flip),Vector2(101,58)]
	_landform.spine=PackedVector2Array(spine)
	_landform.crest=PackedFloat32Array([-32,-13,36,68,61,29,5]) if cos(_season) > 0.0 else PackedFloat32Array([4,32,62,68,32,-14,-34])
	_stroke(spine, 4.0, true)
	for i in [1,3,5]:
		var p: Vector2 = spine[i]
		var side := flip if i == 3 else -flip
		var basin := p + Vector2(0, 17.5*side)
		var ring := [p-Vector2(6,0), basin-Vector2(8,0), basin+Vector2(0,5.5*side),
			basin+Vector2(8,0), p+Vector2(6,0)]
		_stroke(ring,4.4,true)
		_blob(p, Vector2(10.4,7.2), .19)
		_blob(basin+Vector2(0.0,5.0*side),Vector2(6.9,7.2),.3)
	_approach(Vector2i.LEFT,Vector2i(10,56),5.2)
	_approach(Vector2i.RIGHT,Vector2i(101,58),5.3)
	# North/south still feed the western/eastern engagement basins.
	var branch_n := Vector2i(24,27)
	var branch_s := Vector2i(88,84)
	_fishbone_feeder(Vector2i.UP,branch_n)
	_fishbone_feeder(Vector2i.DOWN,branch_s)
	_stroke([Vector2(branch_n),Vector2(23,39),Vector2(spine[1])],4.8,true)
	_stroke([Vector2(branch_s),Vector2(91,72),Vector2(spine[5])],4.8,true)
	_blob(Vector2(branch_n),Vector2(11.1,10.5),.22)
	_blob(Vector2(branch_s),Vector2(11.2,10.6),.25)
	_blob(Vector2(56,54)+Vector2(0, 7*flip),Vector2(9.0,8.2),.27)
	_blob(Vector2(28,55-7*flip),Vector2(11.0,9.0),.22)
	_blob(Vector2(88,54-5*flip),Vector2(11.0,9.0),.22)
	_fishbone_pack_trail(spine[1], spine[5], -flip, with_relief)
	_site_targets = [[branch_n,"ruins"],[branch_s,"defense"],
		[Vector2i(56,54)+Vector2i(0,roundi(7*flip)),"altar"],[Vector2i(25,50),"open"]]
	_combat_targets = [[Vector2i(13,55),"ruins"],[Vector2i(28,50),"open"],[Vector2i(42,56),"ruins"],
		[Vector2i(58,59),"open"],[Vector2i(70,60),"altar"],[Vector2i(88,55),"open"],[Vector2i(80,80),"ruins"]]

func _fishbone_pack_trail(west: Vector2, east: Vector2, side: float, with_relief: bool) -> void:
	# Take off from the inner shoulders of the two outer rings. Vary the
	# location of the bend without consuming the event/encounter RNG stream.
	var a := west + Vector2(8, 17.5 * side)
	var b := east + Vector2(-8, 17.5 * side)
	var shoulder := .43 + .12 * sin(_season)
	var trail: Array[Vector2] = []
	for n in 17:
		var t := float(n) / 16.0
		var bend := t / shoulder if t < shoulder else (1.0 - t) / (1.0 - shoulder)
		var sway := 3.0 * sin(TAU * t) + (6.0 + 2.0 * cos(_season)) * smoothstep(0.0, 1.0, bend)
		trail.append(a.lerp(b, t) - Vector2(0.0, side * sway))
	_stroke(trail, 4.75 if with_relief else 3.5, true)
	if with_relief:
		# The detour is no longer a second thin corridor: one wide meadow
		# on the OUTSIDE of its bend gives a pack room to peel away.
		var meadow := trail[roundi(shoulder * 16)] + Vector2(0, side * 4.25)
		_blob(meadow, Vector2(8.5, 7.25), .15)
	# A passing place opens toward the outer bank, not into the fast lane.
	_blob(trail[roundi(shoulder * 16)] + Vector2(0.0, side * 2.0), Vector2(6.7, 5.5), .25)

func _fishbone_feeder(direction: Vector2i, target: Vector2i) -> void:
	# Sliding seam mouths must not let diagonal entry paint through other
	# basins: stay on the perimeter shelf until reaching THIS bay's longitude.
	var seam: Dictionary = _ports[direction]
	var edge: Vector2i=seam.cell
	var edge_half := float(seam.width_cells-1)*.5
	for depth in range(APERTURE_DEPTH,9):
		var half := roundi(lerpf(edge_half,4.25,smoothstep(0.0,5.0,float(depth-APERTURE_DEPTH))))
		var y := edge.y-direction.y*depth
		for x in range(edge.x-half,edge.x+half+1):
			_floor[_i(x,y)] = 1
	var shelf := edge.y-direction.y*7
	var midpoint := lerpf(float(edge.x),float(target.x),.45)
	_stroke([Vector2(edge.x,shelf),Vector2(midpoint,shelf+sin(_season)*1.5),
		Vector2(target.x,shelf-direction.y*2),Vector2(target)],4.35,true)

func _approach(direction: Vector2i, target: Vector2i, radius: float) -> void:
	var seam: Dictionary = _ports[direction]
	var edge: Vector2i = seam.cell
	var only_inside := -Vector2(direction)
	var half := float(seam.width_cells - 1) * 0.5
	# Flat cap meets its neighbor exactly. Beyond it a smooth shoulder tapers
	# into the terrain's interior width; a wide plain is never reduced to a gate.
	var mouth := Vector2(edge) + only_inside * (float(APERTURE_DEPTH) + 1.0)
	var first := Vector2(edge) + only_inside * (half * .40 + 6.0)
	var points: Array = [mouth, first, first.lerp(Vector2(target), .56), Vector2(target)]
	var last := Vector2(points[0])
	for i in range(1,points.size()):
		var next := Vector2(points[i])
		var samples := maxi(1,ceili(last.distance_to(next)/1.65))
		for j in range(samples+1):
			var blend := (float(j) / samples)
			var along := (float(i-1)+blend) / (points.size()-1)
			var diameter := lerpf(maxf(half+.1,4.0),radius,smoothstep(0.0,0.86,along))
			_disc(last.lerp(next,blend),diameter,true)
		last=next
	if radius < 9.0:
		_ink_line(points, radius * 2.0, "road")

func _enforce_apertures() -> void:
	for depth in APERTURE_DEPTH:
		for t in W:
			_floor[_i(depth,t)] = 0
			_floor[_i(W-1-depth,t)] = 0
			_floor[_i(t,depth)] = 0
			_floor[_i(t,W-1-depth)] = 0
	for d: Vector2i in CARDINAL:
		var seam: Dictionary = _ports[d]
		var c: Vector2i = seam.cell
		var half: int = int(seam.width_cells) >> 1
		var tangent := Vector2i(-d.y, d.x)
		for depth in APERTURE_DEPTH:
			for a in range(-half,half+1):
				var pt := c - d*depth + tangent*a
				_floor[_i(pt.x,pt.y)] = 1

func _stroke(points: Array, radius: float, ink: bool) -> void:
	for i in range(1,points.size()):
		var a := Vector2(points[i-1])
		var b := Vector2(points[i])
		var steps := maxi(1,ceili(a.distance_to(b)/1.4))
		for j in range(steps+1):
			var u := float(j)/steps
			_disc(a.lerp(b,u),radius+(sin(u*PI + _season)*.35),true)
	if ink:
		_ink_line(points,radius*2.0,"road")

func _ink_line(points: Array, width: float, kind: String) -> void:
	var world := PackedVector2Array()
	var widths := PackedFloat32Array()
	for point: Variant in points:
		world.append(_origin + (Vector2(point)+Vector2.ONE*.5)*CELL)
		widths.append(width * CELL)
	_paths.append({"points":world,"widths":widths,"kind":kind,"section":"surface"})

func _cut_island(at: Vector2i, radius: Vector2, kind: String, label: String) -> void:
	_ellipse(Vector2(at),radius,.28,false)
	_mark(Vector2(at),radius,kind,label)

func _blob(at: Vector2, radius: Vector2, rough: float) -> void:
	_ellipse(at,radius,rough,true)

func _ellipse(at: Vector2, r: Vector2, rough: float, value: bool) -> void:
	for y in range(maxi(1, floori(at.y-r.y*1.25)),mini(W-1,ceili(at.y+r.y*1.25)+1)):
		for x in range(maxi(1, floori(at.x-r.x*1.25)),mini(W-1,ceili(at.x+r.x*1.25)+1)):
			var local := (Vector2(x,y)-at)/r
			if local.length_squared() < 1.0 + rough*(0.7*sin(local.angle()*3 + _season) + .3*cos(local.angle()*9 + _season)):
				_floor[_i(x,y)] = int(value)

func _disc(at: Vector2, radius: float, value: bool) -> void:
	var r2 := radius*radius
	for y in range(maxi(1,floori(at.y-radius)),mini(W-1,ceili(at.y+radius)+1)):
		for x in range(maxi(1,floori(at.x-radius)),mini(W-1,ceili(at.x+radius)+1)):
			if Vector2(x,y).distance_squared_to(at) <= r2:
				_floor[_i(x,y)] = int(value)

func _mark(at: Vector2, radius: Vector2, kind: String, label: String) -> void:
	var p := _origin + (at+Vector2.ONE*.5)*CELL
	_terrain.append({"kind":kind,"label":label,"center":p,"bounds":Rect2(p-radius*CELL, 2.0*radius*CELL)})

func _closed_prefix() -> PackedInt32Array:
	var n := W+1
	var prefix := PackedInt32Array()
	prefix.resize(n*n)
	for y in range(1,n):
		var row := 0
		for x in range(1,n):
			row += int(_floor[_i(x-1,y-1)] == 0)
			prefix[y*n+x] = prefix[(y-1)*n+x]+row
	return prefix

func _nearest_open(target: Vector2i, clear_cells: int, max_shift: int, reachable := PackedByteArray()) -> Vector2i:
	var best := INF
	var result := Vector2i(-1,-1)
	for y in range(maxi(clear_cells+1,target.y-max_shift),mini(W-clear_cells-1,target.y+max_shift+1)):
		for x in range(maxi(clear_cells+1,target.x-max_shift),mini(W-clear_cells-1,target.x+max_shift+1)):
			var d := target.distance_squared_to(Vector2i(x,y))
			if d>=best or not reachable.is_empty() and reachable[_i(x,y)] == 0:
				continue
			if _clear_square(Vector2i(x,y), clear_cells):
				best=d
				result=Vector2i(x,y)
	return result

func _clear_square(at: Vector2i, radius: int) -> bool:
	var n := W+1
	var a := at - Vector2i.ONE*radius
	var b := at + Vector2i.ONE*(radius+1)
	if a.x < 0 or a.y < 0 or b.x > W or b.y > W:
		return false
	return _heights[b.y*n+b.x] + _heights[a.y*n+a.x] == _heights[b.y*n+a.x] + _heights[a.y*n+b.x]

func _connected(at: Vector2i, clearance: bool) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(W*W)
	if not _inside(at):
		return seen
	var walk := _floor
	if clearance:
		walk = PackedByteArray()
		walk.resize(W*W)
		# A cached 3x3 check is conservative for the 16px foot circle and
		# avoids repeated coordinate conversion for every visited edge.
		var n := W+1
		for y in range(1,W-1):
			var upper := (y-1)*n-1
			var lower := (y+2)*n-1
			var row := y*W
			for x in range(1,W-1):
				if _heights[lower+x+3]+_heights[upper+x]==_heights[lower+x]+_heights[upper+x+3]:
					walk[row+x]=1
	var queue := PackedInt32Array()
	queue.resize(W*W)
	queue[0] = _i(at.x,at.y)
	seen[queue[0]]=1
	var head := 0
	var tail := 1
	while head<tail:
		var i: int=queue[head]
		head+=1
		var x := i%W
		var next := i-1
		if x>0 and seen[next]==0 and walk[next]!=0:
			seen[next]=1
			queue[tail]=next
			tail+=1
		next=i+1
		if x<W-1 and seen[next]==0 and walk[next]!=0:
			seen[next]=1
			queue[tail]=next
			tail+=1
		next=i-W
		if i>=W and seen[next]==0 and walk[next]!=0:
			seen[next]=1
			queue[tail]=next
			tail+=1
		next=i+W
		if i<W*(W-1) and seen[next]==0 and walk[next]!=0:
			seen[next]=1
			queue[tail]=next
			tail+=1
	return seen

func _space_event_sites(seed: int, key: Vector2i, options: Array[Dictionary]) -> Array[Dictionary]:
	# Trim the generated candidates, rather than making discoveries blink in
	# and out based on player speed or the order they approach.
	var quota := STANDARD_EVENT_BUDGET + int(posmod(hash([seed,key.x,key.y,"wilds-open-space"]),17)<13)
	if options.size()<=quota:
		return options
	var available := options.duplicate()
	var winners: Array[Dictionary] = []
	while winners.size()<quota:
		var best := -INF
		var choice := -1
		for i in available.size():
			var candidate: Dictionary = available[i]
			var rune_pad: bool = candidate.profile in ["altar","ruins"] and candidate.radius>=216.0
			var radius := float(candidate.radius)
			var jitter := float(posmod(hash([seed,candidate.id]),61))
			var score := radius+jitter+(290.0 if rune_pad and winners.is_empty() else 0.0)
			if not winners.is_empty():
				var nearest := INF
				for accepted: Dictionary in winners:
					var here: Vector2 = candidate.position
					nearest=minf(nearest,here.distance_to(accepted.position))
				score += nearest*.40
			if score>best:
				best=score
				choice=i
		winners.append(available.pop_at(choice))
	# Keep authored registration order so the deterministic kind allocation
	# still works independently of reveal direction.
	return options.filter(func(site: Dictionary) -> bool: return winners.has(site))


func _make_sites(key: Vector2i, wanted: Array, navigation: PackedByteArray, initial: int, minimum: int, kind: String = "event") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for n in wanted.size():
		var spec: Array = wanted[n]
		for radius in range(initial, minimum-1, -1):
			var p := _nearest_open(spec[0],radius,11,navigation)
			if p.x < 10 or p.y < 10 or p.x > W-11 or p.y > W-11:
				continue
			var at := _world(p)
			if _near_site(result,at,400.0 if kind=="event" else 140.0):
				continue
			result.append({"id":"%d:%d:%s:%d" %[key.x,key.y,kind,n],"position":at,
				"radius":_measure_open_disk(p, radius, 20 if kind=="event" else 8),"profile":spec[1],"kind":kind})
			break
	return result

# Largest real clear disk about the center, preserving a small safety margin.
# On broad pads the event can reserve more than its qualifying square.
func _measure_open_disk(at: Vector2i, known: int, cap: int) -> float:
	var ratio := float(known)
	for radius in range(known+1, cap+1):
		var inside := true
		for dy in range(-radius-1,radius+2):
			var edge_y := maxf(0.0, float(absi(dy)) - .5)
			if edge_y >= float(radius):
				continue
			var half := ceili(sqrt(float(radius*radius)-edge_y*edge_y)+.5)-1
			var y := at.y + dy
			var lo := at.x-half
			var hi := at.x+half+1
			if y < 0 or y >= W or lo < 0 or hi > W:
				inside = false
				break
			var n := W+1
			if _heights[(y+1)*n+hi] + _heights[y*n+lo] != _heights[(y+1)*n+lo] + _heights[y*n+hi]:
				inside = false
				break
		if not inside:
			break
		ratio=float(radius)
	return ratio*CELL

func _near_event_envelope(points: Array[Dictionary], at: Vector2, gap: float) -> bool:
	for p: Dictionary in points:
		var minimum := maxf(gap, float(p.radius)+110.0)
		if at.distance_squared_to(p.position) < minimum*minimum:
			return true
	return false

func _near_site(points: Array[Dictionary], at: Vector2, gap: float) -> bool:
	for p: Dictionary in points:
		if at.distance_squared_to(p.position) < gap*gap:
			return true
	return false

func _world(at: Vector2i) -> Vector2:
	return _origin + (Vector2(at)+Vector2.ONE*.5)*CELL

static func _i(x: int,y: int) -> int:
	return y*W+x

static func _inside(q: Vector2i) -> bool:
	return q.x>=0 and q.y>=0 and q.x<W and q.y<W

extends RefCounted
## V3: authored compound landmarks and local topology recipes, with seeded
## corridor routing through a shared physical cell mask. Gates are graph edges
## between physical components, not passages carved through intervening void.

const CELL := 24.0
const NAV_CLEARANCE := 16.0 # Lilita actual physics circle has radius 14 px.
const SIZE := Vector2i(246, 180)
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const SURFACE := "surface"
const TERRAIN_SHAPES := [
	["裂岩山脊", "ridge", Vector2(84, 54), Vector2(17, 17)],
	["旧河弯", "river", Vector2(62, 70), Vector2(13, 14)],
	["陡坡林", "woods", Vector2(106, 58), Vector2(9, 15)],
]
const SECTIONS := [
	["surface", "格雷弗德外围", "surface", Rect2i(3, 3, 148, 112)],
	["dungeon_mill", "废水磨坊暗渠", "dungeon", Rect2i(168, 5, 73, 83)],
	["dungeon_crypt", "沉陷墓室回廊", "dungeon", Rect2i(6, 119, 101, 54)],
	["dungeon_hall", "旧厅地窖", "dungeon", Rect2i(119, 122, 41, 53)],
	["arena_mill", "弃轮井底", "arena", Rect2i(173, 94, 32, 29)],
	["arena_crypt", "石棺之底", "arena", Rect2i(211, 116, 31, 30)],
	["arena_hall", "腐化旧厅", "arena", Rect2i(175, 145, 33, 31)],
]
# Compound footprints are individually composed from hand-authored polygons.
# The surface set has separate visual identities and actual pinch points:
# L-shaped yards, facing U arms, rings, pockets, and split plazas.
const OUTLINES := {
	"gate_court": [[Vector2(-1,-0.65),Vector2(-0.65,-0.95),Vector2(0.0,-0.88),Vector2(0.08,-0.28),Vector2(0.83,-0.3),Vector2(0.99,0.2),Vector2(0.71,0.9),Vector2(0.04,0.82),Vector2(-0.27,0.59),Vector2(-0.96,0.76)]],
	"tree_enclosure": [[Vector2(-1,-0.35),Vector2(-0.78,-0.85),Vector2(-0.04,-1),Vector2(0.69,-0.86),Vector2(1,-0.42),Vector2(0.86,0.56),Vector2(0.24,0.91),Vector2(-0.5,0.9),Vector2(-0.91,0.65)]],
	"ridge_watch": [[Vector2(-1,-0.75),Vector2(-0.58,-1),Vector2(-0.21,-0.82),Vector2(-0.19,0.27),Vector2(0.36,0.33),Vector2(0.6,-0.4),Vector2(1,-0.28),Vector2(0.91,0.81),Vector2(0.28,1),Vector2(-0.75,0.89),Vector2(-1,0.42)]],
	"sawyard": [[Vector2(-1,-0.78),Vector2(-0.53,-1),Vector2(0.06,-0.83),Vector2(0.18,-0.2),Vector2(0.58,-0.02),Vector2(0.99,-0.12),Vector2(0.92,0.55),Vector2(0.52,0.89),Vector2(-0.28,1),Vector2(-0.94,0.58)]],
	"river_forks": [[Vector2(-0.98,-0.22),Vector2(-0.81,-0.82),Vector2(-0.32,-0.94),Vector2(0.12,-0.53),Vector2(0.49,-0.62),Vector2(0.94,-0.16),Vector2(0.86,0.2),Vector2(0.41,0.28),Vector2(0.16,0.7),Vector2(-0.35,0.98),Vector2(-0.93,0.68)]],
	"ruin_doublecourt": [[Vector2(-1,-0.66),Vector2(-0.49,-0.95),Vector2(-0.1,-0.76),Vector2(0.57,-0.8),Vector2(0.94,-0.48),Vector2(1,0.17),Vector2(0.62,0.84),Vector2(-0.02,0.75),Vector2(-0.55,0.98),Vector2(-0.89,0.61)]],
	"antechamber": [[Vector2(-0.91,-0.45),Vector2(-0.52,-0.9),Vector2(0.47,-0.9),Vector2(0.92,-0.51),Vector2(0.92,0.47),Vector2(0.52,0.9),Vector2(-0.51,0.94),Vector2(-0.91,0.51)]],
	"side_apse": [[Vector2(-0.99,-0.8),Vector2(0.01,-0.91),Vector2(0.64,-0.59),Vector2(0.96,-0.1),Vector2(0.76,0.37),Vector2(0.16,0.44),Vector2(0.12,0.94),Vector2(-0.91,0.88)]],
	"cistern_cross": [[Vector2(-1,-0.38),Vector2(-0.35,-0.38),Vector2(-0.45,-0.94),Vector2(0.41,-1),Vector2(0.45,-0.42),Vector2(0.92,-0.41),Vector2(0.97,0.53),Vector2(0.42,0.43),Vector2(0.36,0.96),Vector2(-0.53,0.92),Vector2(-0.53,0.45),Vector2(-0.98,0.43)]],
	"gallery_ring": [[Vector2(-1,-0.7),Vector2(-0.57,-0.99),Vector2(0.55,-0.99),Vector2(0.96,-0.63),Vector2(0.94,0.65),Vector2(0.6,0.96),Vector2(-0.57,0.93),Vector2(-0.91,0.58)]],
	"arena": [[Vector2(-0.99,-0.42),Vector2(-0.77,-0.82),Vector2(-0.36,-0.98),Vector2(0.41,-0.95),Vector2(0.86,-0.72),Vector2(0.99,-0.25),Vector2(0.92,0.56),Vector2(0.62,0.88),Vector2(-0.48,0.96),Vector2(-0.9,0.62)]],
}
const HOLES := {
	"tree_enclosure": [[Vector2(-0.08,-0.21),Vector2(0.36,0.39)]],
	"river_forks": [[Vector2(-0.46,0.04),Vector2(0.22,0.28)]],
	"ruin_doublecourt": [[Vector2(-0.5,-0.13),Vector2(0.18,0.29)],[Vector2(0.44,0.01),Vector2(0.16,0.24)]],
	"gallery_ring": [[Vector2(0,-0.18),Vector2(0.34,0.38)]],
}
# Area ids are stable within an expedition; seed alters connections, mouths
# and corridor geometry instead of swapping what a gate points to after entry.
const SURFACE_AREAS := [
	["entry","雾门驿站","entry","gate_court",Vector2i(23,44),Vector2i(13,12)],
	["fork","巨树围环","hub","tree_enclosure",Vector2i(58,24),Vector2i(15,13)],
	["ridge","背风哨台","field","ridge_watch",Vector2i(113,26),Vector2i(15,12)],
	["camp","伐木院","field","sawyard",Vector2i(34,89),Vector2i(15,12)],
	["marsh","双汊河洲","field","river_forks",Vector2i(79,91),Vector2i(16,13)],
	["ruins","断墙双庭","hub","ruin_doublecourt",Vector2i(128,80),Vector2i(16,14)],
]
const SURFACE_GRAPHS := [
	[["entry","fork","trail"],["fork","ridge","pass"],["entry","camp","wide"],["camp","marsh","trail"],["marsh","ruins","causeway"],["ridge","ruins","trail"],["marsh","ridge","shortcut"]],
	[["entry","camp","trail"],["camp","fork","wide"],["fork","ridge","pass"],["ridge","ruins","trail"],["camp","marsh","wide"],["marsh","ruins","causeway"],["entry","fork","shortcut"]],
	[["entry","fork","trail"],["fork","camp","pass"],["entry","camp","shortcut"],["camp","marsh","wide"],["marsh","ruins","causeway"],["ruins","ridge","trail"],["ridge","marsh","pass"]],
]
const DUNGEON_AREAS := {
	"dungeon_mill": [
		["mill_entry","上游进水渠","dungeon","mill_inlet",Vector2i(174,16)],
		["mill_winch","筒仓轮轴厅","dungeon","mill_wheelhead",Vector2i(205,29)],
		["mill_loft","短侧库","dungeon","mill_store",Vector2i(235,49)],
		["mill_drop","落水宽滩","dungeon","mill_tailwater",Vector2i(223,39)],
		["mill_ring","高岸回廊","dungeon","mill_ledge",Vector2i(191,46)],
		["mill_cistern","低岸蓄木池","dungeon","mill_tailwater",Vector2i(225,55)],
		["mill_foundry","沉木岸","dungeon","mill_landing",Vector2i(208,65)],
		["mill_boss_approach","弃轮竖井","dungeon","mill_shaft",Vector2i(185,76)],
		["mill_exit","下游截水闸","dungeon","mill_sluice",Vector2i(230,80)],
	],
	"dungeon_crypt": [
		["crypt_entry","旧墓阶","dungeon","antechamber",Vector2i(15,130),Vector2i(6,6)],
		["crypt_vest","守墓前厅","dungeon","side_apse",Vector2i(35,130),Vector2i(6,6)],
		["crypt_ring","石廊环室","dungeon","gallery_ring",Vector2i(59,131),Vector2i(9,8)],
		["crypt_cells","浅埋壁龛","dungeon","cistern_cross",Vector2i(83,132),Vector2i(8,7)],
		["crypt_apse","祈愿侧堂","dungeon","side_apse",Vector2i(96,150),Vector2i(6,7)],
		["crypt_drain","低水沿廊","dungeon","antechamber",Vector2i(76,157),Vector2i(7,6)],
		["crypt_vault","供奉间","dungeon","side_apse",Vector2i(50,156),Vector2i(7,7)],
		["crypt_ossuary","叠骨侧窟","dungeon","cistern_cross",Vector2i(27,155),Vector2i(8,7)],
		["crypt_boss_approach","主墓室前门","dungeon","antechamber",Vector2i(13,154),Vector2i(5,7)],
	],
	"dungeon_hall": [
		["hall_entry","地窖梯口","dungeon","antechamber",Vector2i(128,131),Vector2i(6,6)],
		["hall_side","酒窖侧室","dungeon","side_apse",Vector2i(150,133),Vector2i(7,7)],
		["hall_ring","风化拱廊","dungeon","gallery_ring",Vector2i(131,154),Vector2i(7,8)],
		["hall_boss_approach","旧厅前廊","dungeon","antechamber",Vector2i(151,158),Vector2i(7,7)],
	],
}
const DUNGEON_GRAPHS := {
	"dungeon_crypt": [[0,1],[1,2],[2,3],[3,4],[4,5],[5,6],[6,2],[6,7],[7,8],[8,0]],
	"dungeon_hall": [[0,1],[1,3],[3,2],[2,0]],
}
# One coherent production floor. The mill is an asymmetrical bank around a
# solid wheel caisson, not nine rooms with identical corridors.
const MILL_MAIN := [
	Vector2(186,27), Vector2(199,23), Vector2(215,24), Vector2(226,26),
	Vector2(229,30), Vector2(228,39), Vector2(231,46), Vector2(229,53),
	Vector2(231,59), Vector2(227,64), Vector2(219,65), Vector2(213,71),
	Vector2(202,70), Vector2(196,66), Vector2(185,67), Vector2(188,60),
	Vector2(188,54), Vector2(187,48), Vector2(188,41), Vector2(188,35),
]
const MILL_CAISSON := [
	Vector2(198,33), Vector2(208,32), Vector2(214,34), Vector2(218,41),
	Vector2(216,49), Vector2(219,52), Vector2(216,58), Vector2(207,61),
	Vector2(200,56), Vector2(197,50), Vector2(196,43),
]
const MILL_WALK_PIECES := [
	# The inlet's foothold and two little elbows make the entrance constricted.
	[[Vector2i(176,15),Vector2i(174,17),Vector2i(175,24),Vector2i(178,28),
		Vector2i(183,30),Vector2i(186,29),Vector2i(192,28)],[3.4,2.8,2.7,2.6,2.8,3.0,3.5]],
	# This storage bay is deliberately a short, blind branch off the lower bank.
	[[Vector2i(227,46),Vector2i(231,47),Vector2i(235,47),Vector2i(236,50)],[2.7,2.45,3.6,3.5]],
	# West and east exits split only after the common sediment landing.
	[[Vector2i(197,66),Vector2i(193,67),Vector2i(187,71),Vector2i(185,76),
		Vector2i(188,79)],[4.6,3.5,2.8,4.0,4.3]],
	[[Vector2i(216,66),Vector2i(221,70),Vector2i(226,72),Vector2i(228,77),
		Vector2i(231,81)],[3.1,2.55,2.7,3.3,3.5]],
]
const MILL_ROUTES := [
	["mill_entry","mill_winch","tunnel"],
	["mill_winch","mill_ring","shortcut"],
	["mill_ring","mill_boss_approach","tunnel"],
	["mill_winch","mill_drop","gallery"],
	["mill_drop","mill_loft","tunnel"],
	["mill_drop","mill_cistern","gallery"],
	["mill_cistern","mill_foundry","gallery"],
	["mill_foundry","mill_boss_approach","gallery"],
	["mill_foundry","mill_exit","tunnel"],
	["mill_ring","mill_foundry","shortcut"],
	["mill_cistern","mill_exit","tunnel"],
]
const ROAD_WIDTHS := {"trail": 8.5, "pass": 5.7, "causeway": 7.2, "wide": 11.0,
	"tunnel": 3.6, "gallery": 4.9, "shortcut": 4.0}

var _seed: int
var _variant: int
var _rng: RandomNumberGenerator
var _noise: FastNoiseLite
var _open: PackedByteArray
var _hard: PackedByteArray
var _owners: PackedInt32Array
var _areas: Array[Dictionary] = []
var _area_by_id: Dictionary = {}
var _section_by_id: Dictionary = {}
var _sections: Array[Dictionary] = []
var _landmarks: Array[Dictionary] = []
var _paths: Array[Dictionary] = []
var _gates: Array[Dictionary] = []
var _elites: Array[Dictionary] = []
var _terrain_marks: Array[Dictionary] = []


static func generate(seed: int) -> Dictionary:
	return new()._generate_map(seed)


# Geometry profile hooks. V3 defaults keep the original layout reproducible.
func _map_size() -> Vector2i:
	return SIZE

func _section_specs() -> Array:
	return SECTIONS

func _terrain_specs() -> Array:
	return TERRAIN_SHAPES

func _surface_specs() -> Array:
	return SURFACE_AREAS

func _surface_links() -> Array:
	return SURFACE_GRAPHS[_variant]

func _dungeon_specs(id: String) -> Array:
	return DUNGEON_AREAS[id]

func _dungeon_links(id: String) -> Array:
	var links: Array = (DUNGEON_GRAPHS[id] as Array).duplicate(true)
	if _variant == 1 and id == "dungeon_crypt":
		links.erase([6,2])
		links.append([3,5])
	elif _variant == 2 and id == "dungeon_crypt":
		links.erase([8,0])
		links.append([1,7])
	return links

func _road_width(kind: String, _dungeon: bool) -> float:
	return float(ROAD_WIDTHS[kind])

func _arena_extent() -> Vector2i:
	return Vector2i(12,11)

func _mill_point(p: Vector2) -> Vector2:
	return p

func _mill_radius(radius: float) -> float:
	return radius

func _extra_anchors() -> void:
	pass


func _generate_map(seed: int) -> Dictionary:
	_seed = seed
	_variant = posmod(seed, 3)
	_rng = RandomNumberGenerator.new()
	_rng.seed = seed
	_noise = FastNoiseLite.new()
	_noise.seed = int(posmod(seed, 2147483629))
	_noise.frequency = 0.086
	var dimensions := _map_size()
	_open.resize(dimensions.x * dimensions.y)
	_hard.resize(_open.size())
	_owners.resize(_open.size())
	for spec: Array in _section_specs():
		var r: Rect2i = spec[3]
		var section := {"id": spec[0], "label": spec[1], "kind": spec[2],
			"bounds": Rect2(Vector2(r.position) * CELL, Vector2(r.size) * CELL), "grid_bounds": r, "areas": []}
		_sections.append(section)
		_section_by_id[spec[0]] = section
	for item: Array in _terrain_specs():
		_add_terrain(item)
	for spec: Array in _surface_specs():
		_add_landmark(SURFACE, spec, true)
	for spec: Array in _surface_links():
		_connect(SURFACE, spec[0], spec[1], spec[2], false)
	_build_mill_compound()
	for section_id: String in ["dungeon_crypt", "dungeon_hall"]:
		var specs := _dungeon_specs(section_id)
		for spec: Array in specs:
			_add_landmark(section_id, spec, false)
		var links := _dungeon_links(section_id)
		for i in links.size():
			var spec: Array = links[i]
			_connect(section_id, specs[spec[0]][0], specs[spec[1]][0],
				"shortcut" if i == links.size() - 1 else ("gallery" if i % 3 == 1 else "tunnel"), true)
	for spec: Array in _section_specs():
		if spec[2] != "arena":
			continue
		var size: Rect2i = spec[3]
		_add_landmark(spec[0], [spec[0],spec[1],"arena","arena",size.get_center(),_arena_extent()], false)
	_discard_isolated_pockets()
	_add_gate_pair("dungeon_mill_entry", "camp", "mill_entry", "dungeon", "dungeon_exit",
		"进入废水磨坊暗渠", "返回伐木院", Vector2.LEFT, Vector2.UP)
	_add_gate_pair("dungeon_mill_exit", "mill_exit", "ruins", "dungeon_exit", "dungeon",
		"走出暗渠 · 断墙双庭", "暗渠后门 · 废水磨坊", Vector2.RIGHT, Vector2.DOWN)
	_add_gate_pair("dungeon_crypt_entry", "ridge", "crypt_entry", "dungeon", "dungeon_exit",
		"进入沉陷墓室", "返回背风哨台", Vector2.UP, Vector2.UP)
	_add_gate_pair("dungeon_hall_entry", "ruins", "hall_entry", "dungeon", "dungeon_exit",
		"进入旧厅地窖", "返回断墙双庭", Vector2.UP, Vector2.UP)
	_add_gate_pair("boss_mill", "mill_boss_approach", "arena_mill", "boss", "return",
		"弃轮井底 · 首领", "返回弃轮井前室", Vector2.DOWN, Vector2.DOWN)
	_add_gate_pair("boss_crypt", "crypt_boss_approach", "arena_crypt", "boss", "return",
		"石棺之底 · 首领", "返回主墓室前门", Vector2.DOWN, Vector2.DOWN)
	_add_gate_pair("boss_hall", "hall_boss_approach", "arena_hall", "boss", "return",
		"腐化旧厅 · 首领", "返回旧厅前廊", Vector2.DOWN, Vector2.DOWN)
	_add_elite("elite_camp", "camp", "bulwark")
	_add_elite("elite_fork", "fork", "ambush")
	_add_elite("elite_marsh", "marsh", "caster")
	_add_elite("elite_mill", "mill_ring", "caster")
	_add_elite("elite_crypt", "crypt_vault", "bulwark")
	_add_elite("elite_hall", "hall_ring", "ambush")
	_extra_anchors()
	var layout := {
		"seed": _seed, "variant": ["河洲穿行","林环绕路","断桥回纹"][_variant],
		"bounds": Rect2(Vector2.ZERO, Vector2(dimensions) * CELL),
		"areas": _areas, "gates": _gates, "elites": _elites,
		"paths": _paths, "roads": _paths, "sections": _sections, "landmarks": _landmarks,
		"terrain_marks": _terrain_marks,
		"grid": {"cell_size": CELL, "size": dimensions, "open": _open},
		"walkable": _floor_rectangles(), "obstacles": [] as Array[Rect2],
		"start": _area_by_id.entry.center,
	}
	return layout


func _build_mill_compound() -> void:
	var section: Dictionary = _section_by_id.dungeon_mill
	var limit: Rect2i = (section.grid_bounds as Rect2i).grow(-2)
	var shape := PackedVector2Array()
	var caisson := PackedVector2Array()
	# Small seeded shoulder variation keeps the inlet, wheel, banks and
	# branches readable. Never rotate them back into a symmetric grid.
	var shoulder := float(_variant - 1)
	for p: Vector2 in MILL_MAIN:
		shape.append(_mill_point(p + Vector2(smoothstep(216, 231, p.x) * shoulder, sin(p.x * 0.28) * shoulder)))
	for p: Vector2 in MILL_CAISSON:
		caisson.append(_mill_point(p + Vector2(shoulder * 0.75, sin(p.y * 0.22) * shoulder * 0.55)))
	for y in range(limit.position.y,limit.end.y):
		for x in range(limit.position.x,limit.end.x):
			var pt := Vector2i(x,y)
			if not Geometry2D.is_point_in_polygon(Vector2(pt), shape):
				continue
			var is_caisson := Geometry2D.is_point_in_polygon(Vector2(pt), caisson)
			_hard[_offset(pt)] = int(is_caisson)
			_open[_offset(pt)] = int(not is_caisson)
	for channel: Array in MILL_WALK_PIECES:
		_carve_mill_channel(channel[0], channel[1], limit)
	_terrain_marks.append({"kind":"mill_caisson", "label":"废水磨坊实心筒仓",
		"center":_world(Vector2i(_mill_point(Vector2(206,47)))),"bounds":Rect2(_mill_point(Vector2(195,32))*CELL,(_mill_point(Vector2(219,61))-_mill_point(Vector2(195,32)))*CELL)})
	var specs: Array = DUNGEON_AREAS.dungeon_mill
	var anchors: Array[Vector2i] = []
	var regional_cells: Array[Array] = []
	for spec: Array in specs:
		var assigned: Array[Vector2i] = []
		regional_cells.append(assigned)
		anchors.append(Vector2i(_mill_point(Vector2(spec[4])).round()))
		# Preserve the old RNG consumption so that reworking the mill cannot
		# shuffle unrelated dungeons or any boss room for the same seed.
		_rng.randi_range(-2,2)
		_rng.randi_range(-2,2)
		_rng.randi()
	for i in 11:
		_rng.randi_range(0,900)
	for y in range(limit.position.y,limit.end.y):
		for x in range(limit.position.x,limit.end.x):
			var pt := Vector2i(x,y)
			if _open[_offset(pt)] == 0:
				continue
			var chosen := 0
			var best := INF
			for i in anchors.size():
				var d := pt.distance_squared_to(anchors[i])
				if d < best:
					chosen = i
					best = d
			regional_cells[chosen].append(pt)
	for i in specs.size():
		var spec: Array = specs[i]
		var cells: Array[Vector2i] = regional_cells[i]
		var pivot := _nearest_open(anchors[i],cells,1)
		var cover := Rect2i(pivot,Vector2i.ONE)
		for c: Vector2i in cells:
			cover = cover.expand(c)
			_owners[_offset(c)] = _areas.size()+1
		var rect := Rect2(Vector2(cover.position)*CELL,(Vector2(cover.size)+Vector2.ONE)*CELL)
		var area := {"id":spec[0],"label":spec[1],"kind":spec[2],"module":spec[3],"rect":rect,
			"center":_world(pivot),"section":section.id,"cells":cells,"sockets":{}}
		_areas.append(area)
		_area_by_id[spec[0]] = area
		section.areas.append(spec[0])
		var entrances: Array[Vector2] = []
		_landmarks.append({"id":spec[0],"area":spec[0],"label":spec[1],"kind":spec[2],"module":spec[3],
			"section":section.id,"center":area.center,"bounds":rect,"radius":minf(rect.size.x,rect.size.y)*0.5,
			"entrances":entrances,"cells":cells,"surface":false,"mirror":false})
	# Areas above are semantic surfaces of one authored floor. Recover
	# route centerlines through the actual shape rather than drilling extra
	# passages through the caisson just to connect each pair of area IDs.
	var nav := AStarGrid2D.new()
	nav.region = limit
	nav.cell_size = Vector2.ONE * CELL
	nav.offset = Vector2.ONE * CELL * 0.5
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	nav.update()
	for y in range(limit.position.y,limit.end.y):
		for x in range(limit.position.x,limit.end.x):
			var cell := Vector2i(x,y)
			nav.set_point_solid(cell, not _cell_has_clearance(cell,1))
	for link: Array in MILL_ROUTES:
		_record_mill_route(nav,link)


func _carve_mill_channel(points: Array, radii: Array, limit: Rect2i) -> void:
	for i in range(1,points.size()):
		var a := _mill_point(Vector2(points[i-1]))
		var b := _mill_point(Vector2(points[i]))
		var steps := maxi(1,ceili(a.distance_to(b)*1.6))
		for j in range(steps+1):
			var weight := float(j)/float(steps)
			_carve_disc(Vector2i(a.lerp(b,weight).round()),_mill_radius(lerpf(radii[i-1],radii[i],weight)),limit)


func _record_mill_route(nav: AStarGrid2D, link: Array) -> void:
	var a: Dictionary = _area_by_id[link[0]]
	var b: Dictionary = _area_by_id[link[1]]
	var points := find_path(nav,a.center,b.center)
	if points.is_empty():
		push_error("Disconnected mill bank: %s -> %s [%d]" % [a.id,b.id,_seed])
		return
	var widths := PackedFloat32Array()
	var box := Rect2(points[0],Vector2.ZERO)
	for i in points.size():
		var tangent := Vector2i((points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).sign())
		var cell := _grid_at(points[i])
		var normal := Vector2i(-tangent.y,tangent.x)
		var width := CELL
		for sign_ in [-1,1]:
			for offset in range(1,8):
				var p: Vector2i = cell+normal*offset*int(sign_)
				if not _valid_cell(p) or _open[_offset(p)] == 0:
					break
				width += CELL
		widths.append(width)
		box = box.expand(points[i])
	_paths.append({"a":a.id,"b":b.id,"section":a.section,"kind":link[2],
		"rect":box.grow(CELL*2.0),"points":points,"widths":widths})
	_landmark_opening(a.id,points[0].lerp(points[mini(3,points.size()-1)],0.9))
	_landmark_opening(b.id,points[-1].lerp(points[maxi(points.size()-4,0)],0.9))


func _add_terrain(spec: Array) -> void:
	var center: Vector2 = spec[2]
	center += Vector2(_rng.randi_range(-2, 2), _rng.randi_range(-3, 3))
	var half: Vector2 = spec[3]
	for y in range(floori(center.y - half.y * 1.3), ceili(center.y + half.y * 1.3)):
		for x in range(floori(center.x - half.x * 1.3), ceili(center.x + half.x * 1.3)):
			var p := Vector2(x,y)
			var noise := _noise.get_noise_2d(p.x * 2.0, p.y * 2.0)
			if ((p - center) / half).length_squared() < 1.0 + noise * 0.48:
				_hard[_offset(Vector2i(x,y))] = 1
	_terrain_marks.append({"label": spec[0],"kind": spec[1],"center": _world(Vector2i(center)),
		"bounds": Rect2((center - half) * CELL, half * CELL * 2.0)})


func _add_landmark(section_id: String, spec: Array, surface: bool) -> void:
	var key: String = spec[0]
	var section: Dictionary = _section_by_id[section_id]
	var limit: Rect2i = section.grid_bounds
	var template: String = spec[3]
	var size: Vector2i = spec[5]
	var ideal: Vector2i = spec[4]
	var shift := Vector2i(_rng.randi_range(-2, 2), _rng.randi_range(-2, 2))
	if section.kind == "arena":
		shift = Vector2i.ZERO
	var origin := ideal + shift
	var sign_x := -1.0 if (_rng.randi() & 1) != 0 else 1.0
	var cells: Array[Vector2i] = []
	var footprint := Rect2i(origin, Vector2i.ONE)
	var rings: Array = []
	var socket_map := {}
	for outline: Array in OUTLINES[template]:
		rings.append(PackedVector2Array(outline))
	for y in range(origin.y - size.y, origin.y + size.y + 1):
		for x in range(origin.x - size.x, origin.x + size.x + 1):
			var pt := Vector2i(x,y)
			if not limit.grow(-2).has_point(pt):
				continue
			var local := Vector2(pt - origin) / Vector2(size)
			local.x *= sign_x
			var inside := false
			for ring: PackedVector2Array in rings:
				inside = inside or Geometry2D.is_point_in_polygon(local, ring)
			if not inside:
				continue
			for hole: Array in HOLES.get(template, []):
				var hcenter: Vector2 = hole[0]
				var half: Vector2 = hole[1]
				if ((local - hcenter) / half).length_squared() < 1.0:
					inside = false
					_hard[_offset(pt)] = 1
					break
			if not inside:
				continue
			# Handcrafted ground takes precedence over the natural cliff mask.
			_hard[_offset(pt)] = 0
			_open[_offset(pt)] = 1
			_owners[_offset(pt)] = _areas.size() + 1
			cells.append(pt)
			footprint = footprint.expand(pt)
	for direction: Vector2i in DIRECTIONS:
		var best := origin
		var top := -INF
		var axis := Vector2(direction)
		for p: Vector2i in cells:
			var delta := Vector2(p - origin)
			# Start the route slightly inside the authored shape. A single
			# optimistic edge cell can be clear but not pass a foot collider.
			var score := delta.dot(axis) - absf(delta.cross(axis)) * 0.95
			if not _cell_has_clearance(p, 1):
				score -= 100.0
			if score > top:
				top = score
				best = p
		socket_map[direction] = best
	var pivot := _nearest_open(origin, cells, 1)
	var rect := Rect2(Vector2(footprint.position) * CELL, (Vector2(footprint.size) + Vector2.ONE) * CELL)
	var area := {"id": key, "label": spec[1], "kind": spec[2], "module": template, "rect": rect,
		"center": _world(pivot), "section": section_id, "cells": cells, "sockets": socket_map}
	_areas.append(area)
	_area_by_id[key] = area
	section.areas.append(key)
	var entrances: Array[Vector2] = []
	_landmarks.append({"id": key,"area": key,"label": spec[1],"module": template,"section": section_id,
		"kind": spec[2],"center": area.center,"bounds": rect, "radius": minf(rect.size.x,rect.size.y) * 0.5,
		"entrances": entrances, "cells": cells, "surface": surface, "mirror": sign_x < 0.0})


func _connect(section_id: String, edge_a: String, edge_b: String, kind: String, dungeon: bool) -> void:
	var a: Dictionary = _area_by_id[edge_a]
	var b: Dictionary = _area_by_id[edge_b]
	var ab := _grid_at(b.center) - _grid_at(a.center)
	var cardinal := Vector2i(signi(ab.x),0) if absi(ab.x) >= absi(ab.y) else Vector2i(0,signi(ab.y))
	var start: Vector2i = a.sockets[cardinal]
	var finish: Vector2i = b.sockets[-cardinal]
	var nav := AStarGrid2D.new()
	nav.region = (_section_by_id[section_id].grid_bounds as Rect2i).grow(-2)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	var start_owner := _owners[_offset(start)]
	var finish_owner := _owners[_offset(finish)]
	var lane_seed := float(_rng.randi_range(0, 900))
	# Cost field creates changing curves even when doors and endpoints are the
	# same. Solid holes/cliffs stay solid; reserved footprints avoid shortcuts
	# through unrelated landmarks except when a fallback is needed.
	_apply_route_costs(nav, start_owner, finish_owner, lane_seed, true)
	nav.set_point_solid(start, false)
	nav.set_point_solid(finish, false)
	var ids := nav.get_id_path(start, finish)
	if ids.is_empty():
		_apply_route_costs(nav, start_owner, finish_owner, lane_seed, false)
		nav.set_point_solid(start, false)
		nav.set_point_solid(finish, false)
		ids = nav.get_id_path(start, finish)
	if ids.is_empty():
		push_error("Unroutable authored link: %s -> %s [%d]" % [edge_a, edge_b, _seed])
		return
	var points := PackedVector2Array()
	var widths := PackedFloat32Array()
	var width := _road_width(kind, dungeon)
	var box := Rect2(_world(start), Vector2.ZERO)
	for i in ids.size():
		var id := ids[i]
		var variation := _noise.get_noise_2d(float(i) * 2.9 + lane_seed, float(ids.size()))
		var pulse := sin(float(i) * 0.43 + lane_seed) * (0.26 if dungeon else 0.67)
		var radius := width * 0.5 + variation * (1.12 if dungeon else 2.05) + pulse
		if not dungeon and (i % 21) in [9,10,11,12]:
			radius += 1.3 # pockets where a pack can fan out, not a constant tube.
		radius = maxf(radius, 2.45)
		_carve_disc(id, radius, nav.region)
		var point := _world(id)
		points.append(point)
		widths.append(radius * 2.0 * CELL)
		box = box.expand(point)
	_paths.append({"a": edge_a, "b": edge_b, "section": section_id, "kind": kind,
		"rect": box.grow(width * CELL * 0.5), "points": points, "widths": widths})
	_landmark_opening(edge_a, points[0])
	_landmark_opening(edge_b, points[-1])


func _apply_route_costs(nav: AStarGrid2D, a: int, b: int, lane_seed: float, respect_landmarks: bool) -> void:
	var region := nav.region
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var p := Vector2i(x,y)
			var index := _offset(p)
			var ownership := _owners[index]
			var blocked := _blocked_route_cell(p) or (respect_landmarks and ownership != 0 and ownership not in [a,b])
			nav.set_point_solid(p, blocked)
			if blocked:
				continue
			var roll := _noise.get_noise_2d(float(x) * 1.25 + lane_seed, float(y) * 1.25 - lane_seed * 0.6)
			var travel := maxf(0.58 + (0.60 + roll) * 1.33, 0.38)
			# Small preference for fresh lanes, while allowing physically
			# coherent road junctions where detouring is worse.
			if _open[index] != 0 and ownership == 0:
				travel += 0.33
			nav.set_point_weight_scale(p, travel)


func _blocked_route_cell(p: Vector2i) -> bool:
	if _hard[_offset(p)] != 0:
		return true
	for direction: Vector2i in DIRECTIONS:
		if _hard[_offset(p + direction)] != 0:
			return true
	return false


func _carve_disc(at: Vector2i, radius: float, limit: Rect2i) -> void:
	var extent := ceili(radius)
	var r2 := radius * radius
	for y in range(-extent, extent + 1):
		for x in range(-extent, extent + 1):
			var offset := Vector2i(x,y)
			var pt := at + offset
			if offset.length_squared() <= r2 and limit.has_point(pt) and _hard[_offset(pt)] == 0:
				_open[_offset(pt)] = 1


func _add_gate_pair(id: String, a: String, b: String, kind_a: String, kind_b: String,
		label_a: String, label_b: String, direction_a: Vector2, direction_b: Vector2) -> void:
	var gate_a := _gate_points(a, direction_a)
	var gate_b := _gate_points(b, direction_b)
	var reverse := "return_" + id.trim_prefix("boss_") if kind_a == "boss" else "reverse_" + id
	var gate := {"id": id,"area": a,"target": b,"label": label_a,"kind": kind_a,
		"position": gate_a[0],"pair_id": reverse,"arrival": gate_b[1]}
	var other := {"id": reverse,"area": b,"target": a,"label": label_b,"kind": kind_b,
		"position": gate_b[0],"pair_id": id,"arrival": gate_a[1]}
	_gates.append(gate)
	_gates.append(other)
	_landmark_opening(a, gate_a[0])
	_landmark_opening(b, gate_b[0])


func _gate_points(area_id: String, direction: Vector2) -> Array[Vector2]:
	var area: Dictionary = _area_by_id[area_id]
	var center := _grid_at(area.center)
	var cells: Array[Vector2i] = area.cells
	var door := _nearest_open(center + Vector2i(direction * 5.5), cells, 1)
	var fall := _nearest_open(center - Vector2i(direction * 2.7), cells, 1)
	if area.kind == "arena":
		fall = _nearest_open(center + Vector2i(-5,2), cells, 1)
	elif door.distance_squared_to(fall) < 16:
		fall = _nearest_open(center + Vector2i(-direction.y,direction.x) * 4, cells, 1)
	return [_world(door), _world(fall)]


func _add_elite(id: String, area_id: String, kind: String) -> void:
	var a: Dictionary = _area_by_id[area_id]
	var p := _nearest_open(_grid_at(a.center) + Vector2i(2,2), a.cells, 1)
	_elites.append({"id": id,"area": area_id,"position": _world(p),"kind": kind,"section": a.section})


func _landmark_opening(id: String, p: Vector2) -> void:
	for l: Dictionary in _landmarks:
		if l.id == id:
			l.entrances.append(p)
			return


func _nearest_open(target: Vector2i, cells: Array[Vector2i], clearance: int) -> Vector2i:
	var selected := target
	var best := INF
	for cell: Vector2i in cells:
		var d := target.distance_squared_to(cell)
		if d < best and _cell_has_clearance(cell, clearance):
			best = d
			selected = cell
	if best != INF:
		return selected
	for cell: Vector2i in cells:
		var d := target.distance_squared_to(cell)
		if d < best:
			best = d
			selected = cell
	return selected


func _cell_has_clearance(p: Vector2i, radius: int) -> bool:
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			var at := p + Vector2i(x,y)
			if not _valid_cell(at) or _open[_offset(at)] == 0:
				return false
	return true


func _discard_isolated_pockets() -> void:
	# A diagonal stroke around a cliff or polygon corner can leave single
	# walkable cells with no cardinal approach. Remove those slivers rather
	# than drawing inaccessible ground that can swallow a spawn or drop.
	var seen := PackedByteArray()
	seen.resize(_open.size())
	for section: Dictionary in _sections:
		var limit: Rect2i = section.grid_bounds
		var first: Dictionary = _area_by_id[section.areas.front()]
		var start := _grid_at(first.center)
		var stack: Array[Vector2i] = [start]
		seen[_offset(start)] = 1
		while not stack.is_empty():
			var at: Vector2i = stack.pop_back()
			for direction: Vector2i in DIRECTIONS:
				var next := at + direction
				if not limit.has_point(next):
					continue
				var index := _offset(next)
				if seen[index] == 0 and _open[index] != 0:
					seen[index] = 1
					stack.append(next)
	for i in seen.size():
		if seen[i] == 0:
			_open[i] = 0
	for area: Dictionary in _areas:
		var cells: Array[Vector2i] = area.cells
		for i in range(cells.size() - 1, -1, -1):
			if seen[_offset(cells[i])] == 0:
				cells.remove_at(i)


func _floor_rectangles() -> Array[Rect2]:
	# Vertically coalesce row runs of identical width. The output has no holes
	# or overlap and never treats an area's rectangular envelope as walkable.
	var active := {}
	var result: Array[Rect2] = []
	var dimensions := _map_size()
	for y in dimensions.y:
		var next := {}
		var x := 0
		while x < dimensions.x:
			if _open[_offset(Vector2i(x,y))] == 0:
				x += 1
				continue
			var begin := x
			while x < dimensions.x and _open[_offset(Vector2i(x,y))] != 0:
				x += 1
			var run := Vector2i(begin, x - begin)
			var rect: Rect2 = active.get(run, Rect2(float(begin) * CELL,float(y) * CELL,float(run.y) * CELL,0))
			rect.size.y += CELL
			next[run] = rect
		for run: Vector2i in active:
			if not next.has(run):
				result.append(active[run])
		active = next
	for rect: Rect2 in active.values():
		result.append(rect)
	return result


func _valid_cell(p: Vector2i) -> bool:
	var dimensions := _map_size()
	return p.x >= 0 and p.y >= 0 and p.x < dimensions.x and p.y < dimensions.y


func _offset(p: Vector2i) -> int:
	return p.y * _map_size().x + p.x


static func _grid_at(p: Vector2) -> Vector2i:
	return Vector2i((p / CELL).floor())


static func _world(p: Vector2i) -> Vector2:
	return (Vector2(p) + Vector2(0.5,0.5)) * CELL


static func point_walkable(data: Dictionary, at: Vector2, clearance := 0.0) -> bool:
	if not at.is_finite() or not _at_grid(data.grid, at):
		return false
	if clearance <= 0.0:
		return true
	for i in 8:
		if not _at_grid(data.grid, at + Vector2.from_angle(i * TAU / 8.0) * clearance):
			return false
	return true


static func _at_grid(grid: Dictionary, at: Vector2) -> bool:
	var p := Vector2i((at / float(grid.cell_size)).floor())
	var size: Vector2i = grid.size
	return p.x >= 0 and p.y >= 0 and p.x < size.x and p.y < size.y and grid.open[p.y * size.x + p.x] != 0


static func build_navigation(data: Dictionary) -> AStarGrid2D:
	var nav := AStarGrid2D.new()
	var grid: Dictionary = data.grid
	var cell := float(grid.cell_size)
	nav.region = Rect2i(Vector2i.ZERO, grid.size)
	nav.cell_size = Vector2.ONE * cell
	nav.offset = Vector2.ONE * cell * 0.5
	# With 24 px samples even an open cell can be only 12 px off a wall.
	# Vertex clearance and cardinal links together guarantee a clear
	# segment for the real foot circle, not merely connected cell indices.
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	nav.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	nav.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	nav.update()
	for y in nav.region.size.y:
		for x in nav.region.size.x:
			var p := Vector2i(x,y)
			var open: bool = grid.open[y * nav.region.size.x + x] != 0
			var safe := open and point_walkable(data, nav.get_point_position(p), NAV_CLEARANCE)
			nav.set_point_solid(p, not safe)
	return nav


static func find_path(nav: AStarGrid2D, from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := _route_cell(nav,from)
	var b := _route_cell(nav,to)
	if a.x < 0 or b.x < 0:
		return PackedVector2Array()
	return nav.get_point_path(a,b)


static func _route_cell(nav: AStarGrid2D, world: Vector2) -> Vector2i:
	var pivot := Vector2i(((world - nav.offset) / nav.cell_size).round())
	var winner := Vector2i(-1,-1)
	var nearest := INF
	for y in range(-1,2):
		for x in range(-1,2):
			var p := pivot + Vector2i(x,y)
			if nav.is_in_boundsv(p) and not nav.is_point_solid(p):
				var d := world.distance_squared_to(nav.get_point_position(p))
				if d < nearest:
					nearest = d
					winner = p
	# Generation and ordinary route queries retain the original 3x3
	# selection. Only a live field with a displaced endpoint can extend it.
	if winner.x < 0 and nav.has_meta(&"arch_approach"):
		var recover: Callable = nav.get_meta(&"arch_approach")
		if recover.is_valid():
			return recover.call(world, pivot)
	return winner

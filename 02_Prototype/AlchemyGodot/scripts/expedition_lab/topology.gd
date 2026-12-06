extends RefCounted
## Curated, seeded expedition layouts. The rectangle union is the physical
## floor; gates add logical transitions, never physical routes to arenas.

const BOUNDS := Rect2(0, 0, 3600, 2700)
const GRID_CELL := 40.0
const ROUTE_CLEARANCE := 13.0
const AREA_ORDER := ["entry", "fork", "ridge", "orchard", "camp", "marsh", "bridge", "ruins"]
const AREA_SPECS := {
	"entry": ["雾门驿道", "entry", Vector2(440, 470), Vector2(620, 520)],
	"fork": ["巨树岔口", "hub", Vector2(1330, 470), Vector2(700, 550)],
	"ridge": ["背风山径", "field", Vector2(2240, 470), Vector2(590, 480)],
	"orchard": ["荒果园", "field", Vector2(3110, 470), Vector2(690, 590)],
	"camp": ["伐木人营地", "field", Vector2(440, 1350), Vector2(660, 550)],
	"marsh": ["浅水河滩", "field", Vector2(1330, 1350), Vector2(720, 600)],
	"bridge": ["旧桥渡口", "hub", Vector2(2240, 1350), Vector2(650, 520)],
	"ruins": ["断墙广场", "field", Vector2(3110, 1350), Vector2(710, 600)],
}
const ARENA_SPECS := [
	["arena_mill", "废水磨坊 · 首领场", Vector2(600, 2300), Vector2(730, 510)],
	["arena_crypt", "沉陷墓室 · 首领场", Vector2(1800, 2300), Vector2(700, 480)],
	["arena_hall", "腐化旧厅 · 首领场", Vector2(3000, 2300), Vector2(765, 545)],
]
# Branches and loops differ by graph, not translations or recolors.
const VARIANTS := [
	{
		"label": "林河双环",
		"links": [
			["entry", "fork", "trail"], ["fork", "ridge", "pass"], ["ridge", "orchard", "trail"],
			["orchard", "ruins", "trail"], ["ruins", "bridge", "causeway"], ["bridge", "marsh", "wide"],
			["marsh", "camp", "wide"], ["camp", "entry", "trail"], ["fork", "marsh", "trail"],
			["ridge", "bridge", "pass"],
		],
		"gate_areas": ["camp", "orchard", "ruins"],
		"elite_areas": ["fork", "marsh", "bridge"],
	},
	{
		"label": "断桥辐射",
		"links": [
			["entry", "camp", "trail"], ["camp", "marsh", "wide"], ["marsh", "fork", "pass"],
			["fork", "ridge", "trail"], ["ridge", "bridge", "pass"], ["bridge", "marsh", "causeway"],
			["bridge", "ruins", "trail"], ["ruins", "orchard", "wide"],
		],
		"gate_areas": ["ridge", "orchard", "ruins"],
		"elite_areas": ["camp", "fork", "bridge"],
	},
	{
		"label": "上下两岛",
		"links": [
			["entry", "fork", "trail"], ["fork", "marsh", "wide"], ["marsh", "camp", "wide"],
			["camp", "entry", "pass"], ["marsh", "bridge", "causeway"],
			["bridge", "ridge", "pass"], ["ridge", "orchard", "trail"],
			["orchard", "ruins", "wide"], ["ruins", "bridge", "trail"],
		],
		"gate_areas": ["camp", "ridge", "ruins"],
		"elite_areas": ["marsh", "orchard", "bridge"],
	},
]
const ROAD_WIDTHS := {"pass": 128.0, "trail": 166.0, "causeway": 195.0, "wide": 225.0}
const GATE_IDS := ["mill", "crypt", "hall"]
const ELITE_ROLES := ["ambush", "bulwark", "caster"]


static func generate(seed: int) -> Dictionary:
	var recipe: Dictionary = VARIANTS[posmod(seed, VARIANTS.size())]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var areas: Array[Dictionary] = []
	var roads: Array[Dictionary] = []
	var gates: Array[Dictionary] = []
	var elites: Array[Dictionary] = []
	var area_index: Dictionary = {}
	var walkable: Array[Rect2] = []
	var obstacles: Array[Rect2] = []
	for id: String in AREA_ORDER:
		var spec: Array = AREA_SPECS[id]
		var center := Vector2(spec[2]) + Vector2(rng.randi_range(-17, 17), rng.randi_range(-18, 18))
		var size := Vector2(spec[3]) + Vector2(rng.randi_range(-24, 24), rng.randi_range(-16, 16))
		_add_area(areas, area_index, walkable, id, spec[0], spec[1], center, size)
	for spec: Array in ARENA_SPECS:
		_add_area(areas, area_index, walkable, spec[0], spec[1], "arena", spec[2], spec[3])
	for spec: Array in recipe.links:
		var a: Rect2 = area_index[spec[0]].rect
		var b: Rect2 = area_index[spec[1]].rect
		var width := float(ROAD_WIDTHS[spec[2]]) + rng.randi_range(-7, 7)
		var rect := _road_rect(a, b, width)
		roads.append({"a": spec[0], "b": spec[1], "rect": rect, "kind": spec[2]})
		walkable.append(rect)
	# Interior cover skirts the core crossings, gate alcoves, and elite anchors.
	for id: String in ["fork", "ridge", "orchard", "camp", "marsh", "bridge", "ruins"]:
		var center: Vector2 = area_index[id].center
		var side := -1.0 if (rng.randi() & 1) == 0 else 1.0
		var offset := Vector2(side * 165.0, -162.0)
		obstacles.append(Rect2(center + offset - Vector2(45, 23), Vector2(90, 46)))
		if id in ["orchard", "ruins", "marsh"]:
			obstacles.append(Rect2(center + Vector2(-side * 194.0, 118.0) - Vector2(38, 25), Vector2(76, 50)))
	for i in GATE_IDS.size():
		var id: String = GATE_IDS[i]
		var area_id: String = recipe.gate_areas[i]
		var target_id := "arena_" + id
		var source: Dictionary = area_index[area_id]
		var target: Dictionary = area_index[target_id]
		var entry_at: Vector2 = source.center + Vector2(0, -128)
		var reverse_at: Vector2 = target.center + Vector2(0, 142)
		gates.append({
			"id": "boss_" + id, "area": area_id, "target": target_id,
			"label": target.label, "kind": "boss", "position": entry_at,
			"pair_id": "return_" + id, "arrival": target.center + Vector2(-126, 83),
		})
		gates.append({
			"id": "return_" + id, "area": target_id, "target": area_id,
			"label": "返回" + String(source.label), "kind": "return", "position": reverse_at,
			"pair_id": "boss_" + id, "arrival": entry_at + Vector2(0, 112),
		})
	for i in ELITE_ROLES.size():
		var id: String = recipe.elite_areas[i]
		var center: Vector2 = area_index[id].center
		elites.append({"id": "elite_" + ELITE_ROLES[i], "area": id,
			"position": center + Vector2(0, 70), "kind": ELITE_ROLES[i]})
	return {
		"seed": seed, "variant": recipe.label, "areas": areas, "roads": roads,
		"gates": gates, "elites": elites, "start": Vector2(area_index.entry.center),
		"bounds": BOUNDS, "walkable": walkable, "obstacles": obstacles,
	}


static func _add_area(areas: Array[Dictionary], index: Dictionary, walkable: Array[Rect2],
		id: String, label: String, kind: String, center: Vector2, size: Vector2) -> void:
	var rect := Rect2(center - size * 0.5, size)
	var item := {"id": id, "label": label, "kind": kind, "rect": rect, "center": center}
	areas.append(item)
	index[id] = item
	walkable.append(rect)


static func _road_rect(a: Rect2, b: Rect2, width: float) -> Rect2:
	var middle := (a.get_center() + b.get_center()) * 0.5
	# Each route overlaps both destinations by 72 px. That makes the floor
	# continuous even after sampling route clearance on the coarse nav grid.
	if absf(a.get_center().x - b.get_center().x) > absf(a.get_center().y - b.get_center().y):
		var left := a if a.position.x < b.position.x else b
		var right := b if a.position.x < b.position.x else a
		var from_x := left.end.x - 72.0
		return Rect2(from_x, middle.y - width * 0.5, right.position.x + 72.0 - from_x, width)
	var top := a if a.position.y < b.position.y else b
	var bottom := b if a.position.y < b.position.y else a
	var from_y := top.end.y - 72.0
	return Rect2(middle.x - width * 0.5, from_y, width, bottom.position.y + 72.0 - from_y)


static func point_walkable(data: Dictionary, at: Vector2, clearance := 0.0) -> bool:
	if clearance <= 0.0:
		return _inside_floor(data, at)
	for offset: Vector2 in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN,
			Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		if not _inside_floor(data, at + offset * clearance):
			return false
	return true


static func _inside_floor(data: Dictionary, at: Vector2) -> bool:
	for obstacle: Rect2 in data.obstacles:
		if obstacle.has_point(at):
			return false
	for floor: Rect2 in data.walkable:
		if floor.has_point(at):
			return true
	return false


static func build_navigation(data: Dictionary) -> AStarGrid2D:
	var nav := AStarGrid2D.new()
	var bounds: Rect2 = data.bounds
	nav.region = Rect2i(Vector2i.ZERO, Vector2i(ceilf(bounds.size.x / GRID_CELL), ceilf(bounds.size.y / GRID_CELL)))
	nav.cell_size = Vector2.ONE * GRID_CELL
	nav.offset = bounds.position + Vector2.ONE * GRID_CELL * 0.5
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	nav.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	nav.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	nav.update()
	for y in nav.region.size.y:
		for x in nav.region.size.x:
			var cell := Vector2i(x, y)
			nav.set_point_solid(cell, not point_walkable(data, nav.get_point_position(cell), ROUTE_CLEARANCE))
	return nav


static func find_path(nav: AStarGrid2D, from: Vector2, to: Vector2) -> PackedVector2Array:
	var start := _route_cell(nav, from)
	var target := _route_cell(nav, to)
	if start.x < 0 or target.x < 0:
		return PackedVector2Array()
	return nav.get_point_path(start, target)


static func _route_cell(nav: AStarGrid2D, point: Vector2) -> Vector2i:
	var center := Vector2i(((point - nav.offset) / nav.cell_size).round())
	var best := Vector2i(-1, -1)
	var distance_sq := INF
	for y in range(-1, 2):
		for x in range(-1, 2):
			var candidate := center + Vector2i(x, y)
			if not nav.is_in_boundsv(candidate) or nav.is_point_solid(candidate):
				continue
			var d := point.distance_squared_to(nav.get_point_position(candidate))
			if d < distance_sq:
				best = candidate
				distance_sq = d
	return best

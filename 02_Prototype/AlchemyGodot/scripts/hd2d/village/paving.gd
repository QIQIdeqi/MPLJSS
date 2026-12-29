extends RefCounted
## Cut the surveyed lanes in plan, then fold them along the same contours as
## the meadow. The same code runs for the authored map and live layout edits.
## There is one top at every road junction, even on a bank or inside a loop.

const LIFT := 0.031
const COBBLES := ["MarketStreet", "WestMarketApproach", "WellStair", "GuardWalk", "MillStair", "GardenStair"]
const STEPS := ["WellStair", "MillStair", "GardenStair", "WestPilgrimWay"]
const TREAD := 0.245
const JOINT := 0.008
const CUT_LIMIT := 80.0
const WELD := .00005

var full
var paving: Array[Dictionary] = []
var occupied: Array[PackedVector2Array] = []


func build(owner: Node3D, banks: Array, grass: Material, dirt: Material, cobble: Material, stone: Material) -> void:
	full = owner
	for bank: PackedVector3Array in banks:
		_lay("BankLip", _stroke(full.ground_outline(bank), .14), cobble, .007, true)
	# Roads stop at the field edges. Keep the ploughed bed and its earth berm.
	for plot: Array in full.layout.farm:
		occupied.append(full.ground_outline(full.points(plot)))
	# Stone streets remain continuous across dirt paths. Cut the junction out
	# of each subsequent surface instead of imposing a draw order on materials.
	for paved in [true, false]:
		for road: Dictionary in full.layout.roads:
			if COBBLES.has(road.id) != paved:
				continue
			var line: PackedVector2Array = full.ground_outline(full.points(road.points))
			var stroke := _stroke(line, road.width)
			if road.id == "WestMarketApproach" or road.id == "WestPilgrimWay":
				stroke = _round_end(stroke, line, road.width)
			var pieces := _claim(stroke)
			_lay(road.id, pieces, cobble if paved else dirt, LIFT)
			if STEPS.has(road.id):
				_stairs(road.id, pieces, stone)
		for pad: Dictionary in full.layout.plazas:
			if (pad.surface == "cobble") != paved:
				continue
			var outline: PackedVector2Array = full.ground_outline(full.points(pad.points))
			var mat := cobble if paved else grass if pad.surface == "grass" else dirt
			_lay(pad.id, _claim([outline]), mat, LIFT)
	var corners := _junctions()
	for surface in paving:
		_finish(surface, corners)


func _claim(shapes: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var pieces := shapes
	for mask in occupied:
		pieces = _subtract(pieces, mask)
		if pieces.is_empty():
			break
	occupied.append_array(shapes)
	return pieces


static func _stroke(line: PackedVector2Array, width: float) -> Array[PackedVector2Array]:
	# Offsetting the whole polyline handles tight inside elbows and the
	# returning LowBankLoop without folding quads back across the centre.
	var loops := Geometry2D.offset_polyline(line, width * .5, Geometry2D.JOIN_SQUARE, Geometry2D.END_BUTT)
	var pieces: Array[PackedVector2Array] = []
	for loop in loops:
		if not Geometry2D.is_polygon_clockwise(loop):
			pieces.append(loop)
	for loop in loops:
		if Geometry2D.is_polygon_clockwise(loop):
			pieces = _subtract(pieces, loop)
	return pieces


static func _round_end(pieces: Array[PackedVector2Array], line: PackedVector2Array,
		width: float) -> Array[PackedVector2Array]:
	# A shallow fan terminates the bridge approach in the apothecary yard
	# and softens the end of the entry lane. The centreline remains in place.
	var head := line[0]
	var forward := head.direction_to(line[1])
	var right := forward.orthogonal()
	var cut := PackedVector2Array([head - (forward+right)*width])
	for i in range(-5, 6):
		var arc := PI * i / 10.0
		cut.append(head + width * (.52 * sin(arc) * right + .32 * (1.-cos(arc)) * forward))
	cut.append(head - (forward-right)*width)
	return _subtract(pieces, cut)


static func _bounds(poly: PackedVector2Array) -> Rect2:
	var box := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		box = box.expand(p)
	return box


static func _band(a: float, b: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-CUT_LIMIT, a), Vector2(CUT_LIMIT, a),
			Vector2(CUT_LIMIT, b), Vector2(-CUT_LIMIT, b)])


static func _subtract(pieces: Array[PackedVector2Array], mask: PackedVector2Array) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	var area := _bounds(mask)
	for piece in pieces:
		if not _bounds(piece).intersects(area):
			result.append(piece)
			continue
		var cuts := Geometry2D.clip_polygons(piece, mask)
		# A clip entirely inside its subject yields a hole. Open it along a
		# horizontal diameter so triangulation and the grass sampler agree.
		if cuts.any(Geometry2D.is_polygon_clockwise):
			var z := area.get_center().y
			for half in [_band(-CUT_LIMIT, z), _band(z, CUT_LIMIT)]:
				for part in Geometry2D.intersect_polygons(piece, half):
					result.append_array(Geometry2D.clip_polygons(part, mask))
		else:
			result.append_array(cuts)
	return result


func _lay(id: String, pieces: Array[PackedVector2Array], mat: Material, lift: float, bank := false) -> void:
	var cells: Array[PackedVector2Array] = []
	for i in range(1, full.grade_samples.size()):
		var band := _band(full.grade_samples[i-1][0], full.grade_samples[i][0])
		for piece in pieces:
			cells.append_array(Geometry2D.intersect_polygons(piece, band))
	if not cells.is_empty():
		paving.append({"id": id, "cells": cells, "mat": mat, "lift": lift, "bank": bank})


func _junctions() -> Dictionary:
	# Clipping terminates one road against the middle of another edge.
	# Share these T vertices (including the grade breaks) on BOTH sides.
	# Otherwise their sub-mm rounding error is visible in long triangles.
	var corners := {}
	for surface in paving:
		if surface.bank:
			continue
		for index in surface.cells.size():
			var cell := PackedVector2Array()
			for point: Vector2 in surface.cells[index]:
				var p := point.snapped(Vector2.ONE * WELD)
				var key := Vector2i(p.floor())
				if not corners.has(key):
					corners[key] = {}
				corners[key][p] = true
				if cell.is_empty() or cell[-1] != p:
					cell.append(p)
			if cell.size() > 1 and cell[0] == cell[-1]:
				cell.resize(cell.size()-1)
			surface.cells[index] = cell
	return corners


static func _stitch(cell: PackedVector2Array, corners: Dictionary) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for i in cell.size():
		var a := cell[i-1]
		var b := cell[i]
		var span := Rect2(a, Vector2.ZERO).expand(b).grow(.00025)
		var split := {}
		for y in range(floori(span.position.y), floori(span.end.y)+1):
			for x in range(floori(span.position.x), floori(span.end.x)+1):
				for p: Vector2 in corners.get(Vector2i(x,y), {}):
					if not span.has_point(p) or p.distance_squared_to(a) <= WELD*WELD or p.distance_squared_to(b) <= WELD*WELD:
						continue
					var q := Geometry2D.get_closest_point_to_segment(p, a, b)
					if q.distance_squared_to(p) < 0.00025 * 0.00025 and q != a and q != b:
						split[q.distance_squared_to(a)] = p
		polygon.append(a)
		if not split.is_empty():
			var distances := split.keys()
			distances.sort()
			for distance in distances:
				polygon.append(split[distance])
	return polygon


func _finish(surface: Dictionary, corners: Dictionary) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells: Array[PackedVector2Array] = []
	for cell: PackedVector2Array in surface.cells:
		if cell.size() < 3:
			continue
		var outline := cell if surface.bank else _stitch(cell, corners)
		if _top(tool, outline, surface.lift):
			cells.append(outline)
	if cells.is_empty():
		return
	var node: MeshInstance3D = full.add_mesh(surface.id, tool.commit(), surface.mat, false)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.set_meta("paving_cells", cells)
	node.set_meta("paving_lift", surface.lift)
	node.set_meta("paving_stone", surface.bank or COBBLES.has(surface.id) or surface.id in ["WellCourt", "DepartureCourt"])
	if not surface.bank:
		node.set_meta("high_gate_floor", true)


func _top(tool: SurfaceTool, cell: PackedVector2Array, lift: float, level := NAN) -> bool:
	var indices := Geometry2D.triangulate_polygon(cell)
	if indices.is_empty():
		push_error("Invalid village paving polygon " + str(cell))
		return false
	var vertices := PackedVector3Array()
	for p in cell:
		var y: float = full.height_at(p.y) + lift if is_nan(level) else level
		vertices.append(Vector3(p.x, y, p.y))
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i+1]]
		var c := vertices[indices[i+2]]
		if (c-a).cross(b-a).y > 0.:
			full.emit_triangle(tool, a, b, c)
		else:
			full.emit_triangle(tool, a, c, b)
	return true


func _stairs(id: String, pieces: Array[PackedVector2Array], stone: Material) -> void:
	# Each tread spans one contour interval. Its top clears the highest
	# corner and its risers end at the inclined road, including on turns.
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var treads: Array[PackedVector2Array] = []
	for i in range(1, full.grade_samples.size()):
		var a: Array = full.grade_samples[i-1]
		var b: Array = full.grade_samples[i]
		if is_equal_approx(a[1], b[1]):
			continue
		var count := ceili((b[0]-a[0]) / TREAD)
		for k in count:
			var start := lerpf(a[0], b[0], float(k)/count) + JOINT*.5
			var end := lerpf(a[0], b[0], float(k+1)/count) - JOINT*.5
			var band := _band(start, end)
			var h := maxf(full.height_at(start), full.height_at(end)) + LIFT + JOINT
			for piece in pieces:
				for cell in Geometry2D.intersect_polygons(piece, band):
					if not _top(tool, cell, LIFT, h):
						continue
					treads.append(cell)
					for j in cell.size():
						var p := Vector3(cell[j-1].x, h, cell[j-1].y)
						var q := Vector3(cell[j].x, h, cell[j].y)
						var r := Vector3(q.x, full.height_at(q.z)+LIFT, q.z)
						var s := Vector3(p.x, full.height_at(p.z)+LIFT, p.z)
						full.emit_triangle(tool, p, r, q)
						full.emit_triangle(tool, p, s, r)
	if not treads.is_empty():
		var node: MeshInstance3D = full.add_mesh(id+"Treads", tool.commit(), stone, false)
		node.set_meta("high_gate_floor", true)
		node.set_meta("tread_cells", treads)

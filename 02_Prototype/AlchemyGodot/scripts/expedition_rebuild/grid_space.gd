extends RefCounted
## An exact cell mask is the sole gameplay boundary. Physics bodies are a lossless
## rectangle decomposition of its complement; decoration never creates passage.
var grid: Dictionary
var cells: PackedByteArray
var dims := Vector2i.ZERO
var origin := Vector2.ZERO
var cell := 24.0

func setup(layout: Dictionary) -> void:
	grid = layout.grid
	cells = grid.open
	dims = grid.size
	cell = float(grid.cell_size)
	origin = grid.get("origin", Vector2.ZERO)

func point_cell(at: Vector2) -> Vector2i:
	# Subtract scalar components in double precision. Vector2 subtraction rounds
	# a point just west of x=0 (e.g. -3.5e-7) to exactly SPAN in its negative
	# chunk, creating an invisible wall at the middle of an open connector.
	var ix := floori((float(at.x) - float(origin.x)) / cell)
	var iy := floori((float(at.y) - float(origin.y)) / cell)
	if ix == dims.x and at.x < origin.x + cell * dims.x:
		ix -= 1
	if iy == dims.y and at.y < origin.y + cell * dims.y:
		iy -= 1
	return Vector2i(ix, iy)

func cell_center(c: Vector2i) -> Vector2:
	return origin + (Vector2(c) + Vector2(0.5, 0.5)) * cell

func is_open(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < dims.x and y < dims.y and cells[y * dims.x + x] != 0

func contains(at: Vector2) -> bool:
	if not at.is_finite():
		return false
	var p := point_cell(at)
	return is_open(p.x, p.y)

func clear_at(at: Vector2, radius: float = 0.0) -> bool:
	if not contains(at):
		return false
	if radius <= 0.01:
		return true
	# Exact circle/grid overlap, not 8 probe points around a player.
	var lo := point_cell(at - Vector2.ONE * radius)
	var hi := point_cell(at + Vector2.ONE * radius)
	if hi == lo:
		return true
	var square := radius * radius
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			if is_open(x,y):
				continue
			var p := origin + Vector2(x,y) * cell
			var q := at.clamp(p, p + Vector2.ONE * cell)
			if at.distance_squared_to(q) < square:
				return false
	return true

func clip(from: Vector2, to: Vector2, radius: float = 9.0) -> Vector2:
	var n := maxi(1, ceili(from.distance_to(to) / minf(3.0, cell * 0.15)))
	var prev := from
	for i in range(1, n + 1):
		var at := from.lerp(to, float(i) / n)
		if not clear_at(at, radius):
			return prev
		prev = at
	return to

func segment_clear(from: Vector2, to: Vector2, radius: float = 9.0) -> bool:
	# An entirely open box proves every point sample is open. Include the
	# actual last lerp (which can round past 'to' at a seam). A blocker in
	# the box is inconclusive: retain clip's spacing and last-good tolerance.
	if radius <= 0.01 and from.is_finite() and to.is_finite():
		var end := from.lerp(to, 1.0)
		if end.is_finite() and box_open(from.min(end), from.max(end)):
			return true
	return clip(from, to, radius).distance_squared_to(to) <= 0.1

func box_open(lo: Vector2, hi: Vector2) -> bool:
	# Same scalar operations as point_cell. Treat a rounded outer
	# boundary as inconclusive, so the exact point probes decide.
	var x0 := floori((lo.x - origin.x) / cell)
	var y0 := floori((lo.y - origin.y) / cell)
	var x1 := floori((hi.x - origin.x) / cell)
	var y1 := floori((hi.y - origin.y) / cell)
	if x0 < 0 or y0 < 0 or x1 >= dims.x or y1 >= dims.y:
		return false
	# Most local checks touch at most two columns and two rows.
	if x1 - x0 <= 1 and y1 - y0 <= 1:
		var top := y0 * dims.x
		var bottom := y1 * dims.x
		return cells[top + x0] != 0 and cells[bottom + x1] != 0 \
				and (top == bottom or x0 == x1 \
				or (cells[top + x1] != 0 and cells[bottom + x0] != 0))
	for y in range(y0, y1 + 1):
		var base := y * dims.x
		for x in range(x0, x1 + 1):
			if cells[base + x] == 0:
				return false
	return true

## Optional mask separates walk-only obstructions from walls. With no mask,
## preserve the original cell union used by pathfinding and older maps.
func solid_rectangles(include_border := true, gorge := PackedByteArray(), gorge_only := false) -> Array[Rect2]:
	var active: Dictionary = {}
	var out: Array[Rect2] = []
	var pad := 2 if include_border else 0
	for y in range(-pad,dims.y+pad):
		var next: Dictionary = {}
		var start := -3
		for x in range(-pad, dims.x+pad+1):
			var solid := x < dims.x + pad and not is_open(x,y)
			if solid and not gorge.is_empty():
				var over_void := x >= 0 and x < dims.x and y >= 0 and y < dims.y and gorge[y*dims.x+x] != 0
				solid = over_void == gorge_only
			if solid and start == -3:
				start = x
			elif not solid and start != -3:
				var key := Vector2i(start,x)
				var rect: Rect2 = active.get(key,Rect2(origin+Vector2(start,y)*cell,Vector2((x-start)*cell,0)))
				rect.size.y += cell
				next[key] = rect
				start = -3
		for key in active:
			if not next.has(key):
				out.append(active[key])
		active = next
	out.append_array(active.values())
	return out

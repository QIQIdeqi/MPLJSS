extends RefCounted
## Read-only guidance, derived from the actual village walk outline and holes.
## This does not move the player, change collisions or persist navigation state.
const CELL := 12
const MARGIN := 14.0 # Matches the Lilita Feet circle in scenes/lilita.tscn.
const REACH := 90.0
const STEP := 6.0
const PROBES := [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT,
	Vector2(0.7071, 0.7071), Vector2(-0.7071, 0.7071), Vector2(0.7071, -0.7071), Vector2(-0.7071, -0.7071)]
var _outer := PackedVector2Array()
var _holes: Array[PackedVector2Array] = []
var _grid: AStarGrid2D
var _from_cell := Vector2i(2147483647, 2147483647)
var _to_cell := Vector2i(2147483647, 2147483647)
var _path := PackedVector2Array()

func setup(boundaries: Node) -> void:
	_grid = null
	_outer.clear()
	_holes.clear()
	_path.clear()
	_from_cell = Vector2i(2147483647, 2147483647)
	_to_cell = _from_cell
	if boundaries == null:
		return
	for child in boundaries.get_children():
		if not child is CollisionPolygon2D or child.disabled:
			continue
		var outline := PackedVector2Array()
		for at: Vector2 in child.polygon:
			outline.append(child.to_global(at))
		if child.name == &"RoadAndRiverbank":
			_outer = outline
		elif outline.size() >= 3:
			_holes.append(outline)
	if _outer.size() < 3:
		return
	var bounds := Rect2(_outer[0], Vector2.ZERO)
	for at: Vector2 in _outer:
		bounds = bounds.expand(at)
	var start := Vector2i((bounds.position / CELL).floor())
	var end := Vector2i((bounds.end / CELL).ceil())
	_grid = AStarGrid2D.new()
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.region = Rect2i(start, end - start + Vector2i.ONE)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for yy in range(start.y, end.y + 1):
		for xx in range(start.x, end.x + 1):
			var id := Vector2i(xx, yy)
			_grid.set_point_solid(id, not _clear(_grid.get_point_position(id)))

func _walkable(at: Vector2) -> bool:
	if not Geometry2D.is_point_in_polygon(at, _outer):
		return false
	for hole: PackedVector2Array in _holes:
		if Geometry2D.is_point_in_polygon(at, hole):
			return false
	return true

func _clear(at: Vector2) -> bool:
	if not _walkable(at):
		return false
	for direction: Vector2 in PROBES:
		if not _walkable(at + direction * MARGIN):
			return false
	return true

func _visible_segment(from: Vector2, to: Vector2) -> bool:
	var count := maxi(1, ceili(from.distance_to(to) / STEP))
	for i in range(1, count + 1):
		if not _clear(from.lerp(to, float(i) / count)):
			return false
	return true

func _closest_cell(at: Vector2, needs_link: bool) -> Vector2i:
	var center := Vector2i((at / CELL).round())
	var best := Vector2i(2147483647, 2147483647)
	var squared := INF
	var lim := ceili(REACH / CELL)
	for yy in range(center.y - lim, center.y + lim + 1):
		for xx in range(center.x - lim, center.x + lim + 1):
			var id := Vector2i(xx, yy)
			if not _grid.is_in_boundsv(id) or _grid.is_point_solid(id):
				continue
			var at_cell := _grid.get_point_position(id)
			var cost := at.distance_squared_to(at_cell)
			if cost < squared and (not needs_link or _visible_segment(at, at_cell)):
				best = id
				squared = cost
	return best

## Vector2.INF: no safe route. Near the target the caller uses its actual
## interaction range rather than asking the player to stand on the NPC.
func next_waypoint(from: Vector2, to: Vector2) -> Vector2:
	if _grid == null or not from.is_finite() or not to.is_finite():
		return Vector2.INF
	if _visible_segment(from, to):
		return to
	var from_cell := _closest_cell(from, true)
	var to_cell := _closest_cell(to, false)
	if not _grid.is_in_boundsv(from_cell) or not _grid.is_in_boundsv(to_cell):
		return Vector2.INF
	if from_cell != _from_cell or to_cell != _to_cell:
		_from_cell = from_cell
		_to_cell = to_cell
		_path = _grid.get_point_path(from_cell, to_cell)
	var next := Vector2.INF
	for at: Vector2 in _path:
		if not _visible_segment(from, at):
			break
		if from.distance_squared_to(at) >= STEP * STEP:
			next = at
	return next

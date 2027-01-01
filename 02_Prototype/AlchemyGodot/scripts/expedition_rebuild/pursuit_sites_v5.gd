extends RefCounted
## Read-only planning for a whole pursuit wave. Never request or mount a chunk.
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const LANES := preload("res://scripts/expedition_rebuild/spawn_lanes_v5.gd")
const COUNT := preload("res://scripts/expedition_rebuild/pursuit_clock_v5.gd").COUNT
const SCREEN_PAD := 96.0
const SAFE_DISTANCE := 300.0
const SPACING := 44.0


# One projection context per synchronous sweep. Never reuse it across
# physics ticks, camera switches, viewport resizing or zoom changes.
class Sight:
	var world
	var camera: Camera3D
	var canvas: Transform2D
	var viewport: Rect2
	var certain := Rect2()
	var valid_view := false
	var hd: bool

	func _init(field, padding: float = 0.0) -> void:
		hd = is_instance_valid(field.hd_view)
		if hd:
			world = field.hd_view.world_view
			if is_instance_valid(world):
				camera = world.camera
				if not is_instance_valid(camera) or not camera.is_inside_tree():
					camera = null
		else:
			canvas = field.actors.get_global_transform_with_canvas()
		viewport = field.get_viewport_rect()
		valid_view = viewport.has_area()
		viewport = viewport.grow(padding)

	# A convex frustum contains the entire box if all eight corners
	# project inside. Include the full authored relief, not just the
	# hero's height. Near edges and close zoom use the original projection.
	func prepare_center(hero: Vector2) -> void:
		if not camera or not valid_view:
			return
		var inner := viewport.grow(-2.0)
		var half := Vector2(208.0, 96.0)
		var relief := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd").MAX_RELIEF_PX
		for sign_x in [-1, 1]:
			for sign_y in [-1, 1]:
				var foot: Vector3 = world.world_at(hero + half * Vector2(sign_x, sign_y))
				for up in [-1, 1]:
					foot.y = up * relief * world.UNITS_PER_PIXEL
					if camera.is_position_behind(foot) or not inner.has_point(camera.unproject_position(foot)):
						return
		certain = Rect2(hero - half, half * 2.0)

	func contains(at: Vector2) -> bool:
		var pixel: Vector2
		if hd:
			if not camera:
				return true # Unknown camera state is never safe for off-screen spawning.
			if certain.has_point(at):
				return true
			var surface: Vector3 = world.surface_at(at)
			if camera.is_position_behind(surface):
				return false
			pixel = camera.unproject_position(surface)
		else:
			pixel = canvas * at
		return not pixel.is_finite() or not valid_view or viewport.has_point(pixel)


static func on_screen(field, at: Vector2, padding: float = 0.0) -> bool:
	return Sight.new(field,padding).contains(at)


func choose(field, key: Vector2i, occupied: Array[Vector2]) -> Dictionary:
	var space: SPACE = field._chunk_space.get(key)
	var hero: Vector2 = field.player.position
	if not space or not space.contains(hero):
		return {}
	var chunk: Dictionary = field.chunks[key]
	var costs := _distances(space, space.point_cell(hero))
	var goal := _opening(field, key, hero, costs)
	if goal.is_empty():
		return {}
	var away: Vector2 = goal.exit.direction_to(hero)
	if away.is_zero_approx():
		away = -Vector2(goal.direction)
	var points: Array[Vector2] = []
	_collect(field, key, hero, away, costs, occupied, points)
	if points.size() < COUNT:
		for dir: Vector2i in chunk.seams:
			var neighbor := key + dir
			if not field._chunk_space.has(neighbor) or Vector2(dir).dot(away) <= 0.0:
				continue
			_collect(field, neighbor, hero, away, PackedInt32Array(), occupied, points, chunk.seams[dir])
			if points.size() == COUNT:
				break
	if points.size() != COUNT:
		return {}
	goal.points = points
	return goal


# The 8px chase grid has this exact mask and forbids diagonals. One flood
# prices every open doorway and every possible landing, including bends.
# 0 = unreachable, 1 = player's cell.
func _distances(space: SPACE, start: Vector2i) -> PackedInt32Array:
	var w := space.dims.x
	var cells := space.cells
	var costs := PackedInt32Array()
	var queue := PackedInt32Array()
	costs.resize(cells.size())
	queue.resize(cells.size())
	queue[0] = start.y * w + start.x
	costs[queue[0]] = 1
	if w == 1:
		return costs # Both vertical strides alias the old row-wrap guard.
	var tail := 1
	var count := cells.size()
	# Fixed cardinal neighbours in the original queue order. Avoid creating
	# a packed-array iterator and testing edge wrap four times per open cell.
	for head in count:
		if head == tail:
			break
		var index := queue[head]
		var cost := costs[index] + 1
		var next := index - w
		if next >= 0 and cells[next] != 0 and costs[next] == 0:
			costs[next] = cost
			queue[tail] = next
			tail += 1
		next = index + w
		if next < count and cells[next] != 0 and costs[next] == 0:
			costs[next] = cost
			queue[tail] = next
			tail += 1
		var column := index % w
		next = index - 1
		if column > 0 and cells[next] != 0 and costs[next] == 0:
			costs[next] = cost
			queue[tail] = next
			tail += 1
		next = index + 1
		if column + 1 < w and cells[next] != 0 and costs[next] == 0:
			costs[next] = cost
			queue[tail] = next
			tail += 1
	return costs


func _opening(field, key: Vector2i, hero: Vector2, costs: PackedInt32Array) -> Dictionary:
	var chunk: Dictionary = field.chunks[key]
	var space: SPACE = field._chunk_space[key]
	var nearest := INF
	var goal := {}
	for dir: Vector2i in chunk.seams:
		var seam: Dictionary = chunk.seams[dir]
		var other: SPACE = field._chunk_space.get(key + dir)
		var tangent := Vector2i(-dir.y, dir.x)
		var half := int(seam.width_cells) >> 1
		for offset in range(-half, half + 1):
			var tile: Vector2i = seam.cell + tangent * offset
			if not space.is_open(tile.x, tile.y):
				continue
			var cost := costs[tile.y * space.dims.x + tile.x]
			if cost == 0:
				continue
			var at := space.cell_center(tile) + Vector2(dir) * (space.cell * 0.5)
			if other and not other.contains(at + Vector2(dir) * (space.cell * 0.5)):
				continue
			if absi(offset) < half:
				at += Vector2(tangent) * clampf((hero - at).dot(Vector2(tangent)), -space.cell * 0.5, space.cell * 0.5)
			# Break equal grid distances by the actual distance to the aperture.
			var score := float(cost) + hero.distance_to(at) * 0.00001
			if score < nearest:
				nearest = score
				goal = {"exit":at, "direction":dir}
	return goal


func _collect(field, key: Vector2i, hero: Vector2, away: Vector2, costs: PackedInt32Array,
		occupied: Array[Vector2], points: Array[Vector2], crossing: Dictionary = {}) -> void:
	var sight := Sight.new(field, SCREEN_PAD)
	var space: SPACE = field._chunk_space[key]
	var lane := LANES.new()
	lane.setup(field.chunks[key], space, hero, away)
	# Keep the central escape lane, ramps, bridges and event sites clear.
	lane.axis = away
	lane.narrow = false
	var event = field.world_events
	if event and event.state in [event.State.ACTIVE, event.State.OFFERED]:
		lane.reserved.append(event.center)
		for target: Vector2 in event.targets:
			lane.reserved.append(target)
	# Two tiles between ranks. Sort cheaply before querying projection and
	# clearance. Prefer the closest ranks directly opposite the opening.
	var candidates: Array[Vector2] = []
	var w := space.dims.x
	var cells := space.cells
	var cell := space.cell
	var origin := space.origin
	var local := not costs.is_empty()
	var across := not crossing.is_empty()
	var axis := Vector2(key - field.chunk_at(hero))
	var to_edge: Vector2 = crossing.get("position", hero) - hero
	var half_width := (float(crossing.get("width_cells", 0)) * space.cell) * 0.5 - 10.0
	for y in range(1, space.dims.y - 1, 2):
		for x in range(1, w - 1, 2):
			var index := y * w + x
			if cells[index] == 0 or (local and costs[index] == 0):
				continue
			var offset := origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * cell - hero
			var distance := offset.length()
			if distance < SAFE_DISTANCE or offset.dot(away) < distance * 0.45:
				continue
			if across:
				# Reject rays intersecting the closed part of this boundary
				# before spending any cross-chunk collision checks.
				var hit := offset * (to_edge.dot(axis) / offset.dot(axis))
				if absf((hit - to_edge).cross(axis)) > half_width:
					continue
			var route := float(costs[index] - 1) * cell if local else distance
			var score := (route + distance) * 0.5 + absf(offset.cross(away)) * 1.5
			candidates.append(Vector2(score, index))
	candidates.sort()
	var clips_left := COUNT * 2
	for candidate in candidates:
		var index := int(candidate.y)
		var at := space.cell_center(Vector2i(index % w, floori(candidate.y / w)))
		if sight.contains(at) or not lane.allowed(at) or _crowded(at, occupied) or _crowded(at, points):
			continue
		# Across a chunk boundary AI only steers directly. Never rely on a
		# hypothetical shortcut across a wall in the adjacent map.
		if across:
			if clips_left == 0:
				return
			clips_left -= 1
			if not field._clip_line(at, hero, 10.0).is_equal_approx(hero):
				continue
		points.append(at)
		if points.size() == COUNT:
			return


func _crowded(at: Vector2, occupied: Array[Vector2]) -> bool:
	for other in occupied:
		if at.distance_squared_to(other) < SPACING ** 2:
			return true
	return false

extends RefCounted
## Work with streamed layouts, not fixed scene coordinates or random timers at spawn.
const C := preload("res://scripts/world_events/catalog.gd")
const ARENA := 167.0
const INTERACT_RING := 408.0
const SECTOR_SITE_RING := 224.0
const ALTAR_SITE_RING := 244.0
const INTERACT_ARENA := INTERACT_RING + 31.0
const SITE_LANE_CLEARANCE := 20.0
const INTERACT_ROTATIONS := 12
const VISIT_CELL := 96.0
const VISIT_CLEARANCE := 94.0
const MAX_OFFER_DISTANCE := 905.0
const OFFER_FOOTPRINT := 85.0
const FRAME_PADDING := 20.0

static func choose(field: Node2D, direction: Vector2, used: Dictionary, rng: RandomNumberGenerator, radius := ARENA, visited: Dictionary = {}, event_kind := -1) -> Vector2:
	var origin: Vector2 = field.player.position
	var best := Vector2.INF
	var merit := -INF
	var footprint_kind := C.Kind.INTERACT if is_equal_approx(radius, INTERACT_ARENA) else event_kind
	var spaced := has_spaced_sites(footprint_kind)
	var obstacles: Array[Rect2] = []
	if spaced:
		obstacles = _site_obstacles(field)
	for coord: Vector2i in field.infinite_layout.active_chunks:
		if used.has(coord):
			continue
		var layout: Dictionary = field.infinite_layout.active_chunks[coord]
		var bounds: Rect2 = layout.bounds.grow(-minf(radius, ARENA) - 12.0)
		if not layout.bounds.grow(MAX_OFFER_DISTANCE + 20.0).has_point(origin):
			continue
		for y in range(ceili(bounds.position.y / 48.0) * 48, floori(bounds.end.y) + 1, 48):
			for x in range(ceili(bounds.position.x / 48.0) * 48, floori(bounds.end.x) + 1, 48):
				var candidate := Vector2(x, y)
				var offset := candidate - origin
				var distance := offset.length()
				if distance < 323.0 or distance > MAX_OFFER_DISTANCE or direction.dot(offset.normalized()) < 0.20:
					continue

				if not is_unvisited(visited, candidate) or not clear_of_existing(field, candidate, ARENA if spaced else radius) \
					or not footprint_clear(layout, candidate, ARENA if spaced else radius) or not outside_camera(field, candidate):
					continue
				var score := 1.28 * direction.dot(offset.normalized()) - absf(distance - 490.0) / 180.0 + rng.randf() * 0.48
				if approach_clear(field, origin, origin.move_toward(candidate, distance - 95.0)):
					score += 1.8
				# Prove the whole objective fits the live streamed collision map
				# before committing the RNG draw. A blocked candidate costs no offer.
				if score > merit and (not spaced or not _plan_sites(field, candidate, footprint_kind, 0, obstacles).is_empty()):
					merit = score
					best = candidate
	return best

static func visit_cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / VISIT_CELL), floori(point.y / VISIT_CELL))

static func is_unvisited(visited: Dictionary, point: Vector2) -> bool:
	var low := visit_cell(point - Vector2.ONE * VISIT_CLEARANCE)
	var high := visit_cell(point + Vector2.ONE * VISIT_CLEARANCE)
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var cell := Vector2i(x, y)
			if not visited.has(cell):
				continue
			var a := Vector2(cell) * VISIT_CELL
			var b := a + Vector2.ONE * VISIT_CELL
			if point.distance_squared_to(point.clamp(a, b)) <= VISIT_CLEARANCE * VISIT_CLEARANCE:
				return false
	return true

## Reject the full projected offer ring and its floating heading, not just
## the center. Use the actual camera tilt/zoom; never infer sight from range.
static func outside_camera(field: Node2D, center: Vector2) -> bool:
	var hd: Node = field.hd_view
	var has_hd := is_instance_valid(hd) and is_instance_valid(hd.world_view)
	var frame: Rect2 = field.get_viewport_rect().grow(FRAME_PADDING)
	var samples := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var projected_bounds := Rect2()
	var visible_corners := 0
	for corner: Vector2 in samples:
		var point := center + corner * OFFER_FOOTPRINT
		var screen: Vector2
		if has_hd:
			var world_point: Vector3 = hd.world_view.surface_at(point)
			if hd.world_view.camera.is_position_behind(world_point):
				continue
			screen = hd.world_view.screen_at(point)
		else:
			screen = field.get_global_transform_with_canvas() * point
		if not screen.is_finite():
			continue
		projected_bounds = Rect2(screen, Vector2.ZERO) if visible_corners == 0 else projected_bounds.expand(screen)
		visible_corners += 1
	if visible_corners == 0:
		return has_hd # All corners are behind the production 3D camera.
	if visible_corners != samples.size():
		return false # Keep offer geometry away from the near plane.
	return not frame.intersects(projected_bounds.grow_individual(6.0, 63.0, 6.0, 7.0))

static func footprint_clear(layout: Dictionary, point: Vector2, radius := ARENA) -> bool:
	# Only the central arena must be contained in its home chunk. The field
	# planner separately checks the wider spokes across chunk seams.
	return disk_clear(layout, point, ARENA if is_equal_approx(radius, INTERACT_ARENA) else radius)

static func disk_clear(layout: Dictionary, point: Vector2, radius: float) -> bool:
	if not layout.bounds.grow(-radius).has_point(point):
		return false
	for prop: Dictionary in layout.props:
		var dimensions: Vector2 = prop.collision
		if dimensions == Vector2.ZERO:
			continue
		var foot := Rect2(prop.position - dimensions * 0.5, dimensions)
		if point.distance_squared_to(point.clamp(foot.position, foot.end)) < radius * radius:
			return false
	return true

static func has_spaced_sites(event_kind: int) -> bool:
	return event_kind in [C.Kind.INTERACT, C.Kind.SECTORS, C.Kind.ALTARS]

static func plan_sites(field: Node2D, center: Vector2, event_kind: int, rotation_step := 0) -> Array[Vector2]:
	return _plan_sites(field, center, event_kind, rotation_step, _site_obstacles(field))

static func _site_obstacles(field: Node2D) -> Array[Rect2]:
	var result: Array[Rect2] = []
	for block in field.blocks:
		var shape: RectangleShape2D = block.get_child(0).shape
		result.append(Rect2(block.position - shape.size * 0.5, shape.size).grow(SITE_LANE_CLEARANCE))
	return result

## Check a small clear landing and a continuous walking corridor back to
## the center, while letting scenery remain between the spokes.
static func _plan_sites(field: Node2D, center: Vector2, event_kind: int, rotation_step: int, obstacles: Array[Rect2]) -> Array[Vector2]:
	if not has_spaced_sites(event_kind):
		return []
	var count := 2 if event_kind == C.Kind.ALTARS else 3
	var radius := INTERACT_RING if event_kind == C.Kind.INTERACT else (SECTOR_SITE_RING if event_kind == C.Kind.SECTORS else ALTAR_SITE_RING)
	var safe_radius := 54.0 if event_kind == C.Kind.SECTORS else 31.0
	var center_chunk: Vector2i = field.chunk_at(center)
	var bounds: Rect2 = field.active_map_bounds().grow(-safe_radius)
	if not field.infinite_layout.active_chunks.has(center_chunk):
		return []
	for step in INTERACT_ROTATIONS:
		var angle := float(posmod(step + rotation_step, INTERACT_ROTATIONS)) * TAU / INTERACT_ROTATIONS
		var sites: Array[Vector2] = []
		for i in count:
			var point := center + Vector2.from_angle(angle + float(i) * TAU / count) * radius
			var chunk: Vector2i = field.chunk_at(point)
			var span := (chunk - center_chunk).abs()
			if not bounds.has_point(point) or maxi(span.x, span.y) > 1 or not field.infinite_layout.active_chunks.has(chunk):
				break
			if not _group_lane_clear(obstacles, center, point):
				break
			var clear := true
			for foot in obstacles:
				var nearest := point.clamp(foot.position, foot.end)
				var clearance := maxf(0.0, safe_radius - SITE_LANE_CLEARANCE)
				if point.distance_squared_to(nearest) <= clearance * clearance:
					clear = false
					break
			if not clear or not clear_of_existing(field, point, safe_radius):
				break
			# Check that even the maximum sector size can form a pack with
			# unobstructed approach lanes at the new, more distant site.
			if event_kind == C.Kind.SECTORS and count_sector_room(field, center, point, angle) == 0:
				break
			sites.append(point)
		if sites.size() == count:
			return sites
	return []

static func count_sector_room(field: Node2D, center: Vector2, point: Vector2, rotation: float) -> int:
	var empty: Array[Vector2] = []
	return group_points(field, point, 9, true, rotation, empty, center.direction_to(point), point).size()

static func clear_of_existing(field: Node2D, point: Vector2, radius := ARENA) -> bool:
	if field.portal_ready and field.portal_position.distance_to(point) < radius + 105.0:
		return false
	if field.field_events:
		for alchemy_point: Vector2 in field.field_events.points.values():
			if alchemy_point.distance_to(point) < radius + 90.0:
				return false
	return true

static func approach_clear(field: Node2D, from: Vector2, to: Vector2) -> bool:
	for block in field.blocks:
		var shape: RectangleShape2D = block.get_child(0).shape
		var bounds := Rect2(block.position - shape.size * 0.5, shape.size).grow(20.0)
		if not bounds.intersects(Rect2(from.min(to), (from - to).abs()).grow(1.0)):
			continue
		if bounds.has_point(from) or bounds.has_point(to):
			return false
		var corners := [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)]
		for i in 4:
			if Geometry2D.segment_intersects_segment(from, to, corners[i], corners[(i+1) % 4]) != null:
				return false
	return true

## Spawn in distinct approach lanes, not evenly scattered around a close ring.
## Keep a real corridor from each spawn to its objective, including across
## streamed chunk seams. Never fall back to a point under the hero.
const GROUP_RING := Vector2(224.0, 336.0)
const SECTOR_RING := Vector2(145.0, 210.0)
const PLAYER_BUFFER := 146.0
const SPAWN_GAP := 25.0

static func group_points(field: Node2D, site: Vector2, count: int, sector: bool, bearing: float, occupied: Array[Vector2], preferred := Vector2.ZERO, hero_hint := Vector2.INF) -> Array[Vector2]:
	var ring := SECTOR_RING if sector else GROUP_RING
	var neighbourhood := Rect2(site - Vector2.ONE * (ring.y + 40.0), Vector2.ONE * (2.0 * ring.y + 80.0))
	var obstacles: Array[Rect2] = []
	for block in field.blocks:
		var shape: RectangleShape2D = block.get_child(0).shape
		var box := Rect2(block.position - shape.size * 0.5, shape.size).grow(12.0)
		if box.intersects(neighbourhood):
			obstacles.append(box)
	var bounds: Rect2 = field.active_map_bounds().grow(-18.0)
	var points: Array[Vector2] = []
	var lanes := mini(count, 4 if count >= 11 else 3)
	var hero: Vector2 = hero_hint if hero_hint.is_finite() else field.player.position
	# Round-robin by lane: loads more than one front from the first few members.
	for member in count:
		var lane := member % lanes
		var row := floori(float(member) / lanes)
		var spread := 0.0 if row == 0 else (1.0 if row % 2 == 1 else -1.0) * ceilf(row * 0.5) * 0.145
		var head := bearing + TAU * float(lane) / lanes + spread
		var picked := Vector2.INF
		for turn in 25:
			var angle := head + (1.0 if turn % 2 == 1 else -1.0) * ceilf(turn * 0.5) * TAU / 36.0
			var normal := Vector2.from_angle(angle)
			# Sector monsters favor the exterior, not neighboring triggers.
			if sector and not preferred.is_zero_approx() and normal.dot(preferred) < -0.42:
				continue
			for step in 5:
				var radius := lerpf(ring.x, ring.y, float((step + lane * 2) % 5) / 4.0)
				var candidate := site + normal * radius
				if not bounds.has_point(candidate) or not field.infinite_layout.active_chunks.has(field.chunk_at(candidate)) \
					or candidate.distance_squared_to(hero) < PLAYER_BUFFER * PLAYER_BUFFER:
					continue
				if occupied.any(func(p: Vector2) -> bool: return p.distance_squared_to(candidate) < SPAWN_GAP * SPAWN_GAP) \
					or points.any(func(p: Vector2) -> bool: return p.distance_squared_to(candidate) < SPAWN_GAP * SPAWN_GAP):
					continue
				if _group_lane_clear(obstacles, site, candidate):
					picked = candidate
					break
			if picked.is_finite():
				break
		if not picked.is_finite():
			return []
		points.append(picked)
	return points

static func _group_lane_clear(obstacles: Array[Rect2], from: Vector2, to: Vector2) -> bool:
	var line_box := Rect2(from.min(to), (from - to).abs()).grow(1.0)
	for foot in obstacles:
		if not foot.intersects(line_box):
			continue
		if foot.has_point(from) or foot.has_point(to):
			return false
		var corners := [foot.position, Vector2(foot.end.x, foot.position.y), foot.end, Vector2(foot.position.x, foot.end.y)]
		for i in 4:
			if Geometry2D.segment_intersects_segment(from, to, corners[i], corners[(i + 1) % 4]) != null:
				return false
	return true

## The interaction arena only needs clear lanes between its mechanisms.
## Don't let a wider reward arc put a real pickup inside/behind a prop there.
static func payout_landing(field: Node2D, origin: Vector2, intended: Vector2, occupied: Array[Vector2]) -> Vector2:
	var direction := origin.direction_to(intended)
	var bounds: Rect2 = field.active_map_bounds()
	var length := origin.distance_to(intended)
	for radius: float in [length, minf(length, 94.0), 72.0]:
		for i in 17:
			var angle := (1.0 if i % 2 == 1 else -1.0) * ceilf(i * 0.5) * TAU / 24.0
			var candidate := origin + direction.rotated(angle) * radius
			if bounds.has_point(candidate) and field.infinite_layout.active_chunks.has(field.chunk_at(candidate)) \
				and not occupied.any(func(point: Vector2) -> bool: return point.distance_squared_to(candidate) < 18.0 * 18.0) \
				and approach_clear(field, origin, candidate):
				return candidate
	return origin

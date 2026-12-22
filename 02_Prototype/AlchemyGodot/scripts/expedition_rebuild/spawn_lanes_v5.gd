extends RefCounted
## A transient, gameplay-space read of an approach. No art, camera or AI inputs.
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const EDGE := 26.0
const RETREAT := -0.62
var space: SPACE
var hero: Vector2
var axis: Vector2
var narrow := false
var bridge := false
var shelf := false
var reserved := PackedVector2Array()
var tags := PackedByteArray()
var decks := PackedByteArray()
var on_top := false
var on_approach := false

func setup(chunk: Dictionary, ground: SPACE, at: Vector2, travel: Vector2) -> void:
	space = ground
	hero = at
	var grid := ground.grid
	if chunk.get("canyon",false):
		decks = grid.bridge
	var terrace:bool = grid.get("elevation_kind","") == "terrace"
	var macro:bool = grid.get("elevation_version",1)==2
	if terrace or macro:
		tags = grid.height_tags
	if terrace:
		for link: Vector2i in grid.elevation_links:
			reserved.append(space.cell_center(link))
	for seam: Dictionary in chunk.get("seams",{}).values():
		reserved.append(seam.position)
	for site: Dictionary in chunk.get("sites",[]):
		reserved.append(site.position)
		for point: Vector2 in site.get("placements",[]):
			reserved.append(point)
	if chunk.has("boss_gate"):
		reserved.append(chunk.boss_gate.position)
	var cell := space.point_cell(at)
	if not space.is_open(cell.x,cell.y):
		axis = Vector2.RIGHT
		return
	var index := cell.y * space.dims.x + cell.x
	on_top = not tags.is_empty() and tags[index] == 2
	on_approach = not tags.is_empty() and tags[index] == 1
	shelf = on_top or on_approach
	bridge = _near_deck(cell,3)
	# Opposing spokes distinguish a lane from a wall alongside an open field.
	var widest := -1.0
	var tightest := INF
	var forward := travel.normalized()
	for i in 4:
		var dir := Vector2.from_angle(i * PI / 4.0)
		var plus := _reach(dir)
		var minus := _reach(-dir)
		tightest = minf(tightest, plus + minus)
		var score := plus + minus + absf(dir.dot(forward)) * 16.0
		if score > widest:
			widest = score
			axis = dir if plus >= minus else -dir
	if bridge:
		axis = Vector2(chunk.bridge_axis)
	elif shelf and terrace:
		axis = Vector2(grid.elevation_links[1]-grid.elevation_links[0]).normalized()
	# Count only contiguous crown cells across the approach, never the
	# walkable low banks beyond it. Both shoulders must have usable space.
	narrow = bridge or (shelf and not on_top) or tightest <= 240.0
	if on_top and not narrow and terrace:
		var across := axis.orthogonal()
		var left := _crown_reach(across)
		var right := _crown_reach(-across)
		narrow = minf(left,right) < 72.0 or left + right <= 240.0
	if not narrow and not on_top and not forward.is_zero_approx():
		axis = forward
	elif axis.dot(forward) < -0.1:
		axis = -axis

func _crown_reach(dir: Vector2) -> float:
	for step in range(1,9):
		var c := space.point_cell(hero + dir * (step * space.cell))
		if not space.is_open(c.x,c.y) or tags[c.y*space.dims.x+c.x] != 2:
			return (step-1)*space.cell
	return 8.0*space.cell

func _reach(dir: Vector2) -> float:
	for step in range(1,9):
		if not space.contains(hero + dir * (step * space.cell)):
			return (step-1)*space.cell
	return 8.0*space.cell

func _near_deck(cell: Vector2i, radius: int) -> bool:
	if decks.is_empty():
		return false
	var width := space.dims.x
	for y in range(maxi(0,cell.y-radius),mini(space.dims.y,cell.y+radius+1)):
		for x in range(maxi(0,cell.x-radius),mini(width,cell.x+radius+1)):
			if decks[y*width+x] != 0:
				return true
	return false

func allowed(point: Vector2, other_shoulder := false) -> bool:
	var offset := point - hero
	# Leave a retreat cone and a center line for movement in either direction.
	if absf(offset.cross(axis)) < EDGE:
		return false
	if not other_shoulder and offset.normalized().dot(axis) < (0.20 if narrow else RETREAT):
		return false
	var cell := space.point_cell(point)
	if not space.is_open(cell.x,cell.y) or _near_deck(cell,2):
		return false
	for target: Vector2 in reserved:
		if point.distance_squared_to(target) < 84.0 ** 2:
			return false
	if not tags.is_empty():
		var tag := tags[cell.y*space.dims.x+cell.x]
		# A ramp is a route, not a spawn platform. Never drop from above
		# onto the low path. On the crown, low reinforcements must walk up
		# the open approach (the encounter validates the whole route).
		if tag in [1,3] or (tag == 2 and not shelf and space.grid.get("elevation_version",1)!=2):
			return false
	return space.clear_at(point,24.0)

func burst_size(total: int) -> int:
	return mini(total, 3 if bridge or shelf else 4) if narrow else total

func candidate(rng: RandomNumberGenerator, slot: int, attempt: int) -> Vector2:
	# Incoming lanes alternate left/right in rooms; feed a single shoulder
	# in a confined pass. Fall back to a wider fan for meandering trails.
	var side := 1.0 if slot % 2 == 0 else -1.0
	if on_top and not narrow and attempt < 16:
		# Wide crowns fan out at the landing; the sloped portion itself is
		# always clear. Crossing a bank still fails the route check.
		return hero + axis * rng.randf_range(264,544) + axis.orthogonal() * side * rng.randf_range(EDGE,154.0)
	if narrow and attempt < 16:
		var flank := side if attempt >= 8 else 1.0
		if bridge or shelf:
			# Reach the dry bank beyond a deck or the foot of a long incline.
			var depth := rng.randf_range(264,544)
			return hero + axis * depth + axis.orthogonal() * side * rng.randf_range(EDGE,106.0)
		return hero + axis * rng.randf_range(224,396) + axis.orthogonal() * flank * rng.randf_range(EDGE,86.0)
	var angle := rng.randf_range(0.25,1.3 if narrow else 2.15)
	return hero + axis.rotated(angle * side) * rng.randf_range(224,414)

extends RefCounted
## Resolve enemy circles after AI movement, before hit tests. Enemy bodies
## retain their terrain-only mask so they never intercept dashes or shots.

const ENEMY := preload("res://scripts/field_enemy.gd")
const CELL := 64.0 # Larger than the widest pair of calf radii.
const PASSES := 4
const TOLERANCE := 18.0
const SEPARATION_SPEED := 300.0

# Reuse only numeric scratch space. No enemy, entry, life ID or pair from
# the previous pass is retained. The live prefix is overwritten in order.
var _points := PackedVector2Array()
var _radii := PackedFloat32Array()
var _mobility_weights := PackedFloat32Array()
var _previous := PackedInt32Array()
var _floor_height := PackedFloat64Array()


# A cell plus a full cell of clearance covers every contact segment
# (maximum span 54 px). A positive test still needs the original ray.
var _ray := PhysicsRayQueryParameters2D.new()
var _query := PhysicsShapeQueryParameters2D.new()

func _init() -> void:
	var box := RectangleShape2D.new()
	box.size = Vector2.ONE * CELL * 3.0
	_query.shape = box
	_query.collision_mask = 1
	_ray.collision_mask = 1

func _cell_open(space: PhysicsDirectSpaceState2D, body: ENEMY, cell: Vector2i) -> bool:
	var origin := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL
	var transform: Transform2D = body.get_parent().global_transform
	_query.transform = transform.translated_local(origin)
	return space.intersect_shape(_query, 1).is_empty()

func solve(field, delta: float) -> void:
	if delta <= 0.0 or field.enemies.size() < 2:
		return
	var capacity: int = field.enemies.size() + 1
	if _points.size() < capacity:
		capacity = maxi(capacity, maxi(32, _points.size() * 2))
		_points.resize(capacity)
		_radii.resize(capacity)
		_mobility_weights.resize(capacity)
		_previous.resize(capacity)
		_floor_height.resize(capacity)
	var bodies: Array[ENEMY] = []
	var points := _points
	var radii := _radii
	var mobility := _mobility_weights
	var previous := _previous
	var heads: Dictionary[Vector2i, int] = {}
	var clear_cells: Dictionary[Vector2i, bool] = {}
	var pairs := PackedInt32Array()
	var space: PhysicsDirectSpaceState2D
	var elevated: bool = field.has_elevated_surface()
	var heights := _floor_height
	var widest := 0.0
	for entry: Dictionary in field.enemies:
		if entry.get("boss", false) or entry.has("spawn_grace_left") or entry.get("hp", 0.0) <= 0.0:
			continue
		var node = entry.get("body")
		if not is_instance_valid(node) or not node is ENEMY or node.dying or node.is_queued_for_deletion():
			continue
		var body: ENEMY = node
		var i := bodies.size()
		var p := body.position
		var radius := body.crowd_radius()
		var weight := _mobility(field, entry, body)
		bodies.append(body)
		points[i] = p
		radii[i] = radius
		mobility[i] = weight
		if elevated:
			heights[i] = INF
		# Only visit earlier cells that the widest possible pair can reach.
		# Keep the old y/x and reverse insertion order. The spare pixel is a
		# conservative guard at the far ends of the world (float32 positions).
		var cell := Vector2i((p / CELL).floor())
		var local := p - Vector2(cell) * CELL
		var reach := radius + widest + 1.0
		widest = maxf(widest, radii[i])
		var rays := 0
		var open := false
		var first_x := cell.x - int(local.x <= reach)
		var end_x := cell.x + 1 + int(local.x >= CELL - reach)
		for y in range(cell.y - int(local.y <= reach), cell.y + 1 + int(local.y >= CELL - reach)):
			for x in range(first_x, end_x):
				var j: int = heads.get(Vector2i(x, y), -1)
				while j >= 0:
					var span := radius + radii[j]
					if p.distance_squared_to(points[j]) < span * span and (weight > 0.0 or mobility[j] > 0.0):
						if elevated:
							# Every pair shares the same pre-projection feet. Numeric
							# indices stay valid until all pairs have been collected.
							if heights[i] == INF:
								heights[i] = field.surface_height_px(p)
							if heights[j] == INF:
								heights[j] = field.surface_height_px(points[j])
							if not (absf(heights[i] - heights[j]) <= TOLERANCE or \
									field.ground_contact_between(p, points[j], TOLERANCE)):
								j = previous[j]
								continue
						# Only pay for a box in crowded groups. Coincident
						# feet already have a clear path (all share actors).
						var clear := p == points[j]
						if not open and not clear:
							rays += 1
							if rays == 1:
								open = clear_cells.get(cell, false)
								if not open:
									# Same terrain mask as ENEMY.clear_path. All feet
									# stay fixed in the actors' space during this pass.
									if not space:
										space = body.get_world_2d().direct_space_state
									_ray.from = body.global_position
							elif rays == 2 and not clear_cells.has(cell):
								open = _cell_open(space, body, cell)
								clear_cells[cell] = open
							if not open:
								var goal := bodies[j].global_position
								_ray.to = goal
								clear = _ray.from.is_equal_approx(goal) or space.intersect_ray(_ray).is_empty()
						if clear or open:
							pairs.append(i)
							pairs.append(j)
					j = previous[j]
		previous[i] = heads.get(cell, -1)
		heads[cell] = i
	# The arena boss keeps its own walk and dash. Summons step out of its
	# footprint, but cannot shove it off a telegraphed attack.
	if is_instance_valid(field.boss) and is_instance_valid(field.boss.body):
		var boss: CharacterBody2D = field.boss.body
		var radius: float = field.boss.RADIUS
		for i in bodies.size():
			if mobility[i] > 0.0 and points[i].distance_to(boss.position) < radii[i] + radius and bodies[i].clear_path(boss.global_position):
				pairs.append(i)
				pairs.append(bodies.size())
		points[bodies.size()] = boss.position
		radii[bodies.size()] = radius
		mobility[bodies.size()] = 0.0
	if pairs.is_empty():
		return
	_project(points, radii, mobility, pairs)
	var limit := minf(10.0, SEPARATION_SPEED * delta)
	var check_map: bool = field.has_method("lab_can_walk")
	for i in bodies.size():
		var body := bodies[i]
		var p := body.position
		if p.distance_squared_to(points[i]) < 0.0025:
			continue
		# Never snap an incoming pursuer or a body outside its old chunk
		# back into bounds. Terrain, ledges and skill walls still win.
		var to := p.move_toward(points[i], limit)
		var bounds := body.travel_bounds
		if bounds.has_area():
			to = to.clamp(bounds.position.min(p), bounds.end.max(p))
		to = field._limit_terrain_enemy_motion(p, to)
		if check_map and not field.lab_can_walk(to):
			continue
		if elevated:
			if heights[i] == INF:
				heights[i] = field.surface_height_px(p)
			var floor_to: float = field.surface_height_px(to)
			if not (absf(heights[i] - floor_to) <= TOLERANCE or field.ground_contact_between(p, to, TOLERANCE)):
				continue
		if not p.is_equal_approx(to):
			body.move_and_collide(to - p)


func _project(points: PackedVector2Array, radii: PackedFloat32Array,
		mobility: PackedFloat32Array, pairs: PackedInt32Array) -> void:
	# Project in memory, move each body at most once. An exact stack needs
	# distinct directions without consuming the run's random stream.
	for pass_index in PASSES:
		var moved := false
		for k in range(0, pairs.size(), 2):
			var i := pairs[k]
			var j := pairs[k + 1]
			var a := points[i]
			var b := points[j]
			var offset := a - b
			var distance := offset.length()
			var overlap := radii[i] + radii[j] - distance
			if overlap <= 0.1:
				continue
			moved = true
			var normal := offset / distance if distance > 0.001 else Vector2.from_angle((i * 31 + j) * 2.399963)
			var wi := mobility[i]
			var wj := mobility[j]
			var shift := normal * (overlap / (wi + wj))
			points[i] = a + shift * wi
			points[j] = b - shift * wj
		if not moved:
			break


func _mobility(field, entry: Dictionary, body: ENEMY) -> float:
	if entry.get("anchored", false) or entry.get("rewinding", false) or entry.get("displacement_immune", false):
		return 0.0
	if entry.get("root_left", 0.0) > 0.0 or entry.get("freeze_left", 0.0) > 0.0:
		return 0.0
	return body.crowd_mobility()

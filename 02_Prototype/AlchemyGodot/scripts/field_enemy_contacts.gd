extends RefCounted
## Resolve enemy circles after AI movement, before hit tests. Enemy bodies
## retain their terrain-only mask so they never intercept dashes or shots.

const ENEMY := preload("res://scripts/field_enemy.gd")
const CELL := 64.0 # Larger than the widest pair of calf radii.
const PASSES := 4
const SEPARATION_SPEED := 300.0


func solve(field, delta: float) -> void:
	if delta <= 0.0 or field.enemies.size() < 2:
		return
	var bodies: Array[ENEMY] = []
	var entries: Array[Dictionary] = []
	var points := PackedVector2Array()
	var radii := PackedFloat32Array()
	var mobility := PackedFloat32Array()
	var heads: Dictionary[Vector2i, int] = {}
	var previous := PackedInt32Array()
	var pairs := PackedInt32Array()
	var elevated: bool = field.has_elevated_surface()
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
		entries.append(entry)
		points.append(p)
		radii.append(radius)
		mobility.append(weight)
		# Only earlier bodies in the nine neighbouring cells can form a pair.
		var cell := Vector2i((p / CELL).floor())
		for y in range(cell.y - 1, cell.y + 2):
			for x in range(cell.x - 1, cell.x + 2):
				var j: int = heads.get(Vector2i(x, y), -1)
				while j >= 0:
					var span := radius + radii[j]
					if weight + mobility[j] > 0.0 and p.distance_squared_to(points[j]) < span * span:
						if (not elevated or field.ground_contact_between(p, points[j], 18.0)) and body.clear_path(bodies[j].global_position):
							pairs.append(i)
							pairs.append(j)
					j = previous[j]
		previous.append(heads.get(cell, -1))
		heads[cell] = i
	# The arena boss keeps its own walk and dash. Summons step out of its
	# footprint, but cannot shove it off a telegraphed attack.
	if is_instance_valid(field.boss) and is_instance_valid(field.boss.body):
		var boss: CharacterBody2D = field.boss.body
		var radius: float = field.boss.RADIUS
		for i in bodies.size():
			if mobility[i] > 0.0 and points[i].distance_to(boss.position) < radii[i] + radius and bodies[i].clear_path(boss.global_position):
				pairs.append(i)
				pairs.append(points.size())
		points.append(boss.position)
		radii.append(radius)
		mobility.append(0.0)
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
		if field.independent_field:
			to = field.independent_field.stop_enemy_motion(entries[i], p, to)
		if check_map and not field.lab_can_walk(to):
			continue
		if elevated and not field.ground_contact_between(p, to, 18.0):
			continue
		if not p.is_equal_approx(to):
			body.move_and_collide(to - p)


func _project(points: PackedVector2Array, radii: PackedFloat32Array,
		mobility: PackedFloat32Array, pairs: PackedInt32Array) -> void:
	# Project in memory, move each body at most once. An exact stack needs
	# distinct directions without consuming the run's random stream.
	for pass_index in PASSES:
		for k in range(0, pairs.size(), 2):
			var i := pairs[k]
			var j := pairs[k + 1]
			var offset := points[i] - points[j]
			var distance := offset.length()
			var overlap := radii[i] + radii[j] - distance
			if overlap <= 0.1:
				continue
			var normal := offset / distance if distance > 0.001 else Vector2.from_angle((i * 31 + j) * 2.399963)
			var shift := normal * (overlap / (mobility[i] + mobility[j]))
			points[i] += shift * mobility[i]
			points[j] -= shift * mobility[j]


func _mobility(field, entry: Dictionary, body: ENEMY) -> float:
	if entry.get("anchored", false) or entry.get("rewinding", false) or entry.get("displacement_immune", false):
		return 0.0
	if entry.get("root_left", 0.0) > 0.0 or entry.get("freeze_left", 0.0) > 0.0:
		return 0.0
	if field.crystal_recipes and field.crystal_recipes.holds(entry):
		return 0.0
	return body.crowd_mobility()

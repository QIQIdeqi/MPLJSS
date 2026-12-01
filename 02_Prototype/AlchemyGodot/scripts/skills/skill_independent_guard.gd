extends RefCounted

const SKILLS := preload("res://data/skills/skill_data.gd")
const COAT := &"combo_thunder_coat"
const MIRROR := &"combo_tide_mirror"
const U := SKILLS.UNIT
const COAT_FX := 1
const MIRROR_FX := 2
const RETURN_FX := 3
const ARC_FX := 4
const ARC_SPEED := 440.0
const ARC_REACH := 150.0
const ARC_MIN_FLIGHT := 0.14
const MIRROR_WIDTH := 1.30 * U
const MIRROR_WINDOW := 0.32
const RETURN_RADIUS := 0.22 * U

var _rules
var _coat_visible := false
var _mirror := {}
var _return := {}
var _arc := {}
var _retry_left := 0.0
var _generation := 0


func setup(rules) -> void:
	_rules = rules


func clear() -> void:
	_generation += 1
	_coat_visible = false
	_mirror.clear()
	_return.clear()
	_arc.clear()
	_retry_left = 0.0


func tick(delta: float, at: Vector2, enemies: Array, context: Dictionary) -> void:
	if _rules.ready(COAT):
		_coat_visible = true
		_show(COAT, "combo_update", COAT_FX, {"phase": "ready", "target": at})
	elif _coat_visible:
		_end_coat()
	_retry_left = maxf(0.0, _retry_left - delta)
	_advance_return(delta, enemies, context)
	_advance_arc(delta, enemies, context)


func mitigate(amount: float, at: Vector2) -> Dictionary:
	var reduction := minf(amount * 0.34, minf(18.0, maxf(0.0, amount - 1.0)))
	if reduction <= 0.0:
		return {}
	var power: float = _rules.commit(COAT)
	if power <= 0.0:
		return {}
	_end_coat()
	_show(COAT, "combo_hit", COAT_FX, {"phase": "absorb", "target": at})
	return {"amount": amount - reduction, "counter_damage": 24.0 * power}


func counter(at: Vector2, source: Node2D, enemies: Array, amount: float, context: Dictionary) -> void:
	if not is_instance_valid(source) or source.is_queued_for_deletion():
		return
	var target := source.position
	if at.distance_to(target) > 3.2 * U or not _rules.clear_path(context, at, target):
		return
	for entry: Dictionary in enemies:
		if entry.body != source or not _living(entry):
			continue
		_show(COAT, "combo_launch", COAT_FX, {"phase": "counter", "from": at, "target": target})
		var hit: Callable = context.get("combo_damage", Callable())
		if hit.is_valid():
			var generation := _generation
			var accepted: Variant = hit.call(COAT, entry, amount)
			if generation == _generation and accepted == true and _rules.has_method("direct_hit"):
				_rules.direct_hit(COAT, entry)
				if _rules.rune(COAT, &"bounce"):
					_arc_to_neighbour(target, enemies, amount * 0.65, context,
						{source.get_instance_id(): true}, _rules.bounce_jumps())
		return


func _arc_to_neighbour(at: Vector2, enemies: Array, amount: float, context: Dictionary,
		hit_targets: Dictionary, jumps: int) -> void:
	if jumps <= 0:
		return
	var best := {}
	var distance := ARC_REACH
	for enemy: Dictionary in enemies:
		if not _living(enemy) or hit_targets.has(enemy.body.get_instance_id()):
			continue
		var next := at.distance_to(enemy.body.position)
		if next <= distance and _rules.clear_path(context, at, enemy.body.position):
			best = enemy
			distance = next
	if best.is_empty():
		return
	_arc = {"pos":at, "target":best, "damage":amount, "left":ARC_REACH,
		"age":0.0, "speed":minf(ARC_SPEED, maxf(1.0, distance / ARC_MIN_FLIGHT)),
		"hit_targets":hit_targets, "jumps_left":jumps - 1}
	_show_arc(at, at, at.direction_to(best.body.position))


func _advance_arc(delta: float, enemies: Array, context: Dictionary) -> void:
	if _arc.is_empty():
		return
	var entry: Dictionary = _arc.target
	if not _living(entry) or not enemies.has(entry):
		_end_arc()
		return
	var at: Vector2 = _arc.pos
	var target: Vector2 = entry.body.position
	var direction := at.direction_to(target)
	_arc.age = float(_arc.age) + delta
	var goal := at.move_toward(target, minf(float(_arc.speed) * delta, float(_arc.left)))
	var end: Vector2 = _rules.clip(context, at, goal)
	_arc.pos = end
	_arc.left = float(_arc.left) - at.distance_to(end)
	_show_arc(at, end, direction)
	if not end.is_equal_approx(goal):
		_end_arc()
	elif end.is_equal_approx(target) and float(_arc.age) >= ARC_MIN_FLIGHT:
		var amount := float(_arc.damage)
		var hits: Dictionary = _arc.hit_targets
		hits[entry.body.get_instance_id()] = true
		var jumps := int(_arc.jumps_left)
		_end_arc()
		_show(COAT, "combo_hit", ARC_FX, {"phase":"arc_impact", "from":at, "target":end, "direction":direction})
		var hit: Callable = context.get("combo_damage", Callable())
		if hit.is_valid():
			var generation := _generation
			hit.call(COAT, entry, amount)
			if generation == _generation:
				_arc_to_neighbour(end, enemies, amount, context, hits, jumps)
	elif float(_arc.left) <= 0.001:
		_end_arc()


func _show_arc(from: Vector2, to: Vector2, direction: Vector2) -> void:
	_show(COAT, "combo_update", ARC_FX, {"phase":"arc_projectile", "from":from, "target":to,
		"direction":direction, "width":8.0})


func _end_arc() -> void:
	_arc.clear()
	_show(COAT, "combo_end", ARC_FX)


func intercept(delta: float, at: Vector2, projectiles: Array[Dictionary], context: Dictionary) -> void:
	# Projectile records carry their owning array so a reflection removes the enemy bullet
	# before that bullet's usual collision and hurt callbacks are reached.
	if not _rules.ready(MIRROR):
		return
	if _mirror.is_empty() and _retry_left <= 0.0:
		_offer_mirror(at, projectiles, context)
	if _mirror.is_empty():
		return
	var center: Vector2 = _mirror.pos
	var normal: Vector2 = _mirror.normal
	var lateral := normal.orthogonal() * (MIRROR_WIDTH * 0.5)
	var first_time := INF
	var chosen := {}
	var contact := Vector2.ZERO
	for projectile: Dictionary in projectiles:
		var from: Vector2 = projectile.pos
		var direction: Vector2 = projectile.direction
		var speed := float(projectile.speed)
		var travel := speed * minf(delta, minf(float(projectile.left), float(_mirror.left)))
		if travel <= 0.0:
			continue
		var end := _projectile_end(projectile, from + direction * travel, context)
		var crossing: Variant = Geometry2D.segment_intersects_segment(from, end, center - lateral, center + lateral)
		if crossing == null or not _rules.clear_path(context, center, crossing):
			continue
		var player_offset := at - from
		var side := absf(player_offset.cross(direction))
		if side < 15.0:
			var player_contact := player_offset.dot(direction) - sqrt(225.0 - side * side)
			if player_offset.dot(direction) >= -15.0 and from.distance_to(crossing) > maxf(0.0, player_contact) + 0.001:
				continue
		var time := from.distance_to(crossing) / speed
		if time < first_time:
			first_time = time
			chosen = projectile
			contact = crossing
	if not chosen.is_empty():
		var power: float = _rules.commit(MIRROR)
		if power > 0.0:
			var container: Array = chosen.owner
			container.erase(chosen.shot)
			var direction: Vector2 = -(chosen.direction as Vector2)
			_end_mirror()
			_return = {"pos": contact, "direction": direction, "left": 7.0 * U, "damage": 24.0 * power, "pierce": _rules.has_method("rune") and _rules.rune(MIRROR, &"pierce")}
			_show(MIRROR, "combo_launch", RETURN_FX, {"from": center, "target": contact,
				"direction": direction, "width": RETURN_RADIUS * 2.0})
			_show_return(contact, contact)
			return
	_mirror.left = float(_mirror.left) - delta
	if float(_mirror.left) <= 0.0:
		_end_mirror()
		_retry_left = 0.65


func _offer_mirror(at: Vector2, projectiles: Array[Dictionary], context: Dictionary) -> void:
	var best_time := INF
	var best := {}
	for projectile: Dictionary in projectiles:
		var from: Vector2 = projectile.pos
		var direction: Vector2 = projectile.direction
		var speed := float(projectile.speed)
		var flight := maxf(0.0, minf(MIRROR_WINDOW, float(projectile.left)))
		var approach := (at - from).dot(direction)
		if approach <= 0.0 or speed <= 0.0 or flight == 0.0:
			continue
		var end := _projectile_end(projectile, from + direction * speed * flight, context)
		var closest := Geometry2D.get_closest_point_to_segment(at, from, end)
		if closest.distance_to(at) > 0.55 * U or not _rules.clear_path(context, closest, at):
			continue
		var time := from.distance_to(closest) / speed
		if time >= best_time:
			continue
		var close_offset := maxf(approach * 0.78, minf(approach - 0.03, 16.0))
		var offset := minf(0.55 * U, close_offset)
		var center := at - direction * offset
		if not _rules.clear_path(context, at, center):
			continue
		best_time = time
		best = {"pos": center, "normal": direction, "left": MIRROR_WINDOW}
	if best.is_empty():
		return
	_mirror = best
	_show(MIRROR, "combo_update", MIRROR_FX, {"phase": "mirror", "target": best.pos,
		"direction": best.normal, "width": MIRROR_WIDTH, "duration": MIRROR_WINDOW})


func _projectile_end(projectile: Dictionary, destination: Vector2, context: Dictionary) -> Vector2:
	var clipper: Callable = projectile.get("clip", Callable())
	if clipper.is_valid():
		return clipper.call(projectile.pos, destination)
	return _rules.clip(context, projectile.pos, destination)


func _advance_return(delta: float, enemies: Array, context: Dictionary) -> void:
	if _return.is_empty():
		return
	var at: Vector2 = _return.pos
	var direction: Vector2 = _return.direction
	var travel := minf(12.0 * U * delta, float(_return.left))
	var goal := at + direction * travel
	var end: Vector2 = _rules.clip(context, at, goal)
	var reached := at.distance_to(end)
	var pierce := bool(_return.get("pierce", false))
	var hits: Array = _return.get("hits", [])
	if hits.size() < (2 if pierce else 1):
		var contacts: Array[Dictionary] = []
		for entry: Dictionary in enemies:
			if not _living(entry) or hits.has(entry.body.get_instance_id()):
				continue
			var point: Vector2 = entry.body.position
			var offset := point - at
			var along := offset.dot(direction)
			var side := absf(offset.cross(direction))
			if side > RETURN_RADIUS:
				continue
			var chord := sqrt(maxf(0.0, RETURN_RADIUS * RETURN_RADIUS - side * side))
			var progress := maxf(0.0, along - chord)
			var impact := at + direction * progress
			if along + chord >= 0.0 and progress <= reached and _rules.clear_path(context, impact, point):
				contacts.append({"entry":entry, "progress":progress, "impact":impact})
		contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.progress < b.progress)
		for contact: Dictionary in contacts:
			var entry: Dictionary = contact.entry
			if not _living(entry):
				continue
			var amount := float(_return.damage) * (1.0 if hits.is_empty() else 0.7)
			hits.append(entry.body.get_instance_id())
			_return.hits = hits
			_show(MIRROR, "combo_hit", RETURN_FX, {"target":entry.body.position, "from":contact.impact,
				"direction":direction, "width":RETURN_RADIUS * 2.0})
			var hit: Callable = context.get("combo_damage", Callable())
			if hit.is_valid():
				var generation := _generation
				var accepted: Variant = hit.call(MIRROR, entry, amount)
				if generation != _generation:
					return
				if accepted == true and _rules.has_method("direct_hit"):
					_rules.direct_hit(MIRROR, entry)
			if not pierce:
				_end_return()
				return
			if hits.size() >= 2:
				break
	_return.pos = end
	_return.left = float(_return.left) - reached
	_show_return(at, end)
	if reached + 0.05 < travel or float(_return.left) <= 0.0001:
		_end_return()


func _show_return(from: Vector2, to: Vector2) -> void:
	_show(MIRROR, "combo_update", RETURN_FX, {"phase": "return", "from": from,
		"target": to, "direction": _return.direction, "width": RETURN_RADIUS * 2.0})


func _end_coat() -> void:
	_coat_visible = false
	_show(COAT, "combo_end", COAT_FX)


func _end_mirror() -> void:
	_mirror.clear()
	_show(MIRROR, "combo_end", MIRROR_FX)


func _end_return() -> void:
	_return.clear()
	_show(MIRROR, "combo_end", RETURN_FX)


func _show(id: StringName, event: String, effect_id: int, info: Dictionary = {}) -> void:
	info["event"] = event
	info["effect_id"] = effect_id
	_rules.emit(id, info)


func _living(entry: Dictionary) -> bool:
	return is_instance_valid(entry.get("body")) and not entry.body.is_queued_for_deletion() and float(entry.get("hp", 0.0)) > 0.0

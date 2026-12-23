extends RefCounted
## 只在有限范围中取样。句柄带有生命序号，不能把一发旧子弹送给复用后的下一只怪。
const MOB := preload("res://scripts/field_enemy.gd")
const MAX_SCAN := 300
const MAX_POOL := 64
const CLUSTER_SAMPLE := 16
const HIT_RADIUS := 13.0

static func living(e: Dictionary) -> bool:
	var b = e.get("body")
	return is_instance_valid(b) and b is Node2D and b.is_inside_tree() and not b.is_queued_for_deletion() \
		and float(e.get("hp",0.0)) > 0 and not e.get("invulnerable",false) and not (b is MOB and b.parked)

static func token(e: Dictionary) -> Dictionary:
	var b: Node2D = e.body
	var life: int = b.life_id if b is MOB else 0
	return {"entry":e,"body":b,"id":"%d/%d" % [b.get_instance_id(),life],"life":life}

static func current(field, target: Dictionary) -> bool:
	if target.is_empty() or not is_instance_valid(target.body) or not living(target.entry):
		return false
	return target.entry.body == target.body and (not target.body is MOB or target.body.life_id == target.life) \
		and field.enemies.has(target.entry)

static func clear_path(field, a: Vector2, b: Vector2) -> bool:
	return field._clip_combo_segment(a,b).distance_squared_to(b) <= 0.1

static func area(field, center: Vector2, radius: float, limit: int, ground := true) -> Array:
	var result: Array = []
	var r2 := radius * radius
	for i in mini(field.enemies.size(),MAX_SCAN):
		var e: Dictionary = field.enemies[i]
		if not living(e):
			continue
		var pos: Vector2 = e.body.position
		if center.distance_squared_to(pos) <= r2 and clear_path(field,center,pos) \
				and (not ground or field.ground_effect_reaches(center,pos)):
			result.append(token(e))
			if result.size() >= limit:
				break
	return result

static func choose(field, center: Vector2, radius: float, aim: String, seen := {}, cap := 5, last := "", slot := {}, claimed := {}) -> Dictionary:
	var pool := area(field,center,radius,MAX_POOL,false)
	var best := {}
	var score := -INF
	for i in pool.size():
		var pick: Dictionary = pool[i]
		if seen.size() >= cap and not seen.has(pick.id):
			continue
		var pos: Vector2 = pick.body.position
		var distance := center.distance_to(pos)
		if not slot.is_empty():
			match slot.spec.shape:
				"field","sigil","ring","trail","orbit":
					if not field.ground_effect_reaches(center,pos):
						continue
					if slot.spec.shape == "orbit" and absf(distance - slot.program.radius_px) > 20:
						continue
				"beam":
					var clipped: Vector2 = field._clip_skill_width(center,pos,slot.program.radius_px*2.0)
					if center.distance_to(clipped) + 1 < distance:
						continue
		var rank := -distance
		match aim:
			"farthest": rank = distance
			"elite": rank += 1000.0 if pick.entry.get("elite",false) or pick.entry.get("boss",false) else 0.0
			"weakest": rank = -float(pick.entry.hp)
			"cluster":
				if i >= CLUSTER_SAMPLE:
					break
				for other: Dictionary in pool:
					if pos.distance_squared_to(other.body.position) <= 96.0 * 96.0:
						rank += 512.0
		if claimed.has(pick.id):
			rank -= 100000.0
		if seen.has(pick.id):
			rank -= 20000.0 if pick.id == last else 10000.0
		if rank > score:
			score = rank
			best = pick
	return best

static func line(field, a: Vector2, b: Vector2, width: float, limit: int, fan := false) -> Array:
	var result: Array = []
	var direction := a.direction_to(b)
	var length := a.distance_to(b)
	if length < 1:
		return result
	for i in mini(field.enemies.size(),MAX_SCAN):
		var e: Dictionary = field.enemies[i]
		if not living(e):
			continue
		var pos: Vector2 = e.body.position
		var along := (pos - a).dot(direction)
		if along < 0.0 or along > length:
			continue
		if fan:
			if a.distance_to(pos) > length or absf(direction.angle_to(pos - a)) > deg_to_rad(32):
				continue
		elif absf((pos-a).cross(direction)) > width + HIT_RADIUS:
			continue
		if clear_path(field,a,pos):
			result.append(token(e))
			if result.size() >= limit:
				break
	return result

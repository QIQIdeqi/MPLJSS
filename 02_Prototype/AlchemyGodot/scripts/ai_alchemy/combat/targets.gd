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

static func _id(b: Node2D, life: int) -> String:
	return "%d/%d" % [b.get_instance_id(),life]

static func token(e: Dictionary) -> Dictionary:
	var b: Node2D = e.body
	var life: int = b.life_id if b is MOB else 0
	return {"entry":e,"body":b,"id":_id(b,life),"life":life}

static func current(field, target: Dictionary) -> bool:
	if target.is_empty() or not is_instance_valid(target.body) or not living(target.entry):
		return false
	return target.entry.body == target.body and (not target.body is MOB or target.body.life_id == target.life) \
		and field.enemies.has(target.entry)

static func clear_path(field, a: Vector2, b: Vector2) -> bool:
	return field._clip_combo_segment(a,b).distance_squared_to(b) <= 0.1

# 只在一次同步选取内借用词条。会跨帧留存的结果必须保留带生命序号的句柄。
static func _nearby(field, center: Vector2, radius: float, limit: int, ground: bool, handles: bool) -> Array:
	var result: Array = []
	var r2 := radius * radius
	var enemies: Array = field.enemies
	for i in mini(enemies.size(),MAX_SCAN):
		var e: Dictionary = enemies[i]
		if not living(e):
			continue
		var pos: Vector2 = e.body.position
		if center.distance_squared_to(pos) <= r2 and clear_path(field,center,pos) \
				and (not ground or field.ground_effect_reaches(center,pos)):
			result.append(token(e) if handles else e)
			if result.size() >= limit:
				break
	return result

static func area(field, center: Vector2, radius: float, limit: int, ground := true) -> Array:
	return _nearby(field,center,radius,limit,ground,true)

# 保留原先前 64 个通过射线和落地检查的候选。重复命中及轨道内圈也占
# 候选名额，只有填满本次快照时才可提前结束，与先取全集再筛选顺序相同。
static func fill_sweep(out: Array, field, center: Vector2, radius: float, orbit: bool,
		swept: Dictionary, remaining: int) -> void:
	out.clear()
	var reach := radius + (24.0 if orbit else 0.0)
	var r2 := reach * reach
	var count := 0
	var enemies: Array = field.enemies
	for i in mini(enemies.size(), MAX_SCAN):
		var e: Dictionary = enemies[i]
		if not living(e):
			continue
		var pos: Vector2 = e.body.position
		if center.distance_squared_to(pos) <= r2 and clear_path(field,center,pos) and field.ground_effect_reaches(center,pos):
			count += 1
			if not orbit or absf(center.distance_to(pos)-radius) <= 24.0:
				var target := token(e)
				if not swept.has(target.id):
					out.append(target)
					if out.size() >= remaining:
						break
			if count == MAX_POOL:
				break

static func choose(field, center: Vector2, radius: float, aim: String, seen := {}, cap := 5, last := "", slot := {}, claimed := {}) -> Dictionary:
	var pool := _nearby(field,center,radius,MAX_POOL,false,false)
	var positions := PackedVector2Array()
	if aim == "cluster":
		for other: Dictionary in pool:
			positions.append(other.body.position)
	var track_ids := not seen.is_empty() or not claimed.is_empty()
	var best := {}
	var score := -INF
	for i in pool.size():
		var pick: Dictionary = pool[i]
		var body: Node2D = pick.body
		var id := _id(body, body.life_id if body is MOB else 0) if track_ids else ""
		if seen.size() >= cap and not seen.has(id):
			continue
		var pos := body.position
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
			"elite": rank += 1000.0 if pick.get("elite",false) or pick.get("boss",false) else 0.0
			"weakest": rank = -float(pick.hp)
			"cluster":
				if i >= CLUSTER_SAMPLE:
					break
				for other in positions:
					if pos.distance_squared_to(other) <= 96.0 * 96.0:
						rank += 512.0
		if claimed.has(id):
			rank -= 100000.0
		if seen.has(id):
			rank -= 20000.0 if id == last else 10000.0
		if rank > score:
			score = rank
			best = pick
	return token(best) if not best.is_empty() else {}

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

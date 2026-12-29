extends RefCounted
## 使用正式小怪的外观、受击和碰撞。测试场只驱动脚步，不进入索敌和攻击状态机。
const ENEMY := preload("res://scripts/field_enemy.gd")
const KINDS := [ENEMY.Kind.SLIME, ENEMY.Kind.SKELETON, ENEMY.Kind.SPIDER, ENEMY.Kind.WOLF]
const GRID := Vector2i(6, 4)
const COUNT := GRID.x * GRID.y
const HEALTH := 60.0
const RESPAWN := 0.85
var bounds: Rect2
var _rng := RandomNumberGenerator.new()


func reset(stage) -> void:
	# F5、切换符文或对照裸招时保持同样的起点与初始行进方向，不干扰技能自己的随机数。
	_rng.seed = 1729
	# 给左侧测试面板让出一段距离，出生点仍在活动区内。
	bounds = Rect2(stage.TEST_SPAWN - Vector2(130, 195), Vector2(510, 395))
	bounds = bounds.intersection(stage.player.movement_bounds.grow(-20))
	for slot in COUNT:
		spawn(stage, slot)


func spawn(stage, slot: int) -> void:
	var cell := bounds.size / Vector2(GRID)
	var jitter := Vector2(_rng.randf_range(0.23, 0.77), _rng.randf_range(0.23, 0.77))
	@warning_ignore("integer_division")
	var point := bounds.position + (Vector2(slot % GRID.x, slot / GRID.x) + jitter) * cell
	var heading := Vector2.from_angle(_rng.randf() * TAU)
	# 开局留出一截弹道，避免第一发在角色身上就炸开。出发后可走进近身范围。
	var offset: Vector2 = point - stage.TEST_SPAWN
	if offset.length() < 85.0:
		point = stage.TEST_SPAWN + offset.normalized() * 85.0
		if heading.dot(offset) < 0.0:
			heading = heading.bounce(offset.normalized())
	var body: ENEMY = stage.combat_pool.acquire_enemy(stage.actors, KINDS[slot % KINDS.size()], bounds, null, point)
	stage.enemies.append({
		"body":body, "hp":HEALTH, "max_hp":HEALTH, "boss":false, "anchored":false,
		"roam_slot":slot, "heading":heading,
		"turn_left":_rng.randf_range(0.4, 2.0), "pace":_rng.randf_range(40.0, 75.0)
	})


func retire(stage, target: Dictionary) -> void:
	var body: ENEMY = target.body
	if body.death_tween and body.death_tween.is_valid():
		body.death_tween.kill()
	stage.retire_enemy(target)


func advance(stage, delta: float) -> void:
	for entry: Dictionary in stage.enemies:
		var body: ENEMY = entry.body
		var speed: float = stage.FAMILY_HITS.walk_scale(entry)
		if stage.quality_battle:
			speed = minf(speed, stage.quality_battle.runes.enemy_speed_scale(entry, speed))
		if entry.get("freeze_left", 0.0) > 0.0 or entry.get("root_left", 0.0) > 0.0 or entry.get("rewinding", false):
			speed = 0.0
		entry.turn_left -= delta * speed
		if entry.turn_left <= 0.0:
			entry.heading = entry.heading.rotated(_rng.randf_range(-2.0, 2.0))
			entry.turn_left = _rng.randf_range(0.8, 2.3)
		var direction: Vector2 = entry.heading
		if stage.quality_battle:
			var goal: Vector2 = stage.quality_battle.runes.enemy_goal(entry, body.position + direction * 80.0)
			direction = body.position.direction_to(goal)
		body.velocity = direction * entry.pace * speed
		var next := body.position + body.velocity * delta
		var clipped := next.clamp(body.travel_bounds.position, body.travel_bounds.end)
		if clipped.x != next.x:
			entry.heading.x = -signf(next.x - clipped.x) * absf(entry.heading.x)
		if clipped.y != next.y:
			entry.heading.y = -signf(next.y - clipped.y) * absf(entry.heading.y)
		body.position = clipped
		body.face_direction(body.velocity)
		body.motion_time += delta * speed
		body.hurt_left = maxf(0.0, body.hurt_left - delta)
		body.update_art()

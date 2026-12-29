extends RefCounted
## Guard contacts can occur outside the motion tick, including during enemy AI.
## Use the original cast for receipts and never change the manager's current cast.

static func advance(m, s: Dictionary, apply_hit: Callable) -> void:
	if m.quality_runes == null:
		s.guard_hit = apply_hit
	if s.reform > 0.0 and s.age >= s.reform:
		s.reform = 0.0
		m.quality_heal(s.runtime, 4.0, m.quality_context.get("heal", Callable()), s.family_cast)
	if s.number != 147 or s.age < s.next or s.left <= 0.0:
		return
	s.next = s.age + 1.5
	var target := {}
	var nearest := float(s.extent)
	for enemy in m.quality_enemies:
		if not m._living(enemy):
			continue
		var distance := Vector2(s.pos).distance_to(enemy.body.position)
		if distance <= nearest and _reaches(m, s.pos, enemy.body.position):
			target = enemy
			nearest = distance
	if not target.is_empty():
		s.pulse = s.age
		s.contact = target.body.position
		_damage(m, s, target, 2.0, s.pos)


static func absorb(m, s: Dictionary, amount: float, at: Vector2, toward: Vector2) -> float:
	if amount <= 0.0 or s.reform > s.age or s.generation != m._battle_generation:
		return 0.0
	var skill: SkillRuntime = s.runtime
	var n := int(s.number)
	var plate := float(s.plate)
	var cast: Dictionary = s.family_cast
	var runes = m.quality_runes
	if n == 146:
		plate *= 1.6 if Vector2(s.dir).dot(toward.normalized()) > .5 else .7
	if n == 148:
		var low: bool = m.quality_context.get("low_health", false)
		if runes != null and is_instance_valid(runes.field) and runes.field.has_method("max_health"):
			low = runes.field.hp < runes.field.max_health() * .5
		if low:
			plate *= 1.5
	var result: Dictionary = m.quality_amount(skill, cast, plate, 2, 1, "absorb")
	var limit := amount * .35 if n == 150 and s.phase == 1 else amount
	var blocked := minf(float(result.total), limit)
	if blocked <= 0.0:
		return 0.0
	m.quality_receipt(skill, cast, result, blocked, 2, "absorb")
	var cracked := n == 145 and blocked < float(result.total) - .001
	if cracked:
		s.plate *= 1.0 - blocked / float(result.total)
		s.cracked = s.age
	else:
		# Commit before any damage callback can remove enemies or clear combat.
		var ratio := .35 if s.phase == 2 else 1.0
		_next_layer(m, s)
		m._emit_fx(skill, "distill_hit", at, at, {"form":"impact", "pos":at, "number":n, "radius":s.extent})
		_shatter(m, s, at, float(skill.value("shards")) * ratio)
	if runes != null and s.generation == m._battle_generation and runes.support._bound_rank(runes, skill.skill_id, "retort", cast.serial) > 0:
		runes.support.retort(runes, skill.skill_id, 1.5 if blocked >= amount else 1.0)
	return blocked


static func _next_layer(m, s: Dictionary) -> void:
	s.layers -= 1
	s.broken = s.age
	if s.number == 144 and s.phase == 0:
		var field = m.quality_runes.field if m.quality_runes != null else m.field
		if is_instance_valid(field) and "hurt_cooldown" in field:
			field.hurt_cooldown = maxf(field.hurt_cooldown, 1.0)
	if s.number in [149, 150] and s.phase == 0:
		s.phase = 1
		s.layers = 1
		if s.number == 149:
			s.plate = 6.0
			s.reform = s.age + .32
			s.left = maxf(s.left, 1.32)
		else:
			s.left = 1.30
	elif s.layers == 0 and m.quality_runes != null:
		var bonus: float = m.quality_runes.support.extra(m.quality_runes, s.runtime.skill_id)
		if bonus > 0.0:
			s.layers = 1
			s.phase = 2
			s.plate = s.origin_plate * bonus
	s.finished = s.layers == 0


static func _reaches(m, at: Vector2, point: Vector2) -> bool:
	var clear: Callable = m.quality_context.get("ground_effect_reaches", Callable())
	return not clear.is_valid() or bool(clear.call(at, point))


static func _shatter(m, s: Dictionary, at: Vector2, damage: float) -> void:
	for enemy in m.quality_enemies.duplicate():
		if s.generation != m._battle_generation:
			return
		if not m._living(enemy) or at.distance_squared_to(enemy.body.position) > s.extent * s.extent:
			continue
		var point: Vector2 = enemy.body.position
		if not _reaches(m, at, point):
			continue
		_damage(m, s, enemy, damage, at)
		if s.number == 147 and s.generation == m._battle_generation and m._living(enemy):
			m.quality_move(s.runtime, s.family_cast, enemy, at.direction_to(point) * 76.0)


static func _damage(m, s: Dictionary, enemy: Dictionary, damage: float, at: Vector2) -> void:
	# Secondary hits count in the arena and can kill. They cannot roll fracture,
	# feed a second retort, charge a second cast or light attack-triggered spells.
	var point: Vector2 = enemy.body.position
	var uid: int = enemy.body.get_instance_id()
	var paid := 0.0
	if m.quality_runes != null:
		paid = m.quality_runes._derived(enemy, damage, false, s.runtime.skill_id)
	else:
		var hit: Callable = s.get("guard_hit", Callable())
		if hit.is_valid():
			var before := float(enemy.hp)
			var receipt: Variant = hit.call(enemy, damage, 0.0, 1.0, s.runtime.base.color)
			paid = before - float(enemy.hp) if receipt == null else float(receipt)
	if paid > 0.0 and s.generation == m._battle_generation:
		if at.distance_to(point) > s.runtime.radius_px():
			m.stat_trigger(s.runtime, "area_up", s.family_cast)
		m._accent_contact(s.runtime, s.family_cast, uid, point, enemy.hp <= 0.0)

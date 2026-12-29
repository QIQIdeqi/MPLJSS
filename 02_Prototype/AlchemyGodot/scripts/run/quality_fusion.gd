extends RefCounted

const GUIDE := preload("res://ui/story_ui/combat_target_guide.gd")
const DATA := preload("res://data/skills/skill_data.gd")
const TRAITS := preload("res://scripts/family_hit_traits.gd")
const SOUND := preload("res://scripts/run/resonance_sound.gd")
const WINDUP_SECONDS := 0.48
const RELEASE_SECONDS := {"star":1.38, "tide":1.45, "crystal":1.30, "aether":1.48}
const MAX_IMPACT_POINTS := 6
const RULES := preload("res://scripts/run/quality_reactions.gd")

static func living(e: Dictionary, include_arrivals := false) -> bool:
	return float(e.get("hp", 0)) > 0 and is_instance_valid(e.get("body")) and not e.body.is_queued_for_deletion() and (include_arrivals or not e.has("spawn_grace_left"))

static func visible_enemies(field) -> Array:
	var result := []
	if not is_instance_valid(field) or not is_instance_valid(field.get("player")):
		return result
	var screen: Rect2 = field.get_viewport_rect()
	var seen := {}
	for enemy: Dictionary in field.enemies:
		if not living(enemy, true) or enemy.get("invulnerable", false):
			continue
		var body_id: int = enemy.body.get_instance_id()
		if seen.has(body_id):
			continue
		var point: Vector2 = enemy.body.position
		if GUIDE.in_front(field, point) and screen.has_point(GUIDE.project(field, point)):
			seen[body_id] = true
			result.append(enemy)
	return result

static func _pure_damage(field, enemy: Dictionary, amount: float) -> float:
	amount *= float(RULES.TABLE.parameters.screen.scale)
	if field.has_method("damage_pure_resonance"):
		return float(field.damage_pure_resonance(enemy, amount))
	return float(field.damage_enemy(enemy, amount))

static func cast(field, recipe: Dictionary, active: Array) -> float:
	if active.size() != 5 or recipe.get("shape") != "5":
		return 0.0
	var enemies := visible_enemies(field)
	if enemies.is_empty():
		return 0.0
	var family := String(recipe.family)
	var screen: Dictionary = RULES.TABLE.parameters.screen
	play_resonance(field, recipe, enemies)
	var total := 0.0
	for e: Dictionary in enemies:
		if not living(e, true) or e.get("invulnerable", false):
			continue
		var scale: float = screen.boss if e.get("boss",false) else (screen.elite if e.get("elite",false) else 1.0)
		total += _pure_damage(field, e, float(recipe.budget) * scale * (float(screen.strong) if recipe.get("strong",false) else 1.0))
		if not living(e, true) or e.get("invulnerable", false):
			continue
		if family == "star":
			TRAITS.burn(e,DATA.BURN_SECONDS,DATA.BURN_DAMAGE)
		elif family == "crystal":
			TRAITS.fracture(e,DATA.FRACTURE_SECONDS,DATA.FRACTURE_FRACTION)
		elif family == "tide" and not e.get("anchored",false):
			TRAITS.slow(e,DATA.TIDE_SLOW_SECONDS,1.0-DATA.TIDE_SPEED_FACTOR)
	if family == "aether" and total > 0:
		field.heal_player(minf(total * 0.08, field.max_health() * 0.20))
	return total

# Start near the player and then span the crowd. Sampling affects art only.
static func _impact_points(enemies: Array, source: Vector2) -> Array[Vector2]:
	var remaining: Array[Vector2] = []
	var points: Array[Vector2] = []
	var nearest := 0
	for enemy: Dictionary in enemies:
		var point: Vector2 = enemy.body.position
		remaining.append(point)
		if source.distance_squared_to(point) < source.distance_squared_to(remaining[nearest]):
			nearest = remaining.size() - 1
	if remaining.is_empty():
		return points
	points.append(remaining.pop_at(nearest))
	while points.size() < MAX_IMPACT_POINTS and not remaining.is_empty():
		var farthest := 0
		var best_distance := 0.0
		for index in remaining.size():
			var separation := INF
			for selected in points:
				separation = minf(separation, selected.distance_squared_to(remaining[index]))
			if separation > best_distance:
				best_distance = separation
				farthest = index
		if best_distance < 1.0:
			break
		points.append(remaining.pop_at(farthest))
	return points

static func play_resonance(field, recipe: Dictionary, targets: Array, windup := false, age := 0.0) -> Dictionary:
	if not is_instance_valid(field) or not field.has_method("play_skill_fx") or not is_instance_valid(field.get("player")):
		return {}
	if recipe.shape != "5":
		return {}
	var source: Vector2 = field.player.position
	var center := GUIDE.project(field, source)
	var dx := GUIDE.project(field, source + Vector2(64, 0)) - center
	var dy := GUIDE.project(field, source + Vector2(0, 64)) - center
	var screen_scale := maxf(Vector2(dx.x, dy.x).length() / 64.0, 0.1)
	var points := _impact_points(targets, source)
	var family := String(recipe.family)
	var duration := WINDUP_SECONDS if windup else float(RELEASE_SECONDS[family])
	var state := {"strong":bool(recipe.get("strong",false)), "shape":recipe.shape, "points":points, "duration":duration,
		"reach":clampf(field.get_viewport_rect().size.x * 0.5 / screen_scale, 180.0, 1050.0)}
	if windup or family in ["crystal", "aether"]:
		state.source_body = field.player
	if windup:
		state.age = age
	SOUND.play(field,recipe,"windup" if windup else "ultimate")
	var event := "ultimate_" + family
	field.play_skill_fx({"skill_id":"resonance_ultimate_fx",
		"event":event + ("_windup" if windup else ""), "from":source,
		"target":source if points.is_empty() else points[0], "state":state})
	return state

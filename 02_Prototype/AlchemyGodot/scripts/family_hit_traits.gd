extends RefCounted

const DATA := preload("res://data/skills/skill_data.gd")
const VFX := preload("res://scripts/family_trait_vfx.gd")

static func resolve(field, entry: Dictionary, cast: Dictionary, dealt: float, force_proc := false,
		starfire_visuals: GDScript = VFX) -> void:
	if dealt <= 0.0 or cast.is_empty():
		return
	cast.erase("res_tide_target")
	var body: Node2D = entry.body
	var attribute: String = cast.attribute
	if attribute == DATA.ATTRIBUTE_AETHER:
		if force_proc or randf() < DATA.TRAIT_CHANCE:
			var restored: float = field.heal_player(dealt * DATA.AETHER_HEAL_RATIO)
			if restored > 0.0:
				VFX.dew(body, field.player)
				field._show_restored_health(restored, field.player.position)
		return
	if attribute != DATA.ATTRIBUTE_STARFIRE and attribute != DATA.ATTRIBUTE_TIDE:
		return
	var rolled: Dictionary = cast.rolled
	var id := body.get_instance_id()
	if rolled.has(id):
		return
	rolled[id] = true
	if not force_proc and randf() >= DATA.TRAIT_CHANCE:
		return
	if attribute == DATA.ATTRIBUTE_STARFIRE:
		entry.family_fire_mark = true
		starfire_visuals.oil(body)
	else:
		entry.family_tide_left = DATA.TIDE_SLOW_SECONDS
		cast.res_tide_target = id
		VFX.tide(body)

static func on_death(field, entry: Dictionary, starfire_visuals: GDScript = VFX) -> void:
	clear_tide(entry)
	if not entry.erase("family_fire_mark"):
		return
	var body: Node2D = entry.body
	VFX.clear_oil(body)
	starfire_visuals.furnace(body)
	for neighbor in field.enemies.duplicate():
		if field.ended or field.boss_death:
			break
		var other: Node2D = neighbor.body
		if not is_instance_valid(other) or other == body or float(neighbor.hp) <= 0.0:
			continue
		if body.position.distance_squared_to(other.position) <= DATA.STARFIRE_MARK_RADIUS ** 2:
			field.damage_enemy(neighbor, DATA.STARFIRE_MARK_DAMAGE)

static func advance(entry: Dictionary, delta: float) -> void:
	if entry.has("family_tide_left"):
		entry.family_tide_left = maxf(0.0, float(entry.family_tide_left) - delta)
		if entry.family_tide_left <= 0.0:
			clear_tide(entry)

static func clear_tide(entry: Dictionary) -> void:
	if entry.erase("family_tide_left"):
		VFX.clear_tide(entry.body)

static func walk_scale(entry: Dictionary) -> float:
	var native := float(entry.get("slow_factor", 1.0)) if float(entry.get("slow_left", 0.0)) > 0.0 else 1.0
	return minf(native, DATA.TIDE_SPEED_FACTOR) if float(entry.get("family_tide_left", 0.0)) > 0.0 else native

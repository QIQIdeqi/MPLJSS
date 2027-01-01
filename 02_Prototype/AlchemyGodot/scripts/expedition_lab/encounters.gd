extends RefCounted
## Space owns each pack, while Field owns combat, kills, loot and movement.
## Ordinary packs and the elite lead share Field's ordinary attack budget.

const ENEMY := preload("res://scripts/field_enemy.gd")
const ENEMY_ROW := preload("res://levels/enemy_spawn_row.gd")
const ARRIVAL := preload("res://scripts/world_events/enemy_arrival_fx.gd")
const WARNING_SECONDS := 0.60
const ELITE_WARNING_SECONDS := 0.85
const BREATH_SECONDS := 1.30
const SPAWN_DISTANCE := 132.0
const CLEARANCE := 24.0
const SPACING := 44.0
const MAX_LIVE := 26
const FALLBACK := [
	ENEMY.Kind.SKELETON, ENEMY.Kind.SLIME, ENEMY.Kind.WOLF, ENEMY.Kind.BAT,
	ENEMY.Kind.SPIDER, ENEMY.Kind.MUSHROOM, ENEMY.Kind.WATER_SPIRIT,
]

var field: Node
var owned_enemies: Array[Dictionary] = []
## Each map-declared elite id exposes state: idle, warning, active or cleared.
var elite_states := {}
## Each announced arrival has {id, position, kind, elite, remaining}.
var warning_points: Array[Dictionary] = []
var _groups := {}
var _seed := 0


func setup(source: Node, map: Dictionary) -> void:
	field = source
	_seed = hash([map.get("seed", 0), map.get("id", map.get("region_id", ""))])
	_groups.clear()
	elite_states.clear()
	owned_enemies.clear()
	warning_points.clear()
	var areas := {}
	for area: Dictionary in map.get("areas", []):
		var aid := String(area.id)
		var rect: Rect2 = area.rect
		var kind := String(area.kind)
		areas[aid] = rect
		if kind in ["arena", "boss", "safe", "checkpoint"]:
			continue
		var at: Vector2 = area.get("center", rect.get_center())
		var profile := "opening" if kind in ["entry", "start"] else aid
		_register("area:" + aid, profile, rect, at, false, profile != "opening")
	for road: Dictionary in map.get("roads", []):
		var rect: Rect2 = road.rect
		if maxf(rect.size.x, rect.size.y) < 205.0:
			continue
		var id := "road:%s:%s:%s" % [road.a, road.b, road.get("id", str(rect.get_center()))]
		_register(id, String(road.get("kind", "trail")), rect, rect.get_center(), false, false, true)
	for elite: Dictionary in map.get("elites", []):
		var at: Vector2 = elite.position
		var rect: Rect2 = areas.get(String(elite.area), Rect2())
		if rect.has_point(at):
			_register(String(elite.id), String(elite.get("kind", "ambush")),
				rect, at, true, false)


func _register(id: String, profile: String, rect: Rect2, center: Vector2, elite: bool,
		reinforce: bool, road := false) -> void:
	if id.is_empty() or rect.get_area() <= 0.0 or _groups.has(id):
		return
	var spread := clampf(minf(rect.size.x, rect.size.y) * 0.28, 52.0, 210.0)
	var group := {"id": id, "kind": profile, "rect": rect, "center": center,
		"spread": spread, "elite": elite, "road": road, "reinforce": reinforce,
		"wave": 0, "state": "idle", "remaining": 0.0, "alive": 0, "level": 1,
		"recipe": [], "points": []}
	_groups[id] = group
	if elite:
		elite_states[id] = group


func advance(delta: float) -> void:
	if not is_instance_valid(field) or field.player == null or field.enemy_config == null or delta <= 0.0:
		return
	_reap_owned()
	warning_points.clear()
	var at: Vector2 = field.player.position
	var pending: Dictionary = {}
	var pending_dist := INF
	var warning_exists := false
	var elite_busy := false
	var pack_load := _pack_load()
	for group: Dictionary in elite_states.values():
		elite_busy = elite_busy or group.state in ["warning", "active"]
	for group: Dictionary in _groups.values():
		match group.state:
			"idle":
				group.remaining = maxf(0.0, group.remaining - delta)
				if group.remaining > 0.0:
					continue
			"active", "cleared":
				continue
			"rest":
				if _nearby(group, at):
					group.remaining -= delta
				if group.remaining > 0.0:
					continue
			"warning":
				if not _nearby(group, at):
					group.state = "idle" if group.wave == 0 else "rest"
					group.remaining = 0.0
					group.points.clear()
					continue
				group.remaining -= delta
				if group.remaining <= 0.0:
					if _spawn_wave(group, at):
						continue
					# The player chased a warning or there's no room. New
					# positions receive a fresh warning, never a surprise spawn.
					if not _arm(group, at):
						continue
				_show_warnings(group)
				warning_exists = true
				continue
		if pack_load >= MAX_LIVE - 5 or (group.elite and (elite_busy or pack_load > 8)):
			continue
		if _nearby(group, at):
			var distance: float = at.distance_squared_to(group.center)
			if distance < pending_dist:
				pending_dist = distance
				pending = group
	if not warning_exists and not pending.is_empty() and _arm(pending, at):
		_show_warnings(pending)


func _nearby(group: Dictionary, at: Vector2) -> bool:
	var rect: Rect2 = group.rect
	if group.elite:
		return rect.grow(16.0).has_point(at) and at.distance_to(group.center) < maxf(170.0, float(group.spread) * 1.40)
	if group.road:
		return rect.grow(10.0).has_point(at) and at.distance_to(group.center) < clampf(rect.size.length() * 0.43, 140.0, 260.0)
	return rect.grow(20.0).has_point(at)


func _arm(group: Dictionary, at: Vector2) -> bool:
	if group.recipe.is_empty():
		group.level = int(field.level)
		group.recipe = _recipe(group)
	group.points = _positions(group, at, group.recipe.size())
	if group.points.is_empty():
		# An invalid or temporarily crowded pack cannot prevent other areas
		# from activating. Try it again after room becomes available.
		group.state = "idle" if group.wave == 0 else "rest"
		group.remaining = 0.28
		return false
	group.state = "warning"
	group.remaining = ELITE_WARNING_SECONDS if group.elite else WARNING_SECONDS
	return true


func _show_warnings(group: Dictionary) -> void:
	for i in group.points.size():
		warning_points.append({"id": group.id, "position": group.points[i], "kind": group.kind,
			"elite": group.elite and i == 0, "remaining": maxf(0.0, group.remaining)})


func _recipe(group: Dictionary) -> Array[int]:
	var kind := String(group.kind).to_lower()
	var level: int = group.level
	var pool := [ENEMY.Kind.SKELETON, ENEMY.Kind.SLIME, ENEMY.Kind.SKELETON, ENEMY.Kind.WOLF]
	var elite_kind := ENEMY.Kind.SKELETON
	match kind:
		"marsh", "bridge", "causeway", "river", "mill":
			pool = [ENEMY.Kind.SLIME, ENEMY.Kind.WATER_SPIRIT, ENEMY.Kind.WOLF, ENEMY.Kind.BAT]
		"orchard", "grove", "wood":
			pool = [ENEMY.Kind.WOLF, ENEMY.Kind.MUSHROOM, ENEMY.Kind.BAT, ENEMY.Kind.SKELETON]
		"ridge", "trail", "pass", "ambush":
			pool = [ENEMY.Kind.WOLF, ENEMY.Kind.SKELETON, ENEMY.Kind.SLIME, ENEMY.Kind.BAT]
			elite_kind = ENEMY.Kind.WOLF
		"ruins", "camp", "bulwark":
			pool = [ENEMY.Kind.SKELETON, ENEMY.Kind.SPIDER, ENEMY.Kind.SLIME, ENEMY.Kind.SKELETON]
		"caster":
			pool = [ENEMY.Kind.SKELETON, ENEMY.Kind.SLIME, ENEMY.Kind.BAT]
			elite_kind = ENEMY.Kind.MUSHROOM
	var count := clampi(6 + int(float(level - 1) / 2.0), 6, 12)
	if group.road:
		count = clampi(3 + int(float(level - 1) / 3.0), 3, 6)
	elif kind == "opening":
		pool = [ENEMY.Kind.SKELETON, ENEMY.Kind.SLIME]
		count = 6
	elif group.elite:
		count = clampi(4 + int(float(level) / 3.0), 4, 8)
	elif group.wave > 0:
		count = clampi(count - 2, 4, 8)
	var result: Array[int] = []
	if group.elite:
		result.append(elite_kind)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, group.id, group.wave])
	var ranged := 0
	while result.size() < count:
		var candidate: int = pool[rng.randi_range(0, pool.size() - 1)]
		if ENEMY_ROW.is_ranged(candidate):
			ranged += 1
			if group.elite or ranged > 1 or level <= 2:
				candidate = ENEMY.Kind.SKELETON
		result.append(candidate)
	return result


func _positions(group: Dictionary, player_at: Vector2, count: int) -> Array[Vector2]:
	var result: Array[Vector2] = []
	var rect: Rect2 = group.rect
	var pad := minf(CLEARANCE, minf(rect.size.x, rect.size.y) * 0.20)
	var inner := rect.grow(-pad)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, group.id, group.wave, "points"])
	for sample in count * 22 + 18:
		if result.size() == count:
			break
		var candidate: Vector2 = group.center
		if group.road or sample > count * 11:
			candidate = inner.position + inner.size * Vector2(rng.randf(), rng.randf())
		elif sample > 0:
			var angle := rng.randf() * TAU
			var radius := sqrt(rng.randf()) * float(group.spread)
			candidate += Vector2.from_angle(angle) * radius
		if rect.has_point(candidate) and _valid_position(candidate, player_at, result):
			result.append(candidate)
	return result


func _valid_position(at: Vector2, player_at: Vector2, chosen: Array) -> bool:
	if at.distance_squared_to(player_at) < SPAWN_DISTANCE * SPAWN_DISTANCE or not field.lab_can_walk(at, CLEARANCE):
		return false
	for entry: Dictionary in owned_enemies:
		var body: Variant = entry.get("body")
		if is_instance_valid(body) and at.distance_squared_to(body.position) < SPACING * SPACING:
			return false
	for other: Vector2 in chosen:
		if at.distance_squared_to(other) < SPACING * SPACING:
			return false
	return true


func _pack_load() -> int:
	return owned_enemies.size()


func _spawn_wave(group: Dictionary, point_of_view: Vector2) -> bool:
	var room := MAX_LIVE - _pack_load()
	if room <= 0:
		return false
	if group.elite and (group.points.is_empty() or not _valid_position(group.points[0], point_of_view, [])):
		return false
	var made := 0
	for i in mini(room, mini(group.recipe.size(), group.points.size())):
		var at: Vector2 = group.points[i]
		if not _valid_position(at, point_of_view, []):
			continue
		var is_elite: bool = group.elite and made == 0
		var kind: int = group.recipe[0] if is_elite else group.recipe[i]
		var entry := _spawn(group, at, kind, is_elite, true, i)
		if not entry.is_empty():
			made += 1
	if made == 0:
		return false
	group.alive = made
	group.points.clear()
	group.recipe.clear()
	group.state = "active"
	group.remaining = 0.0
	return true


func _spawn(group: Dictionary, at: Vector2, kind: int, elite: bool, arrival: bool, slot: int) -> Dictionary:
	var row: Variant = field.enemy_config.row_for_kind(kind)
	if row == null:
		for fallback: int in FALLBACK:
			row = field.enemy_config.row_for_kind(fallback)
			if row != null:
				break
	if row == null:
		return {}
	# ordinary_spawn preserves game's paced materials/coins and attack token
	# accounting. The separate elite flag lets Field award its elite drops.
	var entry: Dictionary = field.add_enemy_at(row, at, ENEMY.ROAMING_ELITE_HP_SCALE if elite else 1.0, true, false)
	if entry.is_empty():
		return entry
	entry.elite = elite
	if elite:
		entry.expedition_elite = true
		if entry.body is ENEMY:
			entry.body.set_farm_elite()
	entry.expedition_group = group.id
	entry.expedition_slot = slot
	entry.expedition_kind = row.kind
	entry.expedition_area = group.rect
	owned_enemies.append(entry)
	if arrival and entry.body is ENEMY:
		ARRIVAL.begin(entry)
	return entry


func defeat(entry: Dictionary) -> void:
	var index := owned_enemies.find(entry)
	if index < 0:
		return
	owned_enemies.remove_at(index)
	var group: Dictionary = _groups.get(entry.get("expedition_group"), {})
	if group.is_empty() or group.state != "active":
		return
	group.alive = maxi(0, group.alive - 1)
	if group.alive == 0:
		if not group.elite and group.reinforce and group.wave == 0 and group.level >= 3:
			group.wave = 1
			group.state = "rest"
			group.remaining = BREATH_SECONDS
		else:
			group.state = "cleared"


func _reap_owned() -> void:
	# Both arrays append in birth order. Scan backwards once, skipping event
	# bodies. If an external reorder breaks that order, check the full list.
	var live: Array = field.enemies
	var end := live.size()
	for i in range(owned_enemies.size() - 1, -1, -1):
		var entry := owned_enemies[i]
		if not is_instance_valid(entry.get("body")):
			defeat(entry)
			continue
		var found := live.rfind(entry, end - 1) if end > 0 else -1
		if found >= 0:
			end = found
		elif end == live.size() or not live.has(entry):
			defeat(entry)


func snapshot() -> Dictionary:
	_reap_owned()
	var groups := {}
	for group: Dictionary in _groups.values():
		groups[group.id] = {"state": group.state, "wave": group.wave, "remaining": group.remaining,
			"level": group.level, "recipe": group.recipe.duplicate()}
	var live: Array[Dictionary] = []
	for entry in owned_enemies:
		live.append({"group": entry.expedition_group, "kind": entry.expedition_kind, "elite": entry.elite,
			"slot": entry.expedition_slot, "position": entry.body.position, "hp": entry.hp, "max_hp": entry.max_hp,
			"damage": entry.body.damage_multiplier if entry.body is ENEMY else 1.0,
			"speed": entry.body.speed_multiplier if entry.body is ENEMY else 1.0})
	return {"groups": groups, "live": live}


func restore(state: Dictionary) -> void:
	## Call after setup in a fresh Field; previously awarded kills do not exist in live.
	var saved_groups: Dictionary = state.get("groups", {})
	for id in saved_groups:
		if not _groups.has(id):
			continue
		var group: Dictionary = _groups[id]
		var saved: Dictionary = saved_groups[id]
		group.state = saved.get("state", "idle")
		group.wave = saved.get("wave", 0)
		group.remaining = saved.get("remaining", 0.0)
		group.level = saved.get("level", 1)
		group.recipe = saved.get("recipe", []).duplicate()
		if group.state == "warning":
			group.state = "idle" if group.wave == 0 else "rest"
	for saved: Dictionary in state.get("live", []):
		var id: String = saved.group
		if not _groups.has(id) or _groups[id].state != "active" or saved.hp <= 0.0:
			continue
		var group: Dictionary = _groups[id]
		var at: Vector2 = saved.position
		if not field.lab_can_walk(at, 0.0):
			at = group.center if field.lab_can_walk(group.center, 0.0) else Vector2.INF
		if not at.is_finite():
			continue
		var entry := _spawn(group, at, saved.kind, saved.elite, false, saved.slot)
		if not entry.is_empty():
			entry.hp = minf(saved.hp, saved.max_hp)
			entry.max_hp = saved.max_hp
			if entry.body is ENEMY:
				entry.body.configure_difficulty(saved.get("damage", 1.0), saved.get("speed", 1.0))
			group.alive += 1
	for group: Dictionary in _groups.values():
		if group.state == "active" and group.alive <= 0:
			group.state = "cleared"

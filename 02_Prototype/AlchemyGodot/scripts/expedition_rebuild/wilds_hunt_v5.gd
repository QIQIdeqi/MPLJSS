extends RefCounted
## One hunt per free expedition. Neither terrain generation nor UI owns a roll.
const GRID := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const MIN_LEVEL := 10
const GUARANTEE := 5
const LEGACY_DISTANCE := 15500.0
var entries := {} # chunk -> level at entry (0 means visited in an older save)
var misses := 0
var gate := {}


static func percent(hero_level: int, failed: int) -> int:
	if hero_level < MIN_LEVEL:
		return 0
	if failed >= GUARANTEE - 1:
		return 100
	# 6% at level ten, +9 points per level. Soften long unlucky streaks.
	return mini(100, 6 + 9 * (hero_level - MIN_LEVEL) + 20 * maxi(0, failed - 1))


static func succeeds(world_seed: int, key: Vector2i, hero_level: int, failed: int) -> bool:
	return posmod(hash([world_seed, key, "wilds_hunt_v1"]), 100) < percent(hero_level, failed)


func snapshot() -> Dictionary:
	return {"version":1, "entries":entries.duplicate(), "misses":misses,
		"position":gate.get("position", Vector2.INF)}


func restore(data: Dictionary) -> Vector2:
	entries = data.get("entries", {}).duplicate()
	misses = clampi(int(data.get("misses", 0)), 0, GUARANTEE - 1)
	return data.get("position", Vector2.INF)


func enter(chunk: Dictionary, space: SPACE, routes: Dictionary, at: Vector2, hero_level: int) -> Vector2:
	var key: Vector2i = chunk.key
	entries[key] = hero_level
	if hero_level < MIN_LEVEL:
		return Vector2.INF
	var pads := _pads(chunk, space)
	if pads.is_empty():
		return Vector2.INF
	# Test final dressed collision. The 28 px path is conservative for 16 px
	# feet. Project a seam tile one cell inward past the grid's padded edge.
	var nav: AStarGrid2D = routes.get(27.0)
	if not nav:
		nav = GRID.build(space, 28.0)
	var entry := space.point_cell(at).clamp(Vector2i.ONE, space.dims - Vector2i(2, 2))
	if nav.is_point_solid(entry):
		return Vector2.INF
	var pick := posmod(hash([chunk.seed, key, "boss_anchor"]), pads.size())
	for i in pads.size():
		var pad := pads[(pick + i) % pads.size()]
		if nav.get_id_path(entry, space.point_cell(pad)).is_empty():
			continue
		if succeeds(chunk.seed, key, hero_level, misses):
			return pad
		misses += 1
		break
	return Vector2.INF


static func _pads(chunk: Dictionary, space: SPACE, old_spawn := Vector2.INF) -> Array[Vector2]:
	var valid: Array[Vector2] = []
	for at: Vector2 in chunk.boss_candidates:
		if not space.clear_at(at, 55.0) or (old_spawn.is_finite() and at.distance_to(old_spawn) < LEGACY_DISTANCE):
			continue
		var occupied := false
		for site: Dictionary in chunk.sites:
			if not site.get("major", false) and at.distance_to(site.position) < float(site.get("radius", 140.0)) + 110.0:
				occupied = true
				break
		# On new runs, packs can already be mounted by the time we enter.
		if not old_spawn.is_finite():
			for spot in chunk.combat_sites:
				var center: Vector2 = spot if spot is Vector2 else spot.position
				if at.distance_to(center) < 270.0:
					occupied = true
					break
		if not occupied:
			valid.append(at)
	return valid


static func legacy_position(chunk: Dictionary, spawn: Vector2) -> Vector2:
	var space := SPACE.new()
	space.setup(chunk)
	var pads := _pads(chunk, space, spawn)
	if pads.is_empty():
		return Vector2.INF
	return pads[posmod(hash([chunk.seed, chunk.key, "boss_anchor"]), pads.size())]

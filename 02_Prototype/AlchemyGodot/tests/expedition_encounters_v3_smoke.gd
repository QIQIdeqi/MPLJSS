extends SceneTree

const DIRECTOR := preload("res://scripts/expedition_rebuild/encounters_v3.gd")
const WAVES := preload("res://levels/first_level_enemies.tres")
const ENEMY := preload("res://scripts/field_enemy.gd")
const LAYOUT := preload("res://scripts/expedition_rebuild/topology_v3.gd")
const GRID_SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")

class FieldFixture extends Node2D:
	var player := Node2D.new()
	var level := 5
	var enemy_config := WAVES
	var enemies: Array[Dictionary] = []
	var playable: Array
	var solid: Array
	var grid_space: RefCounted

	func _ready() -> void:
		add_child(player)

	func lab_can_walk(point: Vector2, radius := 0.0) -> bool:
		if grid_space != null:
			return grid_space.clear_at(point, radius)
		for rect: Rect2 in solid:
			if rect.grow(radius).has_point(point):
				return false
		for rect: Rect2 in playable:
			if rect.grow(-radius).has_point(point):
				return true
		return false

	func add_enemy_at(row, at: Vector2, scale_hp: float, ordinary: bool, random_event: bool) -> Dictionary:
		var body := Node2D.new()
		add_child(body)
		body.position = at
		var entry := {"body": body, "kind": row.kind, "ordinary_spawn": ordinary, "event_spawn": random_event,
			"hp": scale_hp * 20.0, "max_hp": scale_hp * 20.0}
		enemies.append(entry)
		return entry

var _checks := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		push_error(msg)
		_failed += 1

func _fixture() -> Dictionary:
	var west := Rect2(0, 0, 1380, 800)
	var crypt := Rect2(0, 1450, 960, 150)
	var arena := Rect2(1300, 1370, 570, 440)
	return {"seed": 733, "id": "encounters_test", "start": Vector2(80, 395),
		"grid": {"cell_size": 30.0, "size": Vector2i(64, 60), "open": []},
		"neutral_floor": [west, crypt, arena], "neutral_solid": [Rect2(745, 395, 255, 108)],
		"areas": [
			{"id": "entry", "kind": "entry", "section": "surface", "center": Vector2(105, 395), "rect": Rect2(0, 270, 270, 250)},
			{"id": "orchard", "kind": "hub", "section": "surface", "center": west.get_center(), "rect": west},
			{"id": "crypt", "kind": "dungeon", "section": "crypt", "center": crypt.get_center(), "rect": crypt},
			{"id": "arena", "kind": "arena", "section": "crypt", "center": arena.get_center(), "rect": arena},
		],
		"paths": [
			{"id": "main", "kind": "wide", "width": 320, "points": [Vector2(80,395), Vector2(730,395), Vector2(1120,575)]},
			{"id": "crypt", "kind": "corridor", "width": 140, "points": [Vector2(55,1522), Vector2(890,1522)]},
		],
		"landmarks": [{"id": "granary", "kind": "hall", "area": "orchard", "position": Vector2(880, 180)}],
		"elites": [{"id": "guard", "kind": "bulwark", "area": "orchard", "position": Vector2(1160, 220)}],
		"gates": [{"position": Vector2(1270, 620), "arrival": Vector2(1470, 1600)}],
	}

func _open_fixture(map: Dictionary) -> FieldFixture:
	var field := FieldFixture.new()
	root.add_child(field)
	field.playable = map.neutral_floor
	field.solid = map.neutral_solid
	field.player.position = map.start
	return field

func _kill(field: FieldFixture, director: RefCounted) -> void:
	for entry: Dictionary in director.owned_enemies.duplicate():
		field.enemies.erase(entry)
		director.defeat(entry)
		entry.body.queue_free()

func _run() -> void:
	var map := _fixture()
	var field := _open_fixture(map)
	var director := DIRECTOR.new()
	director.setup(field, map)
	var anchors := director.encounter_anchors()
	var tags := {}
	var path_waves: Array = []
	for a in anchors:
		tags[a.role] = true
		if String(a.id).begins_with("path:main"):
			path_waves.append(a)
		_expect(a.position.distance_to(map.start) >= DIRECTOR.ENTRY_PAD and field.lab_can_walk(a.position, 24),
			"All semantic anchors are on validated terrain, not at the entry")
		_expect(not map.areas[3].rect.has_point(a.position), "Arena does not add ordinary encounter bands")
	_expect(tags.has("intro") and tags.has("route") and tags.has("corridor") and tags.has("flank") and tags.has("elite"),
		"Opening, continuous route, corridor, flank and elite are distinct roles")
	_expect(path_waves.size() >= 2, "The wide route hosts multiple separate forward groups, not one rectangular trigger")
	_expect(director.elite_states.has("guard"), "Existing elite UI contract preserved")
	director.advance(0.05)
	var warned := director.warning_points.duplicate()
	_expect(warned.size() >= 4 and field.enemies.is_empty() and String(warned[0].id).begins_with("intro:"),
		"Opening announces a single pack before spawning")
	for p in warned:
		_expect(p.position.x - field.player.position.x >= DIRECTOR.SPAWN_DISTANCE * 0.62,
			"Opening is ahead only, never a 360-degree raid")
	director.advance(0.31)
	_expect(field.enemies.is_empty(), "No early arrivals during advance warning")
	director.advance(0.32)
	var intro_count := field.enemies.size()
	_expect(intro_count >= 4 and intro_count <= 5, "Existing opening difficulty remains measurable")
	for entry: Dictionary in field.enemies:
		_expect(entry.ordinary_spawn and not entry.event_spawn and not entry.elite,
			"Existing normal rewards and attack budgets preserved")
	var survivor: Dictionary = field.enemies[0]
	survivor.hp = 9.0
	field.player.position = Vector2(85, 1525)
	director.activate_section("crypt")
	_expect(not field.enemies.has(survivor) and not survivor.body.visible,
		"Live surface enemies do not consume the dungeon attack/arrival budget")
	var saved: Dictionary = director.snapshot()
	_expect(saved.live.size() == intro_count, "Snapshot preserves enemies parked in another section")
	director.advance(0.02)
	director.advance(0.65)
	_expect(field.enemies.size() >= 2 and field.enemies.size() < 5,
		"Short hallway spawns less than a surface clear can host")
	for entry in field.enemies:
		_expect(entry.kind in [ENEMY.Kind.SKELETON, ENEMY.Kind.WOLF], "Corridor recipe emphasizes short-range stock threats")
	_kill(field, director)
	field.player.position = Vector2(825, 578)
	director.activate_section("surface")
	_expect(field.enemies.has(survivor) and survivor.hp == 9.0 and survivor.body.visible,
		"Returning restores the same damaged survivor; no duplicated kills or heal")
	_kill(field, director)
	director.advance(0.02)
	director.advance(0.65)
	_expect(field.enemies.size() >= 6, "Wide foreground pack supplies a kill-density crest")
	_kill(field, director)
	field.player.position = Vector2(1120, 390)
	for loop in 7:
		director.advance(1.0)
		var elites := field.enemies.filter(func(e): return e.elite)
		if not elites.is_empty():
			_expect(elites.size() == 1 and elites[0].expedition_elite and elites[0].ordinary_spawn,
				"Existing elite drop flag and independent ledger preserved")
			_kill(field, director)
			break
		_kill(field, director)
	_expect(director.elite_states.guard.state == "cleared", "Elite state is stable and once-only after its pack is killed")
	field.queue_free()
	for seed in [26, 27, 28]:
		_test_generation(seed)
	print("EXPEDITION_ENCOUNTERS_V3 ", _checks - _failed, "/", _checks, " checks pass")
	quit(0 if _failed == 0 else 1)

func _test_generation(seed: int) -> void:
	var map: Dictionary = LAYOUT.generate(seed)
	var field := FieldFixture.new()
	root.add_child(field)
	field.grid_space = GRID_SPACE.new()
	field.grid_space.setup(map)
	field.player.position = map.start
	var director := DIRECTOR.new()
	director.setup(field, map)
	var anchors := director.encounter_anchors()
	var openings := 0
	var corridors := {}
	var surface_routes := 0
	var bad := false
	for anchor in anchors:
		var p: Vector2 = anchor.position
		bad = bad or not field.lab_can_walk(p, DIRECTOR.CLEARANCE)
		bad = bad or String(anchor.section).begins_with("arena_")
		if anchor.role == "intro":
			openings += 1
		elif anchor.role == "route" and anchor.section == "surface":
			surface_routes += 1
		if anchor.role == "corridor":
			corridors[anchor.section] = true
	_expect(not bad and openings == 1 and director.elite_states.size() == map.elites.size(),
		"Seed %d: one entry approach, all configured elites, legal and non-arena placements" % seed)
	_expect(surface_routes >= 6 and corridors.has("dungeon_mill") and corridors.has("dungeon_crypt")
		and corridors.has("dungeon_hall"), "Seed %d: connected route density and three differently scoped corridor families" % seed)
	for anchor in anchors:
		if anchor.role != "intro":
			continue
		var nav := LAYOUT.build_navigation(map)
		var path := LAYOUT.find_path(nav, map.start, anchor.position)
		var first_warning := ""
		for point in path:
			field.player.position = point
			director.advance(0.085)
			if not director.warning_points.is_empty():
				first_warning = director.warning_points[0].id
				break
		_expect(first_warning.begins_with("intro:"), "Seed %d: approaching on actual nav triggers the authored opening before other packs" % seed)
	field.queue_free()

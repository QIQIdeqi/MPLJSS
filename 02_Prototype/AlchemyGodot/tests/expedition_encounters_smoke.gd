extends SceneTree

const DIRECTOR := preload("res://scripts/expedition_lab/encounters.gd")
const ENEMY := preload("res://scripts/field_enemy.gd")
const TOPOLOGY := preload("res://scripts/expedition_lab/topology.gd")
const SPACE := preload("res://scripts/expedition_lab/play_space.gd")
const WAVES := preload("res://levels/first_level_enemies.tres")

class MockField extends Node2D:
	var player := Node2D.new()
	var level := 1
	var enemy_config := WAVES
	var enemies: Array[Dictionary] = []
	var space := SPACE.new()

	func _ready() -> void:
		add_child(player)

	func lab_can_walk(p: Vector2, radius: float) -> bool:
		return space.clear_at(p, radius)

	func add_enemy_at(row, at: Vector2, hp_scale: float, ordinary: bool, event: bool) -> Dictionary:
		var body := Node2D.new()
		add_child(body)
		body.position = at
		var entry := {"body": body, "ordinary_spawn": ordinary, "event_spawn": event,
			"hp": 10.0 * hp_scale, "max_hp": 10.0 * hp_scale, "kind": row.kind}
		enemies.append(entry)
		return entry

var _checks := 0
var _errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_errors += 1
		push_error(label)

func _run() -> void:
	for seed in [26, 27, 28]:
		_test_actual_opening(seed)
	_test_roads_and_wide_packs()
	_test_elite_profiles()
	_test_generated_elite_sites()
	_test_snapshot()
	print("EXPEDITION_ENCOUNTERS ", _checks - _errors, "/", _checks, " checks pass")
	quit(0 if _errors == 0 else 1)

func _make(map: Dictionary, level := 1) -> MockField:
	var field := MockField.new()
	root.add_child(field)
	field.space.setup(map)
	field.player.position = map.start
	field.level = level
	return field

func _kill(field: MockField, director: RefCounted) -> void:
	for entry: Dictionary in director.owned_enemies.duplicate():
		field.enemies.erase(entry)
		director.defeat(entry)
		entry.body.queue_free()

func _test_actual_opening(seed: int) -> void:
	var map: Dictionary = TOPOLOGY.generate(seed)
	var field := _make(map)
	var director := DIRECTOR.new()
	director.setup(field, map)
	director.advance(0.02)
	_expect(not director.warning_points.is_empty() and field.enemies.is_empty(), "Seed %d: warn before real opening pack" % seed)
	var known: Array[Vector2] = []
	for point in director.warning_points:
		known.append(point.position)
	director.advance(DIRECTOR.WARNING_SECONDS * 0.7)
	_expect(field.enemies.is_empty(), "Seed %d: no monsters before the warning completes" % seed)
	director.advance(DIRECTOR.WARNING_SECONDS * 0.4)
	var count := field.enemies.size()
	_expect(count >= 4 and count <= 6, "Seed %d: opening is a visible group of 4–6" % seed)
	for entry in field.enemies:
		_expect(known.has(entry.body.position) and field.lab_can_walk(entry.body.position, DIRECTOR.CLEARANCE) 			and entry.body.position.distance_to(field.player.position) >= DIRECTOR.SPAWN_DISTANCE
			and entry.ordinary_spawn and not entry.event_spawn and not entry.elite,
			"Seed %d: pre-marked valid spawn, no on-player arrival, ordinary loot/attack budget" % seed)
	_kill(field, director)
	for i in 12:
		director.advance(1.0)
	_expect(field.enemies.is_empty() and director.warning_points.is_empty(), "Seed %d: entrance cannot be farmed in place" % seed)
	field.queue_free()

func _fixture(profile: String, elite := "", as_road := false) -> Dictionary:
	var region := Rect2(0, 0, 880, 570)
	var at := Vector2(210, 270)
	var road := Rect2(50, 180, 560, 190)
	var areas: Array = [] if as_road else [{"id": profile, "kind": "safe" if not elite.is_empty() else "field",
		"rect": region, "center": Vector2(500, 270)}]
	var roads: Array = [{"a": "test1", "b": "test2", "kind": "pass", "rect": road}] if as_road else []
	var elites: Array = [] if elite.is_empty() else [{"id": "test_elite", "area": profile, "kind": elite, "position": Vector2(360, 270)}]
	return {"seed": 26, "id": "fixture", "bounds": region, "walkable": [road] if as_road else [region],
		"obstacles": [], "start": at, "areas": areas, "roads": roads, "elites": elites, "gates": []}

func _test_roads_and_wide_packs() -> void:
	var road_map := _fixture("ridge", "", true)
	var road_field := _make(road_map, 6)
	var road_director := DIRECTOR.new()
	road_director.setup(road_field, road_map)
	road_director.advance(0.02)
	road_director.advance(0.8)
	var road_count := road_field.enemies.size()
	_expect(road_count == 4, "Road encounter has modest pressure below the clearing's quota")
	_kill(road_field, road_director)
	for i in 5:
		road_director.advance(2.0)
	_expect(road_director.owned_enemies.is_empty(), "Road patrol is finite")
	road_field.queue_free()
	var map := _fixture("orchard")
	var field := _make(map, 6)
	var director := DIRECTOR.new()
	director.setup(field, map)
	director.advance(0.02)
	director.advance(0.8)
	_expect(field.enemies.size() >= 7 and field.enemies.size() > road_count, "Wide orchard gives a stronger kill-density peak")
	_kill(field, director)
	director.advance(0.6)
	_expect(director.warning_points.is_empty() and field.enemies.is_empty(), "No reinforcements before the recovery breath")
	director.advance(0.8)
	_expect(not director.warning_points.is_empty() and field.enemies.is_empty(), "One finite reinforcing wave also has an announcement")
	director.advance(0.9)
	_expect(not field.enemies.is_empty(), "Reinforcing wave arrives")
	_kill(field, director)
	for i in 6:
		director.advance(2.0)
	_expect(field.enemies.is_empty() and director.warning_points.is_empty(), "No third wave")
	field.queue_free()

func _test_elite_profiles() -> void:
	for profile in {"ambush": ENEMY.Kind.WOLF, "bulwark": ENEMY.Kind.SKELETON, "caster": ENEMY.Kind.MUSHROOM}:
		var map := _fixture("elite_area", profile)
		var field := _make(map, 5)
		var director := DIRECTOR.new()
		director.setup(field, map)
		director.advance(0.02)
		_expect(director.elite_states.test_elite.state == "warning" and not director.warning_points.is_empty(),
			"%s gives warning and public elite-state link" % profile)
		field.player.position = Vector2(680, 270)
		director.advance(1.0)
		_expect(director.elite_states.test_elite.state == "idle" and field.enemies.is_empty(),
			"%s aborts warning when approached then abandoned" % profile)
		field.player.position = map.start
		director.advance(0.02)
		director.advance(1.0)
		var elites: Array = field.enemies.filter(func(entry): return entry.elite)
		_expect(elites.size() == 1 and elites[0].kind == {"ambush": ENEMY.Kind.WOLF, "bulwark": ENEMY.Kind.SKELETON, "caster": ENEMY.Kind.MUSHROOM}[profile] 			and elites[0].expedition_elite and elites[0].ordinary_spawn and elites[0].hp > 20.0,
			"%s reuses distinct stock creature with elite flag, HP bonus and ordinary attack budget" % profile)
		_kill(field, director)
		director.advance(3.0)
		_expect(director.elite_states.test_elite.state == "cleared" and field.enemies.is_empty(),
			"%s resolves once and exposes cleared gate signal state" % profile)
		field.queue_free()

func _test_generated_elite_sites() -> void:
	for seed in [26, 27, 28]:
		var map: Dictionary = TOPOLOGY.generate(seed)
		for elite: Dictionary in map.elites:
			var field := _make(map, 6)
			var director := DIRECTOR.new()
			director.setup(field, map)
			field.player.position = elite.position
			var nav := TOPOLOGY.build_navigation(map)
			var ok := false
			for tick in 18:
				director.advance(0.90)
				var reachable := true
				for entry in field.enemies:
					reachable = reachable and not TOPOLOGY.find_path(nav, field.player.position, entry.body.position).is_empty()
				if not reachable:
					break
				var was_active: bool = director.elite_states[elite.id].state == "active"
				_kill(field, director)
				if was_active:
					ok = director.elite_states[elite.id].state == "cleared"
					break
			_expect(ok, "Seed %d %s: built-in elite spawns on a reachable tile and clears along with its cohort" % [seed, elite.id])
			field.queue_free()

func _test_snapshot() -> void:
	var map := _fixture("forest")
	var field := _make(map, 4)
	var src := DIRECTOR.new()
	src.setup(field, map)
	src.advance(0.02)
	src.advance(0.8)
	var killed_position := Vector2.INF
	if field.enemies.size() >= 2:
		var defeated := field.enemies.pop_back() as Dictionary
		killed_position = defeated.body.position
		src.defeat(defeated)
		defeated.body.queue_free()
		field.enemies[0].hp = 4.0
	var state: Dictionary = src.snapshot()
	var other_field := _make(map, 5)
	var dst := DIRECTOR.new()
	dst.setup(other_field, map)
	dst.restore(state)
	var saved: Array = state.live
	var ok := saved.size() == other_field.enemies.size() and saved.size() >= 6
	for i in saved.size():
		if i >= other_field.enemies.size():
			ok = false
			break
		var entry := other_field.enemies[i]
		ok = ok and entry.hp == saved[i].hp and entry.body.position == saved[i].position 			and entry.kind == saved[i].kind and entry.body.position != killed_position
	_expect(ok, "Return restores damaged survivors, kinds and positions without respawning already killed mobs")
	field.queue_free()
	other_field.queue_free()

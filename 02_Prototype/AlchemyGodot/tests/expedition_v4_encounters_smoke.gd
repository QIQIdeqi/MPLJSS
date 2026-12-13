extends SceneTree

const DIRECTOR := preload("res://scripts/expedition_rebuild/encounters_v4.gd")
const V3 := preload("res://scripts/expedition_rebuild/encounters_v3.gd")
const GRID := preload("res://scripts/expedition_rebuild/grid_space.gd")
const WAVES := preload("res://levels/first_level_enemies.tres")
const ENEMY := preload("res://scripts/field_enemy.gd")
const V4_MAP := "res://scripts/expedition_rebuild/topology_v4.gd"

class FixtureField extends Node2D:
	var player := Node2D.new()
	var enemy_config := WAVES
	var level := 8
	var enemies: Array[Dictionary] = []
	var open: Array[Rect2] = []
	var solid: Array[Rect2] = []
	var grid: RefCounted

	func _ready() -> void:
		add_child(player)

	func lab_can_walk(at: Vector2, radius: float = 0.0) -> bool:
		if grid != null:
			return grid.clear_at(at, radius)
		for block in solid:
			if block.grow(radius).has_point(at):
				return false
		for rect in open:
			if rect.grow(-radius).has_point(at):
				return true
		return false

	func add_enemy_at(row, at: Vector2, hp_scale: float, ordinary: bool, event: bool) -> Dictionary:
		var body := Node2D.new()
		add_child(body)
		body.position = at
		var enemy := {"body": body, "kind": row.kind, "ordinary_spawn": ordinary, "event_spawn": event,
			"hp": 20.0 * hp_scale, "max_hp": 20.0 * hp_scale}
		enemies.append(enemy)
		return enemy

var checks := 0
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		push_error(label)
		errors += 1

func _run() -> void:
	var field := FixtureField.new()
	root.add_child(field)
	var yard := Rect2(0, 0, 1790, 1090)
	var tunnel := Rect2(0, 1700, 1100, 128)
	var blocked := Rect2(1050, 533, 230, 180)
	field.open = [yard, tunnel]
	field.solid = [blocked]
	field.player.position = Vector2(80, 560)
	var map := {"seed": 44, "edition": 4, "start": field.player.position, "areas": [
			{"id": "orchard", "section": "surface", "kind": "hub", "rect": yard, "center": yard.get_center()},
			{"id": "tunnel", "section": "crypt", "kind": "dungeon", "rect": tunnel, "center": tunnel.get_center()},
		], "sections": [
			{"id": "surface", "bounds": yard}, {"id": "crypt", "bounds": tunnel},
		], "paths": [
			{"id": "orchard_cross", "a": "from", "b": "orchard", "kind": "wide", "section": "surface",
				"points": [Vector2(85, 495), Vector2(1500, 495)]},
			{"id": "tight_link", "a": "tunnel", "b": "unused", "kind": "tunnel", "width": 126.0, "section": "crypt",
				"points": [Vector2(55, 1764), Vector2(1030, 1764)]},
		], "gates": [{"position": Vector2(1540, 790), "arrival": Vector2(38, 1764)}]}
	var director := DIRECTOR.new()
	director.setup(field, map)
	var anchors := director.encounter_anchors()
	var wide: Array[Dictionary] = []
	var hall: Array[Dictionary] = []
	var intro := 0
	for item in anchors:
		if item.has("wide_poi"):
			wide.append(item)
		if item.role == "corridor":
			hall.append(item)
		if item.role == "intro":
			intro += 1
	_check(intro == 1, "Expansion does not add a second opening ambush")
	_check(wide.size() >= 3 and wide.size() <= 5, "Large clearing gains several spaced beats, not a crowd multiplier")
	for item in wide:
		_check(field.lab_can_walk(item.position, 24.0)
			and director._lane_clear(item.position, item.retreat, 11.0)
			and item.retreat.distance_to(item.position) >= DIRECTOR.RETREAT_DEPTH - 1.0,
			"Beat plus retreat lane are usable within the same continuous map")
		_check(item.position.distance_to(map.gates[0].position) >= DIRECTOR.GATE_PAD,
			"Wide encounter never lands on a safe transition")
	wide.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.position.x < b.position.x)
	for i in range(1, wide.size()):
		_check(wide[i].position.distance_to(wide[i - 1].position) >= DIRECTOR.WIDE_PACK_GAP - 1.0,
			"Wide beats do not stack on top of each other")
	_check(hall.size() <= 3 and hall.size() >= 1, "A long narrow link gets fewer, spaced encounters")
	for item in hall:
		var group: Dictionary = director._groups[item.id]
		group.level = 8
		var kinds := director._recipe(group)
		_check(kinds.size() <= 5 and kinds.all(func(k: int) -> bool: return k in [ENEMY.Kind.SKELETON, ENEMY.Kind.WOLF]),
			"Long narrow route keeps batches short-range and small instead of scaling size")
	_check(DIRECTOR.MAX_LIVE == V3.MAX_LIVE, "Total live enemy cap is unchanged")
	if wide.size() >= 2:
		_test_pressure(field, director, wide[0], wide[1])
	field.queue_free()
	if ResourceLoader.exists(V4_MAP):
		_test_generated(load(V4_MAP))
	else:
		print("EXPEDITION_V4_ENCOUNTERS real topology not present; representative fixture only")
	print("EXPEDITION_V4_ENCOUNTERS ", checks - errors, "/", checks, " checks pass")
	quit(0 if errors == 0 else 1)

func _test_pressure(field: FixtureField, director: RefCounted, first: Dictionary, second: Dictionary) -> void:
	var group_a: Dictionary = director._groups[first.id]
	var group_b: Dictionary = director._groups[second.id]
	group_a.state = "active"
	group_a.alive = 8
	var point: Vector2 = first.position.lerp(second.position, 0.5)
	_check(not director._nearby(group_b, point), "An adjacent wave waits while the preceding crest is active")
	group_a.alive = 4
	_check(director._nearby(group_b, point), "Advancing wave can be primed before killing the last straggler")
	group_a.alive = 8
	_check(director._nearby(group_b, second.position), "Player can deliberately bypass a beat and commit farther down the route")
	group_a.state = "cleared"
	group_b.level = 8
	var recipe: Array = director._recipe(group_b)
	var ranged := recipe.filter(func(k): return k in [ENEMY.Kind.SPIDER, ENEMY.Kind.MUSHROOM, ENEMY.Kind.WATER_SPIRIT])
	_check(recipe.size() in range(4, 12) and ranged.size() <= 1, "Wide waves use existing masses of ordinary mobs without stacking ranged threats")
	for p in director._positions(group_b, point, recipe.size()):
		_check(p.distance_to(second.retreat) >= 66.0 and field.lab_can_walk(p, 24.0),
			"Announced positions leave the retreat apron and obstacles clear")

func _test_generated(topology: Script) -> void:
	for seed in [26, 27, 28]:
		var map: Dictionary = topology.generate(seed)
		var field := FixtureField.new()
		root.add_child(field)
		field.grid = GRID.new()
		field.grid.setup(map)
		field.player.position = map.start
		var director := DIRECTOR.new()
		director.setup(field, map)
		var zones := {}
		var invalid := false
		var total := 0
		var corridors := 0
		for anchor: Dictionary in director.encounter_anchors():
			invalid = invalid or not field.lab_can_walk(anchor.position, 24.0)
			invalid = invalid or String(anchor.section).begins_with("arena_")
			if anchor.role == "corridor":
				corridors += 1
			if anchor.has("wide_poi"):
				zones[anchor.wide_poi] = int(zones.get(anchor.wide_poi, 0)) + 1
				invalid = invalid or not director._lane_clear(anchor.position, anchor.retreat, 13.0)
				total += 1
		_check(not invalid and director.elite_states.size() == map.elites.size(),
			"Seed %d: prior and expanded elites keep valid separated placements" % seed)
		var multipart := 0
		for n in zones.values():
			multipart += int(n >= 2)
		_check(multipart >= 2 and corridors > 0,
			"Seed %d: multiple authentic wide sites have multi-stage play, while tunnels retain some encounters" % seed)
		print("V4_SEED ", seed, " wide beats=", total, " multibeat POI=", multipart, " corridors=", corridors)
		field.queue_free()

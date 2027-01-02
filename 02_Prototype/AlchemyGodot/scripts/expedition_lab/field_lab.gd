extends "res://scripts/field.gd"
## Isolated, data-driven playable test. No production catalog / unlock mutations.

const TOPOLOGY := preload("res://scripts/expedition_lab/topology.gd")
const SCENERY := preload("res://scripts/expedition_lab/scenery.gd")
const ENCOUNTERS := preload("res://scripts/expedition_lab/encounters.gd")
const SPACE := preload("res://scripts/expedition_lab/play_space.gd")
const MAP_UI := preload("res://scripts/expedition_lab/lab_map.gd")
const SCENE := "res://scenes/expedition_lab/greyford_expedition.tscn"
const GATE_TINT := Color("#d1ad75")
const SIDE_TINT := Color("#c4a7dc")
const EXIT_TINT := Color("#9cc5bd")

var layout: Dictionary = {}
var space := SPACE.new()
var encounter = ENCOUNTERS.new()
var nav: AStarGrid2D
var discovered: Dictionary = {}
var cleared_bosses: Dictionary = {}
var nearest_gate: Dictionary = {}
var current_area := ""
var arena_gate: Dictionary = {}
var area_index: Dictionary = {}
var path_cache: Dictionary = {}
var path_epoch := -1
var topology_ui: Control
var _scenery: Node3D
var _finished_by_death := false
var _seed_prepared := false
var _stone_posts: Array[Rect2] = []

func _ready() -> void:
	if not _seed_prepared:
		field_seed = 26
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--expedition-seed="):
				field_seed = maxi(1, arg.get_slice("=", 1).to_int())
	layout_preset = NORMAL_LAYOUT
	super._ready()
	if not startup_complete:
		return
	encounter.setup(self, layout)
	topology_ui = MAP_UI.new()
	$Interface.add_child(topology_ui)
	topology_ui.setup(self)
	_refresh_location()
	# The lab's demonstration spell must never leak into a resumed campaign.
	if not quality_battle and not has_method("is_campaign_stream"):
		alchemy_system.skills.add_skill(&"sk_fireball")
	queue_redraw()

func profile_path() -> String:
	return ""

func is_infinite_field() -> bool:
	return false

func follows_player_combat_canvas() -> bool:
	return true

func active_map_bounds() -> Rect2:
	return layout.get("bounds", MAP)

func generate_field(_boss_stage: bool, layout_seed: int) -> bool:
	layout = {}
	for offset in [0, 137, 271]:
		var candidate := TOPOLOGY.generate(layout_seed + int(offset))
		var candidate_nav := TOPOLOGY.build_navigation(candidate)
		if _valid_manifest(candidate, candidate_nav):
			layout = candidate
			nav = candidate_nav
			break
	if layout.is_empty():
		var fallback := TOPOLOGY.generate(26)
		var fallback_nav := TOPOLOGY.build_navigation(fallback)
		if not _valid_manifest(fallback, fallback_nav):
			return false
		layout = fallback
		nav = fallback_nav
	terrain_seed = int(layout.seed)
	space.setup(layout)
	area_index.clear()
	for area: Dictionary in layout.areas:
		area_index[String(area.id)] = area
	spawn_position = layout.start
	player.position = spawn_position
	player.movement_bounds = layout.bounds
	player.clamp_to_battle_bounds = true
	for rect: Rect2 in space.solid_rectangles():
		add_block(rect.get_center(), rect.size)
	_bind_stone_posts(true)
	return true

func _valid_manifest(m: Dictionary, route_grid: AStarGrid2D) -> bool:
	if m.is_empty() or m.gates.size() != 6 or m.elites.size() != 3:
		return false
	var main_count := 0
	var rooms: Dictionary = {}
	var portals: Dictionary = {}
	for room: Dictionary in m.areas:
		if rooms.has(room.id):
			return false
		rooms[room.id] = room
		var on_main: bool = not TOPOLOGY.find_path(route_grid, m.start, room.center).is_empty()
		if on_main == (room.kind == "arena"):
			return false
		if on_main:
			main_count += 1
	if m.roads.size() < main_count:
		return false
	for gate: Dictionary in m.gates:
		if not rooms.has(gate.area) or not rooms.has(gate.target) or portals.has(gate.id):
			return false
		if not TOPOLOGY.point_walkable(m, gate.arrival, 15.0) \
				or TOPOLOGY.find_path(route_grid, rooms[gate.area].center, gate.position).is_empty():
			return false
		portals[gate.id] = gate
	for gate: Dictionary in m.gates:
		var back: Dictionary = portals.get(gate.pair_id, {})
		if back.is_empty() or back.target != gate.area or back.area != gate.target \
				or not (rooms[gate.target].rect as Rect2).has_point(gate.arrival):
			return false
	for elite: Dictionary in m.elites:
		if not TOPOLOGY.point_walkable(m, elite.position, 24.0) \
				or TOPOLOGY.find_path(route_grid, m.start, elite.position).is_empty():
			return false
	return true

func add_enemy(_row: ENEMY_ROW, _opening := false, _pack_bearing := INF) -> void:
	# Authored finite encounters own all spawns, including the opening.
	pass

func _advance_ordinary_spawns(delta: float) -> void:
	if not layout.is_empty():
		encounter.advance(delta)
	# Use production combat AI attack reservations, capped separately for ranged.
	_refresh_ordinary_attack_budget(clampi(2 + floori(level * 0.50), 2, 7), clampi(1 + floori(level * 0.20), 1, 3))

## The finite route maps predate streamed thresholds. Their arches are
## permanently open and the interaction still belongs to the paired gate.
## Register only the plinths. The same measured boxes are used for casts,
## A* and movement, with no blockers spawned by the rendering viewport.
func _bind_stone_posts(first_survey: bool) -> Dictionary:
	_stone_posts.clear()
	var displaced := {}
	var pixels := THRESHOLD.PIXELS
	var margin := 16.0
	for gate: Dictionary in layout.gates:
		for side: float in [-1.0, 1.0]:
			var base := MODEL_FOOT.stone_post(first_survey, gate.kind == "boss", side)
			var rect := Rect2(Vector2(gate.position) + base.position * pixels, base.size * pixels)
			add_block(rect.get_center(), rect.size)
			_stone_posts.append(rect)
			var range_box := rect.grow(margin)
			var first := Vector2i(((range_box.position - nav.offset) / nav.cell_size).floor())
			var last := Vector2i(((range_box.end - nav.offset) / nav.cell_size).ceil())
			for y in range(first.y, last.y + 1):
				for x in range(first.x, last.x + 1):
					var cell := Vector2i(x, y)
					if not nav.is_in_boundsv(cell):
						continue
					var point := nav.get_point_position(cell)
					if point.distance_squared_to(point.clamp(rect.position, rect.end)) <= margin * margin:
						# Only record centres that this post actually removed. Never
						# redirect a point previously blocked by the terrain itself.
						if not first_survey and not nav.is_point_solid(cell):
							displaced[cell] = Vector2i(((Vector2(gate.position) - nav.offset) / nav.cell_size).round())
						nav.set_point_solid(cell, true)
	return displaced


func _stone_path_clear(a: Vector2, b: Vector2, radius: float) -> bool:
	var extent := Rect2(a.min(b), (a - b).abs()).grow(radius)
	for box in _stone_posts:
		if not extent.intersects(box, true):
			continue
		var center := box.get_center()
		if not THRESHOLD.clears_part(a - center, b - center, box.size * .5, radius):
			return false
	return true


func _finite_dodge_clear(from: Vector2, at: Vector2) -> bool:
	var radius := (player.get_node("Feet").shape as CircleShape2D).radius if is_instance_valid(player) else 14.0
	return _gate_sweep_clear(from, at, radius) and _stone_path_clear(from, at, radius)


func lab_can_walk(p: Vector2, radius: float = 0.0) -> bool:
	return space.clear_at(p, radius) and _stone_path_clear(p, p, radius)

func _valid_dodge_destination(from: Vector2, at: Vector2) -> bool:
	return space.segment_clear(from, at, 12.0) and _finite_dodge_clear(from, at)

func _clip_terrain_bolt(from: Vector2, to: Vector2) -> Vector2:
	return space.clip(from, to, 1.0)

func _limit_terrain_enemy_motion(from: Vector2, to: Vector2) -> Vector2:
	return space.clip(from, to, 8.0)

func _terrain_enemy_goal(entry: Dictionary, target: Vector2) -> Vector2:
	var body = entry.body
	var from: Vector2 = body.position
	var territory: Rect2 = entry.get("expedition_area", Rect2())
	var local_retreat: bool = territory.has_area() and not territory.grow(290.0).has_point(target)
	if local_retreat:
		target = territory.get_center()
		if from.distance_squared_to(target) < 25.0 * 25.0:
			return from
	# Direct path first; sharing a path per grid cell limits work in dense packs.
	var terrain_open := space.segment_clear(from, target, 10.0)
	if not is_instance_valid(nav) or (terrain_open and _stone_path_clear(from, target, 10.0)):
		return target if local_retreat else Vector2.INF
	if not arena_gate.is_empty() and not terrain_open:
		return from
	var epoch := floori(run_time * 5.0)
	if path_epoch != epoch:
		path_epoch = epoch
		path_cache.clear()
	var key := [Vector2i((from / nav.cell_size).floor()), Vector2i((target / nav.cell_size).floor())]
	if not path_cache.has(key):
		path_cache[key] = TOPOLOGY.find_path(nav, from, target)
	var path: PackedVector2Array = path_cache[key]
	if path.size() <= 1:
		return from
	for i in range(mini(path.size() - 1, 4), 0, -1):
		if space.segment_clear(from, path[i], 8.0) and _stone_path_clear(from, path[i], 10.0):
			return path[i]
	return path[0]

func update_camera(delta: float) -> void:
	if not is_instance_valid(camera):
		return
	camera.zoom = Vector2.ONE * 1.24
	camera.position = camera.position.lerp(player.position, 1.0 if delta <= 0.0 else 1.0 - exp(-11.0 * delta))

func _physics_process(delta: float) -> void:
	if _finished_by_death:
		return
	super._physics_process(delta)
	if not world_controls_blocked():
		_refresh_location()

func _refresh_location() -> void:
	var location := ""
	for item: Dictionary in layout.areas:
		if (item.rect as Rect2).has_point(player.position):
			location = item.id
			discovered[location] = true
			break
	current_area = location
	nearest_gate = {}
	var best := 74.0
	for gate: Dictionary in layout.gates:
		if String(gate.area) != current_area:
			continue
		var d: float = player.position.distance_to(gate.position)
		if d < best:
			best = d
			nearest_gate = gate

func world_controls_blocked() -> bool:
	return super.world_controls_blocked() or (is_instance_valid(topology_ui) and bool(topology_ui.atlas))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and not super.world_controls_blocked():
		if BINDINGS.pressed(event, "world_map") and is_instance_valid(topology_ui):
			topology_ui.toggle_atlas()
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode in [KEY_F6, KEY_F7, KEY_F8]:
			var next_seed := field_seed
			if event.physical_keycode == KEY_F7:
				next_seed += 1
			if event.physical_keycode == KEY_F8:
				next_seed = maxi(1, next_seed - 1)
			get_viewport().set_input_as_handled()
			_restart.call_deferred(next_seed)
			return
	if event.is_action_pressed("interact") and not event.is_echo() and not world_controls_blocked() 			and not _finished_by_death and not nearest_gate.is_empty() and boss_death == null:
		use_gate(nearest_gate)
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)

func _restart(new_seed: int) -> void:
	var fresh = (load(SCENE) as PackedScene).instantiate()
	fresh.field_seed = new_seed
	fresh._seed_prepared = true
	var tree := get_tree()
	tree.root.remove_child(self)
	queue_free()
	tree.root.add_child(fresh)
	tree.current_scene = fresh

func use_gate(gate: Dictionary) -> bool:
	if gate.is_empty() or not area_index.has(String(gate.target)) or _finished_by_death or boss_death != null:
		return false
	if is_instance_valid(boss):
		_remove_active_boss()
	player.position = gate.arrival
	player.velocity = Vector2.ZERO
	player.knockback_time = 0.0
	player.dodge = 0.0
	player._phase_endpoint = Vector2.INF
	clear_combat_effects()
	clear_webs()
	arena_gate.clear()
	var destination: Dictionary = area_index[String(gate.target)]
	if String(gate.kind) == "boss":
		arena_gate = gate.duplicate()
		if not cleared_bosses.has(String(gate.id)):
			_begin_lab_boss(gate, destination)
	_refresh_location()
	update_camera(0.0)
	if is_instance_valid(hd_view):
		hd_view.world_view.update_view(0.0)
	return true

func _begin_lab_boss(gate: Dictionary, area: Dictionary) -> void:
	var forward_gates: Array[String] = []
	for other: Dictionary in layout.gates:
		if String(other.kind) == "boss":
			forward_gates.append(String(other.id))
	forward_gates.sort()
	var ordinal := maxi(0, forward_gates.find(String(gate.id)))
	var styles := [0, 1, 2]
	boss = BOSS.instantiate()
	add_child(boss)
	boss.setup(actors, ordinal == 0, Rect2(50,105,1180,550), styles[ordinal % styles.size()], String(area.label))
	boss.travel_bounds = (area.rect as Rect2).grow(-36.0)
	boss.body.position = area.center
	boss.target = player.position
	# Match this shorter validation run, retaining the existing boss patterns.
	boss.max_hp = 180.0 + 65.0 * ordinal + 23.0 * level
	boss.entry.hp = boss.max_hp
	boss.entry.max_hp = boss.max_hp
	enemies.append(boss.entry)
	player.locked = true

func _remove_active_boss() -> void:
	if not is_instance_valid(boss):
		return
	var old = boss
	boss = null
	enemies.erase(old.entry)
	if is_instance_valid(old.body):
		old.body.queue_free()
	old.queue_free()

func damage_enemy(entry: Dictionary, damage: float, critical := false) -> float:
	if not entry.get("boss", false):
		return super.damage_enemy(entry, damage, critical)
	if not is_instance_valid(boss) or not enemies.has(entry) or damage <= 0.0 or ended:
		return 0.0
	var dealt := minf(damage_with_vulnerability(entry, damage), float(entry.hp))
	entry.hp -= dealt
	show_enemy_hit_feedback(entry, dealt, critical)
	if entry.hp > 0.0:
		return dealt
	var dead_body = boss.body
	defeated_art[dead_body] = boss.art
	enemies.erase(entry)
	cleared_bosses[String(arena_gate.get("id", ""))] = true
	kills += 1
	kills_by_kind[boss.display_name] = int(kills_by_kind.get(boss.display_name, 0)) + 1
	var point: Vector2 = dead_body.position
	boss_death = boss.play_death()
	boss_death.finished.connect(func() -> void:
		remove_defeated(dead_body)
		_remove_active_boss()
		boss_death = null
		if DROP_TABLE.TEST_ALL_MATERIALS:
			spawn_material_rewards(point, _roll_material_drops("boss"))
		for delta_pos in [Vector2(-22, 0), Vector2(0, 18), Vector2(22, 0)]:
			add_pickup(point + delta_pos, 1)
		burst(point, GATE_TINT)
	, CONNECT_ONE_SHOT)
	return dealt

func finish(_victory: bool) -> void:
	# Death is sandbox-local. F6/F7 restart without inventory or story writes.
	ended = true
	_finished_by_death = true
	player.locked = true
	_cancel_level_alchemy_open()
	if is_instance_valid(boss):
		boss.stop_attacks()
	clear_combat_effects()
	clear_webs()
	if is_instance_valid(topology_ui):
		topology_ui.show_retry()

func build_authored_scenery(host: Node3D, unit: float) -> void:
	if is_instance_valid(_scenery):
		return
	_scenery = Node3D.new()
	_scenery.name = "ExpeditionScenery"
	host.add_child(_scenery)
	SCENERY.build(_scenery, layout, unit, host.landscape.projected_scenery if host.get("landscape") else null)

func authored_surface_at(p: Vector2) -> StringName:
	if not lab_can_walk(p):
		return &""
	for r: Dictionary in layout.roads:
		if (r.rect as Rect2).has_point(p):
			return &"dirt"
	return &"grass"

func draw_authored_minimap(target: Control) -> void:
	MAP_UI.draw_minimap(target, self)

func screen_at(point: Vector2) -> Vector2:
	if is_instance_valid(hd_view):
		return hd_view.screen_at(point)
	return get_global_transform_with_canvas() * point

func _draw() -> void:
	if is_instance_valid(hd_view) or layout.is_empty():
		return
	draw_rect(layout.bounds.grow(900), Color("#263d35"))
	for r: Rect2 in layout.walkable:
		draw_rect(r, Color("#606747"))
	for road: Dictionary in layout.roads:
		draw_rect(road.rect, Color("#a09067"))
	for o: Rect2 in layout.obstacles:
		draw_rect(o, Color("#3c463c"))
	for gate: Dictionary in layout.gates:
		draw_circle(gate.position, 17, GATE_TINT if gate.kind == "boss" else EXIT_TINT, false, 4.0, true)

extends "res://scripts/expedition_lab/field_lab.gd"
## Separate scene. Reuses the real field mechanics and the earlier prototype's
## gate and HUD integration, not its room layout or encounter design.

const V3_SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const V3_ATLAS := preload("res://scripts/expedition_rebuild/atlas_v3.gd")
const V3_SCENE := "res://scenes/expedition_rebuild/greyford_hollows.tscn"
const V3_TOPOLOGY := "res://scripts/expedition_rebuild/topology_v3.gd"
const V3_SCENERY := "res://scripts/expedition_rebuild/scenery_v3.gd"
const V3_ENCOUNTERS := "res://scripts/expedition_rebuild/encounters_v3.gd"

var v3_space := V3_SPACE.new()
var current_section := ""
var map_sections: Dictionary = {}
var _gen: Script
var _opened_bypass := false
var _discovered_caches: Dictionary = {}
const SIDE_STORES := {
	"mill_loft": "堆栈材料箱",
	"crypt_apse": "祈愿侧堂藏匣",
	"hall_side": "旧厅酒窖藏匣",
}

func _edition_scene() -> String:
	return V3_SCENE

func _edition_topology() -> String:
	return V3_TOPOLOGY

func _edition_encounters() -> String:
	return V3_ENCOUNTERS

func side_stores() -> Dictionary:
	return layout.get("side_stores",SIDE_STORES)

func _ready() -> void:
	if not _seed_prepared:
		field_seed = 26
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--expedition-seed="):
				field_seed = maxi(1,arg.get_slice("=",1).to_int())
		_seed_prepared = true
	if ResourceLoader.exists(_edition_encounters()):
		encounter = load(_edition_encounters()).new()
	super._ready()
	if not startup_complete:
		return
	var old := topology_ui
	topology_ui = V3_ATLAS.new()
	$Interface.add_child(topology_ui)
	topology_ui.setup(self)
	old.queue_free()
	_refresh_location()

func generate_field(_boss_stage: bool, seed_: int) -> bool:
	if not ResourceLoader.exists(_edition_topology()):
		return false
	_gen = load(_edition_topology())
	layout = {}
	for retry in [0, 127, 277, 1301]:
		var candidate: Dictionary = _gen.generate(seed_ + int(retry))
		if _valid_v3(candidate):
			layout = candidate
			break
	if layout.is_empty():
		return false
	terrain_seed = int(layout.seed)
	v3_space.setup(layout)
	nav = _gen.build_navigation(layout)
	for item: Dictionary in layout.areas:
		area_index[String(item.id)] = item
	# These are gameplay decisions, not RNG scatter. The inner bank keeps the
	# existing elite as a lead threat; below the silo the open water yard is
	# for cutting through an ordinary pack, with a smaller flank group later.
	var authored: Array[Dictionary] = []
	for spec in [["mill_drop","hall","marsh"],["mill_cistern","flank","marsh"],["mill_entry","corridor","trail"]]:
		var room: Dictionary = area_index.get(spec[0],{})
		if not room.is_empty():
			authored.append({"id":"purpose_"+String(spec[0]),"area":spec[0],"role":spec[1],"kind":spec[2],"position":room.center})
	layout.encounters = authored
	for section: Dictionary in layout.sections:
		map_sections[String(section.id)] = section
	spawn_position = layout.start
	player.position = spawn_position
	player.movement_bounds = layout.bounds
	player.clamp_to_battle_bounds = true
	for rect in v3_space.solid_rectangles():
		add_block(rect.get_center(),rect.size)
	var displaced := _bind_stone_posts(false)
	nav.set_meta(&"arch_approach", _arch_approach.bind(displaced))
	return true

func _valid_v3(world: Dictionary) -> bool:
	if world.is_empty() or not world.has("grid") or world.get("validation_failed",false):
		return false
	if world.get("sections",[]).size() < 3 or world.get("areas",[]).size() < 18:
		return false
	var ids: Dictionary = {}
	for room: Dictionary in world.areas:
		if ids.has(room.id) or not _gen.point_walkable(world,room.center,11.0):
			return false
		ids[room.id] = room
	for door: Dictionary in world.gates:
		if not ids.has(door.area) or not ids.has(door.target) or not _gen.point_walkable(world,door.position,13.0) \
				or not _gen.point_walkable(world,door.arrival,13.0):
			return false
	return _gen.point_walkable(world,world.start,16.0)

func lab_can_walk(p: Vector2, radius: float = 0.0) -> bool:
	return v3_space.clear_at(p,radius) and _stone_path_clear(p, p, radius)

func _valid_dodge_destination(from: Vector2, at: Vector2) -> bool:
	return v3_space.segment_clear(from,at,12.0) and _finite_dodge_clear(from, at)

func _clip_terrain_bolt(from: Vector2, to: Vector2) -> Vector2:
	return v3_space.clip(from,to,1.0)

func _limit_terrain_enemy_motion(from: Vector2, to: Vector2) -> Vector2:
	# The body owns its swept collision and slides along the physical wall.
	# A second radius clamp before move_and_slide can strand actors in
	# floating-point contact at the outside of a tight bend.
	return v3_space.clip(from,to) if from.distance_squared_to(to) > 400.0 else to

func _terrain_enemy_goal(entry: Dictionary, target: Vector2) -> Vector2:
	var body: FIELD_ENEMY = entry.body
	var from := body.position
	if not is_instance_valid(nav):
		return Vector2.INF
	var region: Rect2 = entry.get("expedition_area",Rect2())
	var retreat: bool = region.has_area() and not region.grow(315.0).has_point(target)
	if retreat:
		target = entry.get("rebuild_home",region.get_center())
		if from.distance_squared_to(target) < 576.0:
			return from
	var clearance := maxf(10.0, body.footprint_radius() + .5)
	if _arch_leg_clear(from, target, clearance):
		return target if retreat else Vector2.INF
	var now := floori((run_time + boss_fight_seconds)*5.0)
	if path_epoch != now:
		path_epoch = now
		path_cache.clear()
	var key := [v3_space.point_cell(from),v3_space.point_cell(target)]
	if not path_cache.has(key):
		path_cache[key] = _gen.find_path(nav,from,target)
	var path: PackedVector2Array = path_cache[key]
	# An existing endpoint can be on a small island cut off by the 16 px
	# grid margin. Only bridge a single nearby pier, using this body's
	# footprint. Never put the resulting waypoints in the shared cell cache.
	if path.is_empty() or clearance > _gen.NAV_CLEARANCE:
		var bypass := _arch_turn(from, target, clearance, true)
		if bypass.is_finite():
			return bypass
		if path.is_empty():
			return from
	var shortcut := maxf(11.0, clearance)
	for n in range(mini(path.size()-1,8),0,-1):
		if _arch_leg_clear(from, path[n], shortcut):
			return path[n]
	# Opposite sides of a jamb may share one approach cell. Complete the
	# last turn without treating that shared cell as arrival at the target.
	if path.size() == 1:
		if _stone_path_clear(from, target, clearance):
			return from
		var last_turn := _arch_turn(from, target, clearance)
		if last_turn.is_finite():
			return last_turn
	# A displaced starting point needs the same check in the other direction.
	if _arch_leg_clear(from, path[0], clearance):
		return path[0]
	var first_turn := _arch_turn(from, path[0], clearance)
	return first_turn if first_turn.is_finite() else from


func _arch_approach(at: Vector2, pivot: Vector2i, displaced: Dictionary) -> Vector2i:
	var missing := Vector2i(-1, -1)
	var aperture := missing
	for y in range(-1, 2):
		for x in range(-1, 2):
			var cell := pivot + Vector2i(x, y)
			if displaced.has(cell):
				aperture = displaced[cell]
				break
		if aperture != missing:
			break
	if aperture == missing:
		return missing
	# Prefer the centre of this arch. At the mill inlet the inner turn
	# pinches shut against the bank, so approach that post from outside.
	if _can_join_arch(at, aperture):
		return aperture
	var best := missing
	var distance := INF
	# At 24 px, a pier plus the 16 px buffer displaces at most three
	# columns from the opening. The original search adds one more cell.
	for y in range(-4, 5):
		for x in range(-4, 5):
			var cell := pivot + Vector2i(x, y)
			if not nav.is_in_boundsv(cell) or nav.is_point_solid(cell):
				continue
			var cost := at.distance_squared_to(nav.get_point_position(cell))
			if cost < distance and _can_join_arch(at, cell):
				distance = cost
				best = cell
	return best


func _can_join_arch(at: Vector2, cell: Vector2i) -> bool:
	if not nav.is_in_boundsv(cell) or nav.is_point_solid(cell):
		return false
	var point := nav.get_point_position(cell)
	if _arch_leg_clear(at, point, 10.0):
		return true
	return _arch_turn(at, point).is_finite()


func _arch_leg_clear(a: Vector2, b: Vector2, radius: float) -> bool:
	return v3_space.segment_clear(a, b, radius) and _stone_path_clear(a, b, radius)


func _arch_turn(from: Vector2, to: Vector2, radius := 10.0, local_bypass := false) -> Vector2:
	var best := Vector2.INF
	var distance := INF
	var span := Rect2(from.min(to), (to - from).abs()).grow(radius)
	for post in _stone_posts:
		if not span.intersects(post, true):
			continue
		if local_bypass:
			# No general fallback across sections or around arbitrary terrain.
			var nearby := post.grow(2.0 * nav.cell_size.x)
			if not nearby.has_point(from) or not nearby.has_point(to):
				continue
		var middle := post.get_center()
		if THRESHOLD.clears_part(from - middle, to - middle, post.size * .5, radius):
			continue
		var rim := post.grow(radius + 2.0)
		for corner: Vector2 in [rim.position, rim.end, Vector2(rim.end.x, rim.position.y), Vector2(rim.position.x, rim.end.y)]:
			var cost := from.distance_to(corner) + corner.distance_to(to)
			if cost >= distance or not _arch_leg_clear(from, corner, radius):
				continue
			if _arch_leg_clear(corner, to, radius):
				distance = cost
				best = corner
				continue
			if not local_bypass:
				continue
			# Opposite faces need two adjacent corners. Check all three legs,
			# and advance past the first corner as soon as the second is visible.
			var opposite := middle * 2.0 - corner
			for exit_corner: Vector2 in [Vector2(opposite.x, corner.y), Vector2(corner.x, opposite.y)]:
				cost = from.distance_to(corner) + corner.distance_to(exit_corner) + exit_corner.distance_to(to)
				if cost >= distance or not _arch_leg_clear(corner, exit_corner, radius):
					continue
				if _arch_leg_clear(exit_corner, to, radius):
					distance = cost
					best = exit_corner if _arch_leg_clear(from, exit_corner, radius) else corner
	return best

func build_authored_scenery(host: Node3D, unit: float) -> void:
	if is_instance_valid(_scenery):
		return
	_scenery = Node3D.new()
	_scenery.name = "HollowsScenery"
	host.add_child(_scenery)
	if ResourceLoader.exists(V3_SCENERY):
		load(V3_SCENERY).build(_scenery, layout, unit, host.landscape.projected_scenery if host.get("landscape") else null)

func authored_surface_at(p: Vector2) -> StringName:
	if not lab_can_walk(p):
		return &""
	var key := _zone_at(p)
	if key.is_empty():
		return &"dirt"
	var room: Dictionary = area_index.get(key,{})
	return &"stone" if room.get("kind","") in ["dungeon","arena","boss"] else &"grass"

func _zone_at(p: Vector2) -> String:
	var best := INF
	var result := ""
	for item: Dictionary in layout.get("areas",[]):
		var region: Rect2 = item.rect
		if region.has_point(p):
			var d := p.distance_squared_to(item.center)
			if d < best:
				best = d
				result = String(item.id)
	return result

func _refresh_location() -> void:
	if layout.is_empty():
		return
	var p: Vector2 = player.position
	var region := _zone_at(p)
	current_area = region
	if area_index.has(region):
		var room: Dictionary = area_index[region]
		discovered[region] = true
		current_section = String(room.get("section",current_section))
	if current_section.is_empty() or not (map_sections.get(current_section,{}).get("bounds",Rect2()) as Rect2).has_point(p):
		for section: Dictionary in layout.sections:
			if (section.bounds as Rect2).has_point(p):
				current_section = String(section.id)
				break
	nearest_gate = {}
	var limit := 82.0 * 82.0
	for gate: Dictionary in layout.gates:
		var d: float = p.distance_squared_to(gate.position)
		if d < limit:
			limit = d
			nearest_gate = gate

func _restart(new_seed: int) -> void:
	var fresh = (load(_edition_scene()) as PackedScene).instantiate()
	fresh.field_seed = new_seed
	fresh._seed_prepared = true
	var tree := get_tree()
	tree.root.remove_child(self)
	queue_free()
	tree.root.add_child(fresh)
	tree.current_scene = fresh

func gate_locked(gate: Dictionary) -> bool:
	return String(gate.get("id",""))=="reverse_dungeon_mill_exit" and not _opened_bypass

func use_gate(gate: Dictionary) -> bool:
	if gate_locked(gate):
		return false
	var result := super.use_gate(gate)
	if result:
		if String(gate.id)=="dungeon_mill_exit":
			_opened_bypass=true
		_refresh_location()
		if encounter.has_method("activate_section"):
			encounter.activate_section(current_section)
	return result

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if ended or not startup_complete or world_controls_blocked() or not side_stores().has(current_area) or _discovered_caches.has(current_area):
		return
	var at: Vector2 = area_index[current_area].center
	if player.position.distance_squared_to(at) < 48.0*48.0:
		_discovered_caches[current_area]=true
		# A small, one-time material and XP reward makes authored side spaces
		# meaningful without introducing new combat or story entities.
		spawn_material_rewards(at, DROP_TABLE.roll_configured(rng, "elite"))
		add_pickup(at+Vector2(14,0),1)
		add_pickup(at+Vector2(-14,5),1)
		burst(at,Color("#e9c68a"))

func draw_authored_minimap(target: Control) -> void:
	if is_instance_valid(topology_ui) and topology_ui.has_method("draw_minimap_layer"):
		topology_ui.draw_minimap_layer(target)

func _draw() -> void:
	if is_instance_valid(hd_view) or layout.is_empty():
		return
	draw_rect(layout.bounds,Color("#18231f"))
	for rect: Rect2 in layout.walkable:
		draw_rect(rect,Color("#655f48"))
	for door: Dictionary in layout.gates:
		draw_circle(door.position,13,Color("#d6b87f"),false,2.0,true)

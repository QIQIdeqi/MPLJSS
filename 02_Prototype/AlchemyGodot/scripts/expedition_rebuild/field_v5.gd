extends "res://scripts/expedition_lab/field_lab.gd"
## Free expeditions own their hunt. Campaign regions override gate progression.
## Legacy Field's is_infinite_field() remains false; this independent entry
## owns its own deterministic scenery, world events and physical boundaries.
const WILDS_CURVE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const ROUTE_HINTS := preload("res://scripts/expedition_rebuild/route_hints_v5.gd")
const ROUTE_VERSION := 1
var route_flow_enabled := true
var route_sites_enabled := true
var route_cue: Dictionary = {}
var route_hints := ROUTE_HINTS.new()
const V5_SCENE := "res://scenes/expedition_rebuild/greyford_wilds.tscn"
const V5_CHUNK := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const V5_ENCOUNTERS := preload("res://scripts/expedition_rebuild/chunk_encounters_v5.gd")
const V5_EVENTS := preload("res://scripts/expedition_rebuild/events_v5.gd")
const V5_ATLAS := preload("res://scripts/expedition_rebuild/atlas_v5.gd")
const V5_ART := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
const V5_SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const SURFACE_V5 := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
const ROUTE_GRID := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const ROUTE_REFRESH_MIN := 8
const ROUTES_PER_TICK := 6
const ROUTE_STEP := 32.0
const WALK_SAMPLE := 8.0
const WALK_BATCH := 8
const WILDS_DROP_LIFETIME := 30.0
const WILDS_DROP_RESTORE_PER_TICK := 12
const WORLD_SPAN := 2688.0
const CELL_WIDTH := 24.0
const DATA_APPROACH := 1250.0
const SEAM_APPROACH := 420.0
const SEAM_HYSTERESIS := 112.0
const VIEW_APPROACH := 132.0
const VIEW_DETAIL_DEPTH := 26.0 # Same detail range as the outdoor landscape.
const MAX_PREPARE_JOBS := 4
const WILDS_HUNT := preload("res://scripts/expedition_rebuild/wilds_hunt_v5.gd")
const HUNT_MATERIALS := ["earth_core","wind_crystal","magic_shard"]
const HUNT_LABELS := ["古根庭","裂谷坛","遗石院"]
const WORLD_BOUNDS := Rect2(-2500000,-2500000,5000000,5000000)

## The launch path chooses whether the trial owns a real village transaction.
@export var from_village_selection := false

var chunks: Dictionary = {}
var boss_gates: Dictionary = {}
var seen_bosses: Dictionary = {}
var active_key := Vector2i.ZERO
var _chunk_space := {}
var _surfaces: Dictionary[Vector2i, SURFACE_V5] = {}
# Cache only exact physics samples. The following render may read the same
# feet, but never add render-only positions to the cache. Mounts clear it.
var _contact_heights: Dictionary[Vector2, float] = {}
const CONTACT_CACHE_LIMIT := 1024
var _sampling_contacts := false
var _chunk_physics := {}
var _gorge_bodies: Dictionary = {}
var _gorge_rids: Array[RID] = []
var _chunk_nav := {}
var _chunk_art := {}
var _gate_art := {}
var _new_entrances := {}
var _remembered_drops := {}
var _drop_clock := 0.0
var _next_live_expiry := INF
var _next_drop_cleanup := 0.0
var _source_host: Node3D
var _art_unit := 0.01
var _stream_requested := false
var _terrain_jobs := {}
var _prepared_chunks := {}
var _arena_home_detached: Array[Dictionary] = []
var _arena_outdoor_suspended := false
var _view_frame := -1
var _view_footprint := PackedVector2Array()
var _route_jobs := {}
var _art_preparations := {}
var _art_painters := {}
var _art_frame := -1
var _stream_frame := -1
var _nav_tick := 0
var _nav_frame := -1
var _nav_budget := ROUTES_PER_TICK
var _walk_probes := _make_walk_probes()

class ChunkJob extends RefCounted:
	var payload: Dictionary
	var solids: Array[Rect2] = []
	var pits: Array[Rect2] = []
	var routes: Dictionary
	var paint_data: Dictionary

	func compute(seed_: int, key: Vector2i, art_unit: float, region: StringName = &"", route_sites := true) -> void:
		payload = V5_CHUNK.generate(seed_, key, false, region, route_sites)
		if payload.is_empty():
			return
		var space := V5_SPACE.new()
		space.setup(payload)
		solids = space.solid_rectangles(false)
		routes = make_routes(space, solids)
		if payload.get("canyon",false):
			solids = space.solid_rectangles(false, payload.grid.gorge)
			pits = space.solid_rectangles(false, payload.grid.gorge, true)
		if art_unit > 0.0:
			paint_data = V5_ART.prepare_ground(payload, art_unit)

	static func make_routes(space: RefCounted, solids: Array[Rect2] = []) -> Dictionary:
		return {8.0: ROUTE_GRID.build(space, 10.0, solids),
			27.0: ROUTE_GRID.build(space, 28.0, solids)}


class RouteJob extends RefCounted:
	var result: Dictionary

	func compute(grid: Dictionary) -> void:
		var space := V5_SPACE.new()
		space.setup({"grid": grid})
		result = ChunkJob.make_routes(space)


var _hunt: WILDS_HUNT
var _chamber := {}
var _first_gate_at := -1.0
var _return_gate: Dictionary = {}
var _rift_arena := Rect2()

# Only the first, not-yet-published outdoor map can own this job.
# The worker receives value arguments: no scene, user data or renderer calls.
var _departure_ground: ChunkJob
var _departure_sites := false
var _preparing_entrance := false

func prepare_departure_ground(tree: SceneTree, story_start: bool) -> bool:
	if not from_village_selection or not incoming_run.is_empty():
		return true
	if field_seed == 0:
		var roll := RandomNumberGenerator.new()
		roll.randomize()
		field_seed = roll.randi_range(1,2147483628)
	_departure_sites = route_flow_enabled and route_sites_enabled and not story_start
	var job := ChunkJob.new()
	var unit := HD_BATTLE.WORLD.UNITS_PER_PIXEL if DisplayServer.get_name() != "headless" else 0.0
	var task := WorkerThreadPool.add_task(job.compute.bind(field_seed, Vector2i.ZERO, unit,
			campaign_region(), _departure_sites), true, "Departure terrain")
	if task < 0:
		return true # Use the original synchronous generator on constrained hosts.
	var deadline := Time.get_ticks_msec() + 60000
	while not WorkerThreadPool.is_task_completed(task):
		if Time.get_ticks_msec() > deadline:
			_drain_departure(tree, task)
			return false
		await tree.process_frame
	if WorkerThreadPool.wait_for_task_completion(task) != OK or job.payload.is_empty():
		return false
	_departure_ground = job
	return true

static func _drain_departure(tree: SceneTree, task: int) -> void:
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)

func _ready() -> void:
	if from_village_selection:
		if field_seed==0:
			var seed_roll:=RandomNumberGenerator.new()
			seed_roll.randomize()
			field_seed=seed_roll.randi_range(1,2147483628)
		_seed_prepared=true
	encounter = V5_ENCOUNTERS.new()
	super._ready()
	if not startup_complete:
		return
	var previous := topology_ui
	topology_ui = V5_ATLAS.new()
	$Interface.add_child(topology_ui)
	topology_ui.setup(self)
	previous.queue_free()
	world_events = V5_EVENTS.new()
	world_events.setup(self)
	world_events.restore_checkpoint(incoming_run.get("world_events", {}))
	for key: Vector2i in chunks:
		world_events.set_chunk_sites(key,chunks[key].get("sites",[]))
		encounter.add_chunk(key,chunks[key],boss_gates.get(key,{}))
	var outdoor: Dictionary = incoming_run.get("outdoor_flow", {})
	if route_flow_enabled:
		if from_village_selection and incoming_run.is_empty():
			encounter.flow.begin_departure(save)
		else:
			encounter.flow.restore(outdoor.get("waves", {}))
	# Restore the departure before travelling to a checkpoint's distant chunk,
	# so it uses the same gate rules as a fresh chunk.
	if campaign_region() == &"" and not is_guided_departure():
		_hunt = WILDS_HUNT.new()
		_restore_hunt(outdoor.get("waves", {}))
	_restore_quality_location()
	if route_flow_enabled:
		route_hints.setup(self, outdoor.get("hints", {}))
	_refresh_location()
	_world_terrain.call_deferred()

func complete_departure_map() -> void:
	# Rasterise the same initial minimap on a separate covered frame, not
	# during terrain/physics registration and not on the first interactive tick.
	if slice_atlas and is_instance_valid(topology_ui):
		topology_ui._register_active()
		slice_atlas = false


func is_guided_departure() -> bool:
	# This counter survives checkpoints and stays nonnegative even at 30 mobs.
	# Gathering.first_trip instead ends as soon as the dew is collected.
	return route_flow_enabled and encounter != null and encounter.flow.intro_kills >= 0

func capture_run() -> Dictionary:
	var state := super.capture_run()
	if _hunt:
		state.wilds_hunt = _hunt.snapshot()
	if route_flow_enabled and encounter != null:
		state.outdoor_flow = {"version":ROUTE_VERSION, "route_sites":route_sites_enabled,
			"waves":encounter.flow.snapshot(), "hints":route_hints.snapshot()}
	return state

func quality_checkpoint_record(state: Dictionary) -> Dictionary:
	var checkpoint := super.quality_checkpoint_record(state)
	if not arena_gate.is_empty() and is_instance_valid(boss):
		state.resume_gate = arena_gate.key
		state.resume_surface = _chamber.return
		state.resume_fight_time = boss_fight_seconds
	return checkpoint

func _restore_quality_location() -> void:
	if not incoming_run.has("resume_position"):
		return
	var position_in_run: Vector2 = incoming_run.resume_position
	if incoming_run.has("resume_gate"):
		var key: Vector2i = incoming_run.resume_gate
		_load_chunk(key)
		if boss_gates.has(key):
			player.position = incoming_run.get("resume_surface", boss_gates[key].position)
			_enter_chamber(boss_gates[key],true)
			var bounds := _rift_arena.grow(-24)
			place_player_for_gate(position_in_run.clamp(bounds.position, bounds.end))
			_restore_boss_checkpoint()
			boss_fight_seconds = float(incoming_run.get("resume_fight_time", 0))
		else:
			place_player_for_gate(spawn_position)
	else:
		_load_chunk(chunk_at(position_in_run))
		place_player_for_gate(position_in_run)

func profile_path() -> String:
	return save_path if from_village_selection and not OS.get_cmdline_user_args().has("--migration-test") else ""

func generate_field(_boss_stage: bool, seed_value: int) -> bool:
	# Pin both streamed and synchronous chunks to the layout that owns the save.
	var outdoor: Dictionary = incoming_run.get("outdoor_flow", {})
	if incoming_run.has("resume_position") or incoming_run.has("world_events") or incoming_run.has("quick_alchemy_position"):
		route_flow_enabled = int(outdoor.get("version", 0)) == ROUTE_VERSION
	var story_start := level_id == &"greyford_01" and save.has_section_key("trial", "starter") and not town_done(&"c01_cleared")
	route_sites_enabled = route_flow_enabled and bool(outdoor.get("route_sites", route_sites_enabled and not story_start))
	# Shared HD renderer reads visual parameters from a preset. The
	# selectable scene owns walkable geometry, but supplies this palette
	# fallback for art/camera only; it doesn't generate legacy chunks.
	if layout_preset==null:
		layout_preset=NORMAL_LAYOUT
	terrain_seed = field_seed if int(field_seed)>0 else seed_value
	player.movement_bounds = WORLD_BOUNDS
	player.clamp_to_battle_bounds = false
	# The profile was re-read in _ready. A changed story flag invalidates
	# the speculative layout, never the player's save.
	var prepared := _departure_ground if _departure_sites == route_sites_enabled and terrain_seed == field_seed else null
	_departure_ground = null
	var origin := _load_chunk(Vector2i.ZERO, prepared.payload if prepared else {}, prepared)
	if origin.is_empty():
		return false
	spawn_position = _starter_lookout(origin)
	player.position = spawn_position
	layout = {"seed":terrain_seed,"id":"greyford_wilds","variant":"无缝地形验证","bounds":WORLD_BOUNDS,
		"start":spawn_position,"areas":[],"gates":[],"paths":[],"elites":[],"roads":[]}
	_update_hint()
	return true

func _starter_lookout(origin: Dictionary) -> Vector2:
	# Start with the giant tree in view, but avoid its true root collision
	# and the event points reserved on either side of the grove.
	for mark: Dictionary in origin.get("terrain_marks",[]):
		if mark.kind!="giant_tree":
			continue
		for offset in [Vector2(-396,25),Vector2(400,30),Vector2(-410,90),Vector2(405,128)]:
			var at: Vector2 = mark.center + offset
			if not lab_can_walk(at,36.0):
				continue
			var near_site := false
			for site: Dictionary in origin.get("sites",[]):
				if at.distance_to(site.position)<170.0:
					near_site=true
					break
			if not near_site:
				return at
	return origin.start

## Empty is the original free expedition. Worker jobs receive a value copy, never a scene node.
func campaign_region() -> StringName:
	return &""

func chunk_at(at: Vector2) -> Vector2i:
	return Vector2i((at / WORLD_SPAN).floor())

func surface_height_px(at: Vector2) -> float:
	if _surfaces.is_empty() or not at.is_finite() or not arena_gate.is_empty():
		return 0.0
	var cached: float = _contact_heights.get(at, INF)
	if cached != INF:
		return cached
	var surface: SURFACE_V5 = _surfaces.get(chunk_at(at))
	var height := surface.sample(at) if surface != null else 0.0
	if _sampling_contacts:
		_contact_heights[at] = height
	return height


func has_elevated_surface() -> bool:
	return not _surfaces.is_empty() and arena_gate.is_empty()


func ground_contact_between(from: Vector2, to: Vector2, tolerance := 30.0) -> bool:
	if super.ground_contact_between(from,to,tolerance):
		return true
	var gap := from.distance_to(to)
	if gap>190.0:
		return false
	var steps := maxi(1,ceili(gap/18.0))
	var height := surface_height_px(from)
	for step in range(steps+1):
		var at := from.lerp(to,float(step)/steps)
		var at_key := chunk_at(at)
		var ground = _chunk_space.get(at_key)
		if ground==null or not _surfaces.has(at_key):
			return false
		var g:Dictionary=chunks[at_key].grid
		if g.get("elevation_version",1)!=2 or not ground.contains(at):
			return false
		var next := surface_height_px(at)
		if absf(next-height)>minf(tolerance,14.0):
			return false
		height=next
	return true


func ground_effect_reaches(from: Vector2, to: Vector2) -> bool:
	if not has_elevated_surface():
		return true
	if not ground_contact_between(from,to):
		return false
	var a := chunk_at(from)
	var b := chunk_at(to)
	if a == b:
		var space = _chunk_space.get(a)
		return space != null and space.segment_clear(from,to,0.0)
	return _clip_combo_walk(from,to).distance_squared_to(to) <= 0.1


func _chunk_bounds(key: Vector2i) -> Rect2:
	return Rect2(Vector2(key)*WORLD_SPAN,Vector2.ONE*WORLD_SPAN)

func _load_chunk(key: Vector2i, generated: Dictionary = {}, prepared: ChunkJob = null) -> Dictionary:
	if chunks.has(key):
		return chunks[key]
	var chunk := generated if not generated.is_empty() else V5_CHUNK.generate(terrain_seed,key,false,campaign_region(),route_sites_enabled)
	if chunk.is_empty():
		return {}
	var grid = V5_SPACE.new()
	grid.setup(chunk)
	_contact_heights.clear()
	chunks[key] = chunk
	_chunk_space[key] = grid
	if not chunk.grid.get("height_px",PackedFloat32Array()).is_empty():
		_surfaces[key] = SURFACE_V5.new(chunk.grid)
		surface_revision += 1
	var base := Vector2(key) * WORLD_SPAN
	if chunk.get("canyon",false):
		var walls := prepared.solids if prepared != null else grid.solid_rectangles(false, chunk.grid.gorge)
		var pits := prepared.pits if prepared != null else grid.solid_rectangles(false, chunk.grid.gorge, true)
		_chunk_physics[key] = _mount_physics(walls, base)
		var body := _mount_physics(pits, base)
		_gorge_bodies[key] = body
		_gorge_rids.append(body.get_rid())
	else:
		_chunk_physics[key] = _mount_physics(prepared.solids if prepared != null else grid.solid_rectangles(false), base)
	if prepared != null:
		_chunk_nav[key] = prepared.routes
		if not prepared.paint_data.is_empty():
			_art_preparations[key] = prepared.paint_data
	var gate := _pick_gate(key,chunk)
	if not gate.is_empty():
		boss_gates[key] = gate
		chunk.boss_gate = gate
	if startup_complete and world_events:
		world_events.set_chunk_sites(key,chunk.get("sites",[]))
		encounter.add_chunk(key,chunk,gate)
	return chunk

func _mount_physics(rects: Array[Rect2], base: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = base
	for rect: Rect2 in rects:
		var col := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size=rect.size
		col.shape=shape
		col.position=rect.get_center()-base
		body.add_child(col)
	add_child(body)
	return body

func _retire_chunk(key: Vector2i) -> void:
	if world_events:
		world_events.retire_chunk(key)
	encounter.retire_chunk(key)
	_suspend_chunk_drops(key)
	if _gorge_bodies.has(key):
		_gorge_rids.erase(_gorge_bodies[key].get_rid())
	for dict: Dictionary in [_chunk_physics,_gorge_bodies,_chunk_art,_gate_art]:
		if is_instance_valid(dict.get(key)):
			var node: Node = dict[key]
			if node.get_parent():
				node.get_parent().remove_child(node)
			node.queue_free()
		dict.erase(key)
	_art_painters.erase(key)
	_art_preparations.erase(key)
	_chunk_nav.erase(key)
	_chunk_space.erase(key)
	if _surfaces.erase(key):
		surface_revision += 1
	_contact_heights.clear()
	chunks.erase(key)
	if boss_gates.has(key):
		_new_entrances.erase(boss_gates[key].id)
	boss_gates.erase(key)

## Wilds drop ages use gameplay delta (pause/menus don't spend the timer).
## The clock is independent of a chunk or a run's level, so backtracking
## restores the original remaining lifetime, never another 30 seconds.
func add_pickup(at: Vector2, kind: int) -> void:
	super.add_pickup(at, kind)
	pickups.back().wilds_expires = _drop_clock + WILDS_DROP_LIFETIME
	_next_live_expiry = minf(_next_live_expiry, pickups.back().wilds_expires)


func spawn_material_drop(at: Vector2, material_id: String, amount: int, scatter := true) -> Dictionary:
	var drop := super.spawn_material_drop(at, material_id, amount, scatter)
	drop.wilds_expires = _drop_clock + WILDS_DROP_LIFETIME
	_next_live_expiry = minf(_next_live_expiry, drop.wilds_expires)
	return drop


func _update_loot(delta: float) -> void:
	_drop_clock += maxf(0.0, delta)
	# A collected item can leave an early deadline, never a late one.
	if _drop_clock >= _next_live_expiry:
		_next_live_expiry = INF
		_expire_wilds_drops(pickups)
		_expire_wilds_drops(material_drops)
	if _drop_clock >= _next_drop_cleanup:
		_next_drop_cleanup = _drop_clock + 1.0
		for key: Vector2i in _remembered_drops.keys():
			var sleeping: Array = _remembered_drops[key]
			for i in range(sleeping.size() - 1, -1, -1):
				if float(sleeping[i].wilds_expires) <= _drop_clock:
					sleeping.remove_at(i)
			if sleeping.is_empty():
				_remembered_drops.erase(key)
	if not _remembered_drops.is_empty() and arena_gate.is_empty():
		_restore_chunk_drops_bounded(chunk_at(player.position))
	super._update_loot(delta)


func _expire_wilds_drops(ground: Array) -> void:
	for i in range(ground.size() - 1, -1, -1):
		var drop: Dictionary = ground[i]
		var sprite: Sprite2D = drop.sprite
		if not is_instance_valid(sprite):
			ground.remove_at(i)
		elif float(drop.get("wilds_expires", INF)) <= _drop_clock:
			sprite.hide()
			sprite.queue_free()
			ground.remove_at(i)
		else:
			_next_live_expiry = minf(_next_live_expiry, drop.get("wilds_expires", INF))


func _suspend_chunk_drops(key: Vector2i) -> void:
	var carry: Array = _remembered_drops.get(key, [])
	for ground: Array in [pickups, material_drops]:
		for i in range(ground.size() - 1, -1, -1):
			var drop: Dictionary = ground[i]
			var sprite: Sprite2D = drop.sprite
			if not is_instance_valid(sprite):
				ground.remove_at(i)
				continue
			var at := LOOT_MOTION.storage_position(drop)
			if chunk_at(at) != key:
				continue
			var stop := float(drop.get("wilds_expires", _drop_clock + WILDS_DROP_LIFETIME))
			if stop > _drop_clock:
				var state := _pickup_state(drop, at) if drop.has("kind") else {
					"position": at, "material_id": drop.material_id, "amount": drop.amount}
				state.scale = sprite.scale
				state.wilds_expires = stop
				carry.append(state)
			sprite.hide()
			sprite.queue_free()
			ground.remove_at(i)
	if not carry.is_empty():
		_remembered_drops[key] = carry


func _restore_chunk_drops_bounded(key: Vector2i) -> void:
	# Older regions have data only; near the seam the chunk may be visually
	# mounted but no dropped objects are rebuilt until the player comes back.
	if not chunks.has(key) or not _remembered_drops.has(key):
		return
	var sleeping: Array = _remembered_drops[key]
	for i in mini(sleeping.size(), WILDS_DROP_RESTORE_PER_TICK):
		var item: Dictionary = sleeping.pop_back()
		var stop := float(item.wilds_expires)
		if stop <= _drop_clock:
			continue
		var drop: Dictionary
		if item.has("kind"):
			drop = _restore_pickup(item)
		else:
			drop = spawn_material_drop(item.position, item.material_id, item.amount, false)
		drop.wilds_expires = stop
		_next_live_expiry = minf(_next_live_expiry, stop)
		drop.sprite.scale = item.scale
	if sleeping.is_empty():
		_remembered_drops.erase(key)


func _wanted_keys(at: Vector2, margin: float) -> Array[Vector2i]:
	var key := chunk_at(at)
	var local := at - Vector2(key)*WORLD_SPAN
	var result: Array[Vector2i] = [key]
	var x := -1 if local.x < margin else (1 if local.x > WORLD_SPAN-margin else 0)
	var y := -1 if local.y < margin else (1 if local.y > WORLD_SPAN-margin else 0)
	if x!=0:
		result.append(key+Vector2i(x,0))
	if y!=0:
		result.append(key+Vector2i(0,y))
	if x!=0 and y!=0:
		result.append(key+Vector2i(x,y))
	return result

## Actual floor footprint of the camera, independent of the wider backend
## preparation band. Clipping to detail depth avoids loading horizon chunks
## when a nearly level street view looks into the sky.
static func _camera_floor(camera: Camera3D, unit: float, relief := 0.0) -> PackedVector2Array:
	if not is_instance_valid(camera) or not camera.is_inside_tree() or unit <= 0.0:
		return PackedVector2Array()
	var viewport := camera.get_viewport().get_visible_rect()
	if viewport.size.x < 2.0 or viewport.size.y < 2.0:
		return PackedVector2Array()
	var corners := [viewport.position, Vector2(viewport.end.x, viewport.position.y),
		viewport.end, Vector2(viewport.position.x, viewport.end.y)]
	var floor := PackedVector2Array()
	var camera_forward := -camera.global_transform.basis.z
	for corner: Vector2 in corners:
		var start := camera.project_ray_origin(corner)
		var direction := camera.project_ray_normal(corner)
		var rate := maxf(.001, direction.dot(camera_forward))
		var limit := minf(camera.far, VIEW_DETAIL_DEPTH) / rate
		var samples := [-.032] if relief <= 0.0 else [-.032-relief,-.032+relief]
		for elevation: float in samples:
			var distance := (start.y - elevation) / -direction.y if direction.y < -.0001 else INF
			var p := start + direction * clampf(distance, 0.0, limit)
			floor.append(Vector2(p.x, p.z) / unit)
	if relief <= 0.0:
		return floor
	var hull := Geometry2D.convex_hull(floor)
	if hull.size() >= 4:
		hull.resize(hull.size()-1)
	return hull


func _camera_residency_view() -> PackedVector2Array:
	var frame := Engine.get_process_frames()
	if _view_frame != frame:
		_view_frame = frame
		var camera: Camera3D = hd_view.world_view.camera if is_instance_valid(hd_view) and is_instance_valid(hd_view.world_view) else null
		_view_footprint = _camera_floor(camera,_art_unit,SURFACE_V5.MAX_RELIEF_PX*_art_unit)
	return _view_footprint


func _view_overlaps(bounds: Rect2, floor: PackedVector2Array) -> bool:
	if floor.size() < 3:
		return false
	var box := PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y),
		bounds.end, Vector2(bounds.position.x, bounds.end.y)])
	return not Geometry2D.intersect_polygons(floor, box).is_empty()


## At most the one adjacent ring is eligible. Off-angle corner chunks do not
## become resident just because two independent axis distances are small.
func _resident_keys(at: Vector2, floor: PackedVector2Array, retain := false) -> Array[Vector2i]:
	var active := chunk_at(at)
	var keys: Array[Vector2i] = [active]
	var extra := SEAM_HYSTERESIS if retain else 0.0
	var coarse_view := Rect2()
	if floor.size() >= 3:
		coarse_view.position = floor[0]
		for p: Vector2 in floor:
			coarse_view = coarse_view.expand(p)
	# Skip the neighbour ring only when both probes are strictly inside.
	# Combat and active-event retention below still run in the interior.
	var home := _chunk_bounds(active)
	var interior := home.grow(-SEAM_APPROACH - extra - 1.0).has_point(at) and (
		not coarse_view.has_area() or home.grow(-VIEW_APPROACH - extra - 1.0).encloses(coarse_view))
	if not interior:
		for y in range(-1, 2):
			for x in range(-1,2):
				var key := active + Vector2i(x,y)
				if key == active:
					continue
				var b := _chunk_bounds(key)
				var distance := at.distance_squared_to(at.clamp(b.position,b.end))
				if distance <= (SEAM_APPROACH + extra) ** 2:
					keys.append(key)
					continue
				var padded := b.grow(VIEW_APPROACH + extra)
				if coarse_view.has_area() and coarse_view.intersects(padded) and _view_overlaps(padded, floor):
					keys.append(key)
	# An underway encounter must end according to the encounter rules, not
	# according to camera angle or the direction the player faces.
	if retain and encounter != null:
		encounter.keep_combat_tiles(keys)
	if world_events != null and world_events.state == world_events.State.ACTIVE:
		var event_key: Vector2i = world_events.coord
		if (event_key-active).abs().x <= 1 and (event_key-active).abs().y <= 1 and event_key not in keys:
			keys.append(event_key)
	return keys


func _sort_stream_keys(keys: Array[Vector2i], at: Vector2) -> void:
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var left := _chunk_bounds(a)
		var right := _chunk_bounds(b)
		var da := at.distance_squared_to(at.clamp(left.position,left.end))
		var db := at.distance_squared_to(at.clamp(right.position,right.end))
		return da < db if da != db else (a.x < b.x if a.x != b.x else a.y < b.y))


func _prepare_keys(at: Vector2, reserve: Array[Vector2i]) -> Array[Vector2i]:
	var keys := _wanted_keys(at, DATA_APPROACH)
	for key: Vector2i in reserve:
		if key not in keys:
			keys.append(key)
	return keys


func _collect_terrain_preparations(preserve: Array[Vector2i]) -> void:
	for key: Vector2i in _prepared_chunks.keys():
		if key not in preserve:
			_prepared_chunks.erase(key)
	for key: Vector2i in _terrain_jobs.keys():
		var task: Dictionary = _terrain_jobs[key]
		if not WorkerThreadPool.is_task_completed(task.id):
			continue
		WorkerThreadPool.wait_for_task_completion(task.id)
		_terrain_jobs.erase(key)
		if key in preserve and not chunks.has(key) and not task.job.payload.is_empty():
			_prepared_chunks[key] = task.job


func _start_terrain_jobs(prepare: Array[Vector2i]) -> void:
	for key: Vector2i in prepare:
		if _terrain_jobs.size() >= MAX_PREPARE_JOBS:
			return
		if chunks.has(key) or _prepared_chunks.has(key) or _terrain_jobs.has(key):
			continue
		var job := ChunkJob.new()
		var id := WorkerThreadPool.add_task(job.compute.bind(terrain_seed, key, _art_unit if is_instance_valid(_source_host) else 0.0, campaign_region(), route_sites_enabled), false, "Wilds terrain prefetch")
		_terrain_jobs[key] = {"job": job, "id": id}


func _stream() -> void:
	_stream_requested = false
	if ended:
		return
	var frame := Engine.get_process_frames()
	if _stream_frame == frame:
		return
	_stream_frame = frame
	if not arena_gate.is_empty():
		_stream_arena_outside()
		return
	var at: Vector2 = player.position
	var view := _camera_residency_view()
	var want := _resident_keys(at, view)
	var retain := _resident_keys(at, view, true)
	var prepare := _prepare_keys(at, retain)
	_warm_routes(chunk_at(at))
	_collect_routes()
	_collect_terrain_preparations(prepare)
	_sort_stream_keys(want, at)
	# Background generation may work beyond the mounting window. Completed
	# jobs stay backend-only until the player or camera needs the chunk.
	_sort_stream_keys(prepare, at)
	_start_terrain_jobs(prepare)

	# Shrinking the view or reversing must actually free stale maps before
	# adding another neighbor. Never evict a currently visible chunk.
	for key: Vector2i in chunks.keys():
		if key not in retain:
			_retire_chunk(key)
			return
	for key in want:
		if not chunks.has(key) and _prepared_chunks.has(key):
			var ready: ChunkJob = _prepared_chunks[key]
			_prepared_chunks.erase(key)
			_load_chunk(key, ready.payload, ready)
			return # One collider/encounter transaction per render frame.
	_world_terrain()


func _stream_arena_outside() -> void:
	var home: Vector2 = _chamber.get("return", spawn_position)
	var home_key := chunk_at(home)
	_collect_terrain_preparations([])
	_collect_routes()
	for key: Vector2i in chunks.keys():
		if key != home_key:
			_retire_chunk(key)
			return
	if _arena_outdoor_suspended:
		return
	_arena_outdoor_suspended = true
	# Preserve a single deterministic retreat anchor without any outdoor
	# collider/mesh/portal still registered to the arena's live SceneTree.
	for lookup: Dictionary in [_chunk_physics, _gorge_bodies, _chunk_art, _gate_art]:
		var node: Node = lookup.get(home_key)
		if is_instance_valid(node) and is_instance_valid(node.get_parent()):
			var owner := node.get_parent()
			_arena_home_detached.append({"node":node, "parent":owner})
			owner.remove_child(node)


func _restore_arena_outside(home: Vector2) -> void:
	for item: Dictionary in _arena_home_detached:
		var node: Node = item.node
		var owner: Node = item.parent
		if not is_instance_valid(node):
			continue
		if is_instance_valid(owner):
			owner.add_child(node)
		else:
			node.free()
	_arena_home_detached.clear()
	_arena_outdoor_suspended = false
	var key := chunk_at(home)
	if not chunks.has(key):
		_load_chunk(key)


func _warm_routes(key: Vector2i) -> void:
	if not chunks.has(key) or _chunk_nav.has(key) or _route_jobs.has(key) or _route_jobs.size() >= 4:
		return
	var job := RouteJob.new()
	var grid: Dictionary = chunks[key].grid
	var id := WorkerThreadPool.add_task(job.compute.bind(grid), false, "Wilds pathfinding warm-up")
	_route_jobs[key] = {"job": job, "id": id, "grid": grid}


func _collect_routes() -> void:
	for key: Vector2i in _route_jobs.keys():
		var task: Dictionary = _route_jobs[key]
		if not WorkerThreadPool.is_task_completed(task.id):
			continue
		WorkerThreadPool.wait_for_task_completion(task.id)
		_route_jobs.erase(key)
		if chunks.has(key) and is_same(task.grid, chunks[key].grid) and not _chunk_nav.has(key):
			_chunk_nav[key] = task.job.result


func _exit_tree() -> void:
	for item: Dictionary in _arena_home_detached:
		if is_instance_valid(item.node):
			item.node.free()
	_arena_home_detached.clear()
	for task: Dictionary in _terrain_jobs.values() + _route_jobs.values():
		WorkerThreadPool.wait_for_task_completion(task.id)
	_terrain_jobs.clear()
	_route_jobs.clear()
	super._exit_tree()


func _needs_art(want: Array[Vector2i]) -> bool:
	for key: Vector2i in want:
		if chunks.has(key) and (not _chunk_art.has(key) or _art_painters.has(key)):
			return true
	return false


func _world_terrain() -> void:
	if _preparing_entrance or not arena_gate.is_empty() or not is_instance_valid(_source_host):
		return
	_sync_gate_art()
	var frame := Engine.get_process_frames()
	if _art_frame == frame:
		return
	var at: Vector2 = player.position
	var want := _resident_keys(at, _camera_residency_view())
	_sort_stream_keys(want, at)
	# Floor coverage takes priority over another chunk's detailed props. All
	# visible terrain neighbours get their original continuous mask first.
	for key: Vector2i in want:
		if not chunks.has(key) or _chunk_art.has(key):
			continue
		var painter := V5_ART.new()
		var art: Node3D = painter.begin_chunk(_source_host, chunks[key], _art_unit, _art_preparations.get(key, {}))
		_art_preparations.erase(key)
		if not is_instance_valid(art):
			continue
		_chunk_art[key] = art
		_art_painters[key] = painter
		_art_frame = frame
		painter.paint_next()
		queue_redraw()
		return
	# Once every near ground mask is present, finish the occupied surface on
	# the nearest chunk first. Chunk offsets are stable and never redo art.
	for key: Vector2i in want:
		var painter = _art_painters.get(key)
		if painter == null:
			continue
		_art_frame = frame
		if painter.paint_next():
			_art_painters.erase(key)
		break
	queue_redraw()


func _sync_gate_art() -> void:
	if not arena_gate.is_empty() or not is_instance_valid(effects):
		return
	for key: Vector2i in boss_gates:
		var gate: Dictionary = boss_gates[key]
		if seen_bosses.has(gate.id) and not _gate_art.has(key):
			_gate_art[key] = FX.portal(effects, gate.position, 1.55)
			var fresh := _new_entrances.erase(gate.id)
			_add_threshold(_gate_art[key], 0.0 if fresh else BOSS_GATE_REVEAL_SECONDS)


func build_authored_scenery(host: Node3D, unit: float) -> void:
	_source_host = host
	_art_unit = unit
	# Entry terrain must be visible from frame zero. Only neighbours stream
	# incrementally once the player already has an intact foreground.
	var from := chunk_at(player.position)
	if chunks.has(from) and not is_instance_valid(_chunk_art.get(from)):
		if _preparing_entrance:
			var painter := V5_ART.new()
			_chunk_art[from] = painter.begin_chunk(host, chunks[from], unit, _art_preparations.get(from, {}))
			_art_preparations.erase(from)
			if is_instance_valid(_chunk_art[from]):
				painter.paint_next() # Ground first; install props in budgeted batches below.
				_art_painters[from] = painter
		else:
			_chunk_art[from] = V5_ART.build_chunk(host, chunks[from], unit)


func departure_ground_ready() -> bool:
	if not arena_gate.is_empty():
		return is_instance_valid(boss) and _rift_arena.has_point(player.position)
	var key := chunk_at(player.position)
	return chunks.has(key) and is_instance_valid(_chunk_physics.get(key)) and lab_can_walk(player.position)


func prepare_departure_view() -> bool:
	if not arena_gate.is_empty() or DisplayServer.get_name() == "headless":
		return true
	_preparing_entrance = true
	hd_view = HD_BATTLE.new()
	add_child(hd_view)
	hd_view.attach(self)
	var key := chunk_at(player.position)
	var painter: V5_ART = _art_painters.get(key)
	if not painter or not is_instance_valid(_chunk_art.get(key)):
		_preparing_entrance = false
		return false
	var deadline := Time.get_ticks_msec() + 60000
	var slice := Time.get_ticks_usec()
	while not painter.paint_next():
		if Time.get_ticks_msec() > deadline:
			_preparing_entrance = false
			return false
		if Time.get_ticks_usec() - slice >= 6000:
			await get_tree().process_frame
			slice = Time.get_ticks_usec()
	_art_painters.erase(key)
	_preparing_entrance = false
	hd_view.world_view.update_view(0.0)
	return is_instance_valid(hd_view.world_view.camera) and hd_view.world_view.camera.is_current()


func _restore_hunt(waves: Dictionary) -> void:
	var data: Dictionary = incoming_run.get("wilds_hunt", {})
	var at := Vector2.INF
	if not data.is_empty():
		at = _hunt.restore(data)
	elif incoming_run.has("resume_position"):
		# V0.2.26 never serialized seen_bosses. Prefer the actual arena,
		# then the surface checkpoint, then the latest visited old site.
		for key: Vector2i in waves.get("arrivals", []):
			_hunt.entries[key] = 0
		var resume: Vector2i = incoming_run.get("resume_gate", chunk_at(incoming_run.resume_position))
		_hunt.entries.erase(resume)
		_hunt.entries[resume] = 0
		var visited := _hunt.entries.keys()
		visited.reverse()
		for key: Vector2i in visited:
			if _chunk_bounds(key).get_center().distance_to(spawn_position) < WILDS_HUNT.LEGACY_DISTANCE - WORLD_SPAN:
				continue
			var chunk := V5_CHUNK.generate(terrain_seed, key, false, campaign_region(), route_sites_enabled)
			if not chunk.is_empty():
				at = WILDS_HUNT.legacy_position(chunk, spawn_position)
			if at.is_finite():
				break
	if at.is_finite() and WORLD_BOUNDS.has_point(at) and chunk_at(at) != Vector2i.ZERO:
		_hunt.gate = _hunt_gate(chunk_at(at), at)
		seen_bosses[_hunt.gate.id] = _hunt.gate.duplicate()


func _pick_gate(key: Vector2i, _chunk: Dictionary) -> Dictionary:
	# Mount only previously discovered doors. Camera and worker preloads
	# never read player level, touch the visit ledger or consume a roll.
	return _hunt.gate if _hunt and _hunt.gate.get("key") == key else {}


func _enter_wilds_chunk() -> void:
	if not _hunt or not _hunt.gate.is_empty() or is_guided_departure():
		return
	var key := chunk_at(player.position)
	if key == Vector2i.ZERO or _hunt.entries.has(key) or not chunks.has(key):
		return
	var at := _hunt.enter(chunks[key], _chunk_space[key], _chunk_nav.get(key, {}), player.position, level)
	if at.is_finite():
		_hunt.gate = _hunt_gate(key, at)
		boss_gates[key] = _hunt.gate
		chunks[key].boss_gate = _hunt.gate
		_refresh_location()
	_queue_quality_checkpoint()


func _hunt_gate(key: Vector2i, at: Vector2) -> Dictionary:
	var identity := posmod(hash([terrain_seed,key,"boss_type"]),HUNT_LABELS.size())
	var material: String = HUNT_MATERIALS[identity]
	var reward_label := "变剂素材" if save.get_value("quality_skills","manor_formulas",false) else "变剂配方与素材"
	return {"id":"wilds_gate_%d_%d" % [key.x,key.y],"kind":"boss","key":key,
		"position":at, "label":"%s · %s" % [HUNT_LABELS[identity],reward_label],
		"style":0,"identity":identity,"material":material}

func world_event_screen_edge_distance() -> float:
	return 680.0

func wilds_guided_gate() -> Dictionary:
	if not arena_gate.is_empty() or ended or world_controls_blocked():
		return {}
	var gate: Dictionary = boss_gates.get(active_key,{})
	return gate if not gate.is_empty() and seen_bosses.has(gate.id) else {}


func owns_world_event_minimap_markers() -> bool:
	return true


func terrain_level_for(key: Vector2i) -> int:
	return WILDS_CURVE.terrain_level(key)


func apply_wilds_event_terrain(entry: Dictionary) -> void:
	var body: FIELD_ENEMY = entry.body
	var area := terrain_level_for(chunk_at(body.position))
	var mods := WILDS_CURVE.terrain_modifiers(area,level)
	entry.hp *= mods.x
	entry.max_hp=entry.hp
	entry.wilds_terrain_level=area
	body.configure_difficulty(body.damage_multiplier*mods.y,body.speed_multiplier)


func _refresh_location() -> void:
	if not is_instance_valid(player):
		return
	nearest_gate = {}
	if not arena_gate.is_empty():
		current_area = "boss_arena"
		if not victory_return_gate and not _return_gate.is_empty() and player.position.distance_to(_return_gate.position)<88.0:
			nearest_gate = _return_gate
		return
	active_key=chunk_at(player.position)
	current_area=String(chunks.get(active_key,{}).get("label","灰渡外野"))
	for gate: Dictionary in boss_gates.values():
		var d: float = player.position.distance_to(gate.position)
		if gate.key==active_key and not seen_bosses.has(gate.id):
			seen_bosses[gate.id]=gate.duplicate()
			_new_entrances[gate.id] = true
			if _first_gate_at < 0.0:
				_first_gate_at = run_time
			_sync_gate_art.call_deferred()
		if d < 88.0:
			nearest_gate = gate

func _physics_process(delta: float) -> void:
	# A mover's final foot becomes the next tick's starting point, even
	# across render frames. Mount and retirement invalidate the entire
	# cache. Bound its size between ticks, not inside a contact sweep.
	var frame := Engine.get_process_frames()
	if _contact_heights.size() >= CONTACT_CACHE_LIMIT:
		_contact_heights.clear()
	_tick_route_budget()
	if startup_complete and not ended and arena_gate.is_empty() and not world_controls_blocked():
		var active_now := chunk_at(player.position)
		if not chunks.has(active_now):
			# A dash/teleport may reach the next chunk before its regular
			# mount transaction. Use ready data first, never let the player
			# stand over an unloaded collision mask.
			var task: Dictionary = _terrain_jobs.get(active_now, {})
			if not task.is_empty() and WorkerThreadPool.is_task_completed(task.id):
				WorkerThreadPool.wait_for_task_completion(task.id)
				_terrain_jobs.erase(active_now)
				if not task.job.payload.is_empty():
					_prepared_chunks[active_now] = task.job
			var ready: ChunkJob = _prepared_chunks.get(active_now)
			if ready != null:
				_prepared_chunks.erase(active_now)
				_load_chunk(active_now, ready.payload, ready)
			else:
				_load_chunk(active_now)
			_stream_frame = Engine.get_process_frames()
		_enter_wilds_chunk()
		encounter.sync_active_chunk(active_now)
		# _stream never runs twice per render frame. During catch-up,
		# keep the emergency mount above but avoid rebuilding a request
		# that its frame guard would immediately discard.
		if not _stream_requested and _stream_frame != frame:
			var at: Vector2 = player.position
			var view := _camera_residency_view()
			var want := _resident_keys(at, view)
			var retain := _resident_keys(at, view, true)
			var needs_stream := not _terrain_jobs.is_empty() or not _route_jobs.is_empty() \
				or not _chunk_nav.has(active_now) or (is_instance_valid(_source_host) and _needs_art(want))
			if not needs_stream:
				for key in chunks:
					if key not in retain:
						needs_stream = true
						break
			if not needs_stream:
				var prepare := _prepare_keys(at, retain)
				for key in prepare:
					if not chunks.has(key) and (not _prepared_chunks.has(key) or key in want):
						needs_stream = true
						break
				for key in _prepared_chunks:
					if key not in prepare:
						needs_stream = true
						break
			if needs_stream:
				_stream_requested = true
				_stream.call_deferred()
		# V5 ticks events before the common combat clock. An unfinished event
		# must not grant its reward after the field time limit.
		if world_events and not (level_id == &"greyford_01" and preload("res://scripts/run/greyford_timeout.gd").due(run_time, delta)):
			world_events.tick(delta)
	elif startup_complete and not ended and not arena_gate.is_empty() and not _stream_requested:
		if not _arena_outdoor_suspended or not _terrain_jobs.is_empty() or not _route_jobs.is_empty() or not _prepared_chunks.is_empty():
			_stream_requested = true
			_stream.call_deferred()
	_sampling_contacts = has_elevated_surface()
	super._physics_process(delta)
	_sampling_contacts = false
	if route_flow_enabled and startup_complete:
		route_cue = route_hints.tick(self, delta)

func _ordinary_orb_pull() -> float:
	return 64.0 if route_flow_enabled and arena_gate.is_empty() and encounter.flow.collect_xp() else 0.0

func _route_event_changed(active: bool, success := false) -> void:
	if not route_flow_enabled:
		return
	route_cue.clear()
	if active:
		encounter.flow.begin_event()
		if encounter.flow.intro_kills >= 0:
			_queue_quality_checkpoint()
	else:
		encounter.flow.finish_event(success)

func present_level_gain(points_gained: int = 1) -> void:
	if route_flow_enabled:
		route_cue.clear()
		route_hints.hold(1.0)
	super.present_level_gain(points_gained)

func _advance_ordinary_spawns(delta: float) -> void:
	if not arena_gate.is_empty():
		return
	if route_flow_enabled and encounter.flow.sweep.activate_if_due(run_time):
		_queue_quality_checkpoint()
	if encounter.flow.intro_kills < 0 or not (encounter.flow.in_event or (field_events and field_events.charging)):
		_advance_timed_elite(delta)
	encounter.advance(delta)
	var slots := WILDS_CURVE.ordinary_attacks(level)
	if route_flow_enabled:
		slots = encounter.flow.attack_slots(slots, level_id)
		var pace: float = encounter.flow.chase_scale()
		for member: Dictionary in encounter.owned_enemies:
			if member.has("ambient_batch") or member.has("pursuit_until"):
				# Off-screen arrivals must outrun the hero even if their roll
				# lands in the trough. chase_speed still brakes at close range.
				member.body.wave_pace = 1.0 if member.body.pursuing else pace
	_refresh_ordinary_attack_budget(slots.x,slots.y)

func _spawn_timed_elite(roller: RandomNumberGenerator) -> Dictionary:
	return encounter.spawn_timed_elite(roller)

func _set_timed_elite_health(entry: Dictionary) -> void:
	super._set_timed_elite_health(entry)
	if route_flow_enabled:
		encounter.flow.sweep.apply_elite_at_birth(entry)

func skill_damage_multiplier() -> float:
	return WILDS_CURVE.skill_damage_scale(level) * talent_run.attack_scale()

func max_health() -> float:
	return WILDS_CURVE.hero_hp(MAX_HP,level) + talent_run.extra_health()

func wilds_event_hp_multiplier(kind: int) -> float:
	return WILDS_CURVE.common_hp_scale(kind,level,true)

func add_enemy_at(row: ENEMY_ROW, at: Vector2, hp_scale := 1.0, ordinary_spawn := false, event_spawn := false) -> Dictionary:
	var entry := super.add_enemy_at(row,at,hp_scale,ordinary_spawn,event_spawn)
	if entry.is_empty() or not ordinary_spawn or event_spawn:
		return entry
	entry.hp *= WILDS_CURVE.common_hp_scale(row.kind,level,false)
	entry.max_hp=entry.hp
	var body: FIELD_ENEMY = entry.body
	body.configure_difficulty(body.damage_multiplier*WILDS_CURVE.ordinary_attack_scale(level),body.speed_multiplier)
	if route_flow_enabled and encounter.flow.spawn_batch >= 0:
		encounter.flow.apply_ambient(entry, chunk_at(at), level)
	elif route_flow_enabled and encounter.flow.spawning_pursuit:
		# The opposite screen edge may already lie on higher-level terrain.
		var scale: Vector3 = encounter.flow.multipliers(encounter.flow.pursuit.home, level, 1)
		entry.hp *= scale.x
		entry.max_hp = entry.hp
		encounter.flow.sweep.apply_at_birth(entry)
		entry.wilds_terrain_level = terrain_level_for(encounter.flow.pursuit.home)
		body.configure_difficulty(body.damage_multiplier * scale.y, body.speed_multiplier)
		body.pursuing = true
	else:
		apply_wilds_event_terrain(entry)
	return entry

func _update_hint() -> void:
	if is_instance_valid(hint):
		hint.text = "" if route_flow_enabled else "沿地貌探索首领门 · 世界事件可绕过"

func update_field_hint() -> void:
	if is_instance_valid(boss):
		super.update_field_hint()
	else:
		_update_hint()

static func _make_walk_probes() -> PackedVector2Array:
	var probes := PackedVector2Array()
	for i in 8:
		probes.append(Vector2.from_angle(TAU * float(i) / 8.0))
	return probes


# A fully open rectangle proves all footprint probes in it pass. Treat any
# blocked tile, unloaded chunk or seam as inconclusive and use the old probes.
# Read the active mask directly so retiring/replacing a chunk needs no cache.
func _walk_box_open(a: Vector2, b: Vector2, radius: float) -> bool:
	var pad := Vector2.ONE * maxf(radius, 0.0)
	var lo := a.min(b) - pad
	var hi := a.max(b) + pad
	for entrance in active_thresholds:
		if entrance.touches_box(lo, hi):
			return false
	var key := chunk_at(lo)
	if key != chunk_at(hi):
		return false
	var space: V5_SPACE = _chunk_space.get(key)
	return space != null and space.box_open(lo, hi)


func lab_can_walk(p: Vector2, radius: float=0.0) -> bool:
	if not p.is_finite():
		return false
	for entrance in active_thresholds:
		if entrance.blocks_feet(p, radius):
			return false
	if not arena_gate.is_empty():
		return _rift_arena.grow(-radius).has_point(p)
	if radius <= 0.01:
		return _point_open(p)
	if _walk_box_open(p, p, radius):
		return true
	return _walk_probes_open(p, radius)


func _walk_probes_open(p: Vector2, radius: float) -> bool:
	if not _point_open(p):
		return false
	for dir in _walk_probes:
		if not _point_open(p + dir * radius):
			return false
	return true

func _point_open(p: Vector2) -> bool:
	var space: V5_SPACE = _chunk_space.get(chunk_at(p))
	return space != null and space.contains(p)

func _clip_line(a: Vector2,b: Vector2,r: float) -> Vector2:
	if not b.is_finite():
		return a
	var reachable := a
	var steps := maxi(1, ceili(a.distance_to(b) / WALK_SAMPLE))
	var outdoor := arena_gate.is_empty()
	for start in range(1, steps + 1, WALK_BATCH):
		var last := mini(start + WALK_BATCH - 1, steps)
		var end := a.lerp(b, float(last) / steps)
		if outdoor and last > start and _walk_box_open(reachable, end, r):
			reachable = end
			continue
		for i in range(start, last + 1):
			var p := a.lerp(b, float(i) / steps)
			if not lab_can_walk(p, r):
				return reachable
			reachable = p
	return reachable

func _combo_ground_clear(at: Vector2) -> bool:
	return lab_can_walk(at,14.0) and super._combo_ground_clear(at)

func _valid_dodge_destination(a: Vector2,b: Vector2) -> bool:
	return _clip_line(a,b,12.0).is_equal_approx(b) and _gate_dodge_clear(a, b)

func _shot_exclusions() -> Array[RID]:
	return _gorge_rids

# Physics handles rock and other authored blockers. Empty space past a streamed
# seam is not an open canyon; stop the trace before it exits loaded terrain.
func _loaded_shot_end(a: Vector2, b: Vector2) -> Vector2:
	if not a.is_finite() or not b.is_finite():
		return a
	if not arena_gate.is_empty():
		return _clip_line(a,b,1.0)
	var start_key := chunk_at(a)
	if not _chunk_space.has(start_key):
		return a
	if start_key == chunk_at(b):
		return b
	var count := maxi(1, ceili(a.distance_to(b) / 8.0))
	for i in range(1, count+1):
		if not _chunk_space.has(chunk_at(a.lerp(b, float(i)/count))):
			return a.lerp(b, float(i-1)/count)
	return b

func _clip_combo_segment(a: Vector2, b: Vector2) -> Vector2:
	return super._clip_combo_segment(a, _loaded_shot_end(a,b))

func _clip_skill_width(a: Vector2, b: Vector2, width: float) -> Vector2:
	return super._clip_skill_width(a, _loaded_shot_end(a,b), width)

func _clip_terrain_bolt(a: Vector2,b: Vector2) -> Vector2:
	if _gorge_rids.is_empty() or not arena_gate.is_empty():
		return _clip_line(a,b,1.0)
	return _clip_combo_segment(a,b)

func _step_enemy_motion(from: Vector2, to: Vector2, entry: Dictionary) -> Vector2:
	# Keep the exact long-motion clip and custom actor transforms. Ordinary
	# short steps already pass through unchanged in the V5 limiter below.
	if actors.global_transform == Transform2D.IDENTITY and from.distance_squared_to(to) <= 48.0 * 48.0:
		return to
	return super._step_enemy_motion(from, to, entry)


func _limit_terrain_enemy_motion(a: Vector2,b: Vector2) -> Vector2:
	return b if a.distance_squared_to(b)<=48.0*48.0 else _clip_line(a,b,8.0)

func _tick_route_budget() -> void:
	_nav_frame = Engine.get_physics_frames()
	_nav_tick += 1
	_nav_budget = ROUTES_PER_TICK


func _terrain_enemy_goal(entry: Dictionary, target: Vector2) -> Vector2:
	# The route helper can also be driven by detached combat/simulation tools
	# with this field's built-in physics callback disabled.
	if _nav_frame != Engine.get_physics_frames():
		_tick_route_budget()
	var body: FIELD_ENEMY = entry.body
	var from := body.position
	if body.state != FIELD_ENEMY.State.CHASE or not target.is_finite():
		return target
	var foot_radius := float(entry.get("event_foot_radius", 8.0))
	var key := chunk_at(from)
	var target_key := chunk_at(target)
	var route: Dictionary = entry.wilds_route if entry.has("wilds_route") else {}
	if route.get("life_id", -1) != body.life_id or route.key != key or route.target_key != target_key or route.radius != foot_radius:
		route = {"life_id":body.life_id, "key":key, "target_key":target_key, "radius":foot_radius,
			"next":_nav_tick + posmod(body.get_instance_id(), ROUTES_PER_TICK),
			"waypoint":Vector2.INF, "direct":false, "last":_nav_tick}
		entry.wilds_route = route

	var waypoint: Vector2 = target if route.direct else route.waypoint
	var distance_sq := from.distance_squared_to(waypoint)
	# A scheduled re-plan that returns a new direct or detour target never
	# consumes the old waypoint. Probe the old step only when it can matter.
	var due := _nav_budget > 0 and _nav_tick >= int(route.next)
	var checked := false
	var got_step := false
	if not due and _nav_budget > 0 and distance_sq <= 16.0 ** 2 \
			and enemies.size() <= ROUTES_PER_TICK * ROUTE_REFRESH_MIN and _nav_tick >= int(route.last) + 3:
		checked = true
		got_step = _route_step_open(from, waypoint, distance_sq, foot_radius)
		due = not got_step
	if due:
		_nav_budget -= 1
		route.last = _nav_tick
		# In very dense waves, space repeat requests farther than a full
		# capped sweep so later actors cannot starve behind the iteration order.
		var period := maxi(ROUTE_REFRESH_MIN, ceili(float(enemies.size()) / ROUTES_PER_TICK) + 2)
		route.next = _nav_tick + period + posmod(body.get_instance_id(), 4)
		if _route_visible(from, target, foot_radius):
			route.direct = true
			route.waypoint = target
			return target
		route.direct = false
		if key == target_key and chunks.has(key):
			var sizes: Dictionary = _chunk_nav.get(key, {})
			if sizes.is_empty() and _route_jobs.has(key) and not is_physics_processing():
				_collect_routes()
				sizes = _chunk_nav.get(key, {})
			if not sizes.has(foot_radius):
				# Never generate a navigation grid lazily inside the enemy loop.
				_warm_routes(key)
				route.next = _nav_tick + 3
			else:
				route.waypoint = _route_detour(sizes[foot_radius], _chunk_space[key], from, target, foot_radius)
				return route.waypoint
		else:
			route.waypoint = Vector2.INF

	# A deferred or unavailable detour falls through to exactly the same
	# first-step test as a tick between re-plans.
	if got_step or (not checked and _route_step_open(from, waypoint, distance_sq, foot_radius)):
		return waypoint
	return _route_short_step(from, target, foot_radius)


# The 8 px terrain route class represents a 9 px body. A 27 px event
# actor already uses its own width. Keep the original terrain spacing and
# require half a pixel of clearance only at moving doors and jambs.
static func _gate_route_radius(radius: float) -> float:
	return maxf(radius, FIELD_ENEMY.FOOT_RADIUS) + .5


func _route_visible(from: Vector2, to: Vector2, radius: float) -> bool:
	return _clip_line(from, to, radius).is_equal_approx(to) and (active_thresholds.is_empty() \
			or _gate_sweep_clear(from, to, _gate_route_radius(radius)))


func _route_step_open(from: Vector2, waypoint: Vector2, distance_sq: float, radius: float) -> bool:
	if not waypoint.is_finite() or distance_sq <= WALK_SAMPLE * WALK_SAMPLE:
		return false
	var tip := from.move_toward(waypoint, ROUTE_STEP)
	var steps := maxi(1, ceili(from.distance_to(tip) / WALK_SAMPLE))
	# Probe the exact same first point. An interior box entirely in this
	# open grid is sufficient. Use the full seam/foot test otherwise.
	var p := from.lerp(tip, 1.0 / steps)
	if not active_thresholds.is_empty() and not _gate_sweep_clear(from, p, _gate_route_radius(radius)):
		return false
	if arena_gate.is_empty() and radius > 0.01:
		var space: V5_SPACE = _chunk_space.get(chunk_at(p))
		var pad := Vector2.ONE * radius
		if space != null and space.box_open(p - pad, p + pad):
			return true
		# Same footprint and seam probes as lab_can_walk, without testing
		# this blocked or out-of-chunk box a second time.
		return _walk_probes_open(p, radius)
	return lab_can_walk(p, radius)


func _route_short_step(from: Vector2, to: Vector2, radius: float) -> Vector2:
	return _clip_line(from, from.move_toward(to, ROUTE_STEP), radius)


func _route_detour(finder: AStarGrid2D, space: RefCounted, from: Vector2, target: Vector2, radius: float) -> Vector2:
	var a: Vector2i = space.point_cell(from)
	var b: Vector2i = space.point_cell(target)
	var changed: Array[Vector2i] = []
	for entrance in active_thresholds:
		entrance.mark_route(finder, space, _gate_route_radius(radius), a, changed)
	var path := finder.get_point_path(a, b, true)
	for cell in changed:
		finder.set_point_solid(cell, false)
	for i in range(mini(path.size()-1, 6), 0, -1):
		if _route_visible(from, path[i], radius):
			return path[i]
	return path[0] if not path.is_empty() else from


func on_world_event_completed(_key: Vector2i, _at: Vector2) -> bool:
	# World events reward optional encounters but never affect gate existence.
	return false

func use_gate(gate: Dictionary) -> bool:
	if manor_intro or gate.is_empty() or ended or boss_death or is_instance_valid(boss_victory):
		return false
	if gate.kind=="return":
		_leave_chamber()
		return true
	if gate.kind!="boss" or is_guided_departure() or not arena_gate.is_empty() or player.position.distance_to(gate.position)>100.0:
		return false
	if not boss_gates.has(gate.key) or boss_gates[gate.key].id!=gate.id:
		return false
	_enter_chamber(gate)
	return true

func _enter_chamber(gate: Dictionary, restoring := false) -> void:
	# The arena is a separate space, not a world-streaming exception at the seam.
	world_events.set_suspended(true)
	encounter.suspend_surface()
	for key: Vector2i in chunks:
		_suspend_chunk_drops(key)
	var arena_at: Vector2 = gate.position+Vector2(0.0, WORLD_SPAN*240.0)
	_rift_arena=Rect2(arena_at-Vector2(535,385),Vector2(1070,770))
	arena_gate=gate.duplicate()
	_return_gate={"id":"chamber_retreat","kind":"return","position":arena_at+Vector2(0,353),"label":"回到野外"}
	_chamber={"return":player.position}
	for line: Rect2 in [
		Rect2(_rift_arena.position-Vector2(48,48),Vector2(_rift_arena.size.x+96,48)),
		Rect2(Vector2(_rift_arena.position.x-48,_rift_arena.end.y),Vector2(_rift_arena.size.x+96,48)),
		Rect2(_rift_arena.position-Vector2(48,0),Vector2(48,_rift_arena.size.y)),
		Rect2(Vector2(_rift_arena.end.x,_rift_arena.position.y),Vector2(48,_rift_arena.size.y))]:
		var body := _mount_physics([line],line.position)
		_chamber[str(line.position)] = body
	_chamber.render = _make_arena_art(arena_at)
	layout.grid = _arena_grid()
	place_player_for_gate(arena_at+Vector2(0,246))
	portal_position=arena_at+Vector2(0,275)
	boss = BOSS.instantiate()
	add_child(boss)
	boss.setup(actors,true,Rect2(50,105,1180,550),int(gate.style),"庄园主")
	boss.travel_bounds=_rift_arena.grow(-36.0)
	boss.body.position=arena_at-Vector2(0,105)
	boss.target=player.position
	boss.max_hp=boss.MANOR.wilds_health(level,boss.manor != null)
	boss.entry.hp=boss.max_hp
	boss.entry.max_hp=boss.max_hp
	enemies.append(boss.entry)
	boss_fight_seconds=0.0
	hint.text="废弃粮仓 · 庄园主"
	if not stage_active:
		# prepare_stage() will attach and play the correct room at activation.
		return
	_prepare_boss_music()
	if boss.manor and is_instance_valid(hd_view) and (not restoring or incoming_run.get("resume_manor_intro",false)):
		_start_manor_intro(_rift_arena)
		_queue_quality_checkpoint()

func place_player_for_gate(at: Vector2) -> void:
	player.position=at
	player.velocity=Vector2.ZERO
	player.dodge=0.0
	player._phase_endpoint=Vector2.INF
	player.knockback_time=0.0
	clear_webs()
	clear_combat_effects()
	update_camera(0.0)
	if is_instance_valid(hd_view):
		hd_view.world_view.update_view(0.0)
	_refresh_location()


func _arena_grid() -> Dictionary:
	var dims := Vector2i((_rift_arena.size / CELL_WIDTH).floor())
	var cells := PackedByteArray()
	cells.resize(dims.x*dims.y)
	cells.fill(1)
	return {"size":dims,"cell_size":CELL_WIDTH,"open":cells,"origin":_rift_arena.position,"self_kind":"arena"}
func _make_arena_art(at: Vector2) -> Node3D:
	if level_id in [&"greyford_wilds",&"greyford_wilds_lab"]:
		return null
	if not is_instance_valid(_source_host):
		return null
	var root:=Node3D.new()
	_source_host.add_child(root)
	root.position=Vector3(at.x*_art_unit,0,at.y*_art_unit)
	V5_ART.VOXELS.arena(root, _rift_arena.size * _art_unit, int(arena_gate.get("identity", 0)))
	return root

func _leave_chamber() -> void:
	if manor_intro:
		manor_intro.close()
	if is_instance_valid(boss):
		boss.stop_attacks()
	_remove_active_boss()
	var home: Vector2 = _chamber.get("return",spawn_position)
	for value: Variant in _chamber.values():
		if value is Node and is_instance_valid(value):
			value.queue_free()
	_chamber.clear()
	layout.erase("grid")
	arena_gate={}
	_return_gate={}
	world_events.set_suspended(false)
	_restore_arena_outside(home)
	place_player_for_gate(home)
	_play_field_music()

func hurt(amount: float, knock_direction := Vector2.ZERO, source: Node2D = null) -> bool:
	if source is FIELD_ENEMY and source.has_method("footprint_radius") and source.footprint_radius()>20.0:
		# Terrain and surviving reinforcements can stack with elite attack, but
		# a healthy player must still get one chance to react.
		amount=minf(amount,max_health()*.82)
	var previous := hp
	var damaged := super.hurt(amount,knock_direction,source)
	if route_flow_enabled and arena_gate.is_empty() and hp < previous:
		encounter.flow.record_hit()
		route_hints.hold(0.6)
		route_cue.clear()
	return damaged


func _record_ambient_kill() -> void:
	if route_flow_enabled and arena_gate.is_empty() and encounter.flow.record_ambient_kill():
		_queue_quality_checkpoint()


func _sample_ambient_hit(entry: Dictionary, damage: float) -> void:
	if route_flow_enabled and arena_gate.is_empty() and not encounter.flow.blocked():
		# In an empty loadout the ten-socket bolt is the actual build.
		var incidental: bool = entry.get("_qr_source", "") == "magic_bolt" and quality_battle != null and not quality_battle.active.is_empty()
		if encounter.flow.sweep.hit(entry, damage, run_time, incidental):
			_queue_quality_checkpoint()


func damage_enemy(entry: Dictionary, damage: float, critical := false) -> float:
	if manor_intro:
		return 0.0
	if entry.get("boss",false):
		# FieldLab uses a repeatable boss-door demo; V5 advances into the
		# production victory ceremony and campaign return portal.
		return _hurt_v5_boss(entry,damage,critical)
	return super.damage_enemy(entry,damage,critical)

func _hurt_v5_boss(entry: Dictionary, damage: float, critical := false) -> float:
	if not is_instance_valid(boss) or not enemies.has(entry) or damage<=0.0 or ended or boss_death:
		return 0.0
	var cast: Dictionary = entry.get("_family_cast", {})
	entry.erase("_family_cast")
	var before := float(entry.hp)
	var recoil := entry.erase("_manor_recoil")
	if boss.manor and boss.manor.blocks_hit():
		return 0.0
	var uncapped := damage if recoil else apply_skill_vulnerability(entry,damage)
	if not recoil and boss.manor:
		uncapped = boss.manor.absorb(uncapped)
		if uncapped <= 0:
			boss.show_hurt()
			return 0.0
	var dealt := minf(uncapped,before)
	if boss.manor:
		dealt = boss.manor.limit_hit(dealt)
		if dealt <= 0.0:
			return 0.0
	entry.hp-=dealt
	show_enemy_hit_feedback(entry,dealt,critical)
	if not recoil:
		_talent_skill_hit(entry, cast, dealt)
		FAMILY_HITS.resolve(self, entry, cast, dealt)
		resonance_hit_receipt(entry, cast, before, uncapped, dealt)
	if not enemies.has(entry):
		return dealt
	if entry.hp>0.0:
		return dealt
	var body = boss.body
	var at: Vector2 = body.position
	_play_enemy_death_sound(true)
	_talent_enemy_defeated(entry, at)
	defeated_art[body]=boss.art
	enemies.erase(entry)
	FAMILY_HITS.on_death(self, entry)
	cleared_bosses[arena_gate.id]=true
	kills+=1
	kills_by_kind[boss.display_name]=int(kills_by_kind.get(boss.display_name,0))+1
	player.locked=true
	boss_death=boss.play_death()
	boss_death.finished.connect(func() -> void:
		remove_defeated(body)
		boss_death=null
		_begin_boss_victory(at)
	,CONNECT_ONE_SHOT)
	return dealt

func finish(victory: bool) -> void:
	if ended:
		return
	if victory:
		if not is_instance_valid(boss):
			return
		# Replace the mid-fight retreat with the actual village exit.
		# The V5 atlas reads this point for its arena marker, while F
		# and the contextual button use the shared campaign gate.
		nearest_gate = {}
		_return_gate = {"id":"victory_return", "kind":"victory_return",
			"position":portal_position, "label":"返回村庄"}
		_finish_combat_run(true)
		return
	# This legacy panel is only for failed runs.
	ended=true
	run_victory=false
	player.locked=true
	if is_instance_valid(boss):
		# Match the campaign failure path: a fatal harvest must release the
		# side guard and audio before the settlement panel is mounted.
		boss.stop_attacks()
	_cancel_level_alchemy_open()
	if skill_alchemy_open():
		quality_rune_panel.close()
	world_events.set_suspended(true)
	clear_combat_effects()
	clear_webs()
	var summary := $Interface/RunSettlement/Panel/Summary
	summary.get_node("Title").text="此次探索结束"
	var back := "{key:interact} 返回格雷弗德村庄"
	if from_village_selection:
		var saved := settle_run()
		_set_run_settlement_status("" if saved else "保存未完成，返回时重试")
	else:
		_set_run_settlement_status("独立验证结果，不写入正式存档")
		back = "{key:interact} 退出试玩    {cap:F6} 原种子重开    {cap:F7} 换种子"
	ENTRY_RESULTS.close_run(summary, &"greyford_wilds", self, "", back)
	$Interface/RunSettlement.show()

func leave_run(to_menu := false) -> void:
	if from_village_selection or victory_return_gate:
		# The standalone arena keeps its isolated profile but uses the
		# same destination as the label on its victory portal.
		super.leave_run(to_menu)
		return
	if ended:
		get_tree().quit()

func can_interact_with_victory_gate() -> bool:
	return not world_controls_blocked() and super.can_interact_with_victory_gate()

func _unhandled_input(event: InputEvent) -> void:
	if startup_complete and event.is_action_pressed("interact") and not event.is_echo():
		if ended and not victory_return_gate:
			get_viewport().set_input_as_handled()
			leave_run()
			return
		_refresh_location()
	if from_village_selection and event is InputEventKey and event.physical_keycode in [KEY_F6,KEY_F7,KEY_F8]:
		return
	super._unhandled_input(event)

func _restart(new_seed: int) -> void:
	if from_village_selection:
		return
	var fresh = (load(V5_SCENE) as PackedScene).instantiate()
	fresh.field_seed=new_seed
	fresh._seed_prepared=true
	var tree:=get_tree()
	tree.root.remove_child(self)
	queue_free()
	tree.root.add_child(fresh)
	tree.current_scene=fresh

func authored_surface_at(p: Vector2) -> StringName:
	if not arena_gate.is_empty() and level_id in [&"greyford_wilds", &"greyford_wilds_lab"]:
		return &"dirt" if _rift_arena.has_point(p) else &""
	return &"stone" if not arena_gate.is_empty() else (&"grass" if lab_can_walk(p) else &"")

func draw_authored_minimap(target: Control) -> void:
	if is_instance_valid(topology_ui):
		topology_ui.draw_minimap_layer(target)

func _draw() -> void:
	if is_instance_valid(hd_view):
		return
	if not arena_gate.is_empty():
		draw_texture_rect(preload("res://art/dirt.png"), _rift_arena, true)
		return
	for key: Vector2i in chunks:
		var grid = _chunk_space[key]
		var bounds := _chunk_bounds(key)
		draw_rect(bounds,Color("#273a31"))
		var c: float = grid.cell
		for y in grid.dims.y:
			var x:=0
			while x<grid.dims.x:
				if not grid.is_open(x,y):
					x+=1
					continue
				var start:=x
				while x<grid.dims.x and grid.is_open(x,y):
					x+=1
				draw_rect(Rect2(grid.origin+Vector2(start,y)*c,Vector2(x-start,1)*c),Color("#62704e"))

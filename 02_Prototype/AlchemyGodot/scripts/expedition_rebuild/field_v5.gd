extends "res://scripts/expedition_lab/field_lab.gd"
## The launch entry is deliberately absent from the production level catalog.
## Legacy Field's is_infinite_field() remains false; this independent entry
## owns its own deterministic scenery, world events and physical boundaries.
const WILDS_CURVE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const V5_SCENE := "res://scenes/expedition_rebuild/greyford_wilds.tscn"
const V5_CHUNK := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const V5_ENCOUNTERS := preload("res://scripts/expedition_rebuild/chunk_encounters_v5.gd")
const V5_EVENTS := preload("res://scripts/expedition_rebuild/events_v5.gd")
const V5_ATLAS := preload("res://scripts/expedition_rebuild/atlas_v5.gd")
const V5_ART := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
const V5_SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const WORLD_SPAN := 2688.0
const CELL_WIDTH := 24.0
const LOAD_APPROACH := 1024.0
const ART_APPROACH := 850.0
const FIRST_HUNT_DISTANCE := 15500.0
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
var _chunk_physics := {}
var _chunk_nav := {}
var _chunk_art := {}
var _gate_art := {}
var _remembered_drops := {}
var _source_host: Node3D
var _art_unit := 0.01
var _stream_requested := false
var _terrain_jobs := {}

class ChunkJob extends RefCounted:
	var payload: Dictionary
	func compute(seed_: int, key: Vector2i) -> void:
		payload=V5_CHUNK.generate(seed_,key)
var _central_safe := Vector2.ZERO
var _chamber := {}
var _first_gate_at := -1.0
var _return_gate: Dictionary = {}
var _rift_arena := Rect2()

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
	for key: Vector2i in chunks:
		world_events.set_chunk_sites(key,chunks[key].get("sites",[]))
		encounter.add_chunk(key,chunks[key],boss_gates.get(key,{}))
	_refresh_location()
	_world_terrain.call_deferred()

func profile_path() -> String:
	return save_path if from_village_selection and not OS.get_cmdline_user_args().has("--migration-test") else ""

func generate_field(_boss_stage: bool, seed_value: int) -> bool:
	# Shared HD renderer reads visual parameters from a preset. The
	# selectable scene owns walkable geometry, but supplies this palette
	# fallback for art/camera only; it doesn't generate legacy chunks.
	if layout_preset==null:
		layout_preset=NORMAL_LAYOUT
	terrain_seed = field_seed if int(field_seed)>0 else seed_value
	player.movement_bounds = WORLD_BOUNDS
	player.clamp_to_battle_bounds = false
	var origin := _load_chunk(Vector2i.ZERO)
	if origin.is_empty():
		return false
	spawn_position = _starter_lookout(origin)
	_central_safe = spawn_position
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

func chunk_at(at: Vector2) -> Vector2i:
	return Vector2i((at / WORLD_SPAN).floor())

func _chunk_bounds(key: Vector2i) -> Rect2:
	return Rect2(Vector2(key)*WORLD_SPAN,Vector2.ONE*WORLD_SPAN)

func _load_chunk(key: Vector2i, generated: Dictionary = {}) -> Dictionary:
	if chunks.has(key):
		return chunks[key]
	var chunk := generated if not generated.is_empty() else V5_CHUNK.generate(terrain_seed,key)
	if chunk.is_empty():
		return {}
	var grid = V5_SPACE.new()
	grid.setup(chunk)
	chunks[key] = chunk
	_chunk_space[key] = grid
	_chunk_physics[key] = _mount_physics(grid.solid_rectangles(false),Vector2(key)*WORLD_SPAN)
	var gate := _pick_gate(key,chunk)
	if not gate.is_empty():
		boss_gates[key] = gate
		chunk.boss_gate = gate
	if startup_complete and world_events:
		world_events.set_chunk_sites(key,chunk.get("sites",[]))
		encounter.add_chunk(key,chunk,gate)
	if _remembered_drops.has(key):
		for item: Dictionary in _remembered_drops[key]:
			if item.has("kind"):
				add_pickup(item.position,item.kind)
			else:
				spawn_material_drop(item.position,item.material_id,item.amount,false)
		_remembered_drops.erase(key)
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
	var carry: Array[Dictionary] = []
	for i in range(pickups.size()-1,-1,-1):
		var item := pickups[i]
		if is_instance_valid(item.sprite) and chunk_at(item.sprite.position)==key:
			carry.append({"kind":item.kind,"position":item.sprite.position})
			item.sprite.queue_free()
			pickups.remove_at(i)
	for i in range(material_drops.size()-1,-1,-1):
		var item := material_drops[i]
		if is_instance_valid(item.sprite) and chunk_at(item.sprite.position)==key:
			carry.append({"material_id":item.material_id,"amount":item.amount,"position":item.sprite.position})
			item.sprite.queue_free()
			material_drops.remove_at(i)
	if not carry.is_empty():
		_remembered_drops[key] = carry
	for dict: Dictionary in [_chunk_physics,_chunk_art,_gate_art]:
		if is_instance_valid(dict.get(key)):
			var node: Node = dict[key]
			if node.get_parent():
				node.get_parent().remove_child(node)
			node.queue_free()
		dict.erase(key)
	_chunk_nav.erase(key)
	_chunk_space.erase(key)
	chunks.erase(key)
	boss_gates.erase(key)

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

func _stream() -> void:
	_stream_requested = false
	if not arena_gate.is_empty() or ended:
		return
	var want := _wanted_keys(player.position,LOAD_APPROACH)
	var retain := _wanted_keys(player.position,1250.0)
	for key: Vector2i in _terrain_jobs.keys():
		var task: Dictionary = _terrain_jobs[key]
		if not WorkerThreadPool.is_task_completed(task.id):
			continue
		WorkerThreadPool.wait_for_task_completion(task.id)
		if key in retain:
			_load_chunk(key,task.job.payload)
		_terrain_jobs.erase(key)
	for key in want:
		if not chunks.has(key) and not _terrain_jobs.has(key):
			var job := ChunkJob.new()
			var id := WorkerThreadPool.add_task(job.compute.bind(terrain_seed,key),false,"Wilds terrain prefetch")
			_terrain_jobs[key]={"job":job,"id":id}
	for key: Vector2i in chunks.keys():
		if not key in retain:
			_retire_chunk(key)
	_world_terrain()

func _exit_tree() -> void:
	for task: Dictionary in _terrain_jobs.values():
		WorkerThreadPool.wait_for_task_completion(task.id)
	_terrain_jobs.clear()


func _needs_art() -> bool:
	for key: Vector2i in _wanted_keys(player.position,ART_APPROACH):
		if chunks.has(key) and not _chunk_art.has(key):
			return true
	return false

func _world_terrain() -> void:
	if not is_instance_valid(_source_host):
		return
	for key: Vector2i in _wanted_keys(player.position,ART_APPROACH):
		if chunks.has(key) and not _chunk_art.has(key):
			_chunk_art[key] = V5_ART.build_chunk(_source_host,chunks[key],_art_unit)
			break
	for key: Vector2i in boss_gates:
		var gate: Dictionary = boss_gates[key]
		if seen_bosses.has(gate.id) and not _gate_art.has(key):
			_gate_art[key] = FX.portal(effects,gate.position,1.55)
	queue_redraw()

func build_authored_scenery(host: Node3D, unit: float) -> void:
	_source_host = host
	_art_unit = unit
	_world_terrain()

func _pick_gate(key: Vector2i, chunk: Dictionary) -> Dictionary:
	# An exploration distance budget, not a stopwatch or world event tally.
	# Launch apron is deliberately exempt; each eligible chunk has one site.
	if key == Vector2i.ZERO or _chunk_bounds(key).get_center().distance_to(_central_safe) < FIRST_HUNT_DISTANCE - WORLD_SPAN:
		return {}
	var p: Variant = chunk.get("boss_candidates",[])
	var valid: Array[Vector2] = []
	for at: Vector2 in p:
		if at.distance_to(_central_safe)<FIRST_HUNT_DISTANCE or not lab_can_walk(at,55.0):
			continue
		var occupied := false
		for site: Dictionary in chunk.get("sites",[]):
			if not site.get("major",false) and at.distance_to(site.position)<float(site.get("radius",140.0))+110.0:
				occupied = true
				break
		if not occupied:
			valid.append(at)
	if valid.is_empty():
		return {}
	var pick := posmod(hash([terrain_seed,key,"boss_anchor"]),valid.size())
	var identity := posmod(hash([terrain_seed,key,"boss_type"]),HUNT_LABELS.size())
	var material: String = HUNT_MATERIALS[identity]
	return {"id":"wilds_gate_%d_%d" % [key.x,key.y],"kind":"boss","key":key,
		"position":valid[pick], "label":"%s · %s" % [HUNT_LABELS[identity],MATERIALS.name_of(material)],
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
		if not _return_gate.is_empty() and player.position.distance_to(_return_gate.position)<88.0:
			nearest_gate = _return_gate
		return
	active_key=chunk_at(player.position)
	current_area=String(chunks.get(active_key,{}).get("label","灰渡外野"))
	for gate: Dictionary in boss_gates.values():
		var d: float = player.position.distance_to(gate.position)
		if gate.key==active_key and not seen_bosses.has(gate.id):
			seen_bosses[gate.id]=gate.duplicate()
			if _first_gate_at < 0.0:
				_first_gate_at = run_time
			_world_terrain.call_deferred()
		if d < 88.0:
			nearest_gate = gate

func _physics_process(delta: float) -> void:
	if startup_complete and not ended and arena_gate.is_empty() and not world_controls_blocked():
		var active_now := chunk_at(player.position)
		if not chunks.has(active_now):
			_load_chunk(active_now)
		for key in _wanted_keys(player.position,LOAD_APPROACH):
			if not chunks.has(key) and not _stream_requested:
				_stream_requested=true
				_stream.call_deferred()
				break
		# Retire outside a bounded neighborhood even on the center of a chunk.
		if (not _terrain_jobs.is_empty() or chunks.size() > _wanted_keys(player.position,1250.0).size() or (is_instance_valid(_source_host) and _needs_art())) and not _stream_requested:
			_stream_requested=true
			_stream.call_deferred()
		if world_events:
			world_events.tick(delta)
	super._physics_process(delta)

func _advance_ordinary_spawns(delta: float) -> void:
	if not arena_gate.is_empty():
		return
	encounter.advance(delta)
	var slots := WILDS_CURVE.ordinary_attacks(level)
	_refresh_ordinary_attack_budget(slots.x,slots.y)

func skill_damage_multiplier() -> float:
	return WILDS_CURVE.skill_damage_scale(level)

func max_health() -> float:
	return WILDS_CURVE.hero_hp(MAX_HP,level)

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
	apply_wilds_event_terrain(entry)
	return entry

func _update_hint() -> void:
	if is_instance_valid(hint):
		hint.text = "沿地貌探索首领门 · 世界事件可绕过"

func update_field_hint() -> void:
	if is_instance_valid(boss):
		super.update_field_hint()
	else:
		_update_hint()

func lab_can_walk(p: Vector2, radius: float=0.0) -> bool:
	if not p.is_finite():
		return false
	if not arena_gate.is_empty():
		return _rift_arena.grow(-radius).has_point(p)
	if not _point_open(p):
		return false
	if radius>0.01:
		for i in 8:
			if not _point_open(p+Vector2.from_angle(TAU*float(i)/8.0)*radius):
				return false
	return true

func _point_open(p: Vector2) -> bool:
	var key := chunk_at(p)
	return _chunk_space.has(key) and _chunk_space[key].contains(p)

func _clip_line(a: Vector2,b: Vector2,r: float) -> Vector2:
	if not b.is_finite():
		return a
	var reachable := a
	var steps := maxi(1,ceili(a.distance_to(b)/8.0))
	for i in range(1,steps+1):
		var p := a.lerp(b,float(i)/float(steps))
		if not lab_can_walk(p,r):
			break
		reachable=p
	return reachable

func _combo_ground_clear(at: Vector2) -> bool:
	return lab_can_walk(at,14.0) and super._combo_ground_clear(at)

func _valid_dodge_destination(a: Vector2,b: Vector2) -> bool:
	return _clip_line(a,b,12.0).is_equal_approx(b)

func _clip_terrain_bolt(a: Vector2,b: Vector2) -> Vector2:
	return _clip_line(a,b,1.0)

func _limit_terrain_enemy_motion(a: Vector2,b: Vector2) -> Vector2:
	return b if a.distance_squared_to(b)<=48.0*48.0 else _clip_line(a,b,8.0)

func _terrain_enemy_goal(entry: Dictionary,target: Vector2) -> Vector2:
	var from: Vector2 = entry.body.position
	var foot_radius := float(entry.get("event_foot_radius",8.0))
	var territory: Rect2 = entry.get("expedition_area",Rect2())
	if territory.has_area() and not territory.grow(300.0).has_point(target):
		target = territory.get_center()
	if _clip_line(from,target,foot_radius).is_equal_approx(target):
		return target
	var key := chunk_at(from)
	if chunk_at(target)!=key or not chunks.has(key):
		return from
	var sizes: Dictionary = _chunk_nav.get_or_add(key,{})
	if not sizes.has(foot_radius):
		var g = _chunk_space[key]
		var finder := AStarGrid2D.new()
		finder.region=Rect2i(Vector2i.ZERO,g.dims)
		finder.cell_size=Vector2.ONE*g.cell
		finder.offset=g.origin+Vector2.ONE*g.cell*.5
		finder.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_NEVER
		finder.update()
		for y in g.dims.y:
			for x in g.dims.x:
				finder.set_point_solid(Vector2i(x,y),not g.clear_at(g.cell_center(Vector2i(x,y)),maxf(10.0,foot_radius+1.0)))
		sizes[foot_radius]=finder
	var finder: AStarGrid2D = sizes[foot_radius]
	var g = _chunk_space[key]
	var a: Vector2i = g.point_cell(from)
	var b: Vector2i = g.point_cell(target)
	var path := finder.get_point_path(a,b, true)
	for i in range(mini(path.size()-1,6),0,-1):
		if _clip_line(from,path[i],foot_radius).is_equal_approx(path[i]):
			return path[i]
	return path[0] if not path.is_empty() else from

func on_world_event_completed(_key: Vector2i, _at: Vector2) -> bool:
	# World events reward optional encounters but never affect gate existence.
	return false

func use_gate(gate: Dictionary) -> bool:
	if gate.is_empty() or ended or boss_death or is_instance_valid(boss_victory):
		return false
	if gate.kind=="return":
		_leave_chamber()
		return true
	if gate.kind!="boss" or not arena_gate.is_empty() or player.position.distance_to(gate.position)>100.0:
		return false
	if not boss_gates.has(gate.key) or boss_gates[gate.key].id!=gate.id:
		return false
	_enter_chamber(gate)
	return true

func _enter_chamber(gate: Dictionary) -> void:
	# The arena is a separate space, not a world-streaming exception at the seam.
	world_events.set_suspended(true)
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
	boss.setup(actors,true,Rect2(50,105,1180,550),int(gate.style),"腐化之源")
	boss.travel_bounds=_rift_arena.grow(-36.0)
	boss.body.position=arena_at-Vector2(0,105)
	boss.target=player.position
	boss.max_hp=240+float(level)*30.0
	boss.entry.hp=boss.max_hp
	boss.entry.max_hp=boss.max_hp
	enemies.append(boss.entry)
	boss_fight_seconds=0.0
	hint.text="腐化之源 · 首领验证"
	play_music(preload("res://audio/Music_Boss.wav"))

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
	if not is_instance_valid(_source_host):
		return null
	var root:=Node3D.new()
	_source_host.add_child(root)
	root.position=Vector3(at.x*_art_unit,0,at.y*_art_unit)
	var ground:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=_rift_arena.size*_art_unit
	ground.mesh=plane
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("#756850")
	mat.albedo_texture=preload("res://art/village_v2/block1_sw/tile_stone_bank.png")
	mat.uv1_scale=Vector3(6.5,6.5,1)
	ground.material_override=mat
	root.add_child(ground)
	return root

func _leave_chamber() -> void:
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
	place_player_for_gate(home)
	play_music(preload("res://audio/Music_Field.wav"))

func hurt(amount: float, knock_direction := Vector2.ZERO, source: Node2D = null) -> bool:
	if source is FIELD_ENEMY and source.has_method("footprint_radius") and source.footprint_radius()>20.0:
		# Terrain and surviving reinforcements can stack with elite attack, but
		# a healthy player must still get one chance to react.
		amount=minf(amount,max_health()*.82)
	return super.hurt(amount,knock_direction,source)


func damage_enemy(entry: Dictionary, damage: float) -> float:
	if entry.get("boss",false):
		# FieldLab uses a repeatable boss-door demo; V5 advances into the
		# production victory ceremony followed by an isolated settlement.
		return _hurt_v5_boss(entry,damage)
	return super.damage_enemy(entry,damage)

func _hurt_v5_boss(entry: Dictionary, damage: float) -> float:
	if not is_instance_valid(boss) or not enemies.has(entry) or damage<=0.0 or ended or boss_death:
		return 0.0
	var dealt := minf(damage_with_vulnerability(entry,damage),float(entry.hp))
	entry.hp-=dealt
	show_enemy_hit_feedback(entry,dealt)
	if entry.hp>0.0:
		return dealt
	var body = boss.body
	var at: Vector2 = body.position
	defeated_art[body]=boss.art
	enemies.erase(entry)
	cleared_bosses[arena_gate.id]=true
	kills+=1
	kills_by_kind[boss.display_name]=int(kills_by_kind.get(boss.display_name,0))+1
	boss_death=boss.play_death()
	boss_death.finished.connect(func() -> void:
		remove_defeated(body)
		boss_death=null
		_begin_boss_victory(at)
	,CONNECT_ONE_SHOT)
	return dealt

func _roll_material_drops(enemy_type: String, mushroom := false) -> Dictionary:
	var payout := super._roll_material_drops(enemy_type,mushroom)
	if enemy_type=="boss" and not arena_gate.is_empty():
		var material := String(arena_gate.get("material",""))
		if not material.is_empty():
			for id: String in HUNT_MATERIALS:
				payout[id]=1 if id!=material else 6
	return payout

func finish(victory: bool) -> void:
	if ended:
		return
	ended=true
	run_victory=victory
	player.locked=true
	_cancel_level_alchemy_open()
	if skill_alchemy_open():
		skill_alchemy_panel.close_immediately()
	world_events.set_suspended(true)
	clear_combat_effects()
	clear_webs()
	var summary := $Interface/RunSettlement/Panel/Summary
	summary.get_node("Title").text="首领已击败" if victory else "此次探索结束"
	summary.get_node("Materials").text="击倒 %d · 素材 %d · 首领战 %.0f 秒" % [kills,run_manager.ledger.total(),boss_fight_seconds]
	if from_village_selection:
		var saved := settle_run()
		summary.get_node("Status").text = "收益已结算" if saved else "保存未完成，可按 F 重试"
		summary.get_node("Return").text = "F 返回格雷弗德村庄"
	else:
		summary.get_node("Status").text="独立验证结果，不写入正式存档"
		summary.get_node("Return").text="F 退出试玩   ·   F6 原种子重开   ·   F7 换种子"
	$Interface/RunSettlement.show()

func leave_run(to_menu := false) -> void:
	if from_village_selection:
		super.leave_run(to_menu)
		return
	if ended:
		get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if startup_complete and event.is_action_pressed("interact") and not event.is_echo():
		if ended:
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
	return &"stone" if not arena_gate.is_empty() else (&"grass" if lab_can_walk(p) else &"")

func draw_authored_minimap(target: Control) -> void:
	if is_instance_valid(topology_ui):
		topology_ui.draw_minimap_layer(target)

func _draw() -> void:
	if is_instance_valid(hd_view):
		return
	if not arena_gate.is_empty():
		draw_rect(_rift_arena,Color("#7a664f"))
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

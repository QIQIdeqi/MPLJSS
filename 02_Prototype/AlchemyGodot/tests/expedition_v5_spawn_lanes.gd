extends SceneTree
## Compare corridor and room with a single controlled mask change, then
## exercise real generated terrain, event reservations and arrival telegraphs.
const FIELD := "res://scenes/levels/greyford_wilds.tscn"
const GEN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const ELEV := preload("res://scripts/expedition_rebuild/surface_elevation_v5.gd")
const SPACE := preload("res://scripts/expedition_rebuild/grid_space.gd")
const HOME := Vector2i.ZERO
var stage
var enc
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	stage = load(FIELD).instantiate()
	stage.field_seed = 26
	stage._seed_prepared = true
	stage.stage_active = false
	stage.save_path = "user://spawn_lanes_qa.cfg"
	root.add_child(stage)
	current_scene = stage
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.stage_active = true
	enc = stage.encounter
	var chunk: Dictionary = stage.chunks[HOME]
	var mask: SPACE = stage._chunk_space[HOME]
	var hero: Vector2 = stage.player.position
	var room := trial(false)
	var lane := trial(true)
	check(lane == trial(true), "repeatability")
	check(room.total == 6 and lane.total == room.total, "same first-wave budget")
	check(room.kinds == lane.kinds, "terrain sampler cannot reroll the pack")
	check(room.first == 6 and lane.first == 4 and lane.second == 2, "one wave vs two volleys")
	check(room.left == 3 and room.right == 3, "two distinct wings")
	crown_width()
	stage.chunks[HOME] = chunk
	stage._chunk_space[HOME] = mask
	stage.player.position = hero
	var land := {}
	var bridge := {}
	for x in 28:
		var key := Vector2i(x,0)
		if x > 0 and GEN.biome_at(26,key) != "valley":
			continue
		var area: Dictionary = stage._load_chunk(key)
		if land.is_empty() and key != HOME and not area.get("canyon",false):
			var legacy := GEN.generate(26,key,true)
			if legacy.grid.get("elevation_kind","") == "terrace":
				land = legacy
		if area.get("canyon",false):
			bridge = area
		if not land.is_empty() and not bridge.is_empty():
			break
	check(not land.is_empty() and not bridge.is_empty(),"seed covers shelf and bridge")
	if not land.is_empty():
		# Exercise the retained V1 socket fixture in isolation, then restore
		# both data sources before exercising the V2 bridge and field.
		var live: Dictionary = stage.chunks[land.key]
		var live_space: SPACE = stage._chunk_space[land.key]
		var legacy_space := SPACE.new()
		legacy_space.setup(land)
		stage.chunks[land.key] = land
		stage._chunk_space[land.key] = legacy_space
		terrace(land)
		stage.chunks[land.key] = live
		stage._chunk_space[land.key] = live_space
	if not bridge.is_empty():
		crossing(bridge)
		macro_approach(bridge)
	check_pack(chunk)
	stage.queue_free()
	await process_frame
	print("WILDS LANES ",checks-failures,"/",checks," room ",room," road ",lane)
	quit(int(failures>0))

func trial(narrow: bool) -> Dictionary:
	var floor_cells := PackedByteArray()
	floor_cells.resize(GEN.W*GEN.W)
	floor_cells.fill(1)
	if narrow:
		for i in floor_cells.size():
			floor_cells[i] = int(absi(floori(float(i)/GEN.W)-56)<=4)
	var test := {"grid":{"open":floor_cells,"size":GEN.SIZE,"cell_size":GEN.CELL,"origin":Vector2.ZERO}}
	var space := SPACE.new()
	space.setup(test)
	stage.chunks[HOME] = test
	stage._chunk_space[HOME] = space
	var at := space.cell_center(Vector2i(56,56))
	stage.player.position = at
	enc._heading = Vector2.RIGHT
	enc._residence.clear()
	var plan = enc._lanes(at)
	check(plan.narrow==narrow,"mask class")
	enc._pulse(HOME,0.71)
	var first: int = enc.owned_enemies.size()
	enc._pulse(HOME,0.15)
	check(first==enc.owned_enemies.size(),"no same-frame flood")
	enc._pulse(HOME,0.17)
	var positions := PackedVector2Array()
	var kinds := PackedInt32Array()
	var left := 0
	for member: Dictionary in enc.owned_enemies.duplicate():
		var p: Vector2 = member.body.position
		positions.append(p)
		kinds.append(member.expedition_kind)
		left += int(p.y < at.y)
		check(member.spawn_grace_left==1.0 and plan.allowed(p),"visible arrival, lanes reserved")
		check(enc._reachable_pulse(at,p,enc._pulse_floor(at)),"walkable attack route")
		enc._hibernate_member(member)
	return {"total":positions.size(),"first":first,"second":positions.size()-first,
		"left":left,"right":positions.size()-left,"hash":hash(positions), "kinds":kinds}

func crown_width() -> void:
	var center := Vector2i(56,56)
	for half_width in [4,10]:
		var cells := PackedByteArray()
		cells.resize(GEN.W*GEN.W)
		cells.fill(1)
		var test := {"grid":{"open":cells,"size":GEN.SIZE,"cell_size":GEN.CELL,"origin":Vector2.ZERO}}
		ELEV._raise(test.grid,GEN.W,center,Vector2i.RIGHT,Vector2i(14,half_width))
		var space := SPACE.new()
		space.setup(test)
		stage.chunks[HOME] = test
		stage._chunk_space[HOME] = space
		var at := space.cell_center(center)
		stage.player.position = at
		var plan = enc._lanes(at)
		var ramp = enc._lanes(space.cell_center(center+Vector2i(11,0)))
		check(plan.on_top and plan.narrow==(half_width==4),"plateau width classification")
		check(ramp.shelf and not ramp.on_top and ramp.burst_size(6)==3,"ramp remains a choke")
		var roller := RandomNumberGenerator.new()
		roller.seed=26
		var count: int = plan.burst_size(6)
		var pack: Array = enc._pulse_positions(Rect2(Vector2.ZERO,Vector2(GEN.SIZE)*GEN.CELL),at,count,roller,plan)
		print("CROWN ",half_width," ",pack)
		check(count==(3 if half_width==4 else 6) and pack.size()==count,"crown capacity")
		if half_width==10:
			check(pack.any(func(p): return p.y<at.y) and pack.any(func(p): return p.y>at.y),"both landing shoulders used")

func macro_approach(area: Dictionary) -> void:
	var ground: SPACE = stage._chunk_space[area.key]
	var tested := 0
	for i in area.grid.open.size():
		if area.grid.height_tags[i] != 1:
			continue
		var p := ground.cell_center(Vector2i(i%GEN.W,i/GEN.W))
		if not ground.clear_at(p,16.0):
			continue
		var plan = enc._lanes(p)
		check(plan.on_approach and plan.burst_size(6) == 3 and not plan.allowed(p),
			"V2 transit strip limits ingress and cannot take a direct spawn")
		tested += 1
	check(area.grid.elevation_version == 2 and tested > 0, "production graded approach exercised")

func terrace(area: Dictionary) -> void:
	var ground: SPACE = stage._chunk_space[area.key]
	var top := ground.cell_center(area.grid.elevation_center)
	var link := ground.cell_center(area.grid.elevation_links[0])
	enc._heading = link.direction_to(top)
	var high = enc._lanes(top)
	check(high.shelf and high.on_top and not high.allowed(link),"clear ramp socket")
	var low = enc._lanes(link - enc._heading * 105)
	check(not low.allowed(top + enc._heading.orthogonal()*30.0),"no enemies dropped on upper shelf from low route")
	var roller := RandomNumberGenerator.new()
	roller.seed=26
	var pack: Array = enc._pulse_positions(area.bounds,top,3,roller,high)
	print("SHELF ",area.key," approach count=",pack.size())
	check(not pack.is_empty(),"crown reachable via approaches")
	for p: Vector2 in pack:
		check(high.allowed(p) and enc._reachable_pulse(top,p,enc._pulse_floor(top)),"crown route")

func crossing(area: Dictionary) -> void:
	var ground: SPACE = stage._chunk_space[area.key]
	var middle: int = area.grid.bridge.find(1)
	var p := ground.cell_center(Vector2i(middle%GEN.W,floori(float(middle)/GEN.W)))
	enc._heading = Vector2(area.bridge_axis)
	var plan = enc._lanes(p)
	check(plan.bridge and plan.burst_size(10)==3,"bridgehead choke")
	var roller := RandomNumberGenerator.new()
	roller.seed=26
	var pack: Array = enc._pulse_positions(area.bounds,p,3,roller,plan)
	print("BRIDGE ",area.key," approach count=",pack.size())
	check(not pack.is_empty(),"bridge approach playable")
	for point: Vector2 in pack:
		check(not plan._near_deck(ground.point_cell(point),2) and plan.allowed(point),"deck and mouth reserved")

func check_pack(chunk: Dictionary) -> void:
	var group: Dictionary = enc._groups[enc._chunk_groups[HOME][0]]
	stage.player.position = group.center
	enc._heading = Vector2.RIGHT
	check(enc._arm(group,group.center),"real combat site arms")
	if group.points.is_empty():
		return
	var blocked: Vector2 = group.points[0]
	var rt = stage.world_events
	rt.state = rt.State.ACTIVE
	rt.targets.append(blocked)
	check(enc._spawn_wave(group,group.center),"remaining telegraphed arrivals")
	for member: Dictionary in enc.owned_enemies:
		check(member.body.position.distance_to(blocked)>=84.0,"new objective excludes stale warning")
	print("AUTHORED ",chunk.key," count=",enc.owned_enemies.size())

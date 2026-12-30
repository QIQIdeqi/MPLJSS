extends SceneTree
## Actual V5 masks, navigation, spawn planner and arrival objects.
## --headless --fixed-fps 60 --script res://tests/expedition_v5_frontier_smoke.gd -- --migration-test
const FLOW := preload("res://scripts/expedition_rebuild/route_flow_v5.gd")
const ROUTE := preload("res://scripts/expedition_rebuild/frontier_route_v5.gd")
const STAGE := "res://scenes/levels/greyford_wilds.tscn"
var checks := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("Frontier: " + label)


func _economy() -> void:
	var flow := FLOW.new()
	flow.travel(Vector2.ZERO)
	flow.advance_ground(10.0)
	check(flow.local_target() == 30, "initial density")
	flow.advance_ground(6.0)
	flow.phase = FLOW.HARVEST
	check(flow.refill_plan(0,false,0).is_empty(), "harvest allows a clean sweep")
	flow.phase = 3.0
	flow.advance_ground(6.0)
	check(flow.local_target() in [15,16] and flow.forward_share() == 1.0, "second stretch is smaller and forward")
	flow.advance_ground(10.0)
	check(flow.local_target() == 0 and flow.refill_plan(0,false,0).is_empty(), "eventually stops")
	for i in 60:
		flow.travel(Vector2.LEFT * (i % 2) * FLOW.CELL)
		flow.enter(Vector2i.LEFT * (i % 2), 0)
	check(flow.local_target() == 0, "oscillation across the boundary cannot recharge")
	for x in range(1,13):
		flow.travel(Vector2(x,0)*FLOW.CELL)
	for y in range(1,9):
		flow.travel(Vector2(12,y)*FLOW.CELL)
	check(flow.local_target() == 0, "480 px of collecting near the kill site cannot trigger another horde")
	var lap := flow.snapshot()
	flow = FLOW.new()
	flow.restore(lap)
	for x in range(11,0,-1):
		flow.travel(Vector2(x,8)*FLOW.CELL)
	check(flow.local_target() == 0, "save and resume inside the collection radius")
	for y in range(9,19):
		flow.travel(Vector2(1,y)*FLOW.CELL)
	check(flow.local_target() == 30, "walking out on new ground resumes without another 480 px wait")
	flow.advance_ground(FLOW.CLEAR_AFTER)
	flow.travel(Vector2(2400,0))
	check(flow.local_target() == 0, "teleport cannot recharge")
	flow.pursued_chunks[Vector2i.ZERO] = true
	var saved := flow.snapshot()
	flow = FLOW.new()
	flow.restore(saved)
	check(flow.local_target() == 0 and flow.pursued_chunks.has(Vector2i.ZERO), "resume retains depletion and rear wave")
	for i in range(1,21):
		flow.travel(Vector2(2400 + i * FLOW.CELL,0))
	check(flow.local_target() == 30, "exploring within a large chunk restores pressure")
	flow.begin_event()
	flow.advance_ground(50.0)
	check(flow.stagnant == 0.0, "events cannot age the ordinary pool")
	flow.restore({"pursuit":{"sent":2,"home":Vector2i.LEFT}})
	check(flow.pursued_chunks.has(Vector2i.LEFT) and flow.local_target() == 30, "legacy pursuit receipt")


func _clear(enc) -> void:
	for e: Dictionary in enc.owned_enemies.duplicate():
		enc._hibernate_member(e)


func _place(f, at: Vector2) -> void:
	f.player.position = at
	f.update_camera(0.0)
	f.camera.force_update_scroll()


func _routes(f) -> void:
	var key := Vector2i.ZERO
	var enc = f.encounter
	var origin: Dictionary = f.chunks[key]
	var space = f._chunk_space[key]
	f._chunk_nav[key] = f.ChunkJob.make_routes(space)
	var hero: Vector2 = f.player.position
	var nav: AStarGrid2D = f._chunk_nav[key][8.0]
	var route := ROUTE.new()
	route.update(f,key,hero,Vector2.RIGHT)
	check(route.next_key != key and not route.axis.is_zero_approx(), "reachable unvisited route")
	var first := route.next_key
	enc.flow.enter(first, 0)
	route = ROUTE.new()
	route.update(f,key,hero,Vector2.RIGHT)
	check(route.next_key != first, "known frontier loses priority")
	var dir := Vector2i.RIGHT
	var seam: Dictionary = origin.seams[dir]
	f._load_chunk(dir)
	f.level = 12
	var here: Vector2 = seam.position - Vector2(dir) * 144.0
	_place(f,here)
	enc.flow = FLOW.new()
	enc.flow.enter(key,0)
	enc.flow.stagnant = 21.0
	enc._heading = Vector2.RIGHT
	enc._emit_pulse(key,{"serial":1,"spawned":0},{"index":2,"batch":10},false,1.0)
	var beyond := 0
	for e: Dictionary in enc.owned_enemies:
		var point: Vector2 = e.body.position
		if e.wilds_home_chunk == dir:
			beyond += 1
			check(f._clip_line(point,here,10.0).is_equal_approx(here), "cross-boundary chase stays clear")
		check(f.lab_can_walk(point,24.0) and (point-here).dot(enc.frontier.axis)>0, "live spawn on forward walkable ground")
		check(absf((point-here).cross(enc.frontier.axis)) >= 52.0, "free walking lane")
	print("FRONTIER crossing ",beyond,"/",enc.owned_enemies.size()," hero=",here," axis=",enc.frontier.axis)
	check(beyond > 0 and not enc.flow.has_visited(dir), "part of the same pulse actually lands ahead without discovery")
	_clear(enc)
	_place(f,hero)
	f.seen_bosses["fixture"] = {"position":seam.position + Vector2.RIGHT * 480.0,"key":dir}
	route = ROUTE.new()
	route.update(f,key,hero,Vector2.LEFT)
	check(route.next_key == dir, "remote known gate wins against heading")
	var path := nav.get_point_path(space.point_cell(hero),seam.cell)
	check(path.size() > 12 and hero.direction_to(path[12]).is_equal_approx(route.axis), "heading follows the navigation path")
	var aim: Vector2 = path[mini(path.size()-1,23)]
	f.seen_bosses.fixture.position = aim
	f.seen_bosses.fixture.key = key
	# Even a newly discovered gate on a fresh patch keeps the rear open.
	enc.flow.stagnant = 0.0
	enc._emit_pulse(key,{"serial":3,"spawned":0},{"index":1,"batch":10},false,1.0)
	check(not enc.owned_enemies.is_empty(), "local gate route can populate")
	for e: Dictionary in enc.owned_enemies:
		var point: Vector2 = e.body.position
		check((point-hero).dot(enc.frontier.axis)>0 and point.distance_to(aim) >= ROUTE.GATE_BUFFER,"toward gate, never on the pad")
	_clear(enc)
	_place(f,aim)
	enc._emit_pulse(key,{"serial":4,"spawned":0},{"index":1,"batch":10},false,1.0)
	check(enc.owned_enemies.is_empty(), "interaction area is quiet")
	f.seen_bosses.clear()
	_place(f,hero)
	enc.flow.stagnant = 32.0
	enc.flow.pursuit.remaining = .05
	enc.advance(.1)
	check(enc.flow.pursuit.sent == 1,"one last pursuit on a quiet patch")
	_clear(enc)
	enc.flow.pursuit.remaining = .05
	for tick in 50:
		enc.advance(.1)
	check(enc.flow.pursuit.sent == 1 and enc.owned_enemies.is_empty(), "no farming another wave from that patch")
	var old: Dictionary = enc.flow.snapshot()
	enc.flow = FLOW.new()
	enc.flow.restore(old)
	_place(f,seam.position + Vector2.RIGHT * 100.0)
	enc.advance(.1)
	_place(f,hero)
	enc.advance(.1)
	enc.flow.pursuit.remaining = .05
	for tick in 15:
		enc.advance(.1)
	check(enc.flow.pursuit.sent == 0 and enc.owned_enemies.is_empty(), "resume and re-entry do not replenish a cleared area")
	var from: Vector2i = space.point_cell(hero)
	var trail := nav.get_point_path(from,seam.cell)
	for i in range(1, mini(23,trail.size())):
		enc.flow.travel(trail[i],f)
	check(enc.flow.local_target() == 30, "real path opens a new pack before crossing the seam")


func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	_economy()
	var f = load(STAGE).instantiate()
	f.field_seed = 26
	f.stage_active = false
	f.save_path = "user://frontier_%d.cfg" % OS.get_process_id()
	root.add_child(f)
	current_scene = f
	f.set_physics_process(false)
	f.player.set_physics_process(false)
	f.stage_active = true
	await process_frame
	_routes(f)
	f.queue_free()
	await process_frame
	print("FRONTIER ",checks-failed,"/",checks)
	quit(int(failed > 0))

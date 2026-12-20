extends SceneTree
## Live campaign scenes with isolated trial-state fixtures. No injected event rewards.
const C := preload("res://scripts/world_events/catalog.gd")
var checks := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func expect(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failed += 1
		push_error(label)
	print("QUEST ", "OK " if value else "FAIL ", label)

func enter(id: String, seed_value: int, foraged: bool):
	var f = load("res://scenes/levels/%s.tscn" % id).instantiate()
	f.save_path = "user://quest_compat_%d.cfg" % OS.get_process_id()
	f.field_seed = seed_value
	f.save.set_value("trial","starter","mist")
	f.save.set_value("trial","foraged",foraged)
	root.add_child(f)
	current_scene = f
	return f

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Test requires -- --migration-test")
		quit(2)
		return
	var original = enter("greyford_01",27711,false)
	var gathering=original.quality_gathering
	expect(gathering.first_trip and original.world_events.registered_sites()[0].allowed.size()>1,"first foraging trip begins with original regional deck")
	# At the last inspect step; the actual successful dew callback transitions the quest.
	gathering.trace=2
	gathering.finish_dew()
	expect(not gathering.first_trip and original.world_events.registered_sites().all(func(site): return site.allowed==[C.Kind.INTERACT]),"continuing the same trip immediately changes loaded sockets to black-fog investigation")
	current_scene=null
	original.free()
	var f = enter("greyford_01",27711,true)
	expect(f.startup_complete and f.quality_gathering.errand and not f.quality_gathering.first_trip,"real C01 investigation scene")
	var ev = f.world_events
	var sites: Array = ev.registered_sites()
	expect(not sites.is_empty() and sites.all(func(site): return site.allowed == [C.Kind.INTERACT]),"mandatory investigation restricts actual native V5 sockets")
	var runtime = f.field_events
	expect(runtime != null and runtime.points.has(runtime.QUICK_POINT),"starter quick alchemy circle installed")
	if runtime and runtime.points.has(runtime.QUICK_POINT):
		var at: Vector2 = runtime.points[runtime.QUICK_POINT]
		expect(f.lab_can_walk(at,22) and f._clip_line(f.spawn_position,at,14).distance_to(at)<0.2,"station on connected walkable approach")
		f.player.position = at
		f.run_manager.collect_material("dew",5)
		runtime.tick_charge(0.4,false)
		expect(runtime.charging,"circle charges with owned ingredients")
		runtime.tick_charge(0.01,true)
		expect(not runtime.charging and runtime.progress_s == 0.0,"damage interrupts channel")
		f._retire_chunk(Vector2i.ZERO)
		runtime.tick_charge(0.01,false)
		expect(runtime.points.is_empty(),"retiring origin removes circle")
		f._load_chunk(Vector2i.ZERO)
		runtime.tick_charge(0.01,false)
		expect(runtime.points.get(runtime.QUICK_POINT,Vector2.INF)==at,"load order does not move circle")
		runtime.tick_charge(1.51,false)
		expect(not f.quick_alchemy.receipt.is_empty(),"real alchemy settlement")
	# Bypass travel only: use real socket resolution, proximity check, F handling and drop-test UI.
	var found := open_assay(f,C.Kind.INTERACT)
	expect(found,"C01 opens the actual black-fog drop-test panel")
	if found:
		expect(ev.name_for_site()=="黑雾的源头" and ev.choose_assay(ev.next_instance,0) and ev.assay.action=="trace","C01 field choice genuinely activates the investigation")
		f.get_node("Interface/NovicePage").close_mix()
	current_scene=null
	f.free()
	var road = enter("trade_road_02",27711,true)
	expect(road.startup_complete and road.quality_gathering.road and road.road_goal()==2,"trade road study and normal threshold preserved")
	road.save.set_value("trial","road_retry",true)
	expect(road.road_goal()==1 and not road.locate_road_gate(road.player.position),"retry threshold does not grant absent sample")
	# Use actual gathering site and actual interact handler; move directly to it in test.
	var g = road.quality_gathering
	await physics_frame
	g._physics_process(1.0/60.0)
	expect(g.sites[0].has("position"),"road generates shale landmark on V5 terrain")
	if g.sites[0].has("position"):
		var point: Vector2 = g.sites[0].position
		expect(road.lab_can_walk(point,14.0),"shale landmark walkable")
		road.player.position=point
		var press := InputEventAction.new()
		press.action=&"interact"
		press.pressed=true
		g._input(press)
		expect(g._road_sampled(),"interact on shale actually records the sampled stone")
	var chest := open_assay(road,C.Kind.DEFEND)
	expect(chest,"real trade-road socket opens medicine-chest assay")
	if chest:
		var events=road.world_events
		expect(events.choose_assay(events.next_instance,0) and events.assay.action=="glue","glue choice starts real medicine-chest defense")
		road.get_node("Interface/NovicePage").close_mix()
		events.objective_hp=60.0 # fixture: verify the player repair action at a damaged chest.
		expect(events.interact() and events.objective_hp==90.0 and events.stone_patch_used,"sample permits one real chest repair")
		events.finish(false,"QA retry")
		events.tick(events.result_left+0.05)
		expect(events.state==events.State.OFFERED and events.interact() and events.state==events.State.ACTIVE,"failed chest can be restarted on same socket")
	current_scene=null
	road.free()
	print("CAMPAIGN QUEST ",checks-failed,"/",checks)
	quit(1 if failed else 0)


func open_assay(field,kind: int) -> bool:
	var events=field.world_events
	for key in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
		field._load_chunk(key)
		var sockets: Array = events._chunks[key]
		events._resolve_chunk_profiles(sockets)
		for site in sockets:
			if site.kind != kind: continue
			field.player.position=site.position
			events.tick(0.0)
			if events.kind==kind and events.interact() and field.has_node("Interface/NovicePage"):
				return true
	return false

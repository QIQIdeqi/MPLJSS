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
	var prior_sites:bool=original.route_sites_enabled
	original.route_sites_enabled=false
	original.update_field_hint()
	expect(original.hint.text.is_empty(),"visible quest route takes priority over the generic gate reminder")
	gathering.route.hide()
	original.update_field_hint()
	expect(not original.hint.text.is_empty(),"exploration without a route keeps its fallback")
	original.portal_ready=true
	original.update_field_hint()
	expect(original.hint.text.is_empty(),"an open gate never asks the player to unlock it")
	original.portal_ready=false
	original.route_sites_enabled=prior_sites
	gathering.route.show()
	var prior_herbs:Array=gathering.sites.duplicate(true)
	gathering.sites[0].harvested=true
	gathering.sites[1].position=Vector2(0,1568)
	gathering.route.begin()
	gathering._update_route(Vector2.ZERO)
	gathering.route.finish(original)
	expect(gathering.route.text.count("15.7 m")==1 and gathering.route.get_node("TaskCompass").visible and "步" not in gathering.route.text and "硝霜" in gathering.route.text and "事件" in gathering.route.text,"one bearing for the ore and a non-directional alternative")
	gathering.sites=prior_herbs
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
		ev.kind=C.Kind.INTERACT
		ev.state=ev.State.ACTIVE
		runtime.tick_charge(3.1,false)
		expect(not runtime.charging and f.quick_alchemy.receipt.is_empty(),"do not gamble while sampling a root")
		ev.kind=-1
		ev.state=ev.State.NONE
		runtime.tick_charge(1.51,false)
		expect(f.quick_alchemy.receipt.is_empty(),"completion does not spend ingredients underfoot")
		f.player.position=f.spawn_position
		runtime.tick_charge(0.1,false)
		f.player.position=at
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
	var first_point:=Vector2(1356,1140)
	var other_point:=Vector2(2124,2028)
	var section:Vector2i=road.chunk_at(first_point)
	var ledger=road.boss_gate_progress
	ledger.complete(section,first_point)
	ledger.complete(road.chunk_at(other_point),other_point)
	expect(ledger.completed.size()==1 and road.quality_gathering.region_counted(other_point),"two sites within one region count once")
	var road_hint:String=road.quality_gathering._road_clue(other_point,road.world_events)
	expect("已计" in road_hint or "未计区域" in road_hint,"already counted region cannot give a false new destination")
	expect(not road.quality_gathering.region_counted(Vector2(-1,-1)),"negative coordinates lie in a different region")
	var exit_point:Vector2=road.quality_gathering.road_exit(other_point)
	var through_seam:=false
	for dir:Vector2i in road.chunks[section].seams:
		var seam:Dictionary=road.chunks[section].seams[dir]
		if Vector2(seam.position).distance_to(exit_point)<=28.1: through_seam=true
	expect(through_seam and road.chunk_at(exit_point)!=section,"direction actually crosses a generated passage rather than a cliff")
	ledger.completed.clear()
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

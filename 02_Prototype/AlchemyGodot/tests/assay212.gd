extends SceneTree
const Runtime=preload("res://scripts/world_events/runtime.gd")
const Assay=preload("res://scripts/world_events/assay.gd")
const C=preload("res://scripts/world_events/catalog.gd")
const Motion=preload("res://scripts/run/loot_motion.gd")

class Gather extends RefCounted:
	var first_trip:=false
	var road:=true
	var errand:=true
	var tracking:=true
	func _road_sampled():return true

class Scene extends Node2D:
	var level_id:=&"greyford_01"
	var level:=1
	var save:=ConfigFile.new()
	var quality_gathering:=Gather.new()
	var quality_battle:=preload("res://scripts/run/quality_battle.gd").new()
	var player:=Node2D.new()
	var run_manager
	var samples:=[]
	func burst(_where,_color):pass
	func _hero_receipt(_copy,_color,_at):pass
	func ground_receipt(_copy,_color,_at):pass
	func show_pickup_notice(_copy):pass
	func collect_material(id,qty):samples.append([id,qty])
	func _queue_quality_checkpoint():pass

class Encounter extends Runtime:
	func _mechanic_sites() -> Array[Vector2]:
		return [Vector2(80,0),Vector2(-300,0),Vector2(120,20)]
	func tick_mechanic() -> void:pass

var failures:=0
var count:=0
func expect(ok:bool,description:String):
	count+=1
	if not ok:
		failures+=1
		push_error(description)

func _initialize():
	run.call_deferred()

func run():
	var stage=Scene.new()
	var battle=stage.quality_battle
	expect(not battle.coat_from_stone(),"cannot spend before charging")
	battle.infuse_stone()
	expect(battle.film_charges==2,"first successful assay")
	battle.infuse_stone()
	battle.infuse_stone()
	expect(battle.film_charges==3,"three coatings max")
	battle.restore(battle.snapshot(),1)
	for i in 3: expect(battle.coat_from_stone(),"charge available")
	expect(not battle.coat_from_stone() and battle.assay_ward==24.0,"cannot repeat")
	battle.restore({},1)
	battle.active.assign(["sk_fire_oil","sk_mist_flask"])
	stage.run_manager=stage
	stage.add_child(stage.player)
	var sites:={
		"seep":[&"greyford_01",C.Kind.INTERACT],
		"scout":[&"patrol_c02",C.Kind.INTERACT],
		"silk":[&"trade_road_02",C.Kind.SECTORS],
		"chest":[&"trade_road_02",C.Kind.DEFEND],
		"bridge":[&"trade_road_02",C.Kind.WAVES],
		"rut":[&"trade_road_02",C.Kind.INTERACT],
		"bloom":[&"manor_03",C.Kind.INTERACT]}
	for key in sites:
		for slot in 2:
			var e=Encounter.new()
			e.field=stage
			stage.level_id=sites[key][0]
			e.kind=sites[key][1]
			e.state=e.State.OFFERED
			e.next_instance=30
			expect(Assay.site(e)==key,"match "+key)
			expect(Assay.option(key,slot,[]).boost==false,"independent of build")
			expect(not e.choose_assay(29,slot),"stale instance")
			expect(not e.choose_assay(30,2),"invalid reagent")
			e.center=Vector2(200,0)
			expect(not e.choose_assay(30,slot),"out of reach")
			e.center=Vector2.ZERO
			var before:float=stage.quality_battle.assay_ward
			if key=="chest":
				e.assay=Assay.option(key,slot,stage.quality_battle.active)
				e.pressure_budget.raider=4
				Assay.apply(e)
				expect(is_equal_approx(e._defense_damage_scale(),0.1575 if slot==0 else 0.315),"glue multiplier")
				if slot==1: expect(e.pressure_budget.raider==2,"attackers")
			else:
				expect(e.choose_assay(30,slot),"valid "+key)
				expect(not e.choose_assay(30,slot),"once only")
				expect(e.tried_sites.has(key),"committed")
				if e.assay.action in ["trace","burn"]:
					expect(e.done==[false,true,false],"farthest target only")
					expect(e.assay.get("resolved_target")==1,"store the exact root even when another point is later completed")
					expect(e.armed[1]==(key=="silk"),"burnt sector stays dormant")
				if e.assay.action=="thin":
					expect(e.pressure_budget["sector" if key=="silk" else "first_wave"]==(2 if key=="silk" else 6),"reduced pressure")
				expect(e.channel_seconds()==(1.0 if e.assay.action=="haste" else 3.0),"channel length")
				if key=="seep":
					expect(("冷封 1 处" in e.objective()) if slot==0 else ("每处 1 秒" in e.objective()),"choice visible during investigation")
					expect(not e.gathers_orbs(),"no orb pull when idle")
					e.interaction={"index":0}
					expect(e.gathers_orbs(),"sample channel draws nearby orbs")
					e.interaction.clear()
			expect(stage.quality_battle.assay_ward-before==8.0,"matching bottle")
			var initial:int=stage.samples.size()
			Assay.collect(e)
			Assay.collect(e)
			expect(stage.samples.size()==initial+1,"discovery pays once")
			expect(e.signal_lit==(key=="scout" and slot==1),"signal only at scout")
	var ordinary=Encounter.new()
	ordinary.field=stage
	ordinary.kind=C.Kind.INTERACT
	ordinary.state=ordinary.State.OFFERED
	stage.level_id=&"greyford_01"
	stage.quality_gathering.first_trip=true
	expect(Assay.site(ordinary).is_empty(),"herb tutorial unchanged")
	stage.quality_gathering.first_trip=false
	expect(ordinary.choose_assay(0,-1) and ordinary.assay.is_empty() and not ordinary.done.has(true),"plain route")
	stage.save.set_value("trial","retry",true)
	expect(Assay.site(ordinary).is_empty(),"retry unchanged")
	var orb=Sprite2D.new()
	orb.position=Vector2(200,0)
	var drop={"sprite":orb}
	Motion.advance_magnet(drop,Vector2.ZERO,0.05,func(_a,_b):return false,232)
	expect(orb.position.x==200,"walls block pull")
	Motion.advance_magnet(drop,Vector2.ZERO,0.05,func(_a,_b):return true,232)
	expect(orb.position.x<200 and orb.position.x>0,"real orb moves over time")
	orb.free()
	var live=preload("res://scripts/expedition_rebuild/events_v5.gd").new()
	live.field=stage
	live.kind=C.Kind.INTERACT
	live.state=Runtime.State.ACTIVE
	live.center=Vector2(60,0)
	live.targets.assign([Vector2(90,20),Vector2(600,20),Vector2(280,20)])
	live.done.assign([false,true,false])
	live.assay={"site":"seep","action":"trace","resolved_target":1}
	expect(live.active_objective_markers().size()==2 and live.navigation_target()==live.targets[0],"only two live markers for frost")
	live.done[0]=true
	expect(live.navigation_target()==live.targets[2],"next target after first check")
	live.done.fill(true)
	live._on_probes_complete()
	expect(live.navigation_target()==live.center and live.active_objective_markers().size()==1,"return to one central marker")
	expect("停步" in live.field_step(Vector2(-120,0),"E").text,"teach stop before arrival")
	expect("1 秒" in live.field_step(live.center,"E").text and not live.field_step(live.center,"E").has("offset"),"filing is one second for either root and never points to zero steps")
	live.assay={"site":"seep","action":"haste"}
	expect("1 秒" in live.field_step(live.center,"E").text,"hot filing time follows actual duration")
	for site in ["rut","bloom"]:
		stage.level_id=&"trade_road_02" if site=="rut" else &"manor_03"
		live._awaiting_deposit=false
		live.targets.assign([Vector2(260,0),Vector2(60,300),Vector2(-140,0)])
		live.done.assign([true,true,false])
		live.assay=Assay.option(site,0,[])
		live.assay.resolved_target=1
		live.interaction={"action":"activate"}
		expect(live.sampling_cold() and live.channel_seconds()==3.0,"guard while sampling "+site)
		expect(live.active_objective_markers().size()==1 and not live.frozen_site(1),"skip resolved "+site)
		var visitor:={"hp":100.0}
		live.root_contact(visitor,live.targets[0])
		expect(visitor.has("freeze_left")==(site=="bloom"),"only pollinated flowers retain frost")
		live.done[2]=true
		live._awaiting_deposit=true
		live.interaction.action="report"
		expect(live.sampling_cold() and live.active_objective_markers()[0].position==live.center,"return protection "+site)
		live.interaction.clear()
		live.assay=Assay.option(site,1,[])
		live._awaiting_deposit=false
		live.done.assign([true,false,false])
		live._probe_feedback(0)
		stage.player.position=Vector2(160,0)
		expect(live.root_rush(),"trail speed "+site)
		stage.player.position=Vector2(160,150)
		expect(live.root_rush()==(site=="bloom"),"rut speed is spatial")
		var enemy:={"hp":80.0}
		live.root_contact(enemy,stage.player.position)
		expect(enemy.has("root_ember")==(site=="bloom"),"flower relays, wheel stays radial")
		live.root_contact(enemy,Vector2(60,150))
		expect(enemy.has("root_ember") and enemy.hp==80.0,"mark before hit")
		live.done.assign([true,true,true])
		live._probe_feedback(2)
		live._awaiting_deposit=true
		expect(live.trail_end(2)==(live.center if site=="bloom" else live.targets[2]),"last link to centre")
		expect(not live.assay.has("axis"),"no granary carry")
		live.state=Runtime.State.RESULT
		expect(not live.reactive_ground() and not live.root_rush(),"no lingering fields")
		live.state=Runtime.State.ACTIVE
	live.field=null
	stage.free()
	print("ASSAY212 checks=",count," failures=",failures)
	quit(int(failures>0))

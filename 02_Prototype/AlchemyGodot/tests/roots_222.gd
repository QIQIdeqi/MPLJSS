extends "res://tests/retort_221.gd"
## Unit fixtures for the two real summon cycles, not timed playthroughs.
const Assay=preload("res://scripts/world_events/assay.gd")

func wave_case(tone:String,ids:Array,repeat_wave:bool):
	field=load(OUTSKIRTS).instantiate()
	field.stage_active=false
	field.field_seed=77
	field.save.set_value("trial","starter","mist")
	field.incoming_run=departure.duplicate(true)
	field.incoming_run.quality_battle={"version":2,"planned":ids,"root_tone":tone}
	root.add_child(field)
	current_scene=field
	start()
	var kit=field.quality_battle
	check(kit.root_tone==tone and kit.root_waves==0,"entry only remembers the sample")
	tick(5)
	if ids.size()==5:
		kit.reacted.emit()
		check(room.members.is_empty() and room.stained==0 and room.opening_seeds==3,"opening beat reserved, not yet paid")
	tick(79)
	var hand:Dictionary=room.members[0]
	check(room.members.size() in [2,3] and kit.root_waves==1,"first deployment has one receipt, not one per hand")
	var snapshot:Dictionary=room.snapshot()
	var hp:float=hand.hp
	room.restore(snapshot)
	check(is_equal_approx(room.members[0].hp,hp) and kit.root_waves==1,"reload in stagger does not reburn")
	tick(65)
	check(room.members.size()==6,"same number of active hands")
	check(room.show_scorch()==(tone=="haste"),"only hot doses reveal straw damage")
	if tone=="haste":
		room.members[0].freeze_left=0.2
		check(room.show_scorch(),"an independent freeze must not change the sample cue")
		room.members[0].erase("freeze_left")
	if ids.size()==5:
		check(room.stained==3 and room.opening_seeds==0,"three real hands consume the saved early beat")
	else:
		for id in ids: field.trial_battle.react(field,room.members[0],id)
	check(room.root_repeat==repeat_wave,"extra batch requires both a match and a reaction")
	for m in room.members:
		if tone=="trace":
			check(m.hp==m.max_hp and m.get("freeze_left",0.0)>0.0 and m.body.cast.is_empty(),"ice delays attacks, no free kills")
		else:
			check(is_equal_approx(m.hp,m.max_hp*.65) and m.get("freeze_left",0.0)==0.0,"burn subtracts 35 percent once")
	room.restore(room.snapshot())
	tick(1020)
	check(room.members.size()==6 and room._round==1 and kit.root_waves==(2 if repeat_wave else 1),"second wave qualification survives saving")
	check((room.members[0].get("root_fx",0.0)>0)==repeat_wave,"effect and VFX agree")
	if ids.size()==5: kit.reacted.emit()
	else:
		field.trial_battle.elapsed+=6
		for id in ids: field.trial_battle.react(field,room.members[0],id)
	tick(1020)
	check(room._round==2 and not room.root_repeat and room.members[0].get("root_fx",0.0)==0,"no endless harvest bonus")
	check(not room.show_scorch(),"transient damage marks fade without affecting later waves")
	var state:Dictionary=kit.snapshot()
	kit.restore(state,1)
	check(kit.root_tone==tone and kit.root_waves==(2 if repeat_wave else 1),"carry tally through save")
	kit.restore({"root_tone":"bad","root_waves":99},1)
	check(kit.root_tone=="" and kit.root_waves==0,"unknown sample ignored")
	field.queue_free()
	await process_frame

func run():
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	# An unattached UI fixture. Do not change a live boss to test rounding.
	var readout=preload("res://scripts/boss_arena.gd").new()
	readout.max_hp=1600.0
	for sample in [[1600.0,"100%"],[1599.9,"99.9%"],[1592.5,"99.5%"],[1584.0,"99%"],[800.0,"50%"],[16.0,"1%"],[8.0,"0.5%"],[0.05,"0.1%"],[0.0,"0%"]]:
		readout.entry={"hp":sample[0]}
		check(readout.health_label()==sample[1],"health %s shows %s not %s"%[sample[0],sample[1],readout.health_label()])
	readout.free()
	var opening=stage("res://scenes/levels/greyford_01.tscn")
	departure=opening.capture_run()
	opening.queue_free()
	await process_frame
	await wave_case("trace",PAIR,true)
	await wave_case("haste",PAIR,true)
	await wave_case("trace",FULL,true)
	await wave_case("haste",FULL,false)
	await wave_case("trace",["sk_mist_flask"],false)
	await fixture(PAIR,true)
	boss.first_encounter=false
	field.save.set_value("trial","mist_losses",4)
	var retry=preload("res://scripts/run/road_rematch.gd")
	check(retry.manor_options(field)==["reserve","boil"],"first revisit loss ignores old campaign defeats")
	field.incoming_run.manor_attempt=1
	check(retry.manor_options(field).has("ward"),"second revisit loss can switch tonic")
	field.quality_battle.gate_brew="ward"
	for id in PAIR: field.trial_battle.react(field,room.members[0],id)
	check(boss.ward_ready,"a guard offered on a return visit actually works")
	var e:Dictionary={"action":"hoe","origin":Vector2.ZERO,"aim":Vector2.RIGHT,"radius":106.0,"half_angle":0.92,"decoy":false,"cancelled":false,"time":-0.4}
	room.state.events.assign([e])
	check(room.hand_warning(Vector2(80,0))=="hoe" and room.hand_warning(Vector2(-80,0))=="","before the hit, only within the actual arc")
	e.decoy=true
	check(room.hand_warning(Vector2(55,0))=="","no false warning for a feint")
	e.decoy=false
	e.action="whip"
	e.width=14
	e.target=Vector2(172,0)
	check(room.hand_warning(Vector2(80,14))=="whip" and room.hand_warning(Vector2(80,15))=="","whip warning follows the exact damage lane")
	e.action="glean"
	e.radius=59.0
	e.flight=0.65
	e.time=0.4
	check(room.hand_warning(e.target)=="glean" and room.hand_warning(e.target+Vector2(0,61))=="","seed only when the point will land on you")
	e.time=1.1
	check(room.hand_warning(e.target)=="","a spent seed cannot keep warning")
	room.state.events.clear() # Discard the synthetic hitbox before the next draw.
	field.queue_free()
	await process_frame
	var ev=preload("res://scripts/expedition_rebuild/events_v5.gd").new()
	ev.kind=ev.C.Kind.INTERACT
	ev.state=ev.State.ACTIVE
	ev.assay=Assay.option("seep",0,[])
	ev.interaction={"action":"activate"}
	check(ev.sampling_cold() and ev.channel_seconds()==3.0 and not ev.root_rush(),"cold protection while sampling")
	ev.interaction.clear()
	check(not ev.sampling_cold(),"interrupted sampling loses protection")
	ev._awaiting_deposit=true
	check(ev.channel_seconds()==1.0,"cold filing one second")
	ev._awaiting_deposit=false
	ev.assay=Assay.option("seep",1,[])
	ev.rush_until=2.5
	check(ev.root_rush() and ev.channel_seconds()==1.0 and not ev.sampling_cold(),"hot speed, no guard")
	ev.elapsed=2.5
	check(not ev.root_rush(),"speed expires precisely")
	for site in ["rut","bloom"]:
		for slot in 2:
			ev.assay=Assay.option(site,slot,[])
			ev._awaiting_deposit=true
			var where:="药箱" if site=="rut" else "种植盆"
			check(Assay.steps(ev.assay,true).ends_with("回%s %d 秒"%[where,int(ev.channel_seconds())]),"drop and journal tell the correct hand-in")
			check(Assay.steps(ev.assay,false)==ev.assay.detail,"no hand-in on pocket maps")
	var points:=[Vector2(12,0),Vector2(0,-84),Vector2(0,79)]
	check(Assay.farthest(points,Vector2.ZERO)==1 and Assay.farthest(points,Vector2(0,-12))==2,"choice depends on actual approach")
	print("ROOTS_222 checks=",checks," failures=",failures)
	quit(int(failures>0))

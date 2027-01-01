extends "res://tests/campaign_v5_quest_compat.gd"
## Fixture checks only. Use the real seed and start position. No encounter rewards.
const A=preload("res://scripts/world_events/assay.gd")

func gate_fixture():
	var config=root.get_node("RunConfig")
	config.reset()
	config.begin_entry(&"greyford_01",[])
	var stage=load("res://scenes/levels/greyford_01.tscn").instantiate()
	stage.field_seed=27711
	stage.save_path="user://empty_gate_%d.cfg"%OS.get_process_id()
	stage.save.set_value("trial","starter","sk_soul_needle")
	stage.save.set_value("trial","foraged",true)
	stage.save.set_value("quality_skills","version",preload("res://scripts/run/profile_store.gd").QUALITY_SAVE_VERSION)
	stage.save.set_value("quality_skills","stock",{})
	stage.save.set_value("quality_skills","loadout",[])
	root.add_child(stage)
	current_scene=stage
	config.confirm_entry()
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	await physics_frame
	var g=stage.quality_gathering
	expect(g.errand and not g.first_trip and stage.quality_battle.active.is_empty(),"empty departure")
	stage.boss_gate_progress.completed[Vector2i.ZERO]=true
	stage.portal_ready=true
	stage.portal_position=stage.player.position
	var bag=stage.profile_store.quality_skill_stock().duplicate()
	expect(stage.request_boss_gate() and stage.gate_mix_button.visible,"gate offers an optional mix")
	await process_frame
	if DisplayServer.get_name()!="headless":
		for n in 10: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("user://gate.png")
	expect(stage.gate_mix_button.has_focus() and stage.portal_dialog.dialog_text.is_empty() and "野外调和" in stage.portal_dialog.get_node("ManorChallenge").preparation[0][1],"safer focus and explanation")
	stage.gate_mix_button.pressed.emit()
	await process_frame
	var page=stage.get_node_or_null("Interface/NovicePage")
	expect(paused and page and page.book.has_node("RetryHeal"),"same Q menu with ready pair")
	if page:
		page.book.get_node("Mix0").pressed.emit()
		await process_frame
		expect(not paused and stage.quality_battle.active.size()==1 and stage.request_boss_gate() and stage.gate_mix_button.visible,"single dose stays outside")
		await process_frame
		stage.gate_mix_button.pressed.emit()
		await process_frame
		page=stage.get_node_or_null("Interface/NovicePage")
		if page:
			page.book.get_node("Mix0").pressed.emit()
			await process_frame
		expect(not paused and stage.quality_battle.active.size()==2 and stage.request_boss_gate() and not stage.gate_mix_button.visible,"pair hides shortcut")
		expect(stage.profile_store.quality_skill_stock()==bag,"no warehouse debit")
		stage.portal_dialog.hide()
		stage._offer_gate_brew(&"field_mix")
		expect(not paused,"stale action ignored")
	paused=false
	current_scene=null
	stage.free()
	config.reset()
	await process_frame

func run():
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	await gate_fixture()
	for id in ["trade_road_02","manor_03"]:
		var stage=enter(id,774188654 if id=="trade_road_02" else 2002998883,true)
		stage.set_physics_process(false)
		stage.player.set_physics_process(false)
		await physics_frame
		var ev=stage.world_events
		var sites:Array=ev._chunks[Vector2i.ZERO].duplicate(true)
		ev._resolve_chunk_profiles(sites)
		var spot:Dictionary={}
		for s in sites:
			print("SITE ",id," ",s.preferred," ",s.kind," ",s.position," ",s.major)
			if s.kind==C.Kind.INTERACT and not s.major: spot=s
		if not spot.is_empty():
			ev._select(spot)
			var key:="rut" if id=="trade_road_02" else "bloom"
			expect(A.site(ev)==key and ev._mechanic_sites().size()==3,id+" reachable campaign option")
			expect(A.inspect(ev),id+" optional cards")
			var page=stage.get_node("Interface/NovicePage")
			expect(page.dish.marks.size()==3 and page.dish.sealed>=0,id+" real positions")
			if DisplayServer.get_name()!="headless":
				for i in 8: await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("user://"+key+".png")
			paused=false
			page.queue_free()
			await process_frame
			ev.targets.assign(ev._mechanic_sites())
			ev.state=ev.State.ACTIVE
			for slot in 2:
				ev.assay=A.option(key,slot,[])
				ev.done.assign([false,false,false])
				A.apply(ev)
				expect(ev.active_objective_markers().size()==2+slot,id+" pending after assay")
				if slot==1:
					ev.done[0]=true
					ev._probe_feedback(0)
					expect(ev.trail_start()==(ev.targets[0] if key=="bloom" else ev.center),id+" correct origin")
				for i in 4: await process_frame
				ev.done.fill(true)
				ev._on_probes_complete()
				expect(ev.active_objective_markers().size()==1 and ev.navigation_target()==ev.center,id+" one return")
				ev._awaiting_deposit=false
		else:
			expect(false,id+" seed did not offer a reactive site")
		current_scene=null
		stage.free()
		await process_frame
	print("TERRAIN_224 checks=",checks," failures=",failed)
	quit(int(failed>0))

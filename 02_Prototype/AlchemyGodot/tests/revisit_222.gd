extends "res://tests/campaign_v5_quest_compat.gd"
const Q=preload("res://scripts/story_workbench/quest_runtime.gd")
const A=preload("res://scripts/world_events/assay.gd")

func run():
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	for attempt in [false,true]:
		for seed_id in [27711,474779627,456932699]:
			var f=load("res://scenes/levels/greyford_01.tscn").instantiate()
			f.stage_active=false
			f.field_seed=seed_id
			f.save.set_value("trial","starter","sk_soul_needle")
			f.save.set_value("trial","foraged",true)
			f.save.set_value("trial","retry",attempt)
			f.save.set_value(Q.SAVE_SECTION,Q.STATE_KEY,{"version":Q.SAVE_VERSION,"facts":{"c01_cleared":not attempt}})
			root.add_child(f)
			current_scene=f
			f.set_physics_process(false)
			f.player.set_physics_process(false)
			var ev=f.world_events
			expect(f.quality_gathering.revisit!=attempt and not ev._investigation(),"correct return type")
			var sites:Array=ev._chunks.get(Vector2i.ZERO,[])
			ev._resolve_chunk_profiles(sites)
			print("VISIT seed=",seed_id," retry=",attempt," n=",sites.size()," marker=",ev.return_sample()," root=",ev._root_id)
			expect(ev.return_sample().is_finite(),"real rack in starting region")
			for site in sites:
				if site.id!=ev._root_id: continue
				expect(site.mechanisms.size()==3 and site.kind==C.Kind.INTERACT,"three verified points")
				ev._select(site)
				expect(A.site(ev)=="seep" and ev.offer_caption().contains("白根"),"revisit can take the other drop")
				expect(ev._mechanic_sites()==site.mechanisms and ev._mechanic_sites()==site.mechanisms,"preview cannot move the roots")
				ev.tried_sites.seep=true
				expect(not ev.return_sample().is_finite() and not ev.offer_caption().contains("滴试"),"spent site has no stale prompt")
			current_scene=null
			f.free()
			await process_frame
	var town=load("res://scenes/levels/village_greyford.tscn").instantiate()
	town.stage_active=false
	town.save.set_value("trial","starter","sk_soul_needle")
	town.save.set_value(Q.SAVE_SECTION,Q.STATE_KEY,{"version":Q.SAVE_VERSION,"facts":{"c01_cleared":true,"c02_cleared":true},"completed_avg_step_ids":{"V04":true}})
	root.add_child(town)
	current_scene=town
	expect(not town.route_available(&"patrol_c02"),"do not displace captain handoff")
	town.story_quest.set_fact("V05")
	expect(town.route_available(&"patrol_c02"),"patrol remains replayable after captain handoff")
	town.entry_select_ui.open()
	expect(town.entry_select_ui.level_buttons.has(&"patrol_c02") and "再访哨兵" in town.entry_select_ui._badge(&"patrol_c02"),"mission list has a new purpose")
	town.entry_select_ui.close()
	var journal=town.get_node("QuestJournal")
	town.save.set_value(A.NOTES,"seep0",true)
	town.save.set_value(A.NOTES,"seep1",true)
	journal.open()
	journal._album()
	for i in 2:
		journal.page.book.get_node("Note0"+str(i)).pressed.emit()
		var labels:=""
		for child in journal.page.book.get_children():
			if child is Label: labels+=child.text+"\n"
		expect("中央取样架站稳 1 秒" in labels and "带它进粮仓" in labels and "可再影响一批" in labels,"diary remembers bottling and the second wave")
		journal.page.book.get_node("BackToAlbum").pressed.emit()
	journal.close()
	current_scene=null
	town.free()
	await process_frame
	print("REVISIT_222 checks=",checks," failures=",failed)
	quit(int(failed>0))

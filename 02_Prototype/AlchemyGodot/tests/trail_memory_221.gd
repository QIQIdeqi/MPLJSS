extends "res://tests/campaign_v5_quest_compat.gd"
## Component tests on isolated native stages. Not a timed playthrough.
class Salvage extends "res://scripts/world_events/runtime.gd":
	func tick_mechanic() -> void: pass # model loose tokens without spawning a mob

func run():
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	var f=enter("manor_03",77,true)
	f.set_physics_process(false)
	f.player.set_physics_process(false)
	await physics_frame
	var ev=Salvage.new()
	ev.field=f
	ev.center=f.player.position
	ev.kind=C.Kind.RECOVER
	ev.state=ev.State.OFFERED
	var kit=f.quality_battle
	kit.prepare_field_sample("sk_mist_flask")
	kit.prepare_field_sample("sk_fire_oil")
	var h:Vector2=f.player.position
	var drops:=[h+Vector2(22,0),h+Vector2(-25,0),h+Vector2(122,0)]
	ev.start()
	ev.tokens.assign(drops)
	expect(ev.channel_seconds()==3.0 and ev.interact(),"untreated pickup begins with normal duration")
	var enemy={"body":f.player}
	var pair=preload("res://scripts/trial_battle.gd").new(null)
	for id in ["sk_fire_oil","sk_mist_flask"]: pair.react(f,enemy,id)
	expect(kit.pair_hits>0 and ev.channel_seconds()==3.0,"reaction never changes an in-flight channel")
	f.player.ordinary_motion=true
	ev._tick_interaction(0.1)
	f.player.ordinary_motion=false
	expect(ev.tokens.size()==3 and ev.hot_recovery() and ev.channel_seconds()==1.0,"cancel loses nothing and next attempt gets warmth")
	var prompt=ev.field_step(h,"Z")
	expect("按 Z" in prompt.text and "种匣 ×2" in prompt.text and "1 秒" in prompt.text,"actual key, collectible, duration and reachable count")
	expect(ev.interact(),"start warm recovery")
	ev._tick_interaction(0.99)
	expect(ev.tokens.size()==3,"no early payout")
	var later=h+Vector2(5,8)
	ev.tokens.append(later)
	ev._tick_interaction(0.01)
	expect(ev.tokens==[drops[2],later],"groups nearby only, never a new drop or distant one")
	ev.state=ev.State.OFFERED
	ev.start()
	expect(not ev.hot_recovery() and ev.channel_seconds()==3.0,"effect does not transfer across events")
	kit.beat+=1 # isolated boundary input, same increment as an actual five-slot release
	expect(ev.hot_recovery(),"resonance beat works as well")
	ev.tokens.assign(drops)
	ev.interact()
	ev.tokens.remove_at(0)
	ev._tick_interaction(1.0)
	expect(ev.tokens.size()==2 and ev.interaction.is_empty(),"retired anchor cancels the whole set")
	ev.field=null
	current_scene=null
	f.free()
	await process_frame
	await herbs()
	await lesson()
	print("TRAIL_221 checks=",checks," failures=",failed)
	quit(int(failed>0))

func herbs():
	var f=enter("greyford_01",77,false)
	f.set_physics_process(false)
	f.player.set_physics_process(false)
	var g=f.quality_gathering
	g.set_physics_process(false)
	await physics_frame
	for x in range(-1,2):
		for y in range(-1,2):
			if not f.chunks.has(Vector2i(x,y)): f._load_chunk(Vector2i(x,y))
	await physics_frame
	g.keep_herb_progress()
	expect(not f.save.has_section_key("trial","herb_count"),"no sample for walking")
	var at:Vector2=f.player.position
	for j in 5:
		var i:=mini(j,2)
		g.trace=maxi(0,j-2)
		g.sites[i].erase("position")
		g._update_route(at)
		var p:Vector2=g.sites[i].position
		expect(f.terrain_level_for(f.chunk_at(p))<=2 and f._gate_walk_clear(at,p),"safe reachable herb leg %d"%j)
		at=p
		if i<2:
			g.sites[i].harvested=true
			g.keep_herb_progress()
			expect(f.save.get_value("trial","herb_count",0)==i+1,"only completed samples persist")
	var second=load("res://scenes/levels/greyford_01.tscn").instantiate()
	second.save_path="user://next_herb_%d.cfg"%OS.get_process_id()
	second.field_seed=27711
	second.save.set_value("trial","starter","mist")
	second.save.set_value("trial","herb_count",f.save.get_value("trial","herb_count",0))
	current_scene=null
	f.free()
	await process_frame
	root.add_child(second)
	current_scene=second
	second.set_physics_process(false)
	second.player.set_physics_process(false)
	var again=second.quality_gathering
	expect(again.first_trip and again.sites[0].harvested and again.sites[1].harvested and not again.sites[2].get("harvested",false),"new map continues at dew without granting it")
	expect(second.run_manager.ledger.total()==0,"resumed samples do not award materials twice")
	again.trace=2
	again.finish_dew()
	expect(not second.save.has_section_key("trial","herb_count") and second.save.get_value("trial","bundle",false) and second.run_manager.ledger.total()==1,"one actual dew closes the bundle and clears partial progress")
	var guide:=preload("res://scripts/trial_guide.gd").new()
	root.add_child(guide)
	guide.set_process(false)
	guide.notes.clear()
	second.portal_ready=true
	second.boss_gate_reveal_age=1.2
	second.boss_gate_opened_at=second.run_time
	for brew in ["","reserve"]:
		second.quality_battle.gate_brew=brew
		second.hp=second.max_health() if brew=="" else 24
		var cue:=preload("res://scripts/trial_battle.gd").new(guide)
		cue.tick(second,1.0)
		cue.tick(second,9.0)
		expect(guide.pending.size()==1,"new gate announces only once")
		var note:Array=guide.pending[0]
		expect("随时可进" in note[1] and ("取雾露" in note[2])==brew.is_empty() and ("回满" in note[2])==(brew!=""),"gate advice matches HP and spent dew")
		cue.gate_menu_opened()
		cue.tick(second,8.0)
		expect(guide.pending.is_empty() and cue.current.is_empty(),"no stale overlay after reading the gate menu")
	guide.free()
	current_scene=null
	second.free()
	await process_frame

func lesson():
	var town=load("res://scenes/levels/village_greyford.tscn").instantiate()
	town.save_path="user://lesson_%d.cfg"%OS.get_process_id()
	root.add_child(town)
	current_scene=town
	town.set_physics_process(false)
	town.player.set_physics_process(false)
	var step:Dictionary=town.story_plan.find_avg_step("V04")
	var ctx={"source":"avg","phase":"after","step_id":"V04","defer_presentation":true}
	for action in step.after_actions:
		var initial:int=town.story_ui_intents.size()
		town._apply_story_action(action,ctx)
		expect(town.story_ui_intents.size()==initial+1,"first-time teaching or skip notice remains")
	town.profile_store.record_crafted_skill("sk_thunder_salt")
	for action in step.after_actions:
		var initial:int=town.story_ui_intents.size()
		var receipt:Dictionary=town._apply_story_action(action,ctx)
		expect(receipt.status=="done" and town.story_ui_intents.size()==initial,"already brewed skips repeated "+str(action.kind))
	var before:int=town.story_ui_intents.size()
	town._apply_story_action({"kind":"workshop"},{"source":"system","defer_presentation":true})
	expect(town.story_ui_intents.size()==before+1,"manual workshop remains available")
	current_scene=null
	town.free()
	await process_frame

extends "res://tests/guided_departure_smoke.gd"
## Standalone disk integration fixture. Not a timed gameplay sample.
const Replay=preload("res://scripts/run/road_rematch.gd")
const BossRoom=&"greyford_01_boss"

func stop_ticks(scene):
	scene.set_physics_process(false)
	scene.player.set_physics_process(false)

func lose(f):
	f.boss.manor.hit_by="glean"
	f.hp=0
	f.finish(false)
	var page=f.get_node_or_null("Interface/NovicePage")
	check(page!=null and f.road_choice and paused,"defeat gives a real choice before paying anything")
	if not page:
		quit(3)
		return null
	check(f._manor_tip().contains("麦种") and not f.run_rewards_saved,"actual attack hint with no loss payout")
	return page

func run():
	if "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var config=root.get_node("RunConfig")
	config.reset()
	config.begin_entry(&"greyford_01",[])
	var file:=ConfigFile.new()
	file.set_value("trial","starter","mist")
	file.set_value("trial","foraged",true)
	file.set_value("village","coins",20)
	file.set_value("quality_skills","version",PROFILE.QUALITY_SAVE_VERSION)
	file.set_value("quality_skills","stock",{"sk_mist_flask":2})
	file.set_value("quality_skills","loadout",["sk_mist_flask"])
	check(PROFILE.write_save(file,path)==OK,"test path")
	var f=stage()
	check(f._commit_skill_departure(&"greyford_01",["sk_mist_flask"]),"one normal inventory charge")
	config.confirm_entry()
	var stock=f.profile_store.quality_skill_stock()
	check(stock.get("sk_mist_flask",0)==1,"one bottle left")
	# The gate, journal and actual page all use the same post-loss unlock.
	f.portal_ready=true
	f.save.set_value("trial","mist_losses",2)
	var journal=f.get_node("QuestJournal")
	check("凝甲" not in f._gate_brew_caption() and "凝甲" not in journal._field_task().description,"one spell cannot support a ward")
	f.quality_battle.prepare_field_sample("sk_soul_needle")
	f.save.set_value("trial","mist_losses",1)
	check("凝甲" not in f._gate_brew_caption(),"not before two failures")
	f.save.set_value("trial","mist_losses",2)
	check("凝甲露" in f._gate_brew_caption() and "凝甲露" in journal._field_task().description,"both gate and journal advertise a usable ward")
	var book=preload("res://scripts/novice_page.gd").new()
	f.get_node("Interface").add_child(book)
	book.gate_brew(f.quality_gathering)
	check(book.book.has_node("Ward") and not book.book.get_node("Ward").disabled,"ward choice on the real page")
	book.close_mix()
	await process_frame
	f.quality_battle.gate_brew="reserve"
	check("凝甲露" not in journal._field_task().description,"do not promise a second potion")
	f.quality_battle.gate_brew=""
	f.save.erase_section_key("trial","mist_losses")
	f.portal_ready=false
	f.quality_battle.root_tone="trace"
	f.coins=8
	f.run_manager.collect_material("dew",2)
	var gate:Dictionary=f.capture_run()
	var run_id:String=gate.run_id
	var first=f.prepare_stage(BossRoom,gate)
	check(first!=null and first.boss.first_encounter,"valid granary entry")
	if not first:
		quit(3)
		return
	f.publish_stage(first)
	stop_ticks(first)
	await process_frame
	var checkpoint:Dictionary=first.quality_checkpoint_record(first.capture_run())
	check(checkpoint.state.manor_gate.run_id==run_id and checkpoint.state.manor_attempt==0,"snapshot preserves the entry")
	check(Replay.entry(checkpoint.state).is_empty(),"granary cannot become a road retry")
	var invalid:Dictionary=checkpoint.state.duplicate(true)
	invalid.run_id="unrelated"
	check(Replay.manor_replay(invalid,"reserve",76).is_empty(),"foreign manifest")
	invalid=checkpoint.state.duplicate(true)
	invalid.erase("manor_gate")
	check(Replay.manor_replay(invalid,"reserve",76).is_empty(),"old midfight autosave is never a gate")
	invalid=gate.duplicate(true)
	invalid.run_rewards_saved=true
	check(Replay.manor_replay(invalid,"reserve",76).is_empty(),"no double settlement")
	check(Replay.manor_replay(gate,"ember",76).is_empty(),"no cross-map potion")
	first.coins=57
	first.run_manager.collect_material("dew",11)
	first.quality_battle.root_waves=2
	var page=lose(first)
	if not page: return
	check(page.retry_keys==["reserve","boil"],"paired build has real alternatives")
	first.choose_road_retry("ward")
	check(first.road_choice and current_scene==first and paused,"cannot request a locked potion")
	var candidate=first.prepare_stage(BossRoom,Replay.manor_replay(first.incoming_run,"reserve",first.max_health()))
	check(candidate!=null,"candidate for a stale-disk check")
	if not candidate:
		quit(6)
		return
	var check_before:=FileAccess.get_file_as_bytes(path)
	var previous:Dictionary=candidate.save.get_value("quality_run","active",{})
	candidate.save.set_value("quality_run","active",{"run_id":"replaced"})
	check(not first._save_manor_replay(candidate) and FileAccess.get_file_as_bytes(path)==check_before,"a new expedition on disk wins")
	candidate.save.set_value("quality_run","active",previous)
	candidate.profile_store.save_path="user://missing_%s/unwritable.cfg"%OS.get_process_id()
	check(not first._save_manor_replay(candidate) and FileAccess.get_file_as_bytes(path)==check_before,"write failure leaves prior checkpoint usable")
	candidate.queue_free()
	await process_frame
	check(first.road_choice and paused and current_scene==first,"failed preparation keeps defeat choices")
	first.choose_road_retry("reserve")
	var again=current_scene
	if again==first:
		push_error("cannot launch replay")
		quit(4)
		return
	stop_ticks(again)
	await process_frame
	check(not paused and again.hp==again.max_health() and again.boss.entry.hp==again.boss.max_hp,"full health on both sides")
	check(again.run_manager.run_id==run_id and not again.profile_store.has_settled(run_id),"same unsettled run")
	check(again.coins==8 and again.run_manager.ledger.count("dew")==2,"failed-attempt pickups are not duplicated")
	check(again.profile_store.quality_skill_stock()==stock,"no second charge")
	check(again.quality_battle.active==["sk_mist_flask","sk_soul_needle"] and again.quality_battle.gate_brew=="reserve","original kit plus selected tonic")
	check(again.quality_battle.root_tone=="trace" and again.quality_battle.root_waves==0,"rearm only the original sample")
	var disk:=ConfigFile.new()
	check(disk.load(path)==OK and disk.get_value("trial","mist_losses",0)==1,"first loss saved with new attempt")
	var mid:Dictionary=disk.get_value("quality_run","active",{}).get("state",{})
	check(mid.get("manor_attempt",0)==1 and not mid.manor_gate.has("manor_gate"),"flat receipt on disk")
	var restored=again.prepare_stage(BossRoom,mid)
	if not restored:
		quit(5)
		return
	again.publish_stage(restored)
	stop_ticks(restored)
	await process_frame
	check(restored.quality_battle.gate_brew=="reserve","restored current attempt")
	page=lose(restored)
	if not page:return
	check(page.retry_keys==["reserve","boil","ward"],"two losses unlock guard")
	restored.choose_road_retry("ward")
	var last=current_scene
	stop_ticks(last)
	await process_frame
	check(last.quality_battle.gate_brew=="ward" and last.incoming_run.manor_attempt==2,"choice survives scene handoff")
	check(not last.incoming_run.manor_gate.has("manor_gate") and last.run_manager.ledger.count("dew")==2,"no nested replays")
	page=lose(last)
	if not page:return
	last.choose_road_retry("home")
	for i in 12: await process_frame
	check(not paused and current_scene.level_id==&"village_greyford","optional home unpauses and returns")
	disk=ConfigFile.new() # load merges missing keys on an existing ConfigFile
	check(disk.load(path)==OK and disk.get_value("settled_runs","ids",[]).count(run_id)==1,"single payout on exit")
	check(disk.get_value("village","coins",0)==28 and disk.get_value("trial","mist_losses",0)==3,"manifest coins paid once, three defeats")
	check(not disk.has_section_key("quality_run","active") and disk.get_value("trial","retry",false),"no live manifest, eight-second shortcut retained")
	var road:Dictionary=gate.duplicate(true)
	road.gathering={"sites":[{"harvested":true}]}
	road.quality_battle.film_tone=1
	road.quality_battle.film_charges=3
	check(not Replay.can_change_coat(road) and Replay.prepare(road,"ember",76).is_empty(),"cannot spend the heal to gain nothing")
	road.quality_battle.film_charges=2
	check(Replay.can_change_coat(road) and Replay.prepare(road,"ember",76).quality_battle.film_charges==3,"two heat charges can still upgrade")
	print("RETRY_222 checks=",checks," failures=",failed)
	quit(int(failed>0))

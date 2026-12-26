extends "res://tests/retry_222.gd"
## Isolated integration fixture. Does not touch an agent's profile or clock.

const Page=preload("res://scripts/novice_page.gd")
const Pair=preload("res://scripts/trial_battle.gd")

func run():
	if "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	check(Replay.trial_mix({"planned":[],"field_mix":[]})==[Pair.MIST,Pair.NEEDLE],"empty belt can borrow a working pair")
	check(Replay.trial_mix({"planned":[Pair.MIST]})==[Pair.NEEDLE],"complete the first bottle")
	check(Replay.trial_mix({"planned":[Pair.OIL]})==[Pair.MIST],"oil works with mist")
	check(Replay.trial_mix({"planned":[Pair.MIST,Pair.SALT]}).is_empty(),"do not replace an existing reaction")
	check(Replay.trial_mix({"planned":[],"field_mix":["sk_magnesium_ribbon","sk_brittle_mark"]}).is_empty(),"respect the two field slots")
	check(Replay.trial_mix({"planned":[Pair.NEEDLE,"sk_gravity_stone","sk_thunder_salt","sk_spirit_gel"]}).is_empty(),"never counterfeit the fifth slot")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var config=root.get_node("RunConfig")
	config.reset()
	config.begin_entry(&"greyford_01",[])
	var file:=ConfigFile.new()
	file.set_value("trial","starter",Pair.NEEDLE)
	file.set_value("trial","foraged",true)
	file.set_value("quality_skills","version",PROFILE.QUALITY_SAVE_VERSION)
	file.set_value("quality_skills","stock",{})
	file.set_value("quality_skills","loadout",[])
	check(PROFILE.write_save(file,path)==OK,"empty belt profile")
	var f=stage()
	check(f._commit_skill_departure(&"greyford_01",[]),"leave without stock")
	config.confirm_entry()
	check(not Page.can_quick_mix(f.quality_gathering),"no one-click double on the normal second trip")
	var g=f.quality_gathering
	var chooser=Page.new()
	f.get_node("Interface").add_child(chooser)
	chooser.mix(g)
	var copy:=PackedStringArray()
	for control in chooser.book.get_children():
		if control is Label: copy.append(control.text)
	var visible_text:="\n".join(copy)
	check("再配迷雾瓶" in visible_text and "凝露" in visible_text and "蒸爆" in visible_text,"an empty rack previews two effects")
	check("升到 3 级" in visible_text and "第二招" in visible_text and "秒间隔" not in visible_text,"first dose gives the next action before timing rules")
	chooser.close_mix()
	await process_frame
	f.save.set_value("trial","retry",true)
	check(Page.can_quick_mix(f.quality_gathering),"empty belt after failure offers two quick recipes")
	f.save.set_value("trial","retry",false)
	check(f.quality_gathering.add_sample(Pair.NEEDLE),"single wild spell as in the E playthrough")
	check(g.ready_partner_hint().is_empty(),"no second spell offered before earning it")
	f.save.set_value("trial","retry",true)
	check("凝露" in g.ready_partner_hint() and Pair.MIST in g.mix_options(),"once unlocked recommend an available partner")
	f.quality_battle.root_tone="haste"
	check("引燃" in g.ready_partner_hint() and Pair.OIL in g.mix_options(),"respect the hot route when both partners work")
	f.quality_battle.root_tone=""
	f.save.set_value("trial","retry",false)
	var gate:Dictionary=f.capture_run()
	var initial:Dictionary=gate.duplicate(true)
	var first=f.prepare_stage(BossRoom,gate)
	if not first:
		quit(3)
		return
	f.publish_stage(first)
	stop_ticks(first)
	await process_frame
	var page=lose(first)
	if not page:return
	check(page.retry_keys==["reserve","mix"] and page.book.has_node("RetryMix"),"choice on defeat")
	check(Replay.manor_replay(gate,"reserve",76).quality_battle.field_mix==[Pair.NEEDLE],"keep old build when choosing the tonic")
	first.choose_road_retry("mix")
	var second=current_scene
	stop_ticks(second)
	await process_frame
	check(second!=first and second.quality_battle.active==[Pair.NEEDLE,Pair.MIST] and second.quality_battle.gate_brew=="","loan instead of tonic")
	check(gate==initial and second.quality_battle.planned.is_empty() and second.profile_store.quality_skill_stock().is_empty(),"no paid slots, prior receipt unchanged")
	var disk=ConfigFile.new()
	check(disk.load(path)==OK,"loan checkpoint")
	var state:Dictionary=disk.get_value("quality_run","active",{}).get("state",{})
	check(state.manor_gate.quality_battle.field_mix==[Pair.NEEDLE,Pair.MIST] and not state.manor_gate.has("manor_gate"),"the choice persists without nesting receipts")
	check(Replay.manor_replay(state,"mix",76).is_empty(),"a second loan is invalid")
	for id in second.quality_battle.active: second.trial_battle.react(second,second.boss.entry,id)
	check(second.quality_battle.pair_counts.get("凝露",0)==1,"real pair reacts")
	page=lose(second)
	if not page:return
	check(page.retry_keys==["reserve","boil","ward"],"further retries recognise the temporary pair")
	second.choose_road_retry("ward")
	var third=current_scene
	stop_ticks(third)
	await process_frame
	check(third.quality_battle.active==[Pair.NEEDLE,Pair.MIST] and third.quality_battle.gate_brew=="ward","no loss of borrowed spell or double borrowing")
	page=lose(third)
	if not page:return
	third.choose_road_retry("home")
	for i in 12: await process_frame
	check(current_scene.level_id==&"village_greyford" and current_scene.profile_store.quality_skill_stock().is_empty(),"no sale or reclaim")
	var ui=current_scene.entry_select_ui
	ui.open()
	await process_frame
	ui.confirm_button.pressed.emit()
	await process_frame
	check(ui.skill_page.draft.is_empty() and "一键调两招" in ui.feedback.text,"empty belt message matches the two retry recipes")
	print("LOANS_222 checks=",checks," failures=",failed)
	quit(int(failed>0))

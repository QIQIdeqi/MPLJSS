extends "res://tests/apothecary_hud_flow.gd"
## Run in an isolated profile. HD_FRAMES optionally captures the live UI.
const TALENTS := preload("res://scripts/talents/talent_service.gd")
const PERKS := preload("res://scripts/alchemy/workshop_talents.gd")
const RUN := preload("res://scripts/run/talent_expedition.gd")


func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var target := OS.get_environment("HD_FRAMES")
	if DisplayServer.get_name() != "headless" and target.is_absolute_path():
		folder = target
		DirAccess.make_dir_recursive_absolute(folder)
	var save := ConfigFile.new()
	var data := ProfileStore.new()
	data.setup(save)
	var baseline := {"cs1":1,"c1":2,"w2":1,"w5":1,"w7":1}
	save.set_value("talents","ranks",baseline.duplicate())
	save.set_value("talents","star_version",1)
	save.set_value("village","coins",550)
	save.set_value("star_workshop","state",{"charged":true,"incubator":{"kills":4}})
	save.set_value("star_workshop","draft",{"fixed_host":"sk_fireball","fixed_rune":"burst"})
	var tree := TALENTS.new(data)
	check(tree.rank_snapshot().is_empty() and tree.stat_counts().hp==0,"no current stats")
	check(tree.purchase("cs1",0)==TALENTS.STATUS_INVALID and tree.gold()==550,"purchases suspended")
	var plan := PERKS.prepare_entry(data,"greyford_01",STOCK)
	check(plan.ok and plan.costs.is_empty() and plan.fixed_rune=="" and not plan.charged and not plan.has_incubator,"no departure advantages")
	PERKS.accept_entry(data,"demo",[],plan)
	PERKS.settle(data,"demo",{"safe":true,"kills":99,"events":2})
	check(save.get_value("talents","ranks")==baseline and PERKS.state(data).charged and PERKS.state(data).incubator.kills==4,"old balance frozen")
	check(save.get_value("star_workshop","draft").has("fixed_rune"),"old draft untouched")
	var early := preload("res://scripts/skills/quality_rune_inventory.gd").new()
	early.enqueue("old:level:2")
	early.queue[0].offers = ["burst"]
	early.enqueue("old:quick")
	early.suspend_talents(1)
	check(early.pending_count() == 1 and early.queue[0].id == "old:quick", "unearned level two deferred without blocking real reward")
	early.restore(early.snapshot())
	early.suspend_talents(1)
	early.enqueue("old:level:2")
	early.enqueue("old:level:2")
	check(early.pending_count() == 2 and early.queue[1].offers == ["burst"],"level two restores exact offers once")
	var old := RUN.new()
	old.restore({"ranks":baseline,"stats":{"attack":3,"hp":2},"prep":{"compass":true},"events":{"gate":true},"compass_sites":{"gate":"burst"}})
	check(old.extra_health()==0 and old.attack_scale()==1 and old.compass_name("gate")=="" and old.completed_sites.has("gate"),"resume suppresses perks only")
	if not await enter_field():
		quit(1)
		return
	hud = stage.get_node("Interface/CombatHUD")
	hud.set_process(false)
	tick()
	meter = hud.quality_meter
	rack = meter.rack
	if not equip_runes():
		quit(1)
		return
	var bag = battle.runes
	bag.talent_ranks = baseline.duplicate()
	bag.refresh_left = 2
	bag.fixed_rune = "burst"
	bag.priority_misses = 1
	bag.suspend_talents(stage.level)
	check(not bag.has_talent("c1") and bag.fixed_rune=="" and bag.refresh_left==0 and bag.priority_misses==1,"resume keeps pity")
	check(bag.instances.size()==15,"runes retained")
	hud.open_panel("pause")
	await screen("pause")
	check(paused and hud._folio.is_visible_in_tree() and hud._folio.critical.x >= 0,"pause keeps stats")
	hud._ask_leave()
	await screen("leave")
	hud._leave_confirm.hide()
	hud._leave_confirm.canceled.emit()
	check(not paused and not stage.ended,"leave cancelled")
	check(battle.grant_catalyst("crystal"),"catalyst ready")
	hud.open_panel("resonance")
	await screen("resonance")
	check(hud.open_catalyst(),"wheel switches to catalyst")
	await screen("catalyst")
	var modal = hud.get_node("CatalystPreview")
	modal._discard()
	check(modal.asking_discard and not battle.catalyst.is_empty(),"discard requires confirmation")
	await screen("discard")
	check(modal.get_node("DiscardConfirm").is_visible_in_tree() and root.gui_get_focus_owner().text == "保留", "safe default on discard")
	root.gui_get_focus_owner().pressed.emit()
	await process_frame
	check(not paused and not battle.catalyst.is_empty(),"cancel keeps catalyst")
	print("FOLIO_06 checks=",checks," failures=",failures)
	quit(int(failures>0))


func screen(key: String) -> void:
	for i in 5:
		await process_frame
	if hud.overlay.visible:
		check(root.get_visible_rect().encloses(hud.get_node("Overlay/Frame").get_global_rect()),"all buttons on screen: "+key)
	if not folder.is_empty():
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(folder.path_join(key+".png"))==OK,"saved: "+key)

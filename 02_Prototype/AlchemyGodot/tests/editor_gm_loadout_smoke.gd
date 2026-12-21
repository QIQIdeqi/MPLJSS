extends "res://tests/editor_gm_smoke.gd"

func select_value(menu: OptionButton, value: String) -> bool:
	for i in menu.item_count:
		if menu.get_item_metadata(i) == value and not menu.is_item_disabled(i):
			menu.select(i)
			menu.item_selected.emit(i)
			return true
	return false

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test") or not await enter_field():
		quit(1)
		return
	await process_frame
	var gm = stage.get_node("EditorGM")
	var editor = gm._loadout
	var kit = battle.runes
	hud = stage.get_node("Interface/CombatHUD")
	hud._process(0)
	rack = hud.quality_meter.rack
	var state: Dictionary = stage.capture_run()
	click(gm._tab)
	await process_frame
	check(gm._switches.speed.is_visible_in_tree() and not editor.visible, "runtime page first")
	click(gm._switches.speed)
	click(gm._tabs.get_node("Loadout"))
	await process_frame
	check(not gm._switches.speed.is_visible_in_tree() and not gm._reset_button.visible, "only loadout page")
	check(paused and editor.visible and editor.bottles.size()==5,"battle editor")
	check(gm._card.size.x <= 1100 and gm._card.size.y < 660 and editor.sockets[0][0].selected == 0, "compact modal and explicit empty rune action")
	check(not editor.change_skill(1,STOCK[0]) and not editor.change_skill(5,"sk_fire_oil"),"duplicate and overflow")
	check(editor.before.is_empty(),"no-op does not snapshot")
	check(select_value(editor.bottles[1],"sk_fire_oil"),"change via picker")
	var skills = stage.alchemy_system.skills
	check(skills.runtime_for("sk_fire_oil")!=null and skills.runtime_for(STOCK[1])==null and rack._ids[1]=="sk_fire_oil","runtime and rack replace while paused")
	click(editor.removals[1])
	check(rack._ids.size()==4 and rack._ids[1]==STOCK[2] and battle.recipe.is_empty(),"remove compacts")
	check(select_value(editor.bottles[4],STOCK[1]) and rack._ids.size()==5,"append")
	check(select_value(editor.sockets[4][0],"quick") and kit.rank(STOCK[1],"quick")==1 and "速炼" in editor.sockets[4][0].text,"rune equipped")
	click(gm._tabs.get_node("Runtime"))
	await process_frame
	check(paused and gm.walk_factor()==2 and not editor.visible and gm._reset_button.visible,"runtime toggles retained")
	click(gm._switches.speed)
	click(gm._tabs.get_node("Loadout"))
	await process_frame
	check(editor.visible and kit.rank(STOCK[1],"quick")==1 and "速炼" in editor.sockets[4][0].text,"rune selection retained")
	check(editor.sockets[0][0].selected == 0,"rune action resets to placeholder after edit")
	check(not editor.change_rune(STOCK[1],1,"quick") and not editor.change_rune(STOCK[2],0,"damage_up"),"duplicate and incompatible")
	check(editor.change_rune(STOCK[1],0,"split") and kit.rank(STOCK[1],"quick")==0 and kit.rank(STOCK[1],"split")==1,"replace rune")
	await process_frame
	check(select_value(editor.sockets[4][0],""),"remove via socket menu")
	check(kit.rank(STOCK[1],"split")==0 and kit.instances.is_empty(),"remove through button")
	check(not editor.change_rune("magic_bolt",0,"quick") and not kit.slots.has("magic_bolt"),"carried skills exclude basic attack sockets")
	check(not stage.quality_checkpoint_pending,"no editor save request")
	var after: Dictionary = stage.capture_run()
	check(after.quality_battle==state.quality_battle and after.skills==state.skills,"capture excludes changes")
	battle.window_left = 1.0
	check(not editor.change_skill(0,""),"resonance window guarded")
	battle.window_left = 0.0
	for i in 5:
		check(editor.change_skill(0,""),"remove to zero")
	check(rack._ids.is_empty() and skills.runtimes.is_empty() and kit.hosts==["magic_bolt"],"empty loadout")
	check(editor.change_rune("magic_bolt",9,"quick") and kit.rank("magic_bolt","quick")==1,"tenth socket on empty loadout")
	gm._close()
	change_scene_to_file("res://scenes/levels/greyford_wilds.tscn")
	await scene_changed
	await process_frame
	stage = current_scene
	gm = stage.get_node("EditorGM")
	click(gm._tab)
	await process_frame
	click(gm._tabs.get_node("Loadout"))
	await process_frame
	editor = gm._loadout
	check(editor.before.is_empty(),"no session leakage")
	var host: String = stage.quality_battle.runes.hosts[0]
	check(editor.change_rune(host,0,"quick") and stage.quality_battle.runes.rank(host,"quick")==1,"Wilds live rune")
	var id := "" if stage.quality_battle.planned.size()>0 else "sk_thunder_salt"
	check(editor.change_skill(0,id) and stage.get_node("Interface/CombatHUD").quality_meter.rack._ids==stage.quality_battle.active,"Wilds skill and HUD")
	gm._close()
	current_scene.queue_free()
	await process_frame
	await process_frame
	print("EDITOR_GM_LOADOUT ",checks-failures,"/",checks)
	quit(1 if failures else 0)

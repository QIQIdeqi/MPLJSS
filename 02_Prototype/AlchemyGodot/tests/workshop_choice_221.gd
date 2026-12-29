extends "res://tests/guidance215.gd"
## Real controls, memory-only profile. Failure case uses an absent private path.

func run():
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var village := Village.new()
	root.add_child(village)
	var cfg := ConfigFile.new()
	cfg.set_value("trial","starter","sk_firewall")
	cfg.set_value("trial","foraged",true)
	cfg.set_value("trial","seal",true)
	cfg.set_value("quality_skills","version",ProfileStore.QUALITY_SAVE_VERSION)
	cfg.set_value("quality_skills","stock",{"sk_soul_needle":1})
	cfg.set_value("quality_skills","loadout",[])
	for mat in ["dew","mist_moss","nitrate_frost","fire_powder"]:
		cfg.set_value("material_inventory",mat,4)
	var p := ProfileStore.new()
	p.setup(cfg)
	var bench = load("res://scenes/workbench_ui.tscn").instantiate()
	root.add_child(bench)
	bench.setup(village,p)
	bench.open()
	await process_frame
	await process_frame
	click(bench.material_rows.dew.button)
	click(bench.material_rows.mist_moss.button)
	check(bench.selected_skill=="sk_mist_flask","first recipe")
	click(bench.get_node("%Brew"))
	for i in range(10):
		await create_timer(0.48).timeout
		if bench.stage=="receipt": break
		tap(KEY_SPACE)
	check(bench.stage=="receipt" and bench.receipt.learned,"reached a real success receipt")
	if bench.stage!="receipt" or not bench.receipt.learned:
		quit(1)
		return
	await create_timer(0.4).timeout
	check(bench.keep_brewing.visible and bench.followup.visible and "加入" in bench.get_node("%Return").text,"optional packing and follow-up preserved")
	check("凝露" in bench.rack_note,"benefit for owned complementary bottle")
	var stock := p.quality_skill_stock()
	check(stock.sk_mist_flask==1 and p.quality_loadout().is_empty(),"brew does not opt into consumption")
	var committed := p.snapshot()
	p.save_path = "user://no_such_dir_%s/blocked.cfg"%OS.get_process_id()
	click(bench.get_node("%Return"))
	check(not bench.packing and "失败" in bench.rack_note and p.snapshot()==committed,"failed preset write preserves the successful brew")
	p.save_path=""
	tap(KEY_ENTER)
	tap(KEY_ENTER)
	click(bench.get_node("%Return"))
	check(bench.packing and p.quality_loadout()==["sk_mist_flask"],"one click produces one preset despite rapid repeat")
	check(p.quality_skill_stock()==stock,"no deduction at the furnace")
	await create_timer(0.85).timeout
	check(not bench.visible,"returns to town without a confirmation dialog")
	var reload := ProfileStore.new()
	reload.setup(cfg)
	check(reload.quality_loadout()==["sk_mist_flask"],"preset survives profile reload")
	var entry=load("res://scenes/entry_select_ui.tscn").instantiate()
	root.add_child(entry)
	entry.setup(village,p)
	entry.open()
	await process_frame
	await process_frame
	check("已预选" in entry.feedback.text,"destination preview shows the selected bottle")
	tap(KEY_ENTER)
	await process_frame
	await process_frame
	var rack=entry.skill_page
	check(rack.visible and rack.draft==["sk_mist_flask"] and "回血" in entry.feedback.text,"preset lands on editable rack with synergy hint")
	click(rack.slots[0],MOUSE_BUTTON_RIGHT)
	await process_frame
	check(rack.draft.is_empty(),"player may unload")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	entry.close()
	check(p.quality_skill_stock()==stock and p.quality_loadout()==["sk_mist_flask"],"backing out neither spends nor changes durable choice")
	bench.open()
	await process_frame
	bench.selected_skill="sk_mist_flask"
	bench.receipt={"learned":true}
	bench._offer_rack()
	check(not bench.keep_brewing.visible and "已在" in bench.rack_note,"no duplicate addition")
	bench.receipt={"learned":false}
	bench._offer_rack()
	check(not bench.keep_brewing.visible and bench.get_node("%Return").text=="返回配方","failed brew retains ordinary back action")
	bench.audio.stop()
	bench.queue_free()
	entry.queue_free()
	village.queue_free()
	await process_frame
	await process_frame
	print("RACK_221 checks=",checks," failures=",failures)
	quit(1 if failures else 0)

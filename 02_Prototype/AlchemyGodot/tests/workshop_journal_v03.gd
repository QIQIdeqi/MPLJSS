extends "res://tests/guidance215.gd"
## Memory-only story snapshots. Use real journal, recipe controls and key handling.

class Town extends Village:
	var save:=ConfigFile.new()
	var profile_store:=ProfileStore.new()
	var combat:=false
	var menu_confirm_dialog: ConfirmationDialog
	var quality_battle
	var stage_active:=true
	var startup_complete:=true
	var ended:=false

	func quest_ui_suppressed() -> bool: return false
	func first_mist_available() -> bool: return true
	func town_done(id:StringName) -> bool:
		return id in [&"V01",&"V02"] or super.town_done(id)

	func _town_task_definition() -> Dictionary:
		if cleared:
			return {"id":"salt","title":"旧书的配方","description":"用火粉和露水炼火球。"}
		return {"id":"town_c01_gate","title":"追查异变","description":"前往外围。","detail":"也可直接出发。","next":"调查黑雾里的白根。"}

func _copy(book:Control) -> String:
	var copy:=""
	for child in book.get_children():
		if child is Label: copy+=child.text+"\n"
	return copy

func run():
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var town:=Town.new()
	root.add_child(town)
	current_scene=town
	var cfg:=town.save
	cfg.set_value("trial","starter","sk_firewall")
	cfg.set_value("trial","foraged",true)
	cfg.set_value("trial","seal",true)
	cfg.set_value("quality_skills","version",ProfileStore.QUALITY_SAVE_VERSION)
	for mat in ["dew","mist_moss","fire_powder"]:
		cfg.set_value("material_inventory",mat,4)
	var p:=town.profile_store
	p.setup(cfg)
	var journal:=preload("res://scripts/quest_journal.gd").new()
	town.add_child(journal)
	var before:=p.snapshot()
	tap(KEY_J)
	check(journal.reading and paused,"journal opens normally")
	if not journal.reading:
		quit(1)
		return
	var book:=journal.page.book
	check("追查异变" in book.get_node("CurrentQuest").text,"active task visible alongside the index")
	tap(KEY_ENTER)
	var copy:=_copy(book)
	check("◆ 探访药屋" in copy and "白根" in copy and "迷雾瓶" in copy and "直接出发" in copy,"progress, next destination and optional recipe")
	tap(KEY_ESCAPE)
	check(journal.reading and book.has_node("CurrentQuest"),"escape returns to album")
	tap(KEY_J)
	check(not paused and p.snapshot()==before,"reading is free and resumes play")
	var bench=load("res://scenes/workbench_ui.tscn").instantiate()
	root.add_child(bench)
	bench.setup(town,p)
	bench.open()
	await process_frame
	check("野外调和" in bench.feedback.text and "变剂槽留空" in bench.feedback.text,"explain town versus field")
	tap(KEY_H)
	bench.close()
	bench.open()
	check(bench.guide_toggle.visible and not is_instance_valid(bench.marker),"respect hidden arrows after reopening")
	tap(KEY_TAB)
	check(bench.potion_mode and "技能炼金" in bench.feedback.text and "庄园主" in bench.feedback.text,"locked tab explains the alternative")
	bench.close()
	town.cleared=true
	p.record_crafted_skill("sk_mist_flask")
	cfg.set_value("story_workbench","progress",{"facts":{"c01_cleared":true}})
	cfg.set_value("quality_skills","manor_formulas",true)
	cfg.set_value("quality_skills","potions",{"shape":1})
	cfg.set_value(journal.Assay.NOTES,"seep0",true)
	tap(KEY_J)
	check(book.get_node("Note00").has_focus(),"existing notes retain focus")
	tap(KEY_TAB)
	tap(KEY_ENTER)
	copy=_copy(book)
	check("变剂槽留空" in copy and "加入下次出战" in copy,"recipe and next departure")
	tap(KEY_J)
	before=p.snapshot()
	bench.open()
	await process_frame
	check(bench.suggested=="sk_fireball" and not is_instance_valid(bench.marker),"fireball is independent")
	click(bench.material_rows.dew.button)
	click(bench.material_rows.fire_powder.button)
	check("首炉必成" in bench.feedback.text and "雾门" in bench.feedback.text,"teach the first attempt only")
	click(bench.potion_buttons.shape)
	check("变体" in bench.feedback.text and "必成" not in bench.feedback.text and not bench.get_node("%Brew").disabled,"variant is optional, not guaranteed")
	click(bench.remove_modifier)
	check("首炉必成" in bench.feedback.text and p.snapshot()==before,"restoring the base recipe costs nothing")
	bench.close()
	bench.queue_free()
	current_scene=null
	town.queue_free()
	await process_frame
	print("WORKSHOP_JOURNAL_V03 checks=",checks," failures=",failures)
	quit(int(failures>0))

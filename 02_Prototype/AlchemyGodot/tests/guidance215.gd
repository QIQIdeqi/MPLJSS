extends SceneTree
## Isolated UI regression with a memory-only profile. No gameplay save is used.
class Village extends Node:
	var town_escape_guard:=0.0
	var cleared:=false
	func town_done(id:StringName) -> bool: return cleared and id in [&"V04",&"c01_cleared"]
	func quality_resume_record() -> Dictionary: return {}
	func _town_task_definition() -> Dictionary: return {"id":"town_c01_gate","target_id":"gate"}

var checks:=0
var failures:=0
func _initialize():
	run.call_deferred()

func check(ok:bool,reason:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",reason)

func key(code: Key, down: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	root.push_input(event, true)

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func click(control: Control, which := MOUSE_BUTTON_LEFT) -> void:
	var bounds := control.get_global_rect()
	var pos := bounds.get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	motion.global_position = pos
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = which
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down and which == MOUSE_BUTTON_LEFT else 0
		event.position = pos
		event.global_position = pos
		root.push_input(event, true)


func has_arrow(ui,button:Button) -> bool:
	return is_instance_valid(ui.marker) and ui.marker.get_parent()==button and ui.marker.mouse_filter==Control.MOUSE_FILTER_IGNORE and ui.marker.focus_mode==Control.FOCUS_NONE

func run():
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var village:=Village.new()
	root.add_child(village)
	var cfg:=ConfigFile.new()
	for id in ["dew","mist_moss","fire_powder","nitrate_frost"]:
		cfg.set_value("material_inventory",id,4)
	cfg.set_value("trial","starter","sk_fire_oil")
	cfg.set_value("quality_skills","version",ProfileStore.QUALITY_SAVE_VERSION)
	cfg.set_value("quality_skills","stock",{"sk_fire_oil":1,"sk_soul_needle":1})
	cfg.set_value("quality_skills","loadout",["sk_fire_oil"])
	var p:=ProfileStore.new()
	p.setup(cfg)
	var entry=load("res://scenes/entry_select_ui.tscn").instantiate()
	root.add_child(entry)
	entry.setup(village,p)
	entry.open()
	await process_frame
	await process_frame
	check(entry.panel.visible and has_arrow(entry,entry.confirm_button),"first gate uses the real panel")
	check("采齐" in entry.destination_description.text,"harvest route")
	tap(KEY_ENTER)
	await process_frame
	await process_frame
	var rack=entry.skill_page
	check(rack.visible and has_arrow(entry,rack.cards.sk_soul_needle),"recommend a compatible bottle")
	check("引燃" in entry.feedback.text and "15" in entry.feedback.text,"benefit before choosing")
	var focus=root.gui_get_focus_owner()
	tap(KEY_H)
	check(not is_instance_valid(entry.marker) and root.gui_get_focus_owner()==focus,"H preserves focus")
	click(entry.guide_toggle)
	check(has_arrow(entry,rack.cards.sk_soul_needle),"mouse restores arrow")
	click(rack.cards.sk_soul_needle)
	check(rack.draft.size()==2 and has_arrow(entry,entry.confirm_button),"card still receives click")
	check("4 秒" in entry.feedback.text,"reaction condition shown")
	tap(KEY_ESCAPE)
	check(not rack.visible and entry.visible,"return to destinations")
	entry.close()
	p.save.set_value("trial","foraged",true)
	p.save.set_value("trial","seal",true)
	p.save.set_value("quality_skills","loadout",[])
	p.save.set_value("quality_skills","stock",{"sk_mist_flask":1,"sk_soul_needle":1})
	entry.open()
	await process_frame
	check("庄园主" in entry._badge(&"greyford_01") and "雾泉" in entry.destination_description.text,"main goal ahead of spring")
	tap(KEY_ENTER)
	await process_frame
	await process_frame
	check(rack.visible and not is_instance_valid(entry.marker) and "18" in entry.feedback.text,"second departure without arrow")
	click(rack.cards.sk_mist_flask)
	check(rack.draft==["sk_mist_flask"] and "回血" in entry.feedback.text,"choice without hints")
	check(p.quality_skill_stock().sk_mist_flask==1,"preview consumes nothing")
	entry.close()
	p.save.set_value("quality_skills","stock",{})
	entry.open()
	await process_frame
	tap(KEY_ENTER)
	await process_frame
	await process_frame
	check(rack.visible and rack.cards.is_empty() and "调和" in entry.feedback.text and not "18" in entry.feedback.text,"empty stock explains the available field action instead of the seal")
	entry.close()
	entry.queue_free()
	var bench=load("res://scenes/workbench_ui.tscn").instantiate()
	root.add_child(bench)
	bench.setup(village,p)
	p.save.set_value("quality_skills","stock",{})
	bench.open()
	await process_frame
	await process_frame
	var rows=bench.material_rows
	check(has_arrow(bench,rows.dew.button),"first brew on regular panel")
	var before=p.snapshot()
	click(rows.fire_powder.button)
	check(not is_instance_valid(bench.marker) and "fire_powder" in bench.selected_materials,"other choice removes hint")
	click(bench.get_node("%Clear"))
	check(has_arrow(bench,rows.dew.button),"reset")
	click(rows.mist_moss.button)
	check(has_arrow(bench,rows.dew.button) and "露水" in bench.feedback.text,"reverse order")
	tap(KEY_H)
	click(rows.dew.button)
	check(not is_instance_valid(bench.marker) and bench.selected_skill=="sk_mist_flask","hide and continue")
	tap(KEY_H)
	check(has_arrow(bench,bench.get_node("%Brew")) and "必成" in bench.feedback.text and "失手" not in bench.feedback.text,"ready and clear")
	check(p.snapshot()==before,"hints and trials consume nothing")
	bench.close()
	village.cleared=true
	p.record_crafted_skill("sk_mist_flask")
	p.save.set_value("story_workbench","progress",{"facts":{"c01_cleared":true}})
	bench.open()
	await process_frame
	await process_frame
	check(bench.guide_toggle.visible and not is_instance_valid(bench.marker),"second brew independently")
	check("闪电瓶" in bench.feedback.text and "露水" in bench.feedback.text and "火粉" in bench.feedback.text,"second recipe in plain sight")
	for name in ["露水","火粉"]:
		for row in rows.values():
			if row.button.tooltip_text.begins_with(name+" "):
				click(row.button)
				break
	check(not is_instance_valid(bench.marker) and bench.selected_skill=="sk_thunder_salt" and not bench.get_node("%Brew").disabled,"two labels suffice")
	click(bench.get_node("%Brew"))
	check(bench.stage=="pour" and not bench.guide_toggle.visible,"brew without H")
	bench.audio.stop()
	await create_timer(.25).timeout
	bench.queue_free()
	village.queue_free()
	await process_frame
	await process_frame
	print("GUIDANCE215 checks=",checks," failures=",failures)
	quit(1 if failures else 0)

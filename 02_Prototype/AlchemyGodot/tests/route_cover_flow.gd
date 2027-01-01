extends SceneTree
## Isolated progress fixtures, live quest plan and real gate. Optional HD_FRAMES.
const QUEST := preload("res://scripts/story_workbench/quest_runtime.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const PLAN := preload("res://stories/town_quest_plan.tres")
const VILLAGE := "res://scenes/levels/village_greyford.tscn"
var captures := ""
var town
var menu
var checks := 0
var failed := 0
var distinct := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(label)


func _show(tag: String, id: StringName, cover: String, task := "") -> void:
	var before: Dictionary = town.profile_store.snapshot()
	town.town_candidate = town.town_fog_gate_handle
	town._activate_town_candidate()
	_check(menu.visible and menu.level_buttons.has(id), "gate offers " + tag)
	if not menu.level_buttons.has(id):
		menu.close()
		return
	if not task.is_empty():
		_check(menu._mission.get("id") == task, tag + " expects " + task)
	var btn: Button = menu.level_buttons[id]
	btn.grab_focus()
	btn.pressed.emit()
	await process_frame
	await process_frame
	var tex: Texture2D = menu.preview.texture
	var expected := "res://art/hd2d/regions/previews/" + cover + ".png"
	_check(menu.selected_level == id and not menu.skill_page.visible, tag + " destination selected")
	_check(tex != null and tex.resource_path == expected, tag + " main cover")
	if tex:
		distinct[tex.resource_path] = true
		_check(tex.get_size() == Vector2(925,363) and menu.preview.size == tex.get_size(), tag + " full cover")
		_check(menu._picture(menu.catalog.find_level(id)) == tex, tag + " same thumbnail source")
	print("ROUTE ",tag," task=",menu._mission.get("id")," level=",id," badge=",menu._badge(id),
		" title=",menu.destination_title.text," preview=",tex.resource_path.get_file() if tex else "nil",
		" entries=",menu.level_buttons.size())
	match task:
		"spring_report": _check(menu.destination_description.source == menu._mission.description, "spring report keeps the actual village objective")
		"road_retry": _check("一处事件" in menu.destination_description.source, "one event for the new sample")
		"hunt_trade_road_02": _check("两个区域" in menu.destination_description.source, "two regions to track the boss")
	if not captures.is_empty():
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(captures.path_join(tag+".png"))==OK,"save "+tag)
	menu.close()
	_check(town.profile_store.snapshot() == before, tag + " selection only")
	await process_frame


func _run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		captures = OS.get_environment("HD_FRAMES")
		if not captures.is_empty() and (not captures.is_absolute_path() or DirAccess.make_dir_recursive_absolute(captures) != OK):
			quit(2)
			return
	root.get_node("TrialGuide").set_process(false)
	root.get_node("RunConfig").reset()
	town = load(VILLAGE).instantiate()
	town.save_path = "user://cover_matrix_%d.cfg" % OS.get_process_id()
	town.save.set_value("trial","starter","sk_soul_needle")
	var plan := QUEST.new()
	plan.setup(PLAN,town.save)
	plan.refresh()
	_check(plan.complete_avg_step("V01") and plan.complete_avg_step("V02"),"unlock gate")
	root.add_child(town)
	current_scene = town
	town.set_physics_process(false)
	town.player.set_physics_process(false)
	menu = town.entry_select_ui
	await process_frame
	var q = town.story_quest
	var save: ConfigFile = town.save
	await _show("01-herbs",&"greyford_01","greyford_01","town_c01_gate")
	save.set_value("trial","foraged",true)
	save.set_value("trial","seal",true)
	await _show("02-pursuit",&"greyford_01","greyford_01_manor_pursuit","town_c01_gate")
	save.set_value("trial","retry",true)
	await _show("03-rematch",&"greyford_01","greyford_01_manor_pursuit","town_c01_gate")
	save.set_value("trial","retry",false)
	save.set_value("trial","spring","spark")
	await _show("04-report",&"greyford_01","greyford_01_mist_spring","spring_report")
	# Probe the alternate path where the optional sample was skipped.
	save.erase_section_key("trial","spring")
	q.set_fact("c01_cleared")
	q.refresh()
	_check(q.complete_avg_step("V03") and q.complete_avg_step("V04","skip"),"patrol prerequisites")
	var taught: Dictionary = FORGE.brew(town.profile_store,FORGE.TEACH_SKILL,0,1)
	_check(taught.get("learned",false),"use V04 materials to learn fireball before patrol")
	await _show("05-rescue",&"patrol_c02","patrol_c02","town_c02_gate")
	await _show("06-spring",&"greyford_01","greyford_01_mist_spring")
	save.set_value("trial","spring","spark")
	save.set_value("trial","reported",true)
	await _show("07-root",&"greyford_01","greyford_01_white_root_test")
	q.set_fact("c02_cleared")
	q.refresh()
	_check(q.complete_avg_step("V05","skip"),"old road prerequisites")
	await _show("08-revisit",&"patrol_c02","patrol_c02")
	await _show("09-stone",&"trade_road_02","trade_road_02_stone_sample","road_lead")
	save.set_value("trial","road_sample",true)
	save.set_value("trial","road_report",true)
	save.set_value("trial","road_retry",true)
	await _show("10-road-retry",&"trade_road_02","trade_road_02_stone_sample","road_retry")
	save.set_value("trial","road_retry",false)
	await _show("11-tracking",&"trade_road_02","trade_road_02_boss_tracking","hunt_trade_road_02")
	save.set_value("trial","clear_trade_road_02",true)
	for id in ["manor_03","pilgrimage_04","capital_05"]:
		await _show(id,StringName(id),id,"hunt_"+id)
		save.set_value("trial","clear_"+id,true)
	await _show("15-wilds",&"greyford_wilds","greyford_wilds","free_roam")
	_check(distinct.size()==11,"nine additions and two preserved covers")
	unload_current_scene()
	await process_frame
	print("ROUTE_COVERS distinct=",distinct.size()," checks=",checks," failures=",failed)
	quit(int(failed != 0))

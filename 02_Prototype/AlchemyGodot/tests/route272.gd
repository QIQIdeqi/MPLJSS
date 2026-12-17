extends SceneTree
func _initialize():
	run.call_deferred()
func shot(tag):
	await create_timer(1.8).timeout
	root.get_texture().get_image().save_png("user://"+tag+".png")
func run():
	if not OS.get_user_data_dir().contains("Trial272/v02-qa-render"):
		quit(5)
		return
	var f=load("res://scenes/levels/village_greyford.tscn").instantiate()
	root.add_child(f)
	current_scene=f
	await create_timer(1).timeout
	f.save.erase_section("quality_run")
	print("START ",f._town_task_definition())
	var sel=f.entry_select_ui
	for id in ["road_lead","spring_report","spring","done"]:
		if id=="spring_report": f.save.set_value("trial","reported",false)
		if id=="spring": f.save.erase_section_key("trial","spring")
		if id=="done":
			f.save.set_value("trial","spring","pure")
			f.save.set_value("trial","reported",true)
			f.save.set_value("trial","road_visited",true)
		var task=f._town_task_definition()
		print("TASK ",id," ",task," ",f.town_task_target())
		if task.get("id","done")!=id: push_error("Wrong task "+id)
		await shot(id)
		if id in ["spring","road_lead"]:
			sel.open()
			sel.select_level(&"trade_road_02" if id=="road_lead" else &"greyford_01")
			print("SELECT ",sel.destination_title.text," ",sel.feedback.text)
			await shot(id+"Gate")
			sel._show_skills(true)
			await shot(id+"Skills")
			sel.hide()
	print("DONE")
	quit()

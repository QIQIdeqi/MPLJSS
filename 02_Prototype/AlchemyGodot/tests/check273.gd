extends SceneTree
func _initialize():
	run.call_deferred()
func shot(tag):
	await create_timer(.55).timeout
	if DisplayServer.get_name()!="headless":
		root.get_texture().get_image().save_png("user://"+tag+".png")
func run():
	if not OS.get_user_data_dir().contains("Trial273/v02-qa-final"):
		quit(5)
		return
	var f=load("res://scenes/levels/village_greyford.tscn").instantiate()
	root.add_child(f)
	current_scene=f
	await create_timer(1).timeout
	if f.save.has_section("quality_run"): f.save.erase_section("quality_run")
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
		if task.get("id","done")!=("road_lead" if id=="done" else id): push_error("Wrong task "+id)
		await shot(id)
		if id in ["spring","road_lead"]:
			sel.open()
			if sel.selected_level!=(&"trade_road_02" if id=="road_lead" else &"greyford_01"): push_error("auto selection")
			print("SELECT ",sel.destination_title.text," ",sel.feedback.text)
			await shot(id+"Gate")
			sel._show_skills(true)
			await shot(id+"Skills")
			sel.hide()

	f.save.erase_section_key("trial","road_visited")
	f.save.erase_section_key("trial","spring")
	f.save.set_value("trial","reported",false)
	if f.save.save(f.save_path)!=OK: push_error("fixture save")
	sel.open()
	sel.confirm_button.pressed.emit()
	await shot("rack")
	sel.confirm_button.pressed.emit()
	await create_timer(2).timeout
	f=current_scene
	print("FIELD ",f.level_id)
	var g=f.quality_gathering
	print("ROUTE ",g.route.text)
	await walk(f,g.sites[0].position,50)
	await shot("near")
	print("NEAR ",g.route.text)
	tap(KEY_F)
	await shot("check")
	var pg=f.get_node("Interface/NovicePage")
	pg.book.get_node("Water0").pressed.emit()
	await create_timer(.8).timeout
	tap(KEY_ENTER)
	await create_timer(.8).timeout
	print("SAMPLE ",g.route.text)
	tap(KEY_R)
	await shot("home")
	f.get_node("Interface/NovicePage").book.get_node("GoHome").pressed.emit()
	await create_timer(2).timeout
	f=current_scene
	print("RETURN ",f.level_id," ",f._town_task_definition())
	if f._town_task_definition().get("id")!="spring_report":push_error("return")
	var npc=f.story_npcs.rows["npc_villager_01"]
	await walk(f,npc.position,36)
	for k in 12:
		if not f._water_due():break
		tap(KEY_F)
		await create_timer(.68).timeout
	print("REPORT ",f._town_task_definition())
	await journal(f,"journal")
	if f._town_task_definition().get("id")!="road_lead":push_error("report")
	await walk(f,f.GATE,24)
	tap(KEY_F)
	await create_timer(.65).timeout
	sel=f.entry_select_ui
	print("ROAD ",sel.visible,sel.selected_level)
	sel.confirm_button.pressed.emit()
	await shot("rack")
	sel.confirm_button.pressed.emit()
	await create_timer(2).timeout
	f=current_scene
	print("ROAD FIELD ",f.level_id)
	if f.level_id!=&"trade_road_02":push_error("old road")
	g=f.quality_gathering
	print("TRADE ",g.route.text)
	if g.stone_collected([{},{"harvested":true}]) or not g.stone_collected([{"harvested":true},{}]):push_error("wrong landmark")
	if not g.road or not g.mix_available() or g.has_spring(): push_error("road state")
	await shot("road_start")
	tap(KEY_Q)
	await shot("first_mix")
	f.get_node("Interface/NovicePage").book.get_node("Mix0").pressed.emit()
	await create_timer(.6).timeout
	tap(KEY_ENTER)
	await create_timer(.55).timeout
	if g.mix_available(): push_error("unearned mix")
	await walk(f,g.sites[0].position,50)
	await shot("stone")
	print("STONE ",g.route.text)
	tap(KEY_F)
	await create_timer(.65).timeout
	if not g.mix_available():push_error("sample")
	tap(KEY_Q)
	await shot("second_mix")
	var page=f.get_node("Interface/NovicePage")
	var option=g.mix_options().find("sk_mist_flask")
	page.book.get_node("Mix"+str(option)).pressed.emit()
	await shot("matched")
	tap(KEY_ENTER)
	await create_timer(.6).timeout
	print("ACTIVE ",f.quality_battle.active," ",g.route.text)
	if g.mix_available() or f.quality_battle.active.size()!=2: push_error("cap")
	for i in 360:
		if f.quality_battle.pair_hits>0:break
		move(Vector2.RIGHT.rotated(i*0.11))
		await process_frame
	move(Vector2.ZERO)
	print("LIVE ",f.quality_battle.report_lines())
	await shot("pairs")
	await journal(f,"field_journal")
	if f.locate_road_gate(f.player.position): push_error("early gate")
	# Independent fixture for the two-location threshold, never used by the five MCP runs.
	f.boss_gate_progress.completed[Vector2i(8,8)]=true
	if f.locate_road_gate(f.player.position): push_error("one event on first visit")
	f.save.set_value("trial","road_retry",true)
	if f.road_goal()!=1:push_error("shortcut missing")
	f.save.erase_section_key("trial","road_retry")
	f.boss_gate_progress.completed[Vector2i(9,8)]=true
	if not f.locate_road_gate(f.player.position) or not f.portal_ready: push_error("no sample gate")
	if f.locate_road_gate(f.player.position):push_error("duplicate gate")
	var restored=f.GATE_PROGRESS.new()
	restored.restore(f.boss_gate_progress.snapshot())
	if not restored.gate_position.is_finite(): push_error("lost gate")
	if f.road_entry_health()<f.hp or f.road_entry_health()<f.max_health()*.65:push_error("entry hp")
	tap(KEY_R)
	await shot("leave")
	f.get_node("Interface/NovicePage").book.get_node("GoHome").pressed.emit()
	await create_timer(2).timeout
	f=current_scene
	print("ROAD END ",f._town_task_definition())
	if not f.save.get_value("trial","road_visited",false):push_error("missing visit")
	if f._town_task_definition().get("id")!="road_report":push_error("missing sample")
	await walk(f,f.story_npcs.rows["npc_villager_01"].position,36)
	for k in 12:
		if not f._road_report_due():break
		tap(KEY_F)
		await create_timer(.68).timeout
	print("AFTER REPORT ",f._town_task_definition())
	if f._town_task_definition().get("id")!="hunt_trade_road_02":push_error("report failed")
	await journal(f,"after")
	f.save.set_value("trial","road_retry",true)
	if f._town_task_definition().id!="road_retry":push_error("missing retry objective")
	f.save.erase_section_key("trial","road_retry")
	var keys=preload("res://scripts/settings/controls.gd")
	var settings=root.get_node("GameSettings")
	var legacy=keys._defaults()
	legacy.erase("journal")
	legacy.alchemy=KEY_J
	var old_keys=settings.read_value("controls","bindings",{})
	settings.write_value("controls","bindings",legacy)
	var mapped=keys._bindings(settings)
	settings.write_value("controls","bindings",old_keys)
	if mapped.alchemy!=KEY_J or mapped.journal==KEY_J:push_error("key collision")
	for area in f.ROUTES:
		if f.expedition_goal().get("level")!=area:push_error("wrong destination "+area)
		f.save.set_value("trial","clear_"+area,true)
	if f.expedition_goal().id!="free_roam":push_error("dead end")
	print("DONE")
	quit()
func journal(f,tag):
	tap(KEY_J)
	await shot(tag)
	if not paused or not f.get_node("QuestJournal").reading: push_error("journal input "+tag)
	tap(KEY_ESCAPE)
	await process_frame
	if paused or f.get_node("QuestJournal").reading: push_error("journal exit "+tag)
func tap(key):
	for b in [true,false]:
		var e=InputEventKey.new()
		e.keycode=key
		e.physical_keycode=key
		e.pressed=b
		root.push_input(e,true)
func move(dir):
	for key in ["move_left","move_right","move_up","move_down"]: Input.action_release(key)
	if abs(dir.x)>0.1: Input.action_press("move_right" if dir.x>0 else "move_left",abs(dir.x))
	if abs(dir.y)>0.1: Input.action_press("move_down" if dir.y>0 else "move_up",abs(dir.y))
func path(f,goal,r):
	var src=f.player.position
	var points=[src]
	var back={src:src}
	for j in 42000:
		if j>=points.size(): break
		var here=points[j]
		if here.distance_to(goal)<r:
			var p=[]
			while here!=src:
				p.push_front(here)
				here=back[here]
			return p
		for step in [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]:
			var at=here+step*16
			if not back.has(at) and f.get_world_2d().direct_space_state.intersect_shape(f._combo_feet_query(at),1).is_empty() and f.get_world_2d().direct_space_state.intersect_shape(f._combo_feet_query((here+at)/2),1).is_empty():
				back[at]=here
				points.append(at)
	return []
func walk(f,goal,r=30):
	var p=path(f,goal,r-6)
	print("PATH ", f.player.position," -> ",goal," ",p.size())
	for j in 1100:
		var here=f.player.position
		while p.size() and here.distance_to(p[0])<8: p.pop_front()
		if not p.size() or here.distance_to(goal)<r: break
		move(here.direction_to(p[0]))
		await process_frame
	move(Vector2.ZERO)
	await create_timer(.4).timeout
	print("AT ", f.player.position," ",f.town_candidate)
func snap(_id): pass

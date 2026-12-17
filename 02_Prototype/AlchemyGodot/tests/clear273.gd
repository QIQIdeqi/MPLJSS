extends SceneTree
func _initialize():
	run.call_deferred()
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
var start_ms=0
var begin_frame=0
func pace():
	var elapsed=Time.get_ticks_msec()-start_ms
	var n=Engine.get_process_frames()-begin_frame
	if n%225==0:print("TRACE ",elapsed," sim ",n/15.0," physics ",Engine.get_physics_frames())
	var wait_ms=n*1000.0/15.0-elapsed
	if wait_ms>0:pass
func run():
	# Scene transitions need real persistence in a fresh sandbox. Migration mode disables it.
	if OS.get_cmdline_user_args().has("--migration-test") or not OS.get_cmdline_user_args().has("--isolated-journey"):
		quit(4)
		return
	print("DIR ",OS.get_user_data_dir())
	var sandbox := OS.get_environment("APPDATA").replace("\\","/").trim_suffix("/").simplify_path()
	if not sandbox.ends_with("/Trial273/v02-qa-clear") or not OS.get_user_data_dir().simplify_path().begins_with(sandbox+"/"):
		quit(4)
		return
	if not DirAccess.get_files_at("user://").is_empty():
		quit(4)
		return
	var menu=load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene=menu
	await create_timer(1).timeout
	start_ms=Time.get_ticks_msec()
	begin_frame=Engine.get_process_frames()
	process_frame.connect(pace)
	print("NEW C ",Time.get_datetime_string_from_system())
	menu.get_node("Actions/Start").pressed.emit()
	await create_timer(1).timeout
	menu.prologue.get_node("Controls/Skip").pressed.emit()
	menu.prologue.get_node("Modal/Confirm/Accept").pressed.emit()
	for i in 900:
		if current_scene!=menu and current_scene: break
		await process_frame
	var f=current_scene
	await create_timer(.8).timeout
	print("SPAWN ", f.player.position," ",f.GATE," ",f.player.movement_bounds)
	for id in [&"V01",&"V02"]:
		if id==&"V01":
			await walk(f,Vector2(341,268),14)
			await walk(f,Vector2(341,227),13)
		else:
			await walk(f,Vector2(341,226),13)
			await walk(f,Vector2(341,272),13)
		await walk(f,f.town_dialogue_at(id).location,45)
		for i in 12:
			if f.town_done(id): break
			tap(KEY_F)
			await create_timer(.6).timeout
		print("TALK ",id," ",f.town_done(id))
	await create_timer(1).timeout
	tap(KEY_1)
	tap(KEY_ENTER)
	await create_timer(.7).timeout
	await walk(f,f.GATE,24)
	tap(KEY_F)
	await create_timer(.6).timeout
	snap("firstGate")
	print("GATE ",f.entry_select_ui.visible)
	if f.entry_select_ui.visible: tap(KEY_ENTER)
	await create_timer(2).timeout
	print("FIELD ",current_scene)
	if current_scene==f:
		push_error("First departure failed: "+f.entry_select_ui.feedback.text)
		quit(5)
		return
	await play()
	move(Vector2.ZERO)
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	await process_frame
	await process_frame
	quit()



func button(n,label):
	if n is Button and label in n.text and n.visible: return n
	for c in n.get_children(true):
		var b=button(c,label)
		if b:return b
	return null
func town(v):
	move(Vector2.ZERO)
	await create_timer(1.1).timeout
	print("HOME ",Engine.get_process_frames()/15.0," ",v.profile_store.quality_skill_stock()," ",v._town_task_definition())
	if v.town_done(&"c01_cleared") and not v.town_done(&"V04"):
		for id in [&"V03",&"V04"]:
			if v.town_done(id):continue
			if id==&"V04":
				await walk(v,Vector2(341,268),14)
				await walk(v,Vector2(341,227),13)
			await walk(v,v.town_dialogue_at(id).location,34)
			for i in 10:
				if v.town_done(id):break
				tap(KEY_F)
				await create_timer(.6).timeout
			print("TALK ",id,v.town_done(id))
	if v.town_done(&"V04"):
		await lab(v)
	if v.cottage.interior_t>0:
		await walk(v,Vector2(341,226),13)
		await walk(v,Vector2(341,272),13)
	if v._bundle_due() or v._water_due():
		var npc=v.story_npcs.rows["npc_villager_01"]
		print("REPORT WALK ",npc.position," ",v.town_task_target())
		await walk(v,npc.position,36)
		for j in 12:
			if not v._bundle_due() and not v._water_due():break
			tap(KEY_F)
			await create_timer(.68).timeout
			if j==1 and not v.save.get_value("trial","seal",false):snap("handoff")
		print("REPORT DONE ",v._town_task_definition()," ",v.save.get_value("trial","seal",false))
		if v._bundle_due() or v._water_due():return
	if not v.town_done(&"V04"):
		await lab(v)
	await walk(v,v.GATE,24)
	tap(KEY_F)
	await create_timer(.5).timeout
	var sel=v.entry_select_ui
	if sel.visible:
		if is_instance_valid(sel.novice) and sel.novice.visible:
			for i in 3:
				snap("pack"+str(i))
				var equip=sel.novice.book.get_node_or_null("Equip")
				if not equip:break
				print("EQUIP ",equip.text)
				equip.pressed.emit()
				await create_timer(.6).timeout
			print("PACK ",v.profile_store.quality_loadout())
			tap(KEY_ENTER)
			await create_timer(1.2).timeout
			return
		sel.confirm_button.pressed.emit()
		await create_timer(.8).timeout
		if not is_instance_valid(sel): return
		var rack=sel.skill_page
		for id in rack.cards:
			if id in ["sk_thunder_salt","sk_fire_oil","sk_mist_flask"] and rack.cards[id].is_visible_in_tree() and not rack.cards[id].disabled and id not in rack.draft:
				rack.cards[id].pressed.emit()
				await create_timer(.6).timeout
				break
		print("DRAFT ",rack.draft)
		print("PACK ",v.profile_store.quality_loadout())
		sel.confirm_button.pressed.emit()
		await create_timer(1.2).timeout
func snap(id):
	if DisplayServer.get_name()!="headless":
		root.get_texture().get_image().save_png("user://"+id+".png")
func play():
	var visit=0
	var end_frame=begin_frame+6900
	var captured=false
	var next=0
	var last=Vector2.ZERO
	var angle=0.2
	var cooldown=0
	var stall=0
	while Engine.get_process_frames()<end_frame:
		await process_frame
		var n=Engine.get_process_frames()
		var f=current_scene
		if not is_instance_valid(f): continue
		if visit>120: break
		if f.combat and not captured and f.quality_battle and f.quality_battle.seal>0 and f.stage_is_boss and f.boss and f.boss.locked:
			snap("before_hit")
		if f.combat and not captured and f.quality_battle and f.quality_battle.spring=="clear" and f.quality_battle.seal<33.9 and visit==1:
			await create_timer(.17).timeout
			snap("shield")
			captured=true
		if not f.combat:
			visit+=1
			await town(f)
			if f==current_scene:
				print("BLOCK TOWN ",visit)
				tap(KEY_ESCAPE)
				await create_timer(1).timeout
			continue
		if n>next:
			snap("tick"+str(n))
			print("TICK ",n/15.0," ",f.level_id," ",f.player.position," hp ",f.hp," level ",f.level," kills ",f.kills," paused ",paused)
			next=n+450
		var p=f.quality_rune_panel
		if paused:
			if f.get_node_or_null("Interface/NovicePage"):
				move(Vector2.ZERO)
				await create_timer(.7).timeout
				print("CHOICE ",n/15.0," ",visit," lv ",f.level)
				var pg=f.get_node_or_null("Interface/NovicePage")
				if not pg:continue
				print("PAGE ",pg.mode)
				if pg.book.has_node("Water0"):
					snap("spring")
					pg.book.get_node("Water"+str((visit-1)%3 if not pg.book.get_node("Water2").disabled else 0)).pressed.emit()
					await create_timer(.8).timeout
					snap("result")
					tap(KEY_ENTER)
				elif pg.mode=="inspect":
					for c in pg.book.get_children():
						if c.get_meta("sample","")=="dew" and c.is_visible_in_tree():
							c.pressed.emit()
							break
				elif pg.mode=="harvest":
					pg.book.get_node("GoHome").pressed.emit()
				elif pg.mode=="mix":
					var oil=button(pg,"迷雾瓶" if "sk_soul_needle" in f.quality_battle.active else "魂针")
					if oil and oil.is_visible_in_tree():oil.pressed.emit()
					else:tap(KEY_ENTER)
				else:tap(KEY_ESCAPE)
				await create_timer(1.8).timeout
				continue
			if p.visible and not p.finishing and not p.cards.is_empty() and n%12==0:
				if p.selected=="":
					tap(KEY_1)
				elif p.select_host.is_empty():tap(KEY_RIGHT)
				else:
					print("RUNE ",n/15.0," ",p.selected," ",p.select_host)
					tap(KEY_ENTER)
			stall+=1
			if stall>300:
				print("BLOCK PAUSE ",p.visible,p.cards)
				break
			continue
		stall=0
		if n%2: continue
		var here=f.player.position
		if f.ended:
			Input.action_release("dodge")
			if f.stage_is_boss and (not f.victory_return_gate or n%15==0) and is_instance_valid(f.boss) and f.boss.entry.has("hp"):print("END ",n/15.0," hp ",f.hp," boss% ",snappedf(100.0*f.boss.entry.hp/f.boss.max_hp,.1))
			if f.victory_return_gate:
				if f.battle_summary and f.battle_summary.visible:
					var dep=button(f.battle_summary,"返回村庄")
					if dep: dep.pressed.emit()
				elif here.distance_to(f.portal_position)<48:
					move(Vector2.ZERO)
					tap(KEY_F)
				else:
					await walk(f,f.portal_position,46)
			else:
				move(Vector2.ZERO)
				tap(KEY_F)
			continue
		if f.portal_dialog.visible:
			move(Vector2.ZERO)
			if visit==0:
				var home=button(f.portal_dialog,"带药回村")
				if home:home.pressed.emit()
				else:
					print("MISSING RETURN")
					break
			else:
				if f.gate_brew_button and f.gate_brew_button.visible:
					var before=f.hp
					f.gate_brew_button.pressed.emit()
					await create_timer(.6).timeout
					var book=f.get_node("Interface/NovicePage").book
					var kind="Dew" if before<60 or f.save.get_value("trial","retry",false) else "Boil"
					book.get_node(kind).pressed.emit()
					await create_timer(.55).timeout
					print("BREW PASS ",kind," ",before," -> ",f.hp," ",f.portal_dialog.visible)
					if f.gate_brew_button.visible or not f.portal_dialog.visible or f.quality_battle.gate_brew.is_empty():quit(12);return
				print("BOSS ",n/15.0," ",f.level," ",f.hp)
				f.portal_dialog.get_ok_button().pressed.emit()
			await create_timer(1).timeout
			continue
		if here.distance_to(last)<5: angle+=1.4
		last=here
		var dir=Vector2.RIGHT.rotated(angle+sin(n/50.0)*0.5)
		if f.stage_is_boss:
			var boss=f.boss
			if not is_instance_valid(boss) or not is_instance_valid(boss.body) or not boss.entry.has("hp"):continue
			var rel=here-boss.body.position
			var tangent=rel.normalized().rotated(PI/2 if visit%2 else -PI/2)
			dir=(tangent+rel.normalized()*clamp((185-rel.length())/100.0,-1,1)).normalized()
			if here.distance_to(Vector2(640,380))>240:dir=(dir+here.direction_to(Vector2(640,380))*1.2).normalized()
			if boss.locked:
				var side=boss.aim.orthogonal()
				if here.distance_to(Vector2(640,380))>150 and side.dot(here.direction_to(Vector2(640,380)))<0:side=-side
				dir=side
			var danger=boss.locked and rel.length()<290 and rel.normalized().dot(boss.aim)>.83
			for shot in boss.shots:
				if shot.point.distance_to(here)<58 and shot.point.direction_to(here).dot(shot.direction)>.72:danger=true
			if danger:Input.action_press("dodge")
			else:Input.action_release("dodge")
			if n%15==0:print("DUEL ",n/15.0," hp ",f.hp," boss% ",snappedf(100.0*boss.entry.hp/boss.max_hp,.1))
		elif f.quality_gathering.has_spring() and f.quality_gathering.sites[0].has("position"):
			var spring=f.quality_gathering.sites[0].position
			if here.distance_to(spring)<45:
				move(Vector2.ZERO)
				tap(KEY_F)
				continue
			dir=here.direction_to(spring)
		elif f.portal_ready and not (f.quality_gathering and f.quality_gathering.mix_available() and (f.quality_gathering.errand or f.quality_gathering.revisit)):
			if here.distance_to(f.portal_position)<48:
				tap(KEY_F)
				continue
			dir=here.direction_to(f.portal_position)
		else:
			var g=f.quality_gathering
			if (g.errand or g.revisit) and g.mix_available() and (not g.first_trip or g.sites[1].get("harvested",false)) and n%12==0:
				move(Vector2.ZERO)
				tap(KEY_Q)
				await create_timer(.7).timeout
				var pg=f.get_node_or_null("Interface/NovicePage")
				if pg and pg.mode=="mix":
					if visit==0:snap("wild")
					var oil=button(pg,"迷雾瓶" if "sk_soul_needle" in f.quality_battle.active else "魂针")
					if oil and oil.is_visible_in_tree():oil.pressed.emit()
					else:tap(KEY_ENTER)
					await create_timer(.65).timeout
					tap(KEY_ENTER)
					await create_timer(.6).timeout
					print("MIX ",n/15.0," ",f.level," ",f.quality_battle.active," ",f.quality_battle.field_mix)
				continue

			if not g.first_trip or (g.sites and g.sites[-1].get("harvested",false)):
				dir=Vector2.RIGHT.rotated(n*.008+angle)
				var event=f.world_events
				if not g.errand and event and not event.offer_caption().is_empty():
					if here.distance_to(event.navigation_target())<=60:
						if n%6==0: tap(KEY_F)
					else:dir=here.direction_to(event.navigation_target())
			for site in f.quality_gathering.sites:
				if site.has("position") and not site.get("harvested",false):
					dir=here.direction_to(site.position)
					if g.first_trip and site==g.sites[1] and not g._clear_vein() and here.distance_to(site.position)<400:
						dir=here.direction_to(site.position+Vector2.RIGHT.rotated(n*.055)*185)
					elif here.distance_to(site.position)<48:
						tap(KEY_F)
						print("PICK ",n/15.0," ",f.run_manager.ledger.materials)
					break
		move(dir)
	print("COMPLETE ",Time.get_ticks_msec()-start_ms," sim ",(Engine.get_process_frames()-begin_frame)/15.0," frame_time ",Engine.get_process_frames()/15.0," visits ",visit)




func lab(v):
	for main in (([] if v.profile_store.has_crafted_skill("sk_thunder_salt") and not v.workbench_ui.visible else ["salt"]) if v.town_done(&"V04") else (["mist_moss"] if not v.profile_store.has_crafted_skill("sk_mist_flask") else [])):
		if main=="mist_moss" and not (v.profile_store.material_count("dew") and v.profile_store.material_count(main)):continue
		if main=="fire_powder" and v.profile_store.quality_skill_stock().has("sk_fire_oil"):continue
		if main=="fire_powder" and not (v.profile_store.material_count("nitrate_frost") and v.profile_store.material_count(main)>=2):continue
		if not v.workbench_ui.visible:tap(KEY_Q)
		await create_timer(.7).timeout
		var ui=v.workbench_ui
		if ui.visible and is_instance_valid(ui.lesson) and ui.lesson.visible:
			for trial in 3:
				if not ui.visible or not ui.lesson.visible:break
				snap("bench")
				print("LESSON ",ui.lesson.recipe)
				for i in 3:
					tap(KEY_ENTER)
					await create_timer(.65).timeout
				for i in 13:
					print("WORK ",ui.stage)
					if ui.stage=="idle":break
					if ui.stage=="receipt":
						snap("receipt")
						print("RECEIPT ",ui.selected_skill," learned ",ui.receipt.learned," oil ",ui.followup.is_visible_in_tree())
						if ui.followup.is_visible_in_tree() and not ui.followup.disabled:
							print("OIL FOLLOWUP ",Engine.get_process_frames()/15.0)
							ui.followup.pressed.emit()
						else:tap(KEY_ENTER)
						await create_timer(.7).timeout
						break
					tap(KEY_SPACE)
					await create_timer(.75).timeout
			if ui.visible:tap(KEY_ESCAPE)
			await create_timer(.45).timeout
			print("AFTER BREW ",v.profile_store.quality_skill_stock())
		elif ui.visible:
			tap(KEY_ESCAPE)
			await create_timer(.5).timeout

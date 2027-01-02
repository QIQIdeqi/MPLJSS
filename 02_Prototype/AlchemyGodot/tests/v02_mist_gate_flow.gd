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
func run():
	print("DIR ",OS.get_user_data_dir())
	var sandbox=OS.get_environment("ALCHEMY_QA_HOME").replace("\\", "/").simplify_path()
	if not sandbox.is_absolute_path() or not sandbox.get_file().begins_with("v02-qa-") or not OS.get_user_data_dir().simplify_path().begins_with(sandbox+"/"):
		push_error("Use a fresh v02-qa-* directory for APPDATA, LOCALAPPDATA and ALCHEMY_QA_HOME.")
		quit(4)
		return
	var menu=load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene=menu
	await create_timer(1).timeout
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
	print("GATE ",f.entry_select_ui.visible)
	if not f.entry_select_ui.visible or not f.entry_select_ui.novice.visible or f.entry_select_ui.level_buttons.size()!=1:
		push_error("Expected one destination"); quit(3); return
	snap("depart")
	tap(KEY_ENTER)
	await create_timer(2).timeout
	print("FIELD ",current_scene)
	var awarded:=false
	for i in 4800:
		await process_frame
		f=current_scene
		if not f.combat: break
		var page=f.get_node_or_null("Interface/NovicePage")
		if page:
			move(Vector2.ZERO)
			await create_timer(.55).timeout
			if f.portal_ready or not paused:
				push_error("Harvest should pause separately"); quit(3); return
			if page.mode=="inspect":
				snap("inspect")
				for child in page.book.get_children():
					if child.has_meta("sample") and child.get_meta("sample")!="dew":
						child.pressed.emit()
						break
				if not f.quality_gathering.first_trip:
					push_error("Wrong sample advanced"); quit(3); return
				await create_timer(.55).timeout
				snap("wrong")
				for child in page.book.get_children():
					if child.has_meta("sample") and child.get_meta("sample")=="dew":
						child.pressed.emit()
						break
				await create_timer(.6).timeout
			snap("herbs")
			tap(KEY_ESCAPE)
			await create_timer(.5).timeout
			if paused or f.portal_ready:
				push_error("Failed to continue exploring"); quit(3); return
			tap(KEY_R)
			await create_timer(.4).timeout
			if not paused or not f.get_node_or_null("Interface/NovicePage"):
				push_error("Return shortcut did not reopen"); quit(3); return
			tap(KEY_LEFT)
			tap(KEY_ENTER)
			await create_timer(1.8).timeout
			print("RETURN ",current_scene)
			break
		if paused:
			var p=f.quality_rune_panel
			if p.visible and not p.finishing and p.cards.size()>0:
				await create_timer(.7).timeout
				snap("runes1")
				tap(KEY_1)
				await create_timer(.6).timeout
				snap("runes2")
				tap(KEY_RIGHT)
				tap(KEY_ENTER)
				awarded=true
			continue
		var dir=Vector2.RIGHT.rotated(sin(i*.025))
		var g=f.quality_gathering
		if i%150==0: print("QUEST ",i/30.0," ",g.route.text," ",f.player.position," ward=",g.ward)
		if g.sites[1].get("harvested",false) and g.can_open_mix() and f.quality_battle.field_mix.is_empty() and g.mix_available():
			move(Vector2.ZERO)
			tap(KEY_Q)
			await create_timer(.7).timeout
			snap("mix")
			tap(KEY_ENTER)
			await create_timer(.5).timeout
			snap("mixed")
			tap(KEY_ENTER)
			await create_timer(.5).timeout
			print("MIX ",f.quality_battle.active)
			continue
		for site in g.sites:
			if site.has("position") and not site.get("harvested",false):
				dir=f.player.position.direction_to(site.position)
				if site==g.sites[1] and not g._clear_vein() and f.player.position.distance_to(site.position)<400:
					dir=f.player.position.direction_to(site.position+Vector2.RIGHT.rotated(i*.028)*190)
					if i%150==0: snap("ward")
				elif f.player.position.distance_to(site.position)<50: tap(KEY_F)
				break
		move(dir)
	if not current_scene.combat:
		tap(KEY_Q)
		await create_timer(.65).timeout
		for i in 3:
			var w=current_scene.workbench_ui
			if not w.visible or not w.lesson.visible or w.lesson.step!=i:
				push_error("Recipe step mismatch"); quit(3); return
			if i==2 and (not w.forecast.teaching or w.forecast.rate!=100):
				push_error("First bottle should be guaranteed"); quit(3); return
			snap("brew"+str(i))
			print("BREW ",current_scene.workbench_ui.selected_materials)
			tap(KEY_ENTER)
			await create_timer(.58).timeout
		for i in 5:
			snap("pot"+str(i))
			print("STAGE ",current_scene.workbench_ui.stage)
			tap(KEY_ESCAPE if current_scene.workbench_ui.stage=="play" else KEY_SPACE)
			await create_timer(1.0).timeout
		tap(KEY_ENTER)
		await create_timer(.8).timeout
		print("STOCK ",current_scene.profile_store.quality_skill_stock()," AWARD ",awarded)
		snap("again")
		tap(KEY_F)
		await create_timer(.6).timeout
		snap("second")
		tap(KEY_ENTER)
		await create_timer(.6).timeout
		snap("equipped")
		print("EQUIPPED ",current_scene.entry_select_ui.skill_page.draft)
		if not current_scene.entry_select_ui.skill_page.draft.has("sk_mist_flask") :
			push_error("Loadout or rune tutorial not persisted"); quit(3); return
		current_scene.entry_select_ui.novice.book.get_node("Depart").pressed.emit()
		await create_timer(2).timeout
		f=current_scene
		if not f.combat or f.quality_gathering.first_trip or not f.quality_battle.field_mix.is_empty():
			push_error("Repeated errand or sample leaked"); quit(3); return
		snap("hunt")
		tap(KEY_Q)
		await create_timer(.6).timeout
		tap(KEY_ENTER)
		await create_timer(.5).timeout
		tap(KEY_ENTER)
		await create_timer(.6).timeout
		print("SECOND ",f.quality_battle.active," ",f.quality_gathering.route.text)
		var samples=f.quality_battle.field_mix.duplicate()
		var stock=f.profile_store.quality_skill_stock().duplicate()
		tap(KEY_Q)
		await create_timer(.4).timeout
		tap(KEY_ENTER)
		await create_timer(.5).timeout
		if f.quality_battle.field_mix!=samples or paused:
			push_error("Early repeat mixed");quit(8);return
		for tick in 5500:
			await process_frame
			if f.ended: break
			if paused:
				var rune=f.quality_rune_panel
				if rune.visible and not rune.finishing and not rune.cards.is_empty() and tick%15==0:
					if rune.selected=="":tap(KEY_1)
					elif rune.select_host.is_empty():tap(KEY_RIGHT)
					else:tap(KEY_ENTER)
				continue
			if f.level>=3: break
			var here=f.player.position
			var event=f.world_events
			if event and not event.offer_caption().is_empty():
				if here.distance_to(event.navigation_target())<=60:
					print("EVENT ",f.quality_gathering.route.text)
					tap(KEY_F)
				else: move(here.direction_to(event.navigation_target()))
			else:
				move(Vector2.RIGHT.rotated(sin(tick*.021)*1.5+tick*.004))
		move(Vector2.ZERO)
		print("MIX2 AT ",f.level," ",f.run_time)
		tap(KEY_Q)
		await create_timer(.7).timeout
		tap(KEY_RIGHT)
		tap(KEY_ENTER)
		await create_timer(.5).timeout
		tap(KEY_ENTER)
		await create_timer(.7).timeout
		print("FIELD ACTIVE ",f.quality_battle.active)
		if f.quality_battle.field_mix.size()!=2 or f.profile_store.quality_skill_stock()!=stock:
			push_error("Failed free second mix");quit(7);return
		print("MIX LIMIT & STOCK PASS")
		print("NO B USED")
		for delay in 420:
			await process_frame
			if f.portal_ready: break
			if paused and delay%12==0:
				var panel=f.quality_rune_panel
				if panel.visible and not panel.finishing and not panel.cards.is_empty():
					if panel.selected=="":tap(KEY_1)
					elif panel.select_host.is_empty():tap(KEY_RIGHT)
					else:tap(KEY_ENTER)
		await create_timer(1.25).timeout
		if not f.portal_ready or f.quality_battle.field_mix.size()!=2:
			push_error("Hunt not ready"); quit(3); return
		snap("track")
		if f.portal_dialog.visible or f.stage_is_boss: quit(9);return
		for step in 480:
			await process_frame
			if paused:
				var choice=f.quality_rune_panel
				if choice.visible and not choice.finishing and not choice.cards.is_empty() and step%12==0:
					if choice.selected=="":tap(KEY_1)
					elif choice.select_host.is_empty():tap(KEY_RIGHT)
					else:tap(KEY_ENTER)
				continue
			if f.can_interact_with_boss_gate() and f.player.position.distance_to(f.portal_position)<42: break
			move(f.player.position.direction_to(f.portal_position))
		move(Vector2.ZERO)
		print("Arrived ",f.player.position," ",f.portal_position," ",paused," ",f.can_interact_with_boss_gate())
		tap(KEY_F)
		await create_timer(1.8).timeout
		if not f.portal_dialog.visible: push_error("No F");quit(10);return
		snap("confirm")
		f.gate_brew_button.pressed.emit()
		await create_timer(.75).timeout
		snap("gatebrew")
		f.get_node("Interface/NovicePage").book.get_node("Boil").pressed.emit()
		await create_timer(.65).timeout
		if not f.portal_dialog.visible or f.gate_brew_button.visible:quit(14);return
		snap("boiled")
		tap(KEY_ESCAPE)
		await create_timer(.5).timeout
		if f.portal_dialog.visible or not f.portal_ready or f.stage_is_boss: quit(11);return
		print("ONBOARDING PASS")
	else:
		push_error("Did not return to village"); quit(3); return
	print("DONE")
	quit()
func snap(id):
	if DisplayServer.get_name()!="headless":
		root.get_texture().get_image().save_png("user://"+id+".png")

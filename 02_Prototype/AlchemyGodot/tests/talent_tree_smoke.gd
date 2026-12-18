extends SceneTree

const SERVICE := preload("res://scripts/talents/talent_service.gd")
const CHART := preload("res://data/talents/star_chart.gd")
const PANEL := preload("res://scenes/talent_tree_ui.tscn")
var failed := 0
var checked := 0

func _initialize() -> void:
	run.call_deferred()

func expect(value: bool, why: String) -> void:
	checked += 1
	if not value:
		failed += 1
		printerr("STAR_CHART_FAIL ", why)

func store_with(coins: int) -> ProfileStore:
	var save := ConfigFile.new()
	save.set_value("village","coins",coins)
	var profile := ProfileStore.new()
	profile.setup(save)
	return profile

func run() -> void:
	var profile := store_with(1664)
	var service := SERVICE.new(profile)
	expect(service.migrate_in_village(),"new profile starts star rules")
	expect(service.all_states().size()==69 and CHART.LINKS.size()==78,"approved star graph")
	expect(service.neighbors.root.size()==6,"six exits from root")
	var cost_table := {"c1":10,"c2":12,"c3":10,"c4":50,"c5":38,"c6":46,"c7":119,"c8":140,"c9":151,"c10":283,"w1":10,"w2":10,"w3":12,"w4":38,"w5":40,"w6":56,"w7":120,"w8":145,"w9":158,"w10":244}
	for id: String in cost_table:
		expect(service.cheapest_route(id).cost == cost_table[id],"lowest travel cost " + id)
	var quote := service.cheapest_route("w10")
	expect("c7" in quote.path,"244 gold crosses through reaction recharge")
	expect(service.purchase("w10",0) == SERVICE.STATUS_LOCKED,"unconnected single purchase blocked")
	expect(service.purchase_route("w10",quote) == SERVICE.STATUS_PURCHASED and service.gold()==1420,"route atomic cost")
	expect(service.purchase_route("w10",quote) == SERVICE.STATUS_STALE and service.gold()==1420,"stale path cannot double spend")
	for id: String in CHART.NODES:
		if id == "root" or service.node_info(id).rank > 0: continue
		expect(service.purchase_route(id,service.cheapest_route(id)) == SERVICE.STATUS_PURCHASED,"acquire path " + id)
	expect(service.gold()==318 and service.rank_snapshot().size()==68,"all first ranks cost 1346")
	for id: String in ["c1","c7","w1"]:
		for rank in range(1,CHART.NODES[id].prices.size()):
			expect(service.purchase(id,rank)==SERVICE.STATUS_PURCHASED,"rank up " + id)
	expect(service.gold()==0,"whole star chart costs 1664")
	expect(service.stat_counts()=={"hp":9,"move":10,"attack":5,"pickup":6,"xp":10,"dodge":8},"small stat distribution")
	var old_profile := store_with(9)
	old_profile.save.set_value("talents","ranks",{"combat_hp_1":1,"combat_move_1":1,"combat_specialization":3,"combat_skill_form":1,"unknown":6})
	old_profile.save.set_value("quality_run","active",{"run_id":"old"})
	var old := SERVICE.new(old_profile)
	expect(old_profile.pending_star_return().is_empty(),"orphaned checkpoint has no resumable expedition")
	expect(old.migrate_in_village() and old.gold()==44 and old.rank_snapshot().is_empty(),"verified old investments only")
	expect(old.migrate_in_village() and old.gold()==44,"no duplicate refund")
	expect(old_profile.save.get_value("quality_run","active") == {"run_id":"old"},"orphaned checkpoint is left intact")
	var legacy_workshop := store_with(2)
	legacy_workshop.save.set_value("entry","last_id","workshop_run")
	legacy_workshop.save.set_value("quality_run","active",{"run_id":"workshop_run"})
	var legacy_tree := SERVICE.new(legacy_workshop)
	expect(legacy_tree.migrate_in_village() and legacy_tree.purchase("ws4",0)==SERVICE.STATUS_PURCHASED and legacy_tree.gold()==0, "no old purchases and exact balance with pending exploration")
	var old_crafter := store_with(0)
	old_crafter.save.set_value("entry","last_id","craft_run")
	old_crafter.save.set_value("quality_run","active",{"run_id":"craft_run"})
	old_crafter.save.set_value("talents","ranks",{"workshop_pickup_1":1,"workshop_xp_1":1,"workshop_material_drop":1,"workshop_dodge_1":1,"workshop_pickup_2":1,"workshop_success_rate":1})
	var crafting_tree := SERVICE.new(old_crafter)
	expect(crafting_tree.workshop_processing_tier()==1 and crafting_tree.migrate_in_village() and crafting_tree.workshop_processing_tier()==1, "keep legacy processing entitlement for its active run")
	old_crafter.mark_settled("craft_run")
	expect(crafting_tree.workshop_processing_tier()==0 and old_crafter.pending_star_return().is_empty(), "legacy processing entitlement ends on settlement")
	old_profile.save.set_value("talents","ranks",{"w10":1})
	expect(old.rank_snapshot().is_empty(),"disconnected invalid rank ignored")
	old_profile.save.set_value("talents","star_version",2)
	expect(not old.migrate_in_village() and old.purchase("cs1",0)==SERVICE.STATUS_INVALID,"future version protected")
	var locked_panel := PANEL.instantiate()
	root.add_child(locked_panel)
	locked_panel.setup(old)
	locked_panel.open()
	locked_panel._select_node("ws4")
	expect(locked_panel._purchase.disabled and locked_panel._feedback.visible and locked_panel._feedback.text.contains("版本"), "read-only reason stays visible on a selected node")
	locked_panel.free()
	await exercise_panel()
	if not OS.get_cmdline_user_args().has("--chart-only"):
		await village_entry()
	print("STAR_CHART_RESULT checks=",checked," failures=",failed)
	quit(1 if failed else 0)

func exercise_panel() -> void:
	var profile := store_with(15)
	var tree := SERVICE.new(profile)
	var panel := PANEL.instantiate()
	root.add_child(panel)
	panel.setup(tree)
	panel.open()
	await process_frame
	var paths=panel._paths
	expect(paths.visible and paths.get_child_count()==3,"three branch previews")
	for suggestion in paths.get_children():
		var target=suggestion.get_meta("target")
		var before=tree.gold()
		suggestion.pressed.emit()
		expect(panel._selected==target and tree.gold()==before and not panel._confirming,"suggestion only previews")
		expect(panel._quote.cost==tree.cheapest_route(target).cost,"quote follows actual graph")
		panel.close()
	var view = panel._graph
	var original: Vector2 = view.screen_point("c1")
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = original
	view._gui_input(wheel)
	expect(view.zoom>1 and original.distance_to(view.screen_point("c1")) < 0.01,"zoom anchored at cursor")
	view.fit()
	expect(view._hit(view.screen_point("cs1"))=="cs1" and view._hit(view.screen_point("w10"))=="w10","small and large hit targets")
	var exchange: Vector2 = view.screen_point("w3")
	expect(not "材料置换" in view._get_tooltip(exchange), "hover omits the node name")
	expect(view._hit(exchange + Vector2.DOWN * 45.0 * view.chart_scale()).is_empty(), "former exchange label is not a click target")
	for pressed in [true,false]:
		var click := InputEventMouseButton.new()
		click.pressed = pressed
		click.position = view.screen_point("c1")
		click.button_index = MOUSE_BUTTON_LEFT
		view._gui_input(click)
	expect(panel._selected=="c1" and not panel._purchase.disabled,"pointer selects distant star")
	expect(panel._title.text == "符文刷新", "selected talent name is shown in the details panel")
	panel._purchase.pressed.emit()
	expect(panel._confirming and tree.gold()==15,"route preview free")
	panel.close()
	expect(not panel._confirming and panel.visible,"Esc cancels confirmation")
	panel._purchase.pressed.emit()
	panel._purchase.pressed.emit()
	expect(tree.gold()==5 and tree.node_info("c1").rank == 1,"confirmed purchase")
	expect(panel._purchase.disabled,"insufficient funds for next rank")
	panel.close()
	panel.close()
	expect(not panel.visible,"Esc exits after inspecting node")
	panel.free()

func village_entry() -> void:
	var folder := "user://star_chart_test_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var path := folder + "/fixture.cfg"
	var fixture := ConfigFile.new()
	fixture.set_value("village","coins",1358)
	fixture.set_value("material_inventory","dew",4)
	fixture.set_value("talents","ranks",{"combat_hp_1":1})
	var checkpoint := {"run_id":"interrupted","entry_level":"greyford_01","scene_level":"greyford_01","state":{"run_id":"interrupted","coins":12}}
	fixture.set_value("entry","last_id",checkpoint.run_id)
	fixture.set_value("quality_run","active",checkpoint)
	expect(ProfileStore.write_save(fixture,path)==OK,"isolated fixture created")
	var menu = load("res://scenes/menu.tscn").instantiate()
	menu.save_path = path
	root.add_child(menu)
	current_scene = menu
	expect(await menu.enter_village(), "production menu enters the village with the isolated save")
	var village = current_scene
	if "--migration-test" in OS.get_cmdline_user_args():
		# Migration mode intentionally disables automatic profile reads. Inject
		# only this test's private fixture through the normal migration service.
		village.save.clear()
		expect(ProfileStore.load_save(village.save, path) == OK, "isolated fixture loaded")
		village.profile_store.setup(village.save, path)
	await process_frame
	# A cold HD entry also has the root-owned reveal. It consumes mouse
	# events until it goes away. Always click the real, uncovered controls.
	var deadline := Time.get_ticks_msec() + 4000
	while root.has_node("StoryBookHandoff") and Time.get_ticks_msec() < deadline:
		await process_frame
	expect(not root.has_node("StoryBookHandoff"), "village revealed before clicking on the chart")
	expect(village.startup_complete and is_instance_valid(village.talent_tree_ui),"official village has talent table")
	key_tap(KEY_G)
	await process_frame
	var panel = village.talent_tree_ui
	var service = village.talent_service
	expect(panel.visible and service.gold()==1363,"village migration refunds five gold with unfinished expedition")
	expect(village.profile_store.pending_star_return() == checkpoint,"previous expedition still protected when changing destination")
	key_tap(KEY_Q)
	key_tap(KEY_F)
	await process_frame
	expect(panel.visible and not village.workbench_ui.visible and not village.entry_select_ui.visible,"other modals stay closed during talent inspection")
	key_tap(KEY_ESCAPE)
	await process_frame
	expect(not panel.visible,"Escape returns to the village")
	village.get_node("Interface/TalentButton").pressed.emit()
	expect(panel.visible,"village HUD and G open the same chart")
	await process_frame
	pointer_click(panel._graph.get_global_transform_with_canvas() * panel._graph.screen_point("ws4"))
	await process_frame
	expect(panel._selected=="ws4" and panel._purchase.is_visible_in_tree() and not panel._purchase.disabled and panel._purchase.text == "点亮 · 2 金", "village pointer reaches 2-gold experience star")
	var prevented := ProjectSettings.globalize_path(path + ".tmp")
	expect(DirAccess.make_dir_absolute(prevented)==OK,"simulate failed save")
	pointer_click(panel._purchase.get_global_rect().get_center())
	expect(service.gold()==1363 and service.node_info("ws4").rank==0,"write failure rolled back")
	DirAccess.remove_absolute(prevented)
	pointer_click(panel._purchase.get_global_rect().get_center())
	expect(service.gold()==1361 and service.node_info("ws4").rank==1,"retry succeeds once")
	var reloaded := ConfigFile.new()
	expect(ProfileStore.load_save(reloaded,path)==OK and reloaded.get_value("talents","ranks",{}).get("ws4",0)==1 and reloaded.get_value("village","coins")==1361,"rank and debit survive reload")
	expect(reloaded.get_value("quality_run","active")==checkpoint,"talent purchase preserves unfinished run and its earnings")
	expect(reloaded.get_value("material_inventory","dew",0)==4,"preserve materials")
	await preload("res://tests/support/release_fixture.gd").finish(self)

func pointer_click(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = at
		click.pressed = pressed
		root.push_input(click, true)

func key_tap(code: Key) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()

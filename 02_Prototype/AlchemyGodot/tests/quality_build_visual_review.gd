extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _shot(dir: String, label: String) -> bool:
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var ok := image != null and image.save_png(dir.path_join(label + ".png")) == OK
	print("QUALITY_VISUAL %s %s %s" % [label,image.get_size() if image else Vector2i.ZERO,ok])
	return ok

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--battle-capture" and DisplayServer.get_name() != "headless":
		var captured := await _battle(args[1])
		quit(0 if captured else 1)
		return
	if args.size() != 2 or args[0] != "--migration-test" or DisplayServer.get_name() == "headless":
		quit(2)
		return
	var dir := args[1]
	var scene = load("res://scenes/levels/village_greyford.tscn").instantiate()
	scene.save_path = dir.path_join("visual-fixture.cfg")
	root.add_child(scene)
	current_scene = scene
	await physics_frame
	var p = scene.profile_store
	for id in p.material_inventory:
		p.material_inventory[id] = 10
	p.save.set_value("story_workbench","progress",{"version":1,"facts":{"c01_cleared":true}})
	scene.open_town_workbench()
	if not scene.workbench_ui.visible:
		push_error("The village could not open the workshop.")
		quit(1)
		return
	var station = scene.workbench_ui
	station.material_rows.fire_powder.button.pressed.emit()
	station.material_rows.dew.button.pressed.emit()
	if not "？？？" in station.get_node("%Forecast").text or station.get_node("%Brew").disabled:
		push_error("The undiscovered recipe did not reach the furnace.")
		quit(1)
		return
	var ok := await _shot(dir,"workshop")
	station.get_node("%Brew").pressed.emit()
	station._process(1.0)
	station._skip()
	station._process(2.4)
	station._process(1.8)
	if not p.has_crafted_skill("sk_thunder_salt"):
		push_error("The first confirmed craft did not register.")
		quit(1)
		return
	ok = await _shot(dir,"workshop-first-skill") and ok
	station._return_to_recipe()
	station.get_node("%Codex").pressed.emit()
	var page = station.skill_page
	ok = await _shot(dir,"skill-codex") and ok
	for i in page.list.item_count:
		if page.list.get_item_text(i) == "？？？":
			page.list.select(i)
			page.list.item_selected.emit(i)
			break
	if page.title.text != "？？？" or not page.hint_button.visible:
		push_error("The unknown gallery entry disclosed its result.")
		quit(1)
		return
	page.hint_button.pressed.emit()
	ok = await _shot(dir,"skill-codex-unknown") and ok
	change_scene_to_file("res://scenes/skill_test_stage.tscn")
	await scene_changed
	var arena = current_scene
	arena._build_panel._preset("star_32")
	var controls = arena._build_panel
	controls.tabs.current_tab = 1
	var practice = controls.practice
	for rune in ["split","burst","kill_chain"]:
		practice.choices[rune].pressed.emit()
	if practice.socket_grid.columns != 3 or practice.sockets.filter(func(s): return s.is_visible_in_tree()).size() != 3 \
			or practice._bindings().size() != 3:
		push_error("The trial did not expose three usable sockets.")
		quit(1)
		return
	ok = await _shot(dir,"rune-trial-three") and ok
	controls.switch_editor.pressed.emit()
	controls.slot_menu.get_popup().index_pressed.emit(0)
	controls.rank_menu.get_popup().index_pressed.emit(1)
	if controls.slot_menu.item_count != 3 or arena.quality_battle.runes.rank("sk_thunder_salt", "split") != 2:
		push_error("The selected rune did not reach the active build.")
		quit(1)
		return
	ok = await _shot(dir,"rune-group-three") and ok
	controls.tabs.current_tab = 0
	arena.quality_battle.charge_practice()
	for i in 390:
		await physics_frame
	arena._build_panel._update_status()
	ok = await _shot(dir,"five-slot-test") and ok
	quit(0 if ok else 1)

func _battle(dir: String) -> bool:
	var path := dir.path_join("battle-visual-%d.cfg" % Time.get_ticks_usec())
	var profile := ProfileStore.new()
	var cfg := ConfigFile.new()
	profile.setup(cfg,path)
	var ids := ["sk_thunder_salt","sk_soul_needle","sk_frost_powder","sk_mist_flask","sk_blast_flask"]
	var stock := {}
	for id in ids:
		stock[id] = 1
	cfg.set_value("quality_skills","stock",stock)
	cfg.set_value("tutorial","brew_introduced",true)
	if not profile.set_quality_loadout(ids):
		return false
	var village = load("res://scenes/levels/village_greyford.tscn").instantiate()
	village.save_path = path
	root.add_child(village)
	current_scene = village
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	village.on_entry_confirmed(&"greyford_01",[])
	var field = current_scene
	if field == village or field.quality_battle == null or field.quality_battle.active != ids:
		return false
	for i in 270:
		await physics_frame
	var ok := await _shot(dir,"battle-hud")
	field.xp = field.xp_needed()
	for i in 220:
		await physics_frame
		if field.quality_rune_panel.visible:
			break
	if not field.quality_rune_panel.visible:
		field.toggle_skill_alchemy()
	if not field.quality_rune_panel.visible:
		return false
	var runes = field.quality_battle.runes
	var offers: Array = runes.current_offers()
	if offers.size() != 3:
		return false
	var selected: String = offers[0]
	for rune in offers:
		if rune in runes.SPECIAL:
			selected = rune
			break
	var action: Dictionary = runes.targets(selected)[0]
	field.quality_rune_panel._select(selected)
	field.quality_rune_panel._target(action)
	print("QUALITY_VISUAL earned level=",field.level," offers=",offers," selected=",selected," host=",action.host)
	return await _shot(dir,"level-rune-choice") and ok

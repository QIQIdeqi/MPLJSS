extends SceneTree
## Resume-page regression: settle the interrupted run before changing destination.
const STAR := preload("res://scripts/alchemy/workshop_talents.gd")
const CHART := preload("res://data/talents/star_chart.gd")
const TALENTS := preload("res://scripts/talents/talent_service.gd")
var failures := []
var save_path := ""
var memory_profile: ConfigFile
func check(value: bool, message: String) -> void:
	if not value:
		failures.append(message)
		push_error(message)

func _initialize() -> void:
	if OS.get_cmdline_user_args().has("--migration-test"):
		node_added.connect(_handoff_in_memory)
	call_deferred("_test")

func _handoff_in_memory(node: Node) -> void:
	# Field deliberately skips disk I/O with --migration-test. Give each new
	# village/expedition a fresh copy of this fixture's previous checkpoint.
	if node.get_parent() != root or not node.has_method("activate_stage") or node.save_path != save_path:
		return
	if memory_profile != null:
		check(node.save.parse(memory_profile.encode_to_text()) == OK, "checkpoint reload")
	memory_profile = node.save

func village():
	var stage = load("res://scenes/levels/village_greyford.tscn").instantiate()
	stage.save_path = save_path
	root.add_child(stage)
	current_scene = stage
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	return stage

func depart(town) -> void:
	var ui = town.entry_select_ui
	ui.open()
	ui.select_level(&"greyford_01")
	ui.confirm_button.pressed.emit()
	check(current_scene == town and ui.skill_page.visible, "new expedition opens the skill page first")
	ui.confirm_button.pressed.emit()

func _test() -> void:
	save_path = "user://star-return-%s.cfg" % Time.get_ticks_usec()
	var p := ProfileStore.new()
	p.setup(ConfigFile.new(),"" if OS.get_cmdline_user_args().has("--migration-test") else save_path)
	var ranks := {}
	for id in CHART.NODES:
		ranks[id] = 1
	p.save.set_value("talents","ranks",ranks)
	p.save.set_value("talents","star_version",1)
	p.save.set_value("village","coins",11)
	p.save.set_value("quality_skills","stock",{"sk_soul_needle":2})
	p.save.set_value("quality_skills","loadout",["sk_soul_needle"])
	STAR.put(p,{"personal":{"sk_soul_needle":1},"samples":{"sk_soul_needle":1},"charged":true,
		"incubator":{"skill":"sk_soul_needle","inputs":{"dew":1},"kills":25}})
	p.save_profile()
	memory_profile = p.save
	var town = village()
	depart(town)
	var stage = current_scene
	if stage == town:
		check(false,"fixture departure")
		quit(1)
		return
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	var previous: String = stage.run_manager.run_id
	stage.talent_run.qualifying_kills = 5
	stage.talent_run.bounty_done = true
	stage.run_manager.collect_material("dew",3)
	stage.coins = 2
	stage._save_quality_checkpoint()
	root.remove_child(stage)
	stage.free()
	town = village()
	var ui = town.entry_select_ui
	ui.open()
	ui.select_level(&"trade_road_02")
	check(ui.confirm_button.text.contains("结算"),"explicit return before replacement")
	ui._cancel()
	check(town.profile_store.pending_star_return().get("run_id","") == previous,"cancel keeps checkpoint")
	ui.open()
	ui.select_level(&"trade_road_02")
	ui.confirm_button.pressed.emit()
	check(current_scene == town and town.profile_store.has_settled(previous),"old run settled; player remains in village")
	var after := STAR.state(town.profile_store)
	check(after.charged and int(after.incubator.kills) == 30,"unshown rune returned and incubator matured")
	check(int(town.save.get_value("village","coins",0)) == 19 and town.profile_store.material_count("dew") == 3,"bounty, coins and collected material restored once")
	check(town.profile_store.pending_star_return().is_empty() and not ui.confirm_button.text.contains("结算"),"next departure now enabled")
	var disk := ConfigFile.new()
	var err := disk.parse(memory_profile.encode_to_text()) if OS.get_cmdline_user_args().has("--migration-test") else ProfileStore.load_save(disk,save_path)
	check(err == OK and int(disk.get_value("village","coins",0)) == 19,"durable settlement")
	root.remove_child(town)
	town.free()
	test_legacy_resume()
	print("WORKSHOP STAR INTERRUPTED RETURN: ", "PASS" if failures.is_empty() else failures)
	quit(0 if failures.is_empty() else 1)

func test_legacy_resume() -> void:
	memory_profile = null
	save_path = "user://star-legacy-return-%s.cfg" % Time.get_ticks_usec()
	var town = village()
	depart(town)
	var stage = current_scene
	if stage == town:
		check(false, "legacy fixture departure")
		return
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	var run_id: String = stage.run_manager.run_id
	stage.coins = 12
	stage.run_manager.collect_material("dew", 3)
	stage._save_quality_checkpoint()
	var data: ConfigFile = stage.save
	var checkpoint: Dictionary = data.get_value("quality_run", "active")
	checkpoint.state.erase("talent_run") # A checkpoint written before the star chart existed.
	data.set_value("quality_run", "active", checkpoint)
	data.erase_section_key("talents", "star_version")
	data.set_value("talents", "ranks", {"combat_hp_1":1})
	data.set_value("village", "coins", 1358)
	check(ProfileStore.write_save(data, "" if OS.get_cmdline_user_args().has("--migration-test") else save_path) == OK, "legacy checkpoint fixture written")
	root.remove_child(stage)
	stage.free()
	town = village()
	check(town.talent_service.gold() == 1363 and town.talent_service.purchase("ws4", 0) == TALENTS.STATUS_PURCHASED, "purchase before resuming old run")
	check(town.profile_store.pending_star_return() == checkpoint, "old exploration snapshot survives migration")
	town.entry_select_ui.open()
	town.entry_select_ui.select_level(&"greyford_01")
	check(town.entry_select_ui.resuming and not town.entry_select_ui.skill_page.visible, "resume uses the existing expedition without reconfiguration")
	town.entry_select_ui.confirm_button.pressed.emit()
	stage = current_scene
	if stage == town:
		check(false, "old expedition resumes from the village")
		return
	check(stage.run_manager.run_id == run_id and stage.coins == 12 and int(stage.talent_run.stats.get("xp", 0)) == 0, "resumed run keeps earnings and its original stats")
	check(stage.settle_run() and stage.profile_store.material_count("dew") == 3, "old expedition settles its material ledger")
	root.remove_child(stage)
	stage.free()
	town = village()
	check(town.talent_service.gold() == 1373 and town.profile_store.pending_star_return().is_empty(), "return credits only expedition gold")
	depart(town)
	stage = current_scene
	check(stage != town and stage.run_manager.run_id != run_id and stage.talent_run.stats.get("xp", 0) == 1, "experience star applies to next new expedition")

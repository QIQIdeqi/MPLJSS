extends SceneTree
## Production scene/object calls, not a mouse-event or visual acceptance test.
## Run without --migration-test: every real write targets this isolated SSD fixture.
const PROFILE := preload("res://scripts/run/profile_store.gd")
const OUTPUT := "user://qa/quality_level_entry"
const PLANNED := ["sk_blast_flask","sk_brittle_mark","sk_fire_oil","sk_soul_needle","sk_mist_flask"]
const SAVE_PATH := OUTPUT + "/progress.cfg"
var checks: Array[Dictionary] = []
var failures := 0
var active: Node
var config: Node
var fixture_before: Dictionary = {}

func _initialize() -> void:
	run_checks.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks.append({"passed": ok, "check": message})
	if not ok:
		failures += 1
		printerr("LEVEL_ENTRY_FLOW_FAIL: " + message)
	return ok

func read_disk() -> ConfigFile:
	var data := ConfigFile.new()
	check(PROFILE.load_save(data, SAVE_PATH) == OK, "isolated fixture reloads")
	return data

func stop_audio(node: Node) -> void:
	if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
		node.stop()
	for child in node.get_children():
		stop_audio(child)

func run_checks() -> void:
	if not check(not OS.get_cmdline_user_args().has("--migration-test"), "real fixture persistence enabled"):
		await finish_checks()
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	# Remove only the empty directory used by this fixture's forced write failure.
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".tmp")):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".tmp"))
	var fixture := ConfigFile.new()
	fixture.set_value("village", "coins", 10)
	fixture.set_value("material_inventory", "dew", 4)
	fixture.set_value("material_inventory", "fire_powder", 5)
	fixture.set_value("ability_inventory", "split", 2)
	fixture.set_value("ability_inventory", "spark", 2)
	var initial_stock := {PLANNED[0]:3,PLANNED[1]:1,PLANNED[2]:1,PLANNED[3]:1,PLANNED[4]:1, "sk_thunder_salt":3}
	var remaining := {PLANNED[0]:2, "sk_thunder_salt":3}
	fixture.set_value("quality_skills", "version", PROFILE.QUALITY_SAVE_VERSION)
	fixture.set_value("quality_skills", "stock", initial_stock)
	fixture.set_value("quality_skills","loadout",PLANNED)
	check(PROFILE.write_save(fixture, SAVE_PATH) == OK, "fixture starts with two split abilities")
	config = root.get_node("RunConfig")
	config.reset()
	var scene := load("res://scenes/levels/village_greyford.tscn") as PackedScene
	if not check(scene != null, "real registered village scene loads"):
		await finish_checks()
		return
	active = scene.instantiate()
	active.save_path = SAVE_PATH
	root.add_child(active)
	current_scene = active
	active.process_mode = Node.PROCESS_MODE_DISABLED
	if not check(active.startup_complete and active.startup_error.is_empty(), "village finishes initialization"):
		await finish_checks()
		return
	active.entry_select_ui.open()
	active._physics_process(0.0)
	check(active.player.locked, "preparation locks village movement")
	var action := InputEventAction.new()
	action.action = "alchemy"
	action.pressed = true
	active._unhandled_input(action)
	check(not active.workbench_ui.visible, "workbench cannot overlap preparation")
	check(active.profile_store.ability_count("split") == 2, "opening preparation does not consume stock")
	active.on_entry_confirmed(&"unknown_level", [])
	check(current_scene == active and active.entry_select_ui.visible, "unknown destination keeps village preparation open")
	check(int(read_disk().get_value("ability_inventory", "split", 0)) == 2, "invalid destination does not debit disk")
	check(active.profile_store.quality_skill_stock() == initial_stock, "invalid destination preserves all skill stock")
	var real_catalog = active.level_catalog
	var invalid_catalog = real_catalog.duplicate(true)
	var invalid_scene := Node2D.new()
	var packed := PackedScene.new()
	check(packed.pack(invalid_scene) == OK, "fixture packs an invalid gameplay root")
	invalid_scene.free()
	check(ResourceSaver.save(packed, OUTPUT + "/invalid_stage.tscn") == OK, "invalid destination fixture saved separately")
	invalid_catalog.find_level(&"greyford_01").scene_path = OUTPUT + "/invalid_stage.tscn"
	active.level_catalog = invalid_catalog
	active.on_entry_confirmed(&"greyford_01", [])
	check(current_scene == active and not active.entry_busy and active.entry_select_ui.visible, "uninitializable gameplay scene rolls back to preparation")
	check(not config.entry_confirmed and active.profile_store.ability_count("split") == 2, "failed scene never confirms or consumes ability")
	check(active.profile_store.quality_skill_stock() == initial_stock, "failed stage initialization preserves all skill stock")
	active.level_catalog = real_catalog
	# A directory where the temporary save file must be created forces a real I/O failure.
	check(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".tmp")) == OK, "fixture forces a temporary-file write failure")
	active.on_entry_confirmed(&"greyford_01", [])
	check(current_scene == active and not active.entry_busy and active.entry_select_ui.visible, "arrival save failure keeps original village")
	check(not config.entry_confirmed and active.profile_store.ability_count("split") == 2, "arrival save failure restores confirmation and stock")
	var failed_disk := read_disk()
	check(active.profile_store.quality_skill_stock() == initial_stock and failed_disk.get_value("quality_skills", "stock", {}) == initial_stock, "failed arrival save rolls back all five copies in memory and on disk")
	check(failed_disk.get_value("quality_run", "active", {}).is_empty(), "failed arrival creates no continuation")
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".tmp")) == OK, "fixture removes forced failure directory")
	var village := active
	active.entry_select_ui.level_buttons[&"greyford_01"].pressed.emit()
	active.entry_select_ui.confirm_button.pressed.emit()
	check(current_scene == village and active.entry_select_ui.skill_page.visible and active.entry_select_ui.skill_page.draft == PLANNED, "destination confirmation opens the saved draft without leaving the village")
	check(not active.entry_select_ui.has_method("select_ability") and active.entry_select_ui.skill_list.get_child_count() == 5,"only five skill slots in the departure panel")
	for key in ["split", "spark"]:
		active.on_entry_confirmed(&"greyford_01",[key])
		check(current_scene == active and active.profile_store.ability_count(key) == 2,"reject retired inventory on a fresh entry: "+key)
	active.entry_select_ui.confirm_button.pressed.emit()
	active = current_scene
	if not check(active != village and active != null and active.combat and not active.stage_is_boss, "final confirm publishes independent normal scene immediately"):
		await finish_checks()
		return
	active.process_mode = Node.PROCESS_MODE_DISABLED
	check(active.startup_complete and active.stage_active and config.entry_confirmed, "published battle is initialized and confirmed")
	check(active.scene_file_path == "res://scenes/levels/greyford_01.tscn" and active.level_id == &"greyford_01", "normal stable ID maps to its own scene")
	check(active.save_path == SAVE_PATH and active.profile_store.save_path == SAVE_PATH, "battle inherits isolated profile path")
	check(active.quality_battle != null and active.profile_store.ability_count("spark") == 2 and active.profile_store.ability_count("split") == 2, "existing goods and rune remain archived")
	check(active.quality_battle.planned == PLANNED and active.quality_battle.active == PLANNED,"five packed skills all active")
	check(active.profile_store.quality_skill_stock() == remaining and read_disk().get_value("quality_skills","stock",{}) == remaining, "first entry charges one per carried skill, never the other skills")
	check(read_disk().get_value("entry","items",["unexpected"]).is_empty(),"fresh arrival has a durable empty item receipt")
	var paid_receipt: Dictionary = read_disk().get_value("quality_run","active", {})
	check(active.profile_store.commit_entry_items([],"greyford_01",config.entry_id,paid_receipt) and active.profile_store.quality_skill_stock() == remaining,"replaying the same departure receipt cannot consume a second copy")
	var other_receipt := paid_receipt.duplicate(true)
	other_receipt.state.quality_battle.planned = ["sk_thunder_salt"]
	check(not active.profile_store.commit_entry_items([],"greyford_01",config.entry_id,other_receipt) and active.profile_store.quality_skill_stock() == remaining,"a different skill party cannot claim the same departure receipt")
	active.hp = active.MAX_HP - 33.0
	active.xp = 7
	active.level = 4
	active.coins = 13
	active.kills = 29
	active.run_time = 301.0
	active.until_attack = 0.31
	active.hurt_cooldown = 0.72
	active.inventory = [3, 2, 1, 0, 0, 0]
	active.player.cooldown = 0.41
	active._sync_quality_skills(4)
	var runtime = active.alchemy_system.skills.runtime_for(&"sk_blast_flask")
	runtime.reset_cooldown()
	var cast_duration: float = runtime.cooldown_total
	runtime.cooldown_left = 1.23
	active.alchemy_system.skills.runtime_for("sk_soul_needle").config.needle_index = 2
	var runes = active.quality_battle.runes
	var awarded: String = runes.current_offers()[0]
	var destination: Dictionary = runes.targets(awarded)[0]
	var selected_receipt: String = runes.queue[0].id
	check(runes.claim(selected_receipt,awarded,destination.host,destination.slot,destination.old),"level reward creates an equipped rune and receipt")
	var offers_before: Array = runes.current_offers().duplicate(true)
	check(offers_before.size() == 3,"level 4 carries a three-choice offer")
	var receipt_before: Dictionary = active.quality_battle.runes.snapshot().duplicate(true)
	active.alchemy_system.skills.chain_cooldowns = {&"link_blast_mark": 2.5, &"combo_fuse": 3.5, &"combo_furnace": 4.25}
	active.alchemy_system.synergies.cooldowns = {&"test_synergy": 1.4}
	active.run_manager.collect_material("dew", 3)
	active.run_manager.collect_material("fire_powder", 2)
	active.brew.pills = {1: {"main":0,"support":1,"level":2,"quality":1,"trait":0}}
	active.brew.equipped.append(1)
	active.brew.bag.append(2)
	active.brew.cooldowns = {1: 0.67}
	var normal_seed: int = active.rng.seed
	var run_id: String = active.run_manager.run_id
	var normal_path: String = active.scene_file_path
	var expected_seed: int = int((str(normal_seed) + ":greyford_01_boss").hash()) + 1
	check_legacy_boss(active.capture_run())
	active.portal_ready = true
	active.player.position = active.portal_position
	var boss_failure_catalog = real_catalog.duplicate(true)
	boss_failure_catalog.find_level(&"greyford_01_boss").scene_path = OUTPUT + "/invalid_stage.tscn"
	active.level_catalog = boss_failure_catalog
	active.enter_boss()
	check(current_scene == active and active.portal_ready and active.hp == active.MAX_HP - 33.0 and active.run_manager.ledger.materials == {"dew":3,"fire_powder":2}, "failed Boss scene preserves current battle and ledger")
	check(int(read_disk().get_value("ability_inventory", "spark", 0)) == 2 and int(read_disk().get_value("ability_inventory", "split", 0)) == 2, "failed Boss scene does not charge entry again")
	active.level_catalog = real_catalog
	var normal := active
	active.enter_boss()
	active = current_scene
	if not check(active != normal and active != null and active.stage_is_boss, "voluntary portal publishes an independent Boss scene"):
		await finish_checks()
		return
	active.process_mode = Node.PROCESS_MODE_DISABLED
	check(active.scene_file_path != normal_path and active.level_id == &"greyford_01_boss", "Boss stable ID has separate scene")
	check(active.startup_complete and active.boss != null, "Boss controller starts inside its own stage")
	check(active.quality_battle != null and active.quality_battle.planned == PLANNED, "Boss continues the loadout reserved for this run")
	check(active.profile_store.quality_skill_stock() == remaining, "Boss handoff never reserves the same supplies twice")
	check(active.run_manager.run_id == run_id and config.entry_confirmed, "Boss is the same confirmed run")
	check(active.hp == active.MAX_HP - 33.0 and active.xp == 7 and active.level == 4 and active.coins == 13 and active.kills == 29, "Boss preserves health XP level coins kills")
	check(active.run_time == 301.0 and is_equal_approx(active.until_attack, 0.31) and is_equal_approx(active.hurt_cooldown, 0.72), "Boss preserves elapsed time and combat cooldowns")
	check(active.inventory == [3,2,1,0,0,0] and is_equal_approx(active.player.cooldown, 0.41), "Boss preserves inventory and player cooldown")
	runtime = active.alchemy_system.skills.runtime_for(&"sk_blast_flask")
	check(runtime != null and runtime.level == 1 and is_equal_approx(runtime.cooldown_left, 1.23) and active.alchemy_system.skills.runtime_for("sk_soul_needle").config.get("needle_index") == 2, "Boss resumes base strength while retaining cooldown and configuration")
	check(runtime != null and is_equal_approx(runtime.cooldown_total, cast_duration), "Boss preserves the cooldown HUD progress denominator")
	var unlocked: Array = active.alchemy_system.skills.unlocked_chains()
	check(active.alchemy_system.skills.runtimes.size() == 5 and unlocked.is_empty() and active.alchemy_system.skills.chain_cooldowns.is_empty(), "quality handoff restores five skills without fixed recipes")
	var resumed_runes = active.quality_battle.runes
	check(resumed_runes.current_offers() == offers_before and resumed_runes.queue == receipt_before.queue and resumed_runes.receipts == receipt_before.receipts and resumed_runes.slots == receipt_before.slots, "pending queue, claimed receipts, bindings and offered choices survive Boss handoff")
	check(not resumed_runes.claim(selected_receipt,awarded,destination.host,destination.slot,destination.old),"claimed level cannot be redeemed twice after handoff")
	check(active.run_manager.ledger.materials == {"dew":3,"fire_powder":2} and active.run_manager.is_run_active(), "Boss preserves unsettled material ledger")
	check(active.brew.pills.has(1) and active.brew.equipped == [1] and active.brew.bag == [2] and active.brew.cooldowns.get(1) == 0.67, "Boss preserves current drag-brew pills equipment bag and cooldowns")
	check(active.field_seed == expected_seed and active.field_seed != normal_seed and active.layout_preset.boss, "Boss layout has derived independent stage seed and preset")
	check(active.rng.seed == normal_seed, "combat RNG identity continues across independent layout generation")
	check(int(read_disk().get_value("ability_inventory", "spark", 0)) == 2 and int(read_disk().get_value("ability_inventory", "split", 0)) == 2, "Boss entry never consumes another ability")
	active.finish(true)
	var disk := read_disk()
	check(active.ended and active.run_rewards_saved, "finish settles complete run")
	check(int(disk.get_value("village", "coins", 0)) == 23, "final coins written once")
	check(int(disk.get_value("material_inventory", "dew", 0)) == 7 and int(disk.get_value("material_inventory", "fire_powder", 0)) == 7, "material ledger written once")
	# A five-slot party reaching the boss reclaims exactly the first two paid slots.
	var settled_stock := remaining.duplicate()
	settled_stock[PLANNED[0]] += 1
	settled_stock[PLANNED[1]] = 1
	check(disk.get_value("quality_skills","stock",{}) == settled_stock, "five slots reclaim only the first two paid skills")
	check(disk.get_value("settled_runs", "ids", []).has(run_id), "settled run ID is durable")
	active.finish(true)
	check(active.settle_run(), "repeat finish and settlement succeed idempotently")
	disk = read_disk()
	check(int(disk.get_value("village", "coins", 0)) == 23 and int(disk.get_value("material_inventory", "dew", 0)) == 7, "repeat finish never duplicates rewards")
	check(disk.get_value("quality_skills","stock",{}) == settled_stock, "repeat settlement cannot reclaim the same bottles twice")
	# The production exit must transfer this custom profile path to the menu.
	active.leave_run(true)
	await process_frame
	active = current_scene
	if check(active != null and active.scene_file_path == "res://scenes/menu.tscn", "unified exit reaches menu"):
		check(active.save_path == SAVE_PATH and not active.get_node("Actions/Continue").disabled, "menu continues the same isolated profile")
	check(not config.entry_confirmed and config.pending_run.is_empty(), "exit clears transient entry and stage handoff")
	disk = read_disk()
	check(int(disk.get_value("ability_inventory", "spark", 0)) == 2 and int(disk.get_value("ability_inventory", "split", 0)) == 2 and int(disk.get_value("village", "coins", 0)) == 23, "exit does not double-charge or double-settle")
	active.enter_village()
	active = current_scene
	if check(active != null and active.level_id == &"village_greyford", "menu Continue returns to catalog village"):
		active.process_mode = Node.PROCESS_MODE_DISABLED
		check(active.save_path == SAVE_PATH and active.startup_complete, "Continue transfers isolated profile before village initialization")
		check(active.profile_store.ability_count("spark") == 2 and active.profile_store.ability_count("split") == 2 and int(active.save.get_value("village", "coins", 0)) == 23, "Continue reloads final ability and coin balances")
	await finish_checks()

func check_legacy_boss(quality_save: Dictionary) -> void:
	var old := quality_save.duplicate(true)
	old.erase("quality_battle")
	old.items = ["split"]
	old.ability = "split"
	old.skills = []
	for id in ["sk_blast_flask","sk_brittle_mark","sk_fire_oil"]:
		var rt := SkillRuntime.new()
		rt.setup(id)
		old.skills.append({"id":id,"level":1,"cooldown":0.0,"cooldown_total":rt.cooldown(),"config":rt.config.duplicate(true)})
	old.chain_cooldowns = {"combo_furnace":4.25,"retired_fixture_recipe":2.0}
	var legacy: Variant = active.prepare_stage(&"greyford_01_boss",old)
	if not check(legacy != null and legacy.quality_battle == null,"unversioned in-flight save opens in legacy mode"):
		return
	var skills: SkillManager = legacy.alchemy_system.skills
	var available := skills.unlocked_chains()
	check(skills.ability_id == &"split" and skills.runtimes.size() == 3 and available.size() == 1 and available[0].id == &"combo_furnace","legacy split ability and fixed recipe survive independently")
	check(skills.chain_cooldowns.size() == 1 and is_equal_approx(float(skills.chain_cooldowns.get(&"combo_furnace",0.0)),4.25),"legacy recipe cooldown survives and retired recipe is filtered")
	legacy.free()
	old.items = ["split", "fire_ring"]
	old.workshop_items = [{}, {"elapsed":6.25, "next_pulse":8.0}]
	var mixed = active.prepare_stage(&"greyford_01_boss",old)
	if check(mixed != null, "resume an old rune plus consumable"):
		check(mixed.alchemy_system.skills.active_runes.has(&"split") and mixed.workshop_loadout.size() == 2 and mixed.workshop_loadout[1].item_key == "fire_ring"
			and is_equal_approx(mixed.workshop_loadout[1].elapsed, 6.25)
			and is_equal_approx(mixed.workshop_loadout[1].next_pulse, 8.0), "rune binding and an active fire ring's exact pulse timer survive the handoff")
		mixed.free()

func finish_checks() -> void:
	for child in root.get_children():
		stop_audio(child)
	for child in root.get_children():
		if child != config:
			child.queue_free()
	await process_frame
	await process_frame
	await create_timer(0.3).timeout
	var report := {"checks": checks, "count": checks.size(), "failures": failures, "save_path": SAVE_PATH, "player_save_touched": false, "method": "production object calls, not mouse/visual acceptance"}
	var output := FileAccess.open(OUTPUT + "/verification.json", FileAccess.WRITE)
	output.store_string(JSON.stringify(report, "\t"))
	output.close()
	print("LEVEL_ENTRY_FLOW_SMOKE_%s %d checks" % ["PASS" if failures == 0 else "FAIL", checks.size()])
	quit(0 if failures == 0 else 1)

extends SceneTree
## Run without --migration-test. Both cases use their own SSD save under .godot.

const MATERIALS := preload("res://data/materials/material_data.gd")
const START_COINS := 23
const RUN_COINS := 13

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("GREYFORD_SETTLEMENT_FAIL: ", message)
	return ok

func run() -> void:
	if check(not OS.get_cmdline_user_args().has("--migration-test"), "real fixture persistence enabled"):
		for scenario: String in ["normal", "retry"]:
			var save_path := "res://.godot/greyford_settlement_%d_%s.cfg" % [OS.get_process_id(), scenario]
			var before := failures
			check(await test_return(save_path, scenario == "retry"), scenario + " case completed")
			if is_instance_valid(current_scene):
				current_scene.free()
			var absolute_path := ProjectSettings.globalize_path(save_path)
			for suffix: String in ["", ".bak", ".tmp"]:
				DirAccess.remove_absolute(absolute_path + suffix)
			if failures == before:
				print("GREYFORD_SETTLEMENT_CASE_PASS: ", scenario)
	print("GREYFORD_SETTLEMENT_%s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)

func test_return(save_path: String, fail_first_write: bool) -> bool:
	var fixture := ConfigFile.new()
	fixture.set_value("tutorial", "brew_introduced", true)
	fixture.set_value("village", "coins", START_COINS)
	fixture.set_value("material_inventory", "dew", 4)
	fixture.set_value("material_inventory", "fire_powder", 2)
	if not check(ProfileStore.write_save(fixture, save_path) == OK, "isolated baseline saved"):
		return false
	var disk_before := FileAccess.get_file_as_string(save_path)
	var blocked_path := ProjectSettings.globalize_path(save_path + ".tmp")
	if fail_first_write and not check(DirAccess.make_dir_absolute(blocked_path) == OK, "temporary save path blocked"):
		return false

	var packed := load("res://scenes/levels/greyford_01_boss.tscn") as PackedScene
	var boss = packed.instantiate()
	boss.save_path = save_path
	boss.field_seed = 1001
	root.add_child(boss)
	current_scene = boss
	boss.set_physics_process(false)
	if not check(boss.startup_complete and boss.stage_is_boss, "Boss scene initialized"):
		return false
	check(boss.battle_summary == null and not boss.portal_ready, "no return gate or modal before victory")
	var profile: ProfileStore = boss.profile_store
	var profile_before := profile.snapshot()
	var manager: RunManager = boss.run_manager
	var run_id := manager.run_id
	var ledger := manager.ledger
	boss.coins = RUN_COINS
	manager.collect_material("dew", 2)
	boss.kills = 4
	boss.kills_by_kind = {"史莱姆":3, "骷髅":1}
	boss.boss_fight_seconds = 35.0
	preload("res://tests/support/manor_finish.gd").finish(boss, 999999.0)
	await boss.boss_death.finished
	var ceremony: Node = boss.boss_victory
	if not check(is_instance_valid(ceremony) and not boss.ended and boss.player.locked and not boss.portal_ready,
			"real death launches ceremony before enabling gate"):
		return false
	var unit_count := 0
	for count: int in ceremony.payout.values():
		unit_count += count
	var expected_rewards := ledger.summary()
	for id: String in ceremony.payout:
		expected_rewards[id] = int(expected_rewards.get(id, 0)) + int(ceremony.payout[id])
	check(ceremony.drops.size() == unit_count, "ceremony emits one visual drop per material unit")
	var harvest := 0
	for id: String in MATERIALS.MANOR:
		var units := int(ceremony.payout.get(id,0))
		check(units > 0, "Manor drops " + id)
		harvest += units
	check(harvest >= 5 and harvest <= 12 and unit_count == harvest+1, "Boss drops one base ingredient and 5-12 modifier ingredients")
	check(ledger.manor_formulas and not profile.save.get_value("quality_skills","manor_formulas",false), "Recipes pending, not yet committed")
	check(not boss.can_open_skill_alchemy() and not boss.settle_run() and ledger.total() == 2,
		"ceremony blocks early return and credits no duplicate drops")
	boss.leave_run()
	check(current_scene == boss, "cannot skip the ceremony with a return request")
	for i in 64:
		if boss.ended:
			break
		boss._physics_process(0.075)
		await process_frame
	if not check(boss.ended and boss.victory_return_gate and is_instance_valid(boss.portal)
			and not boss.player.locked and boss.battle_summary == null,
			"completed ceremony opens gate and resumes movement without popup"):
		return false
	var rewards := ledger.summary()
	check(rewards == expected_rewards, "ledger contains previous pickups plus the exact ceremony payout once")
	boss.player.position = boss.portal_position - Vector2(140, 0)
	press_f()
	await process_frame
	check(boss.battle_summary == null, "F outside gate opens nothing")
	boss.player.position = boss.portal_position
	press_f()
	await process_frame
	var panel: CanvasLayer = boss.battle_summary
	if not check(is_instance_valid(panel) and panel.visible and panel.layer > 70 and boss.player.locked,
			"F at the gate opens top confirmation without leaving scene"):
		return false
	var status: Label = panel._status
	check(panel._kills_total.text == "5" and panel._boss_time.text == "00:35" and panel._materials_total.text == str(ledger.total())
		and panel._kills_list.get_child_count() == 3 and panel._materials_list.get_child_count() == rewards.size(),
		"modal renders total and per-kind kills, Boss time and material totals")
	var expected_inventory: Dictionary = profile_before.materials.duplicate()
	for id: String in rewards:
		expected_inventory[id] = int(expected_inventory.get(id, 0)) + int(rewards[id])
	press_f()
	await process_frame
	check(current_scene == boss and panel.visible, "repeat F never confirms accidentally")
	panel.cancel_requested.emit()
	check(not panel.visible and not boss.player.locked and boss.portal_ready, "cancel leaves player and portal active")
	press_f()
	await process_frame
	check(panel.visible and current_scene == boss, "same gate reopens the modal")
	if fail_first_write:
		check(profile.last_error != OK and not boss.run_rewards_saved, "first settlement encounters a real write error")
		check(status.visible and status.text == "保存失败，本局收益已保留。", "visible status explains the failed save")
		check(manager.is_run_active() and profile.snapshot() == profile_before,
			"first failure restores the active run and pre-settlement profile")
		check(FileAccess.get_file_as_string(save_path) == disk_before, "first failure leaves the disk save intact")
		panel.return_requested.emit()
		await process_frame
		if not check(current_scene == boss and panel.visible, "confirm with blocked writes keeps retry in the Boss arena"):
			return false
		check(manager.ledger == ledger and manager.is_run_active() and ledger.summary() == rewards and boss.coins == RUN_COINS,
			"failed return retains the same active ledger and coins")
		check(profile.snapshot() == profile_before, "failed writes roll back in-memory inventory, coins and marker")
		check(FileAccess.get_file_as_string(save_path) == disk_before and not FileAccess.file_exists(save_path + ".bak"),
			"failed writes leave the original disk save intact")
		if not check(DirAccess.remove_absolute(blocked_path) == OK, "temporary save path restored"):
			return false
	else:
		check(boss.run_rewards_saved and panel._coins_total.text == str(RUN_COINS) and not status.visible and not panel._notes.visible, "coins appear once, without a duplicate receipt or narration")

	panel.return_requested.emit()
	await physics_frame
	await physics_frame
	var village = current_scene
	if not check(is_instance_valid(village) and village.level_id == &"village_greyford" and village.startup_complete,
			"confirmation returns to the initialized village"):
		return false
	check(village.save_path == save_path, "village inherits the isolated save path")
	var at: Vector2 = village.player.position
	check(at.distance_to(village.village_layout.fog_gate_return_spawn()) < 1.0
		and at.distance_to(village.GATE) >= 40.0 and at.distance_to(village.GATE) <= 120.0
		and village.village_layout.is_in_walk_area(at)
		and village.get_world_2d().direct_space_state.intersect_shape(village._combo_feet_query(at), 1).is_empty(),
		"return uses the authored V2 anchor on walkable ground in front of the gate")
	# The V2 arrival marker is outside interaction range. Verify real access instead of an obsolete 80 px offset.
	Input.action_press("move_up")
	for i in 24:
		await physics_frame
		if village.town_candidate == village.town_fog_gate_handle: break
	Input.action_release("move_up")
	check(village.town_candidate == village.town_fog_gate_handle and village.player.position.distance_to(village.GATE)<at.distance_to(village.GATE),
		"walking toward the gate from the arrival marker offers another departure")
	check(village.profile_store.material_inventory == expected_inventory, "village inventory deltas match all displayed materials")
	check(village.save.get_value("village", "coins", 0) == START_COINS + RUN_COINS, "village credits coins once")
	var saved := ConfigFile.new()
	if not check(ProfileStore.load_save(saved, save_path) == OK, "isolated save reloads from disk"):
		return false
	var reloaded := ProfileStore.new()
	reloaded.setup(saved, save_path)
	check(reloaded.material_inventory == expected_inventory, "disk inventory credits each material once")
	check(saved.get_value("quality_skills","manor_formulas",false), "first victory unlocks recipes together with materials")
	check(saved.get_value("village", "coins", 0) == START_COINS + RUN_COINS, "disk credits coins once")
	check(reloaded.settled_runs == [run_id], "disk contains exactly one settlement marker for this run")
	return true

func press_f() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_F
		event.keycode = KEY_F
		event.pressed = pressed
		Input.parse_input_event(event)

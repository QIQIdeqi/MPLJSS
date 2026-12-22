extends SceneTree

const QUICK := preload("res://scripts/run/quick_alchemy.gd")
const EVENTS := preload("res://scripts/field_event_runtime.gd")
var save_path: String
var run_config: Node
var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		printerr("QUICK_ALCHEMY_FAIL: ", message)

func make_field(seed_value: int, handoff: Dictionary = {}) -> Node2D:
	var packed := load("res://scenes/levels/greyford_01.tscn") as PackedScene
	var field := packed.instantiate()
	field.process_mode = Node.PROCESS_MODE_DISABLED
	field.stage_active = false
	field.field_seed = seed_value
	field.incoming_run = handoff
	field.save_path = save_path
	root.add_child(field)
	current_scene = field
	for enemy: Dictionary in field.enemies:
		enemy.body.queue_free()
	field.enemies.clear()
	field.until_spawn = 999.0
	return field

func lock_reward(field: Node2D, grade: int, reward: String, fixture: String) -> bool:
	var original: String = field.run_manager.run_id
	var quick: QUICK = field.quick_alchemy
	var pool := quick.available_materials()
	for attempt in 2048:
		field.run_manager.run_id = "%s_%d" % [fixture, attempt]
		var draw := quick.lock_draw(pool)
		if draw.grade == grade and draw.reward == reward:
			field.run_manager.run_id = original
			quick.draft = draw
			return true
	field.run_manager.run_id = original
	check(false, "could not roll %s at grade %d in %s" % [reward,grade,fixture])
	return false

func run() -> void:
	run_config = root.get_node("RunConfig")
	save_path = "user://quick_alchemy_smoke_%s.cfg" % run_config.new_run_id()
	if OS.get_cmdline_user_args().has("--migration-test"):
		printerr("This test needs an isolated user directory with disk saves enabled.")
		quit(1)
		return
	var expected_odds := [
		[4000, 4500, 1300, 200], [3900, 4425, 1275, 400],
		[3800, 4350, 1250, 600], [3700, 4275, 1225, 800],
		[3600, 4200, 1200, 1000], [3500, 4125, 1175, 1200],
		[3400, 4050, 1150, 1400], [0, 0, 0, 10000],
	]
	for misses in expected_odds.size():
		var counts := [0, 0, 0, 0]
		for roll in QUICK.WEIGHT_TOTAL:
			counts[QUICK.grade_for(roll, misses)] += 1
		check(counts == expected_odds[misses], "all four odds match at pity step %d" % misses)
	check(QUICK.grade_for(0, 7) == 3, "eighth draw is forced jackpot")
	run_config.begin_entry(&"greyford_01", [])
	var id: String = run_config.entry_id
	var field := make_field(1001)
	var events: EVENTS = field.field_events
	check(field.startup_complete and events.points.has(EVENTS.QUICK_POINT), "Greyford spawns the extra point")
	if not events.points.has(EVENTS.QUICK_POINT):
		field.free()
		quit(1)
		return
	check(field.profile_store.commit_entry_items([], "greyford_01", id), "entry fixture saved")
	var point: Vector2 = events.points[EVENTS.QUICK_POINT]
	field.profile_store.material_inventory.fire_powder = 3
	field.save.set_value(QUICK.SECTION, "misses", 7)
	field.run_manager.collect_material("fire_powder", 1)
	field.player.position = point
	events.tick_charge(1.5, false)
	check(not events.charging and field.quick_alchemy.missing() == 1, "warehouse materials do not start charging")
	field.stage_active = true
	field.spawn_material_drop(point, "dew", 1, false)
	field._physics_process(0.01)
	check(not events.points.has(Vector2i.ZERO) and not field.portal_ready, "legacy branch is gone and the gate cannot open")
	check(field.run_manager.ledger.count("dew") == 1 and field.quick_alchemy.missing() == 0, "real picked-up material qualifies")
	# Keep exactly one local fire powder and one dew to exercise the origin split.
	field.run_manager.ledger.materials.fire_powder = 1
	field.player.position = point
	events.tick_charge(1.49, false)
	events.tick_charge(0.01, true)
	check(not events.charging and field.quick_alchemy.receipt.is_empty(), "damage on the final frame cancels")
	events.tick_charge(0.8, false)
	field.player.position = point + Vector2(81, 0)
	events.tick_charge(0.8, false)
	check(not events.charging and events.progress_s == 0.0, "leaving the circle resets charge")
	field.player.position = point
	events.tick_charge(0.8, false)
	field.player.position = Vector2(6400, 3600)
	# The V5 field mounts the player's chunk before retiring stale chunks.
	# This fixture disables processing, so advance both parts of the stream.
	field._physics_process(.01)
	for frame in 8:
		await process_frame
		field._stream()
		events.tick_charge(0.0, false)
		if not field.chunks.has(Vector2i.ZERO):
			break
	check(not events.charging and not events.points.has(EVENTS.QUICK_POINT), "unloading the chunk resets charge")
	await physics_frame
	field.player.position = point
	field._physics_process(.01)
	check(events.points.get(EVENTS.QUICK_POINT) == point, "returning restores the same point")
	# Exercise the character-upgrade branch for the save/reload case.
	if not lock_reward(field,3,"level","quick_level"):
		field.free()
		quit(1)
		return
	field.profile_store.save_path = "user://missing_parent_" + id + "/progress.cfg"
	field.hp = 37.0
	events.tick_charge(1.5, false)
	var locked: Dictionary = field.quick_alchemy.draft.duplicate(true)
	check(locked.get("grade") == 3 and field.quick_alchemy.receipt.is_empty(), "failed write keeps the draw unrevealed")
	check(field.level == 1 and field.run_manager.ledger.total() == 2 and field.save.get_value(QUICK.SECTION, "misses", 0) == 7,
		"failed write keeps ledger, level and pity")
	check(is_equal_approx(field.hp, 37.0), "failed write does not heal or trigger a level-up")
	field.profile_store.save_path = save_path
	events.tick_charge(1.5, false)
	check(locked.has("cost") and field.quick_alchemy.receipt.get("cost") == locked.cost and field.level == 2 and field.skill_points == 0
		and field.quality_battle.runes.pending_count()==1, "retry commits the same draw with one level reward")
	if field.quick_alchemy.receipt.is_empty():
		field.free()
		quit(1)
		return
	var checkpoint: Dictionary = field.quick_alchemy.receipt.state.get("outdoor_flow",{})
	check(checkpoint.has("waves") and checkpoint.has("hints"), "receipt includes outdoor state")
	check(field.hp == field.MAX_HP and field.quick_alchemy.receipt.state.hp == field.MAX_HP,
		"successful character-level jackpot heals once and persists the healed HP")
	check(field.run_manager.ledger.total() == 0 and field.profile_store.material_count("fire_powder") == 3,
		"only the two local units were consumed")
	check(field.quick_alchemy.reveal_left > 0.0 and not paused and not field.skill_alchemy_open(), "reveal leaves gameplay running")
	field.free()
	# A restart loses the in-memory entry ID. Exercise the real village reentry.
	run_config.reset()
	var village_pack := load("res://scenes/levels/village_greyford.tscn") as PackedScene
	var village := village_pack.instantiate()
	village.save_path = save_path
	root.add_child(village)
	current_scene = village
	village.on_entry_confirmed(&"greyford_01", [])
	field = current_scene
	check(field != village and field.run_manager.run_id == id and field.level == 2, "village reload resumes the saved run once")
	check(field.quick_alchemy.reveal_left == 0.0 and not field.skill_alchemy_open() and field.skill_points == 0
		and field.quality_battle.runes.pending_count()==1, "reentry restores exactly one rune selection")
	check(field.hp == field.MAX_HP, "reentry restores saved health without replaying healing")
	check(field.route_flow_enabled and checkpoint.has("waves") and is_equal_approx(field.encounter.flow.phase, checkpoint.waves.phase),
		"reentry restores the current wave instead of starting a new one")
	check(field.save.get_value(QUICK.SECTION, "misses", -1) == 0, "jackpot resets cross-run pity")
	field.free()
	field = make_field(1001)
	check(field.level == 2 and field.skill_points == 0 and field.upgrades_chosen == 0
		and field.quality_battle.runes.pending_count()==1, "repeated restore cannot duplicate the rune selection")
	field.run_manager.collect_material("poison_sac", 1)
	check(field.settle_run() and field.settle_run(), "normal exit is idempotent")
	check(field.profile_store.material_count("fire_powder") == 3 and field.profile_store.material_count("poison_sac") == 1,
		"exit brings back only remaining materials")
	field.free()
	run_config.reset()
	field = make_field(1002)
	check(field.level == 1 and field.quick_alchemy.receipt.is_empty(), "new run gets an unused point")
	check(field.save.get_value(QUICK.SECTION, "misses", -1) == 0, "new run reads prior pity from disk")
	field.free()
	test_cross_run_pity()
	test_legacy_skill_reward(false)
	test_legacy_skill_reward(true)
	print("QUICK_ALCHEMY checks=%d failures=%d" % [checks, failed])
	quit(0 if failed == 0 else 1)

func test_cross_run_pity() -> void:
	# Bring each non-jackpot grade through the live transaction at least once.
	for index in 8:
		var field := make_field(1002)
		var quick: QUICK = field.quick_alchemy
		check(int(field.save.get_value(QUICK.SECTION, "misses", -1)) == index, "new runs read the persisted pity sequence")
		field.run_manager.collect_material("poison_sac", 1)
		field.run_manager.collect_material("ember_core", 1)
		field.run_manager.collect_material("earth_core", 6)
		var eligible := quick.available_materials()
		check(eligible == {"poison_sac": 1, "ember_core": 1, "earth_core": 6}, "rare materials enter the pool by unit")
		var expected: int = [0, 1, 2, 1, 1, 2, 2, 3][index]
		var reward: String = ["none", "xp", "material", "material", "coins", "xp", "coins", "rune"][index]
		var amount := 2 if expected == 1 else 5
		var starting_xp := 2 if index == 5 else 0
		field.xp = starting_xp
		if not lock_reward(field,expected,reward,"quick_grade_%d" % index):
			field.free()
			return
		check(quick.settle() and quick.receipt.grade == expected, "the expected grade settles")
		var consumed := 0
		for count: int in quick.receipt.cost.values():
			consumed += count
		var expected_materials := 8 - consumed + (amount if reward == "material" else 0)
		var expected_coins := (4 if expected == 1 else 10) if reward == "coins" else 0
		check(consumed >= 2 and consumed <= 4 and field.run_manager.ledger.total() == expected_materials,
			"cost stays within 2–4 units when the bag holds more than four")
		check(field.coins == expected_coins and field.level == 1, "grade grants the listed reward")
		check(quick.settle() and field.coins == expected_coins and field.run_manager.ledger.total() == expected_materials,
			"revisiting a completed point cannot pay out twice")
		check(field.xp == starting_xp + (amount if reward == "xp" else 0), "experience matches draw")
		if reward == "material":
			var material: String = quick.receipt.material
			check(material in ["fire_powder", "dew"] and quick.available_materials().get(material, 0) == amount,
				"grade %d puts the full material reward into the spendable pool" % expected)
		if index == 5:
			field.stage_active = true
			field._physics_process(0.01)
			check(field.level == 2 and field.xp == 1 and field.skill_points == 0 and not field.skill_alchemy_open()
				and field.quality_battle.runes.pending_count()==1, "experience crosses one level and queues one rune")

		if reward == "rune":
			var instance_id: String = field.run_manager.run_id+":"+QUICK.POINT_ID
			check(field.level==1 and field.skill_points==0 and field.quality_battle.runes.pending_count()==1
				and field.quality_battle.runes.queue[0].id==instance_id, "furnace awards one unique selection without a level")
			var copy := make_field(1002,QUICK.resume_state(quick.receipt))
			check(copy.level==1 and copy.quality_battle.runes.pending_count()==1 and copy._level_alchemy_pending,
				"restoring the furnace receipt resumes one delayed rune selection")
			copy.free()
		check(field.settle_run(), "the tested run settles")
		field.free()
	var readback := ConfigFile.new()
	check(readback.load(save_path) == OK and readback.get_value(QUICK.SECTION, "misses", -1) == 0,
		"eighth actual transaction clears pity")

func test_legacy_skill_reward(maxed: bool) -> void:
	var fresh := make_field(1002)
	var legacy: Dictionary = fresh.capture_run()
	fresh.free()
	legacy.erase("quality_battle")
	legacy.erase("gathering")
	legacy.erase("outdoor_flow")
	legacy.resume_position = Vector2(1344,1344)
	legacy.skills = []
	var field := make_field(1002,legacy)
	var quick: QUICK = field.quick_alchemy
	check(field.quality_battle==null,"old checkpoint retains skill reinforcement rules")
	check(not field.route_flow_enabled and not field.route_sites_enabled, "old checkpoint keeps old pacing and event positions")
	field.save.set_value(QUICK.SECTION, "misses", QUICK.PITY_LIMIT)
	field.run_manager.collect_material("dew", 2)
	var skill_id := StringName(UpgradeManager.SKILLS.ROWS[0].id)
	field.alchemy_system.skills.add_skill(skill_id)
	var runtime: SkillRuntime = field.alchemy_system.skills.runtime_for(skill_id)
	var other := StringName(UpgradeManager.SKILLS.ROWS[1].id)
	field.alchemy_system.skills.add_skill(other)
	# Restoring an empty legacy list can also supply the starter spell.
	# This case requires exactly one valid upgrade target.
	for candidate: SkillRuntime in field.alchemy_system.skills.runtimes:
		if candidate.skill_id != skill_id:
			candidate.level = UpgradeManager.MAX_SKILL_LEVEL
	if not lock_reward(field,3,"skill","legacy_quick"):
		field.free()
		return
	if maxed:
		runtime.level = UpgradeManager.MAX_SKILL_LEVEL
		check(quick.settle() and quick.receipt.reward == "level" and field.level == 2
			and runtime.level == UpgradeManager.MAX_SKILL_LEVEL, "old skill jackpot falls back to a level when all skills are maxed")
		quick.tick(QUICK.REVEAL_SECONDS + 0.01)
		check(not field.skill_alchemy_open() and field.skill_points == 1
			and is_equal_approx(quick.receipt.state.level_alchemy_remaining, 1.0),
			"old fallback grants a skill point with the one-second delay")
	else:
		check(quick.settle() and quick.settle() and quick.receipt.skill_id==skill_id and runtime.level==2
			and field.alchemy_system.skills.runtime_for(other).level==UpgradeManager.MAX_SKILL_LEVEL,
			"old jackpot upgrades the eligible skill exactly once")
	field.free()

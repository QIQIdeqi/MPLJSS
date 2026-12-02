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

func make_field(seed_value: int) -> Node2D:
	var packed := load("res://scenes/levels/greyford_01.tscn") as PackedScene
	var field := packed.instantiate()
	field.process_mode = Node.PROCESS_MODE_DISABLED
	field.stage_active = false
	field.field_seed = seed_value
	field.save_path = save_path
	root.add_child(field)
	current_scene = field
	for enemy: Dictionary in field.enemies:
		enemy.body.queue_free()
	field.enemies.clear()
	field.until_spawn = 999.0
	return field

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
	field.player.position = events.points[Vector2i.ZERO]
	field._physics_process(1.5)
	check(events.completed.has(Vector2i.ZERO) and field.boss_gate_cuts == 1, "old branch still supplies drops and gate cut")
	field.player.position = events.points[Vector2i.ZERO]
	field._physics_process(0.01)
	check(field.run_manager.ledger.count("dew") == 1 and field.quick_alchemy.missing() == 0, "picked-up event drop qualifies")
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
	field.stream_field()
	check(not events.charging and not events.points.has(EVENTS.QUICK_POINT), "unloading the chunk resets charge")
	await physics_frame
	field.player.position = point
	field.stream_field()
	check(events.points[EVENTS.QUICK_POINT] == point, "returning restores the same point")
	# Exercise the character-upgrade branch for the save/reload case.
	while true:
		var draw: Dictionary = field.quick_alchemy.lock_draw(field.quick_alchemy.available_materials())
		if draw.reward == "level":
			field.quick_alchemy.draft = draw
			break
		field.run_manager.run_id += "a"
	field.run_manager.run_id = id
	field.profile_store.save_path = "user://missing_parent_" + id + "/progress.cfg"
	events.tick_charge(1.5, false)
	var locked: Dictionary = field.quick_alchemy.draft.duplicate(true)
	check(locked.get("grade") == 3 and field.quick_alchemy.receipt.is_empty(), "failed write keeps the draw unrevealed")
	check(field.level == 1 and field.run_manager.ledger.total() == 2 and field.save.get_value(QUICK.SECTION, "misses", 0) == 7,
		"failed write keeps ledger, level and pity")
	field.profile_store.save_path = save_path
	events.tick_charge(1.5, false)
	check(field.quick_alchemy.receipt.cost == locked.cost and field.level == 2 and field.quick_alchemy.pending(),
		"retry commits the same draw with a saved upgrade")
	check(field.run_manager.ledger.total() == 0 and field.profile_store.material_count("fire_powder") == 3,
		"only the two local units were consumed")
	check(field.quick_alchemy.reveal_left > 0.0 and not paused and not field.upgrade_ui.visible, "reveal leaves gameplay running")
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
	check(field.quick_alchemy.reveal_left == 0.0 and field.quick_alchemy.pending(), "reentry reveals the saved grade and pending cards")
	check(field.save.get_value(QUICK.SECTION, "misses", -1) == 0, "jackpot resets cross-run pity")
	var candidates: Array = field.quick_alchemy.receipt.candidates
	field.quick_alchemy.tick(QUICK.RESULT_BEFORE_CHOICE_SECONDS)
	check(field.upgrade_ui.visible and field.upgrade_ui.candidates == candidates, "same pending upgrade is offered")
	var pick: Dictionary = candidates[0]
	field.upgrade_ui._choose(pick)
	check(field.quick_alchemy.receipt.selected == pick and not field.quick_alchemy.pending(), "choice saves before it applies")
	field.free()
	field = make_field(1001)
	check(field.level == 2 and field.upgrades_chosen == 1 and not field.quick_alchemy.pending(), "chosen reward restores exactly once")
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
	test_maxed_skill_fallback()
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
		var reward: String = ["none", "xp", "material", "material", "coins", "xp", "coins", "skill"][index]
		var amount := 2 if expected == 1 else 5
		var starting_xp := 2 if index == 5 else 0
		var maxed_id := StringName(UpgradeManager.SKILLS.ROWS[1].id)
		var skill_id := StringName(UpgradeManager.SKILLS.ROWS[0].id)
		field.xp = starting_xp
		if reward == "skill":
			field.alchemy_system.skills.add_skill(skill_id)
			field.alchemy_system.skills.add_skill(maxed_id)
			field.alchemy_system.skills.runtime_for(maxed_id).level = UpgradeManager.MAX_SKILL_LEVEL
		# Select a stable run identifier which naturally rolls the grade under test.
		var salt := 0
		while quick.lock_draw(eligible).grade != expected or quick.lock_draw(eligible).reward != reward:
			salt += 1
			field.run_manager.run_id = "quick_grade_%d_%d" % [index, salt]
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
			check(field.level == 2 and field.xp == 1 and field.upgrade_ui.visible and field.upgrade_ui.candidates.size() == 3,
				"large experience reward crosses the threshold and opens the regular three choices")
			field.upgrade_ui._choose(field.upgrade_ui.candidates[0])
		if reward == "skill":
			check(quick.receipt.skill_id == skill_id and field.alchemy_system.skills.runtime_for(skill_id).level == 2
				and field.alchemy_system.skills.runtime_for(maxed_id).level == UpgradeManager.MAX_SKILL_LEVEL,
				"jackpot upgrades the eligible equipped skill exactly once and skips the maxed skill")
		check(field.settle_run(), "the tested run settles")
		field.free()
	var readback := ConfigFile.new()
	check(readback.load(save_path) == OK and readback.get_value(QUICK.SECTION, "misses", -1) == 0,
		"eighth actual transaction clears pity")

func test_maxed_skill_fallback() -> void:
	var field := make_field(1002)
	var quick: QUICK = field.quick_alchemy
	field.save.set_value(QUICK.SECTION, "misses", QUICK.PITY_LIMIT)
	field.run_manager.collect_material("dew", 2)
	var skill_id := StringName(UpgradeManager.SKILLS.ROWS[0].id)
	field.alchemy_system.skills.add_skill(skill_id)
	var runtime: SkillRuntime = field.alchemy_system.skills.runtime_for(skill_id)
	# Find a seed that rolls skill reinforcement, then replay it with every slot maxed.
	var salt := 0
	while quick.lock_draw(quick.available_materials()).reward != "skill":
		salt += 1
		field.run_manager.run_id = "quick_maxed_%d" % salt
	for equipped: SkillRuntime in field.alchemy_system.skills.runtimes:
		equipped.level = UpgradeManager.MAX_SKILL_LEVEL
	check(quick.settle() and quick.receipt.reward == "level" and field.level == 2
		and runtime.level == UpgradeManager.MAX_SKILL_LEVEL, "a skill jackpot with all equipped skills maxed grants a character level")
	quick.tick(QUICK.REVEAL_SECONDS + QUICK.RESULT_BEFORE_CHOICE_SECONDS + 0.01)
	check(field.upgrade_ui.visible and field.upgrade_ui.candidates.size() == 3,
		"maxed-skill fallback opens the regular three choices")
	field.free()

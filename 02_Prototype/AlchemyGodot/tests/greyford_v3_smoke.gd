
extends SceneTree

const DROP_TABLE := preload("res://data/materials/drop_table.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GREYFORD_FAIL: ", message)

func workbench_gate() -> void:
	var village := (load("res://scenes/levels/village_greyford.tscn") as PackedScene).instantiate()
	root.add_child(village)
	var workbench = village.workbench_ui
	var profile: ProfileStore = village.profile_store
	for id in ["dew", "fire_powder", "wind_crystal"]:
		profile.material_inventory[id] = 2
	workbench.open()
	workbench._select_material("wind_crystal")
	workbench._select_material("fire_powder")
	workbench._submit_experiment()
	workbench._submit_experiment()
	workbench.close() # Skip the already committed animation and expose the receipt.
	check(workbench.visible and workbench.feedback.text.contains("粗炼火花"), "G0 same-screen result can be read after skipping")
	check(profile.ability_count("spark") == 1 and profile.material_count("wind_crystal") == 1
		and profile.material_count("fire_powder") == 1, "G0 one common item for two materials; repeated Enter does not charge twice")
	workbench._select_material("dew")
	workbench._remove_material(0)
	check(profile.material_count("dew") == 2, "G0 withdrawing an uncommitted ingredient is free")
	workbench.close()
	check(not workbench.visible, "G0 return to village after reviewing the result")
	village.free()

func boss_loot_gate() -> void:
	var field := (load("res://scenes/levels/greyford_01_boss.tscn") as PackedScene).instantiate()
	field.field_seed = 1001
	root.add_child(field)
	current_scene = field
	field.player.position = field.boss.body.position + Vector2(170, 0)
	field.profile_store.save_path = "res://project.godot/greyford_v3.cfg"
	field.damage_enemy(field.boss.entry, 999999.0)
	var death: Tween = field.boss_death
	check(death != null and field.run_manager.ledger.total() == 0, "G0 remote Boss kill waits for the death animation")
	if death == null:
		field.free()
		return
	await death.finished
	for i in 300:
		if field.ended:
			break
		await physics_frame
	check(field.ended and not field.run_rewards_saved and field.profile_store.material_count("dew") == 0,
		"G0 failed save rolls back the persistent inventory")
	var save_path: String = "res://.godot/greyford_v3_" + field.run_manager.run_id + ".cfg"
	field.profile_store.save_path = save_path
	check(field.settle_run() and field.settle_run(), "G0 existing ledger saves on retry and repeated exits are idempotent")
	var saved := ConfigFile.new()
	check(ProfileStore.load_save(saved, save_path) == OK, "G0 Boss rewards persist to an isolated SSD save")
	var reloaded := ProfileStore.new()
	reloaded.setup(saved, save_path)
	if DROP_TABLE.TEST_ALL_MATERIALS:
		var payout: Dictionary = field.run_manager.ledger.summary()
		check(payout.size() == 1 and field.run_manager.ledger.total() == 1
			and reloaded.material_count(payout.keys()[0]) == 1, "G0 one random Boss material survives a failed save and retry")
	else:
		for entry in DROP_TABLE.BOSS_DROPS:
			var amount := reloaded.material_count(entry.material_id)
			check(amount >= int(entry.min) and amount <= int(entry.max), "G0 reloaded material matches single Boss roll: " + entry.material_id)
	var replay := RunManager.new()
	replay.setup(reloaded)
	replay.start_run(field.run_manager.run_id)
	replay.collect_material("dew", 4)
	var before := reloaded.material_count("dew")
	check(replay.settle_run_materials("test") and reloaded.material_count("dew") == before, "G0 replay of the same run ID does not duplicate rewards")
	field.leave_run()
	check(current_scene != field and not current_scene.combat, "G0 settled Boss returns to village")
	current_scene.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	await process_frame

func run() -> void:
	check(OS.get_cmdline_user_args().has("--migration-test"), "isolated save mode")
	if failures == 0:
		workbench_gate()
		await boss_loot_gate()
	print("GREYFORD_SMOKE_%s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures else 0)

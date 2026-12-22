extends SceneTree
## Use real isolated profile writes, without --migration-test.
const OUTDOORS := "res://scenes/levels/greyford_01.tscn"
const LEGACY := "res://scenes/battle.tscn"
const TIMER := preload("res://scripts/run/greyford_timeout.gd")
var checks := 0
var failures := 0
var paths: Array[String] = []


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("GREYFORD TIMEOUT " + reason)


func stage_for(scene: String, path: String, incoming := {}) -> Node:
	var stage := (load(scene) as PackedScene).instantiate()
	stage.save_path = path
	stage.field_seed = int(incoming.get("stage_seed", 27711))
	stage.incoming_run = incoming
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(stage)
	current_scene = stage
	check(stage.startup_complete and stage.stage_active, "loaded " + scene)
	return stage


func isolated_profile() -> String:
	var path := "user://greyford_timeout_%s_%s.cfg" % [OS.get_process_id(), paths.size()]
	paths.append(path)
	var cfg := ConfigFile.new()
	cfg.set_value("tutorial", "brew_introduced", true)
	cfg.set_value("village", "coins", 40)
	cfg.set_value("material_inventory", "dew", 4)
	check(ProfileStore.write_save(cfg, path) == OK, "isolated profile initialized")
	return path


func run() -> void:
	if OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Run greyford_timeout_smoke without --migration-test")
		quit(1)
		return
	var elapsed := 0.0
	for i in 53999:
		elapsed += 1.0 / 60.0
	check(not TIMER.due(elapsed, 0.0) and TIMER.due(elapsed, 1.0 / 60.0), "exact 60 Hz boundary")
	check_campaign()
	var old := stage_for(LEGACY, isolated_profile())
	old.run_time = 953.0
	old._physics_process(1.0 / 60.0)
	check(old.ended and old.run_rewards_saved and not old.run_victory, "overdue legacy save extracts on resume")
	old.free()
	for scene: String in ["res://scenes/levels/greyford_wilds.tscn", "res://scenes/levels/greyford_01_boss.tscn"]:
		var other := stage_for(scene, isolated_profile())
		other.run_time = 900.0
		other._physics_process(1.0 / 60.0)
		check(not other.ended and not other.run_rewards_saved and other.run_manager.is_run_active(),
			"unaffected " + scene)
		other.free()
	await process_frame
	for path in paths:
		for suffix: String in ["", ".bak", ".tmp"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
	print("GREYFORD TIMEOUT ", checks - failures, "/", checks)
	quit(int(failures > 0))


func check_campaign() -> void:
	var path := isolated_profile()
	var stage := stage_for(OUTDOORS, path)
	stage.run_time = 899.95
	stage.topology_ui.atlas = true
	stage._physics_process(0.5)
	check(not stage.ended and stage.run_time == 899.95, "atlas pauses timeout")
	stage.topology_ui.atlas = false
	stage._physics_process(0.01)
	check(not stage.ended and is_equal_approx(stage.run_time, 899.96), "field active until deadline")
	stage.coins = 17
	stage.run_manager.collect_material("dew", 3)
	stage._save_quality_checkpoint()
	var disk := ConfigFile.new()
	check(disk.load(path) == OK, "saved field checkpoint on disk")
	var checkpoint: Dictionary = disk.get_value("quality_run", "active", {})
	var state: Dictionary = checkpoint.get("state", {})
	check(not state.is_empty() and is_equal_approx(float(state.get("run_time", 0.0)), 899.96),
		"checkpoint includes field clock")
	stage.free()
	if state.is_empty():
		return
	stage = stage_for(OUTDOORS, path, state)
	var events = stage.world_events
	var sites: Array = events.registered_sites()
	if not sites.is_empty():
		stage.player.position = sites[0].position
		events.tick(0.0)
		events.start()
	check(events.state == events.State.ACTIVE, "in-progress event at timeout")
	stage.spawn_material_drop(stage.player.position, "dew", 11, false)
	var health: float = stage.hp
	stage._physics_process(0.1)
	check(stage.run_time == 900.0 and stage.ended and stage.hp == health and stage.player.locked,
		"deadline stops combat without killing hero")
	check(stage.run_rewards_saved and not stage.run_victory and not stage.town_first_clear
		and not stage.victory_return_gate and not stage.town_done(&"c01_cleared"), "no boss or story clear")
	check(events.state == events.State.NONE and events.mobs().is_empty() and stage.boss_gate_progress.completed.is_empty(),
		"unfinished event suspended without gate progress")
	var summary := stage.get_node("Interface/RunSettlement")
	check(summary.visible and "安全撤离" in summary.get_node("Panel/Summary/Title").text, "normal withdrawal report")
	stage._physics_process(1.0)
	stage.finish(false)
	check(stage.settle_run() and stage.run_manager.run_id == checkpoint.run_id,
		"settlement retains the restored run identity")
	# ConfigFile.load merges into its current contents. Read this as a fresh
	# process would, without the pre-settlement checkpoint in memory.
	var settled := ConfigFile.new()
	check(settled.load(path) == OK and not settled.has_section_key("quality_run", "active"),
		"settlement committed and checkpoint retired")
	check(settled.get_value("village", "coins", -1) == 57 and settled.get_value("material_inventory", "dew", -1) == 7
		and stage.material_drops.is_empty(), "banked exactly once, no late pickups")
	stage.free()

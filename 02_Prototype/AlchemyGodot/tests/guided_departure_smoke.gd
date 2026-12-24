extends SceneTree
## Isolated real profile and campaign scene. Do not pass --migration-test.
const PROFILE := preload("res://scripts/run/profile_store.gd")
const FLOW := preload("res://scripts/expedition_rebuild/route_flow_v5.gd")
const STAGE := "res://scenes/levels/greyford_01.tscn"
var checks := 0
var failed := 0
var path := "user://qa/guided_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error("GUIDED " + label)

func stage(state: Dictionary = {}):
	var f = (load(STAGE) as PackedScene).instantiate()
	f.stage_active = false
	f.field_seed = 26
	f.save_path = path
	f.incoming_run = state
	root.add_child(f)
	current_scene = f
	f.set_physics_process(false)
	f.player.set_physics_process(false)
	f.update_camera(0.0)
	f.camera.force_update_scroll()
	check(f.startup_complete and f.startup_error.is_empty(), "campaign initialized")
	return f

func tick(enc, steps: int) -> void:
	for i in steps:
		enc.advance(.1)

func kill(f) -> void:
	var target: Dictionary = f.encounter.owned_enemies.front()
	f.damage_pure_resonance(target, 999999)
	check(not f.enemies.has(target), "one real lethal hit")

func run() -> void:
	if "--migration-test" in OS.get_cmdline_user_args():
		push_error("guided departures need an isolated disk profile")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var profile := ConfigFile.new()
	var old := FLOW.new()
	old.begin_departure(profile)
	check(old.population_target() == 30 and old.intro_kills < 0, "legacy profiles keep the normal target")
	profile.set_value("entry", "guided_start", true)
	check(PROFILE.write_save(profile, path) == OK, "create new profile")
	var config = root.get_node("RunConfig")
	config.reset()
	config.begin_entry(&"greyford_01", [])
	var f = stage()
	var enc = f.encounter
	check(enc.flow.population_target() == 5, "first entry starts at five")
	check(not f._commit_skill_departure(&"greyford_01", ["unknown"]), "a rejected loadout does not count")
	check(f._commit_skill_departure(&"greyford_01", f.quality_battle.planned), "confirm and write departure")
	config.confirm_entry()
	var receipt: Dictionary = f.save.get_value("quality_run","active",{})
	check(receipt.state.outdoor_flow.waves.intro_kills == 0, "arrival snapshot already contains tutorial state")
	tick(enc, 490)
	check(enc.owned_enemies.size() == 5 and enc.flow.pursuit.sent == 0, "waiting neither spawns pursuers nor raises target")
	if enc.owned_enemies.is_empty():
		quit(1)
		return
	enc.owned_enemies.front().body.position += Vector2.RIGHT * 2100
	tick(enc, 8)
	check(enc.flow.intro_kills == 0 and enc.owned_enemies.size() == 5, "retirement and refill do not count")
	for i in 8:
		kill(f)
		tick(enc, 6)
		check(enc.flow.intro_kills == i+1, "one death counted exactly once")
		check(enc.owned_enemies.size() == (5 if i < 4 else 10), "first threshold after five kills")
	var ev = f.world_events
	ev.state = ev.State.ACTIVE
	f._route_event_changed(true)
	kill(f)
	tick(enc, 80)
	check(enc.owned_enemies.size() == 9 and enc.flow.intro_kills == 8, "pause refills and freeze progress during event")
	check(not enc._spawn_wave({}, f.player.position), "a pending camp cannot spawn during the event")
	var captured: Dictionary = f.capture_run()
	var saved := FLOW.new()
	saved.restore(captured.outdoor_flow.waves)
	check(saved.population_target() == 10 and saved.intro_kills == 8, "checkpoint preserves partial five")
	ev.state = ev.State.RESULT
	f._route_event_changed(false, true)
	tick(enc, 20)
	check(enc.owned_enemies.size() == 9, "post-event rest preserved")
	tick(enc, 32)
	check(enc.owned_enemies.size() == 10, "resume at saved target")
	var handoff: Dictionary = f.quality_checkpoint_record(f.capture_run()).state
	f.free()
	f = stage(handoff)
	enc = f.encounter
	tick(enc, 15)
	check(enc.owned_enemies.size() == 10 and enc.flow.intro_kills == 8, "resume keeps first run despite paid receipt")
	for n in range(9, 28):
		kill(f)
		tick(enc, 7)
		var target := mini(30, 5 + n - n % 5)
		check(enc.owned_enemies.size() == target, "after %d kills expected %d got %d" % [n,target,enc.owned_enemies.size()])
	tick(enc, 485)
	check(enc.flow.pursuit.sent == 0 and enc.flow.population_target() == 30, "no pursuit after reaching cap")
	check(enc._pack_load() >= enc.MAX_LIVE, "authored packs cannot overshoot the guided cap")
	f.free()
	config.begin_entry(&"greyford_01", [])
	f = stage()
	enc = f.encounter
	tick(enc, 17)
	check(enc.owned_enemies.size() == 10, "next fresh departure starts at ten")
	tick(enc, 43)
	check(enc.owned_enemies.size() == 30, "regular population restored")
	enc.flow.pursuit.remaining = .1
	tick(enc, 3)
	check(enc.flow.pursuit.sent == 1 and enc.owned_enemies.filter(func(e): return e.has("pursuit_until")).size() == 20, "pursuit restored on later departures")
	f.queue_free()
	await process_frame
	print("GUIDED DEPARTURE ", checks-failed, "/", checks)
	quit(int(failed != 0))

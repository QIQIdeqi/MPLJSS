extends SceneTree
## --headless --fixed-fps 60 --script res://tests/wilds_hunt_smoke.gd -- --migration-test
## Fixed-rank fixtures exercise the actual free field, not campaign event doors.
const HUNT := preload("res://scripts/expedition_rebuild/wilds_hunt_v5.gd")
const STAGE := "res://scenes/levels/greyford_wilds.tscn"
const CAMPAIGN := "res://scenes/levels/greyford_01.tscn"
var checks := 0
var failures := 0
var f
var path := "user://hunt_%d.cfg" % OS.get_process_id()


func _initialize() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)


func stage(state := {}, scene := STAGE) -> void:
	if is_instance_valid(f):
		f.free()
	f = (load(scene) as PackedScene).instantiate()
	f.field_seed = 26
	f.stage_active = false
	f.incoming_run = state
	root.add_child(f)
	current_scene = f
	f.set_physics_process(false)
	f.player.set_physics_process(false)
	check(f.startup_complete and f.startup_error.is_empty(), "field started")


func save_reload() -> Dictionary:
	var save := ConfigFile.new()
	save.set_value("quality_run", "active", f.quality_checkpoint_record(f.capture_run()))
	check(save.save(path) == OK, "write real ConfigFile checkpoint")
	var read := ConfigFile.new()
	check(read.load(path) == OK, "parse disk checkpoint")
	return read.get_value("quality_run", "active").state


func cross(key: Vector2i, rank: int) -> void:
	var chunk: Dictionary = f._load_chunk(key)
	f.player.position = chunk.seams[Vector2i.LEFT].position + Vector2(3, 0)
	f.level = rank
	f._physics_process(1.0 / 60.0)


func curve() -> bool:
	for rank in [1, 9, 10, 11, 12, 14, 16, 20, 21]:
		var first := 0
		var count := 0
		var total := 0
		for world in range(1, 10001):
			for i in HUNT.GUARANTEE:
				var key := Vector2i(i + 1, 0)
				if HUNT.succeeds(world, key, rank, i):
					count += 1
					total += i + 1
					first += int(i == 0)
					break
		print("Lv", rank, " first=", first, "/10000 mean legal=", total / 10000.0)
		check(count == (0 if rank < 10 else 10000), "level cutoff and bounded tail")
		check(absi(first - 100 * HUNT.percent(rank, 0)) < 180, "seeded first-chunk sample")
	check(HUNT.percent(10, 0) == 6 and HUNT.percent(21, 0) == 100, "low start, high cap")
	for rank in range(10, 21):
		check(HUNT.percent(rank + 1, 0) > HUNT.percent(rank, 0), "strict rank growth")
	return true


func pity() -> bool:
	stage()
	# These actual seed-26 pads miss with 9,90,52,99 against 6,6,26,46.
	for x in [1, 2, 4, 6]:
		cross(Vector2i(x, 0), 10)
	check(f._hunt.misses == 4 and f.boss_gates.is_empty(), "four legal misses in mounted terrain")
	stage(save_reload())
	cross(Vector2i(6, 0), 10)
	check(f._hunt.misses == 4 and f.boss_gates.is_empty(), "reloading and revisiting preserve pity")
	cross(Vector2i(8, 0), 10)
	check(f.boss_gates.has(Vector2i(8, 0)) and not is_instance_valid(f.boss), "fifth legal chunk guarantees a door, not a fight")
	return true


func play() -> bool:
	stage()
	var far := Vector2i(12, 0)
	var near := Vector2i.RIGHT
	f.level = 21
	f._load_chunk(far)
	f.topology_ui._register_active()
	f._refresh_location()
	check(f._hunt.entries.is_empty() and f.boss_gates.is_empty(), "preload and atlas do not roll")
	cross(far, 9)
	check(f.terrain_level_for(far) > 10 and f._hunt.entries.get(far) == 9 and f.boss_gates.is_empty(), "far low-level entry blocked")
	f.level = 21
	f._enter_wilds_chunk()
	f._retire_chunk(far)
	cross(far, 21)
	check(f._hunt.entries.get(far) == 9 and f._hunt.misses == 0 and f.boss_gates.is_empty(), "level gain and remount cannot reroll")
	cross(near, 10)
	check(f._hunt.misses == 1 and f._hunt.entries.get(near) == 10, "seed 26 rolls 9 at level ten and misses")
	var state := save_reload()
	stage(state)
	cross(near, 21)
	check(f._hunt.entries.get(near) == 10 and f._hunt.misses == 1 and f.boss_gates.is_empty(), "reload cannot reroll")
	cross(Vector2i(3, 0), 21)
	check(f._hunt.misses == 1 and f.boss_gates.is_empty(), "chunk without legal pad does not advance pity")
	var owner := Vector2i(4, 0)
	cross(owner, 21)
	check(f.boss_gates.has(owner) and f.seen_bosses.size() == 1 and not is_instance_valid(f.boss), "only an arch appears, no forced fight")
	if not f.boss_gates.has(owner):
		return false
	var gate: Dictionary = f.boss_gates[owner]
	check(f._chunk_space[owner].clear_at(gate.position, 55.0) and f.chunk_at(gate.position) == owner and not f.use_gate(gate), "underlying pad clears 55px before fitting piers, owned and out of F range")
	f._retire_chunk(owner)
	cross(Vector2i(5, 0), 21)
	check(f.seen_bosses.size() == 1 and f.boss_gates.is_empty(), "unloaded owner prevents other rolls")
	stage(save_reload())
	check(f.seen_bosses.get(gate.id) == gate and f.boss_gates.is_empty(), "offscreen owner survived disk")
	f._load_chunk(owner)
	check(f.boss_gates.get(owner) == gate, "exact door restored on remount")
	f.place_player_for_gate(gate.position)
	check(f.use_gate(gate) and is_instance_valid(f.boss), "nearby voluntary entry")
	f.boss.entry.hp = 32.0
	stage(save_reload())
	check(is_instance_valid(f.boss) and f.boss.entry.hp == 32.0 and f.arena_gate == gate, "fight resumes at saved door with HP")
	f._leave_chamber()
	check(f.seen_bosses.size() == 1 and f.boss_gates.get(owner) == gate, "retreat keeps same door")
	# Pre-patch saves had no hunt ledger. Restore the original seeded
	# distant gate rather than rolling at the current level on load.
	state.erase("wilds_hunt")
	var old := Vector2i(8, 0)
	var chunk: Dictionary = f._load_chunk(old)
	var old_at := HUNT.legacy_position(chunk, f.spawn_position)
	state.resume_position = chunk.start
	state.level = 4
	stage(state)
	check(old_at.is_finite() and f._hunt.gate.get("position") == old_at, "old surface checkpoint preserves its existing arch")
	state.resume_position = old_at + Vector2(0, f.WORLD_SPAN * 240.0 + 246.0)
	state.resume_surface = old_at
	state.resume_gate = old
	state.resume_boss_hp = 49.0
	stage(state)
	check(is_instance_valid(f.boss) and f.boss.entry.hp == 73.5 and f.boss.max_hp == 810.0 and f.arena_gate.position == old_at, "legacy landlord keeps 49/540 HP, now 73.5/810")
	if is_instance_valid(f.boss):
		check(f.boss.manor.duel_count == 3 and not f.boss.manor.duel, "old hunt without a manor snapshot does not replay passed thresholds")
		stage(save_reload())
		check(is_instance_valid(f.boss) and f.boss.entry.hp == 73.5 and f.boss.manor.duel_count == 3, "migrated HP and consumed thresholds survive the next disk load")
	state.outdoor_flow.waves.intro_kills = 0
	stage(state)
	check(f.is_guided_departure() and f._hunt == null and not is_instance_valid(f.boss) and f.seen_bosses.is_empty(), "guided first trip vetoes stale gate")
	stage({}, CAMPAIGN)
	cross(far, 21)
	check(f._hunt == null and f.boss_gate_progress != null and not f.capture_run().has("wilds_hunt"), "campaign event contract unchanged")
	return true


func run() -> void:
	check(curve(), "curve checks returned")
	check(play(), "actual scene checks returned")
	check(pity(), "tail checks returned")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("WILDS HUNT ", checks - failures, "/", checks)
	quit(int(failures != 0))

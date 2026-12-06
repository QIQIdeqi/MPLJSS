extends SceneTree
## Run with --headless -s res://tests/expedition_v5_spawn_prefetch_smoke.gd -- --migration-test.
const WILDS := "res://scenes/levels/greyford_wilds.tscn"
const KEY := Vector2i.ZERO
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(valid: bool, message: String) -> void:
	checks += 1
	if not valid:
		failures += 1
		push_error("WILDS_SPAWN_PREFETCH: " + message)


func run() -> void:
	var field = (load(WILDS) as PackedScene).instantiate()
	field.field_seed = 26
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.stage_active = true
	var rt = field.world_events
	var authored: Array = field.chunks[KEY].sites
	check(field.startup_complete and authored.size() >= 2, "selectable Wilds opens with predefined sites")
	if not field.startup_complete or authored.is_empty():
		quit(1)
		return
	var origin: Vector2 = authored[0].position
	field.player.position = origin + Vector2(1130,0)
	var planner_started := Time.get_ticks_usec()
	rt._prefetch_profiles(field.player.position)
	check(rt._profile_jobs.has(KEY) and not rt._chunks[KEY][0].resolved,
		"worker starts beyond marker reveal distance without mutating the published chunk")
	while rt._profile_jobs.has(KEY) and Time.get_ticks_usec() - planner_started < 3_000_000:
		await process_frame
		rt._harvest_profiles()
	var site: Dictionary = rt._chunks[KEY][0]
	check(not rt._profile_jobs.has(KEY) and site.resolved and site.has("spawn_packs"),
		"completed job publishes type and reusable placement together")
	if not site.has("spawn_packs"):
		quit(1)
		return
	for anchor: Vector2 in site.spawn_packs:
		for point: Vector2 in site.spawn_packs[anchor]:
			check(field.lab_can_walk(point, 14.0) and rt._lane_clear(anchor, point, 12.0),
				"detached-mask result agrees with live walkability and route")
	field.player.position = origin
	rt.tick(0.0)
	check(rt.kind == site.kind and rt.center == origin, "placement planning does not move or reroll the event")
	var free_positions: Array[Vector2] = []
	var pack: Array[Vector2] = rt._consume_spawn_pack(origin, 5, false, free_positions, Vector2.ZERO, 0.0)
	check(pack.size() == 5, "cache satisfies the actual request without a fresh search")
	if pack.size() == 5:
		var occupied: Array[Vector2] = [pack[0]]
		field.player.position = pack[1]
		var moved: Array[Vector2] = rt._consume_spawn_pack(origin, 5, false, occupied, Vector2.ZERO, 0.0)
		check(moved.size() == 5 and moved.all(func(p: Vector2) -> bool:
			return p.distance_to(occupied[0]) >= 23.0 and p.distance_to(field.player.position) >= 146.0),
			"reuse still filters by current crowd and player position")
	field.player.position = origin
	check(rt.interact() and rt.mobs().size() == int(rt.pressure_budget.raider),
		"real F activation creates the complete planned group immediately")
	rt.finish(false, "测试结束")
	rt.tick(4.0)
	rt._current.spawn_packs.erase(origin) # Deliberately exercise the occupied-cache fallback.
	check(rt.interact() and rt.mobs().is_empty() and rt.waves == 0 and rt._pack_jobs.size() == 1,
		"a cache miss submits work without a synchronous search or partial group")
	var refill_by := Time.get_ticks_usec() + 3_000_000
	while not rt._pack_jobs.is_empty() and Time.get_ticks_usec() < refill_by:
		await process_frame
		rt._harvest_pack_jobs()
	check(rt._pack_answers.size() == 1 and rt.mobs().is_empty(),
		"worker completion only prepares positions; it cannot create scene objects")
	rt.tick(0.251)
	check(rt.waves == 1 and rt.mobs().size() == int(rt.pressure_budget.raider),
		"next normal retry admits exactly one complete group")
	rt.finish(false, "测试结束")

	# A worker result for a prior load must never replace the same key's
	# newer generation after moving away and back before publication.
	rt._known.clear()
	rt.retire_chunk(KEY)
	rt.set_chunk_sites(KEY, authored)
	rt._prefetch_profiles(origin)
	check(rt._profile_jobs.has(KEY), "reloaded region schedules new work")
	rt.retire_chunk(KEY)
	rt.set_chunk_sites(KEY, authored)
	var generation: int = rt._chunks[KEY][0].profile_generation
	var by := Time.get_ticks_usec() + 3_000_000
	while rt._profile_jobs.has(KEY) and Time.get_ticks_usec() < by:
		await process_frame
		rt._harvest_profiles()
	check(not rt._profile_jobs.has(KEY) and rt._chunks[KEY][0].profile_generation == generation
		and not rt._chunks[KEY][0].resolved, "stale asynchronous placement does not publish onto a reloaded chunk")
	field.queue_free()
	await process_frame
	print("WILDS SPAWN PREFETCH %d/%d" % [checks - failures, checks])
	quit(int(failures != 0))

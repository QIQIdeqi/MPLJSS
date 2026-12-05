extends SceneTree
## Production scenes, normal movement/collision, separate deterministic mechanic checks. Run with --migration-test.
const C := preload("res://scripts/world_events/catalog.gd")
const P := preload("res://scripts/world_events/placement.gd")
const CATALOG := preload("res://levels/catalog.tres")
const CASES := ["greyford_01", "greyford_01", "trade_road_02", "pilgrimage_04", "manor_03", "trade_road_02", "capital_05"]
const DIRS := [&"move_right", &"move_left", &"move_down", &"move_up"]
var total := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	total += 1
	if not ok:
		failed += 1
		printerr("WORLD_EVENT_FAIL " + message)

func make(id: String, seed: int, auto := false) -> Node2D:
	var entry := CATALOG.find_level(StringName(id))
	var scene := load(entry.scene_path) as PackedScene
	var field := scene.instantiate()
	field.field_seed = seed
	field.stage_active = auto
	if not auto:
		field.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(field)
	current_scene = field
	return field

func visit(field: Node2D, point: Vector2) -> void:
	field.player.position = point
	field.stream_field()

func press_f(field: Node2D) -> void:
	var action := InputEventAction.new()
	action.action = &"interact"
	action.pressed = true
	field._unhandled_input(action)

func kill(field: Node2D, mob: Dictionary) -> void:
	field.damage_enemy(mob, 100000.0)

func set_heading(heading: Vector2) -> void:
	for i in DIRS.size():
		var component := heading.x if i < 2 else heading.y
		component *= 1.0 if i % 2 == 0 else -1.0
		if component > 0.21:
			Input.action_press(DIRS[i], absf(component))
		else:
			Input.action_release(DIRS[i])

func run_exploration(id: String, seed: int, heading: Vector2) -> void:
	var field := make(id, seed, true)
	await physics_frame
	await physics_frame
	var w = field.world_events
	var before: Vector2 = field.player.position
	var idle_long := id == "greyford_01" and seed == 77
	if idle_long:
		var saved_spawn: float = field.until_spawn
		field.until_spawn = 999.0
		var saved_enemies: Array = field.enemies.duplicate()
		field.enemies.clear()
		for enemy: Dictionary in saved_enemies:
			enemy.body.hide()
		for i in 1260:
			await physics_frame
		field.run_time = 0.0
		field.until_spawn = saved_spawn
		for enemy: Dictionary in saved_enemies:
			enemy.body.show()
			field.enemies.append(enemy)
	else:
		for i in 4:
			await physics_frame
	check(w.state == w.State.NONE and w.walked == 0.0 and field.player.position.is_equal_approx(before), id + " idling does not spawn a world event")
	# This route driver uses ordinary movement inputs, avoiding actual collision geometry by choosing adjacent headings.
	var moved_time := 0.0
	var state_seen := false
	var offered_at := 0.0
	var base := heading
	var turns: Array[float] = [0.0, 0.38, -0.38, 0.83, -0.83, 1.38, -1.38, PI]
	for frame in 2280:
		if w.state == w.State.OFFERED and is_zero_approx(offered_at):
			offered_at = moved_time
		if w.state == w.State.OFFERED and w.discovered:
			state_seen = true
			break
		if frame % 14 == 0:
			var current: Vector2 = field.player.position
			var desired := current.direction_to(w.center) if w.state == w.State.OFFERED else base
			var chosen := Vector2.ZERO
			for angle in turns:
				var option := desired.rotated(angle)
				var snapped := Vector2(signf(option.x) if absf(option.x) > 0.21 else 0.0, signf(option.y) if absf(option.y) > 0.21 else 0.0).normalized()
				var point := current + snapped * 94.0
				var clear := true
				for block in field.blocks:
					var rect: RectangleShape2D = block.get_child(0).shape
					var footprint := Rect2(block.position - rect.size * 0.5, rect.size).grow(17.0)
					if footprint.has_point(point) or Geometry2D.segment_intersects_segment(current, point, footprint.position, Vector2(footprint.end.x, footprint.position.y)) != null \
						or Geometry2D.segment_intersects_segment(current, point, footprint.position, Vector2(footprint.position.x, footprint.end.y)) != null \
						or Geometry2D.segment_intersects_segment(current, point, footprint.end, Vector2(footprint.end.x, footprint.position.y)) != null \
						or Geometry2D.segment_intersects_segment(current, point, footprint.end, Vector2(footprint.position.x, footprint.end.y)) != null:
						clear = false
						break
				if clear:
					chosen = snapped
					break
			set_heading(chosen if chosen != Vector2.ZERO else desired)
		await physics_frame
		if field.player.walked_this_frame:
			moved_time += 1.0 / 60.0
		if field.ended:
			break
	set_heading(Vector2.ZERO)
	check(state_seen, id + " finds an event while actually walking, seed " + str(seed))
	if state_seen:
		check(moved_time >= 17.0 and moved_time <= 26.0, id + " first encounter is near target window, %.2fs" % moved_time)
		check(P.footprint_clear(field.infinite_layout.active_chunks[w.coord], w.center), id + " clear connected arena")
		check(w.pool.has(w.kind), id + " chooses a legal regional type")
		print("WORLD_EVENT_TIMING %s seed=%d walking=%.2fs offered=%.2fs alive_hp=%.1f event=%s" % [id, seed, moved_time, offered_at, field.hp, C.TITLES[w.kind]])
	else:
		print("WORLD_EVENT_TIMING %s seed=%d state=%d walking=%.2fs distance=%.0f hp=%.1f" % [id, seed, w.state, moved_time, w.walked, field.hp])
	field.free()
	await process_frame

func mechanic(kind: int) -> void:
	var field := make(CASES[kind], 77)
	field.stage_active = true
	var w = field.world_events
	var at := Vector2.INF
	for coord: Vector2i in field.infinite_layout.active_chunks:
		var chunk: Dictionary = field.infinite_layout.active_chunks[coord]
		for y in range(240, int(chunk.bounds.size.y) - 220, 32):
			for x in range(240, int(chunk.bounds.size.x) - 220, 32):
				var candidate: Vector2 = chunk.bounds.position + Vector2(x,y)
				if P.footprint_clear(chunk, candidate) and P.clear_of_existing(field, candidate):
					at = candidate
					break
			if at.is_finite():
				break
		if at.is_finite():
			break
	check(at.is_finite(), C.TITLES[kind] + " fixture finds actual region terrain")
	if not at.is_finite():
		field.free()
		return
	for enemy in field.enemies.duplicate():
		enemy.body.queue_free()
	field.enemies.clear()
	field.until_spawn = 999.0
	w.offer(at)
	w.kind = kind
	visit(field, at + Vector2(w.USE_RADIUS + 5, 0))
	press_f(field)
	check(w.state == w.State.OFFERED, C.TITLES[kind] + " F cannot start outside interaction radius")
	visit(field, at)
	press_f(field)
	check(w.state == w.State.ACTIVE, C.TITLES[kind] + " enters through real field F handling")
	match kind:
		C.Kind.INTERACT:
			w.elapsed = 25.0
			visit(field, w.targets[0])
			press_f(field)
			press_f(field)
			check(w.done.count(true) == 1, "interaction point is unique")
			for i in [1,2]:
				visit(field, w.targets[i])
				press_f(field)
			check(w.result.begins_with("事件完成"), "ordinary success survives the mastery timeout")
		C.Kind.WAVES:
			field.spawn_enemy()
			var outside: Dictionary = field.enemies.back()
			check(not outside.has("world_event"), "background mobs are separate")
			kill(field, outside)
			check(w.kill_count == 0, "background kill cannot count")
			check(w.mobs().size() == 3, "wave one spawns at event")
			for mob in w.mobs():
				kill(field, mob)
			w.tick(0.1)
			check(w.mobs().size() == 4, "wave two starts after wave one")
			for mob in w.mobs():
				kill(field, mob)
		C.Kind.SECTORS:
			for i in 3:
				visit(field, w.targets[i])
				w.tick(0.1)
				check(w.mobs().size() == 2, "sector only activates its own fresh group")
				for mob in w.mobs():
					kill(field, mob)
				check(w.done.count(true) == i + 1, "sector progress is unique")
		C.Kind.ALTARS:
			check(w.mobs().is_empty() and not w.elite_live, "central elite cannot be attacked while locked")
			for i in 2:
				visit(field, w.targets[i])
				press_f(field)
			check(w.mobs("elite").size() == 1 and not w.mobs("elite")[0].boss, "both altars spawn one independent event elite")
			for mob in w.mobs("elite"):
				kill(field, mob)
		C.Kind.RECOVER:
			for mob in w.mobs():
				kill(field, mob)
			check(w.tokens.size() == 3 and w.state == w.State.ACTIVE, "killing carriers doesn't replace recovery")
			while not w.tokens.is_empty():
				visit(field, w.tokens[0])
				press_f(field)
		C.Kind.DEFEND:
			check(w.mobs("raider").size() == 2, "defense spawns dedicated raiders")
			field.player.position = at + Vector2(0, 115)
			field.set_physics_process(false)
			field.player.set_physics_process(false)
			field.process_mode = Node.PROCESS_MODE_INHERIT
			# Register the real collision bodies before manually advancing the field.
			await physics_frame
			await physics_frame
			var player_hp: float = field.hp
			for i in 155:
				field._physics_process(1.0 / 60.0)
				await physics_frame
			check(w.objective_hp < 100.0 and field.hp == player_hp, "real enemy AI damages defended object rather than player")
			for mob in w.mobs():
				kill(field, mob)
			w.tick(8.0)
			for mob in w.mobs():
				kill(field, mob)
			w.tick(8.0)
			for mob in w.mobs():
				kill(field, mob)
			w.tick(8.0)
		C.Kind.EMPOWERED:
			var leader: Dictionary = w.mobs("elite")[0]
			var damage: float = leader.body.damage_multiplier
			w.tick(4.05)
			check(w.buffs == 1 and leader.body.damage_multiplier > damage, "live supporters strengthen leader")
			for mob in w.mobs("support"):
				kill(field, mob)
			w.tick(8.0)
			check(w.buffs == 1, "killing supporters stops new buffs")
			kill(field, leader)
	check(w.state == w.State.RESULT and w.mobs().is_empty(), C.TITLES[kind] + " resolves and clears tagged mobs")
	var drops: Array = field.material_drops.filter(func(drop: Dictionary) -> bool: return drop.get("launch_at", Vector2.INF) == at)
	var basic: String = C.REWARDS[field.level_id][0]
	var units: int = drops.reduce(func(sum: int, drop: Dictionary) -> int: return sum + (drop.amount if drop.material_id == basic else 0), 0)
	check(units == 2 and drops.all(func(drop: Dictionary) -> bool: return drop.amount == 1),
		C.TITLES[kind] + " sprays the normal material units individually")
	check((drops.size() == 3) == w.result.begins_with("精通达成"), C.TITLES[kind] + " mastery reward independent")
	check(drops.all(func(drop: Dictionary) -> bool: return drop.landing.distance_to(at) >= 40.0 and drop.landing.distance_to(at) <= P.ARENA), C.TITLES[kind] + " lands drops outward but inside the validated arena")
	var count: int = field.material_drops.size()
	w.finish(true)
	check(field.material_drops.size() == count, C.TITLES[kind] + " repeated finish cannot duplicate payout")
	check(not field.portal_ready and field.boss_gate_progress.completed.size() == 1, C.TITLES[kind] + " records one successful event without opening the Boss gate")
	field.free()
	await process_frame

func boundaries() -> void:
	var field := make("trade_road_02", 803)
	field.stage_active = true
	var w = field.world_events
	var seen := {}
	for i in w.pool.size():
		seen[w.next_kind()] = true
	var last: int = w.previous_kind
	check(seen.size() == w.pool.size() and w.next_kind() != last, "random deck cycles regional types without immediate repeat")
	w.offer(field.player.position)
	w.kind = C.Kind.DEFEND
	w.start()
	w.hit_objective(1000.0, Vector2.ZERO)
	check(w.result == "守卫目标已损毁" and field.material_drops.is_empty() and w.mobs().is_empty(), "destroyed defense pays nothing and cleans up")
	w.offer(field.player.position)
	w.kind = C.Kind.WAVES
	w.start()
	var old: Vector2i = w.coord
	visit(field, field.player.position + Vector2(5400, 5000))
	w.tick(0.1)
	check(w.result == "已离开事件范围" and w.used.has(old) and w.mobs().is_empty(), "leaving/unloading fails, cleans up and remembers chunk")
	var boss: Node2D = field.prepare_stage(&"trade_road_02_boss", field.capture_run())
	check(boss != null and boss.world_events == null, "separate Boss receives no overworld encounter")
	if boss:
		boss.free()
	field.free()
	await process_frame

func run() -> void:
	check(OS.get_cmdline_user_args().has("--migration-test"), "use isolated save flag")
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(1)
		return
	for kind in C.TITLES.size():
		await mechanic(kind)
	await boundaries()
	for i in 5:
		await run_exploration(C.POOLS.keys()[i], 77, [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2.RIGHT][i])
	if OS.get_cmdline_user_args().has("--wide"):
		for i in 5:
			await run_exploration(C.POOLS.keys()[i], 2026, [Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2.RIGHT, Vector2.UP][i])
	check(total >= 95, "all mechanism and exploration checks actually executed")
	print("WORLD_EVENT_%s checks=%d failures=%d" % ["PASS" if failed == 0 else "FAIL", total, failed])
	quit(int(failed > 0))

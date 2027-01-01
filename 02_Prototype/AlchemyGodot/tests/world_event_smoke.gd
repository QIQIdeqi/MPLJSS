extends SceneTree
## Production scenes, normal movement/collision, separate deterministic mechanic checks. Run with --migration-test.
const C := preload("res://scripts/world_events/catalog.gd")
const P := preload("res://scripts/world_events/placement.gd")
const LEGACY := preload("res://tests/legacy_battle_fixture.gd")
const CASES := ["greyford_01", "greyford_01", "greyford_01", "pilgrimage_04", "manor_03", "trade_road_02", "capital_05"]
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
	var field := LEGACY.make_legacy(StringName(id))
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

func finish_read(w) -> void:
	w.tick(w.INTERACTION_SECONDS)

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
		# This test observes optional encounters, not the upgrade desk. A real
		# level-up may pause the route; close its modal without spending points.
		if paused and field.skill_alchemy_open():
			field.quality_rune_panel.close()
			await physics_frame
			continue
		if w.state == w.State.OFFERED and is_zero_approx(offered_at):
			offered_at = moved_time
			check(P.outside_camera(field, w.center), id + " first offer and its ground ring are entirely outside the current camera")
			check(P.is_unvisited(w.visited_cells, w.center), id + " first offer lies outside the explored trail")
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
		if not paused and field.player.walked_this_frame:
			moved_time += 1.0 / 60.0
		if field.ended:
			break
	set_heading(Vector2.ZERO)
	check(state_seen, id + " finds an event while actually walking, seed " + str(seed))
	if state_seen:
		check(offered_at >= 16.0 and offered_at <= 28.0, id + " eligible offscreen site is offered near the walking window, %.2fs" % offered_at)
		check(moved_time - offered_at <= 10.0, id + " first offer is reachable by continuing exploration: %.2fs" % moved_time)
		check(P.footprint_clear(field.infinite_layout.active_chunks[w.coord], w.center), id + " clear central arena")
		if P.has_spaced_sites(w.kind):
			check(not P.plan_sites(field, w.center, w.kind).is_empty(), id + " all wide objectives remain reachable from the offer")
		check(w.pool.has(w.kind), id + " chooses a legal regional type")
		print("WORLD_EVENT_TIMING %s seed=%d walking=%.2fs offered=%.2fs alive_hp=%.1f event=%s" % [id, seed, moved_time, offered_at, field.hp, C.TITLES[w.kind]])
	else:
		print("WORLD_EVENT_TIMING %s seed=%d state=%d walking=%.2fs distance=%.0f hp=%.1f" % [id, seed, w.state, moved_time, w.walked, field.hp])
	field.free()
	await process_frame

func mechanic(kind: int, player_level := 1, seed := 77) -> void:
	var field := make(CASES[kind], seed)
	field.level = player_level
	field.stage_active = true
	var w = field.world_events
	var at := Vector2.INF
	for coord: Vector2i in field.infinite_layout.active_chunks:
		var chunk: Dictionary = field.infinite_layout.active_chunks[coord]
		for y in range(240, int(chunk.bounds.size.y) - 220, 32):
			for x in range(240, int(chunk.bounds.size.x) - 220, 32):
				var candidate: Vector2 = chunk.bounds.position + Vector2(x,y)
				if P.footprint_clear(chunk, candidate) and P.clear_of_existing(field, candidate) \
						and (not P.has_spaced_sites(kind) or not P.plan_sites(field, candidate, kind).is_empty()):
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
	# Lock the ordinary director to the fixture's starting level so clearing
	# its normal enemies really isolates this optional encounter.
	field._pacing_level = player_level
	w.offer(at)
	w.kind = kind
	visit(field, at + Vector2(w.USE_RADIUS + 5, 0))
	press_f(field)
	check(w.state == w.State.OFFERED, C.TITLES[kind] + " F cannot start outside interaction radius")
	visit(field, at)
	press_f(field)
	check(w.state == w.State.ACTIVE and w.interaction.is_empty(), C.TITLES[kind] + " starts from real F without an opening channel")
	var budget: Dictionary = w.Pressure.plan(player_level)
	if kind==C.Kind.DEFEND and field.level_id==&"trade_road_02":
		budget.raider=int(budget.raider)-1
		check(player_level!=1 or budget.raider==4,"first road defense has four attackers per wave")
	if kind==C.Kind.SECTORS and field.level_id==&"trade_road_02":
		budget.sector=int(budget.sector)-1
	check(w.pressure_budget == budget, "event locks the size budget to acceptance level")
	match kind:
		C.Kind.INTERACT:
			check(w.targets[0].distance_to(w.targets[1]) > 705.0, "three mechanisms are at twice the previous separation")
			w.elapsed = C.MASTERY_SECONDS[kind] + 1.0
			visit(field, w.targets[0])
			press_f(field)
			press_f(field)
			finish_read(w)
			check(w.done.count(true) == 1, "interaction point is unique")
			for i in [1,2]:
				visit(field, w.targets[i])
				press_f(field)
				finish_read(w)
			check(w.result.begins_with("事件完成"), "ordinary success survives the mastery timeout")
		C.Kind.WAVES:
			field.spawn_enemy()
			var outside: Dictionary = field.enemies.back()
			check(not outside.has("world_event"), "background mobs are separate")
			kill(field, outside)
			check(w.kill_count == 0, "background kill cannot count")
			check_pack(field, w, at, w.Pressure.wave_size(0, budget), false, "opening wave")
			check(w.objective().ends_with(str(w.Pressure.wave_total(budget))), "HUD quota matches both actual waves")
			# Leveling inside an event does not rewrite its kill target.
			field.level += 3
			for mob in w.mobs():
				kill(field, mob)
			w.tick(0.1)
			check_pack(field, w, at, w.Pressure.wave_size(1, budget), false, "second wave after leveling")
			for mob in w.mobs():
				kill(field, mob)
		C.Kind.SECTORS:
			check(w.targets[0].distance_to(w.targets[1]) > 385.0, "three combat sites are at more than double the previous separation")
			for i in 3:
				visit(field, w.targets[i])
				w.tick(0.1)
				check_pack(field, w, w.targets[i], int(budget.sector), true, "sector %d only activates its own fresh group" % i)
				for mob in w.mobs():
					kill(field, mob)
				check(w.done.count(true) == i + 1, "sector progress is unique")
		C.Kind.ALTARS:
			check(w.targets[0].distance_to(w.targets[1]) >= 487.0, "satellite altars are at double the previous separation")
			check(w.mobs().is_empty() and not w.elite_live, "central elite cannot be attacked while locked")
			for i in 2:
				visit(field, w.targets[i])
				press_f(field)
				finish_read(w)
			check(w.mobs("elite").size() == 1 and not w.mobs("elite")[0].boss, "both altars spawn one independent event elite")
			check(w.mobs("escort").size() == int(budget.altar_escort), "satellite altar elite has a full escort group")
			for mob in w.mobs("elite"):
				kill(field, mob)
		C.Kind.RECOVER:
			check(w.mobs("carrier").size() == 3 and w.mobs("escort").size() == int(budget.recovery) - 3, "carrier guards do not add recovery objectives")
			for mob in w.mobs():
				kill(field, mob)
			check(w.tokens.size() == 3 and w.state == w.State.ACTIVE, "killing carriers doesn't replace recovery")
			while not w.tokens.is_empty():
				visit(field, w.tokens[0])
				press_f(field)
				finish_read(w)
		C.Kind.DEFEND:
			check_pack(field, w, at, int(budget.raider), false, "defense spawns dedicated raiders")
			field.player.position = at + Vector2(0, 115)
			field.set_physics_process(false)
			field.player.set_physics_process(false)
			field.process_mode = Node.PROCESS_MODE_INHERIT
			# Register the real collision bodies before manually advancing the field.
			await physics_frame
			await physics_frame
			var player_hp: float = field.hp
			for i in 330:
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
			check(w.mobs("support").size() == int(budget.support), "leader starts with a scaled support group")
			if w.mobs("elite").is_empty():
				check(false, "leader can find a legal distant spawn")
				field.free()
				return
			var leader: Dictionary = w.mobs("elite")[0]
			var damage: float = leader.body.damage_multiplier
			w.tick(8.05)
			check(w.buffs == 1 and leader.body.damage_multiplier > damage, "live supporters strengthen leader")
			for mob in w.mobs("support"):
				kill(field, mob)
			w.tick(8.0)
			check(w.buffs == 1, "killing supporters stops new buffs")
			kill(field, leader)
	check(w.state == w.State.RESULT and w.mobs().is_empty(), C.TITLES[kind] + " resolves and clears tagged mobs")
	var drops: Array = field.material_drops.filter(func(drop: Dictionary) -> bool: return drop.get("launch_at", Vector2.INF) == at)
	var mastered: bool = w.result.begins_with("精通达成")
	var feedback = field.get_node("Interface/CombatHUD").feedback
	var card: Dictionary = feedback._current
	if not feedback._queue.is_empty():
		card = feedback._queue.front()
	check(card.get("title")=="事件完成" and card.get("subject")==w.name_for_site(), "the shared notice retains the event identity")
	var facts := String(card.get("detail","")).split("\n",false)
	check(facts.count("精通达成")==int(mastered) and (w.result_detail.is_empty() or w.result_detail in facts), "mastery and the original outcome have their own lines")
	var payout := C.payout(field.level_id, mastered)
	check(drops.all(func(drop: Dictionary) -> bool: return drop.amount == 1),
		C.TITLES[kind] + " sprays the real material units individually")
	check(drops.map(func(drop: Dictionary) -> String: return drop.material_id) == payout,
		C.TITLES[kind] + " pays the ordinary or mastery recipe in distinct waves")
	check(drops.all(func(drop: Dictionary) -> bool: return drop.landing.distance_to(at) >= 40.0 and drop.landing.distance_to(at) <= P.ARENA), C.TITLES[kind] + " lands drops outward but inside the validated arena")
	var count: int = field.material_drops.size()
	w.finish(true)
	check(field.material_drops.size() == count, C.TITLES[kind] + " repeated finish cannot duplicate payout")
	check(not field.portal_ready and field.boss_gate_progress.completed.size() == 1, C.TITLES[kind] + " records one successful event without opening the Boss gate")
	field.free()
	await process_frame

func check_pack(field: Node2D, w, site: Vector2, expected: int, sector: bool, label: String) -> void:
	var batch: Array[Dictionary] = w.mobs()
	var ring := P.SECTOR_RING if sector else P.GROUP_RING
	check(batch.size() == expected, label + " has the intended count at level %d" % field.level)
	var legal := true
	var spread := {}
	var positions: Array[Vector2] = []
	for entry: Dictionary in batch:
		var point: Vector2 = entry.body.position
		var distance := point.distance_to(site)
		var toward := site.direction_to(point)
		spread[posmod(floori((toward.angle() + PI) / (TAU / 6.0)), 6)] = true
		legal = legal and distance >= ring.x - 0.01 and distance <= ring.y + 0.01 \
			and point.distance_to(field.player.position) >= P.PLAYER_BUFFER - 0.01 \
			and field.infinite_layout.active_chunks.has(field.chunk_at(point)) \
			and entry.hp <= w.Pressure.health_ceiling(entry.event_role, field.level, field.basic_bolt_damage()) + 0.01
		for other in positions:
			legal = legal and point.distance_to(other) >= P.SPAWN_GAP - 0.01
		for block in field.blocks:
			var dimensions: Vector2 = block.get_child(0).shape.size
			legal = legal and not Rect2(block.position - dimensions * 0.5, dimensions).grow(9.0).has_point(point)
		positions.append(point)
	check(legal, label + " keeps clear of terrain and hero, keeps spacing and uses current-level HP ceiling")
	check(spread.size() >= 2, label + " approaches from multiple directions")
	print("WORLD_EVENT_PACK %s level=%d count=%d directions=%d" % [label, field.level, batch.size(), spread.size()])

func boundaries() -> void:
	var field := make("trade_road_02", 803)
	field.stage_active = true
	var w = field.world_events
	var seen := {}
	var last := -1
	var same := false
	for i in 40:
		w.offer(field.player.position)
		seen[w.kind] = true
		same = same or w.kind == last
		last = w.kind
	check(seen.size() == w.pool.size() and not same, "karma offers all regional types without immediate repeat")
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
	if OS.get_cmdline_user_args().has("--mechanics-only"):
		for kind in range(1, C.TITLES.size()):
			await mechanic(kind, 12, 2026)
		print("WORLD_EVENT_%s checks=%d failures=%d" % ["PASS" if failed == 0 else "FAIL", total, failed])
		quit(int(failed > 0))
		return
	for i in 5:
		await run_exploration(C.POOLS.keys()[i], 77, [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2.RIGHT][i])
	if OS.get_cmdline_user_args().has("--wide"):
		for kind in range(1, C.TITLES.size()):
			await mechanic(kind, 12, 2026)
		for i in 5:
			await run_exploration(C.POOLS.keys()[i], 2026, [Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2.RIGHT, Vector2.UP][i])
	check(total >= 95, "all mechanism and exploration checks actually executed")
	print("WORLD_EVENT_%s checks=%d failures=%d" % ["PASS" if failed == 0 else "FAIL", total, failed])
	quit(int(failed > 0))

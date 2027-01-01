extends SceneTree
const LEGACY := preload("res://tests/legacy_battle_fixture.gd")
## Reward visuals and real field drops. Use --migration-test to avoid regular saves.
const C := preload("res://scripts/world_events/catalog.gd")
const PLACEMENT := preload("res://scripts/world_events/placement.gd")
const FOUNTAIN := preload("res://scripts/world_events/loot_fountain.gd")
const MOTION := preload("res://scripts/run/loot_motion.gd")

var checked := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await _case(false, false)
	await _case(true, false)
	await _case(true, true)
	print("loot_fountain_smoke: %d/%d checks passed" % [checked - failures, checked])
	quit(0 if failures == 0 else 1)

func _case(mastered: bool, failed_event: bool) -> void:
	var field := LEGACY.make_legacy()
	field.field_seed = 49107
	field.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(field)
	current_scene = field
	field.stage_active = true
	var runtime: RefCounted = field.world_events
	var center: Vector2 = field.player.position + Vector2(144.0, 36.0)
	runtime.offer(center)
	runtime.kind = C.Kind.INTERACT
	runtime.start()
	runtime.elapsed = 10.0 if mastered else 30.0
	var encounter_integer: int = runtime.rng.state
	var field_integer: int = field.rng.state
	if not failed_event:
		var scatter_seed := int(field.infinite_layout.seed_value) ^ (int(runtime.next_instance) * 7334147) \
			^ (roundi(center.x) * 397) ^ roundi(center.y)
		var raw := FOUNTAIN.plan_rewards(center, C.payout(field.level_id, mastered), scatter_seed)
		field.add_block(raw[0].landing, Vector2(30, 30))
	runtime.finish(not failed_event, "test failure")
	if failed_event:
		_check(field.material_drops.is_empty() and not runtime.fountain._active and field.boss_gate_progress.completed.is_empty(),
			"A failed event never creates loot, shows a celebratory fountain, or advances gate")
	else:
		var count := 3 if mastered else 2
		var totals := {}
		var positions: Array[Vector2] = []
		var prior_delay := 0.0
		var prior_land := 0.0
		_check(field.material_drops.size() == count, "Expected one droplet per actual rewarded unit")
		_check(runtime.fountain._active and runtime.fountain.units.size() == count
			and runtime.fountain.flecks.size() == FOUNTAIN.BURST_FLECKS + FOUNTAIN.UNIT_FLECKS * count, "Cosmetic fountain has its own separate fragment budget")
		_check(runtime.rng.state == encounter_integer and field.rng.state == field_integer, "No progression or loot RNG is advanced by the fountain")
		for i in count:
			var drop: Dictionary = field.material_drops[i]
			var unit: Dictionary = runtime.fountain.units[i]
			var id := String(drop.material_id)
			totals[id] = int(totals.get(id, 0)) + int(drop.amount)
			var delay := -float(drop.flight_clock)
			var land := delay + float(drop.airtime)
			var expected_tint := FOUNTAIN.BONE.lerp(field.loot_color(id), 0.83)
			_check(expected_tint.is_equal_approx(runtime.fountain.flecks[FOUNTAIN.BURST_FLECKS + i * FOUNTAIN.UNIT_FLECKS].tint)
				and expected_tint.is_equal_approx(runtime.fountain._reward_tint(id)),
				"Shard and landing accents derive from the same tier color as actual loot")
			_check(drop.amount == 1 and drop.launch_at == center and drop.sprite.position == center and not drop.sprite.visible,
				"Each unit begins delayed, exactly at the event center, before rendering")
			_check(delay > prior_delay and land > prior_land and drop.landing == unit.landing and is_equal_approx(land, float(unit.delay + unit.airtime)),
				"Launch and landing stagger match both the real drop and its landing VFX")
			_check(center.distance_to(drop.landing) >= 71.9 and center.distance_to(drop.landing) <= 145.0,
				"Each unit lands inside the event's cleared arena")
			positions.append(drop.landing)
			_check(PLACEMENT.approach_clear(field, center, drop.landing), "Each real drop stays on the reachable side of terrain")
			prior_delay = delay
			prior_land = land
			MOTION.advance_flight(drop, delay + float(drop.airtime) * 0.5)
			_check(drop.sprite.visible and is_equal_approx(float(drop.height), float(unit.peak_height)),
				"At the apex a real visible pickup is raised to the planned height")
			MOTION.advance_flight(drop, float(unit.airtime) * 0.5 + 0.001)
			_check(not drop.has("launch_at") and drop.sprite.position.is_equal_approx(unit.landing) and is_zero_approx(drop.height),
				"A real pickup lands at its precomputed point, then becomes collectible")
		_check(positions[0].distance_to(positions[1]) > 70.0, "Scatter is radial rather than stacked at center")
		var expected_mats: Array[String] = C.payout(field.level_id, mastered)
		for id: String in totals:
			_check(totals[id] == expected_mats.count(id), "Real reward matches the reward plan (%s)" % id)
		var waves: Array = runtime.fountain.units.map(func(unit: Dictionary) -> int: return int(unit.wave))
		_check(waves == range(count) and is_equal_approx(prior_delay, FOUNTAIN.EMISSIONS[count - 1]) and prior_land > prior_delay,
			"Each genuine event reward gets a distinct burst and landing")
		_check(runtime.fountain.units.back().tier == (2 if mastered else 1), "Last burst contains the proper-grade finale")
		var before_total: int = field.run_manager.ledger.total()
		field.player.position = positions[0]
		field._update_loot(0.05)
		_check(field.run_manager.ledger.total() > before_total, "Landed real items can enter the run ledger")
		_check(field.boss_gate_progress.completed.size() == 1, "Completion advances the Boss gate once")
		var after_pickup: int = field.material_drops.size()
		runtime.finish(true)
		_check(field.material_drops.size() == after_pickup, "Repeated completion cannot duplicate the payout")
		runtime.tick(0.3)
		_check(is_equal_approx(runtime.fountain.age, 0.3), "Only world-event ticks drive the visual phase")
		runtime.tick(4.0)
		_check(not runtime.fountain._active and runtime.fountain.flecks.is_empty(), "Completed cosmetic particles are released")
		if mastered:
			_check_replay(runtime.fountain, center)
	root.remove_child(field)
	field.queue_free()
	await process_frame

func _check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		failures += 1
		push_error(label)

func _check_replay(fx: Node2D, origin: Vector2) -> void:
	var ids: Array[String] = ["dew", "fire_powder", "ember_core", "dew", "fire_powder", "ember_core"]
	var six := FOUNTAIN.plan_rewards(origin, ids, 991)
	var four := FOUNTAIN.plan_rewards(origin, ids.slice(0, 4), 991)
	var rng_before: int = fx.field.rng.state
	var count_before: int = fx.field.material_drops.size()
	fx.play(origin, four, 991)
	_check(fx._waves == FOUNTAIN.EMISSIONS and fx.units == four, "Four real launches retain their exact beats")
	fx.advance(0.15)
	fx.play(origin, six, 991)
	_check(fx.age == 0.0 and fx.units == six and fx.flecks.size() == 58, "A six-item shower replaces the previous one")
	var particles: Array = fx.flecks.duplicate(true)
	for i in 20:
		fx.advance(0.09)
		fx.play(origin, six, 991)
	_check(fx.flecks == particles and fx.field.rng.state == rng_before, "Identical echoes, no accumulated emitters or RNG drift")
	var stress := FOUNTAIN.plan_rewards(origin, ids + ids, 991)
	fx.play(origin, stress, 991)
	_check(fx.flecks.size() == 58 and fx.units == stress, "Only world-event decoration is capped")
	fx.play(origin, stress, 991, true)
	_check(fx.flecks.size() == 56 + 12 * 5 and fx.units == stress, "Ceremonial particles keep their separate budget")
	var empty: Array[Dictionary] = []
	fx.play(origin, empty, 991)
	_check(not fx._active and not fx.visible and not fx.is_processing() and fx.flecks.is_empty() and fx.units.is_empty(),
		"An empty payout cancels the last presentation without a flash")
	_check(fx.field.material_drops.size() == count_before, "Cosmetic replays never spawn drops")

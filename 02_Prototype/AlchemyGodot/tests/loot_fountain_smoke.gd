extends SceneTree
## Reward visuals and real field drops. Use --migration-test to avoid regular saves.
const C := preload("res://scripts/world_events/catalog.gd")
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
	var field: Node2D = (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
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
			and runtime.fountain.flecks.size() == 22 + 4 * count, "Cosmetic fountain has its own separate fragment budget")
		_check(runtime.rng.state == encounter_integer and field.rng.state == field_integer, "No progression or loot RNG is advanced by the fountain")
		for i in count:
			var drop: Dictionary = field.material_drops[i]
			var unit: Dictionary = runtime.fountain.units[i]
			var id := String(drop.material_id)
			totals[id] = int(totals.get(id, 0)) + int(drop.amount)
			var delay := -float(drop.flight_clock)
			var land := delay + float(drop.airtime)
			var expected_tint := FOUNTAIN.BONE.lerp(field.loot_color(id), 0.83)
			_check(expected_tint.is_equal_approx(runtime.fountain.flecks[22 + i * 4].tint)
				and expected_tint.is_equal_approx(runtime.fountain._reward_tint(id)),
				"Shard and landing accents derive from the same tier color as actual loot")
			_check(drop.amount == 1 and drop.launch_at == center and drop.sprite.position == center and not drop.sprite.visible,
				"Each unit begins delayed, exactly at the event center, before rendering")
			_check(delay > prior_delay and land > prior_land and drop.landing == unit.landing and is_equal_approx(land, float(unit.delay + unit.airtime)),
				"Launch and landing stagger match both the real drop and its landing VFX")
			_check(center.distance_to(drop.landing) > 62.0 and center.distance_to(drop.landing) < 112.0,
				"Each unit lands inside the event's cleared arena")
			positions.append(drop.landing)
			prior_delay = delay
			prior_land = land
			MOTION.advance_flight(drop, delay + float(drop.airtime) * 0.5)
			_check(drop.sprite.visible and is_equal_approx(float(drop.height), float(unit.peak_height)),
				"At the apex a real visible pickup is raised to the planned height")
			MOTION.advance_flight(drop, float(unit.airtime) * 0.5 + 0.001)
			_check(not drop.has("launch_at") and drop.sprite.position.is_equal_approx(unit.landing) and is_zero_approx(drop.height),
				"A real pickup lands at its precomputed point, then becomes collectible")
		_check(positions[0].distance_to(positions[1]) > 70.0, "Scatter is radial rather than stacked at center")
		_check(totals.get("dew", 0) == 2 and totals.get("fire_powder", 0) == int(mastered), "Normal and mastery economic totals are unchanged")
		_check(field.boss_gate_progress.completed.size() == 1, "Completion advances the Boss gate once")
		runtime.finish(true)
		_check(field.material_drops.size() == count, "Repeated completion cannot duplicate the payout")
		runtime.tick(0.3)
		_check(is_equal_approx(runtime.fountain.age, 0.3), "Only world-event ticks drive the visual phase")
		runtime.tick(1.7)
		_check(not runtime.fountain._active and runtime.fountain.flecks.is_empty(), "Completed cosmetic particles are released")
	root.remove_child(field)
	field.queue_free()
	await process_frame

func _check(ok: bool, label: String) -> void:
	checked += 1
	if not ok:
		failures += 1
		push_error(label)

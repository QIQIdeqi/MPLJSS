extends "res://tests/eleven_skills_level_one.gd"
## Regression cases for the eleven level-one rune adaptations. Reuse the battle harness.

var events: Array[Dictionary] = []

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(1)
		return
	var log_capture := RuntimeLog.new()
	OS.add_logger(log_capture)
	for step: float in [0.01, 2.0]:
		for index in [0, 7, 9]:
			_reversal(index, step)
	for index in [0, 7, 9]:
		_enter_return_path(index)
	for index in [3, 4, 5, 8]:
		_echo_source(index)
	_burst_moths()
	for rays in [2, 3, 4]:
		_split_cast(rays)
	_split_few_targets()
	_split_tracking()
	_scales_bounce()
	for mode in ["normal", "out_of_range", "wall", "dead", "reset"]:
		_reserve_cast(mode)
	_reserve_retarget()
	manager.clear()
	for body in bodies:
		body.free()
	await process_frame
	_expect(log_capture.errors == 0, "no engine or script errors")
	OS.remove_logger(log_capture)
	print("EXPANDED_RUNES_LEVEL_ONE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

func play_skill_fx(fx: Dictionary) -> void:
	super.play_skill_fx(fx)
	events.append(fx)

func _equip(index: int, rune: StringName) -> void:
	_start(IDS[index])
	manager.ability_id = rune
	events.clear()

func _events_named(value: String) -> Array:
	return events.filter(func(fx): return fx.event == value)

func _reversal(index: int, step: float) -> void:
	_equip(index, &"reversal")
	var center := _enemy(155.0)
	_step(0)
	var cast: Dictionary = manager.active[0]
	var base: float = manager.runtimes[0].damage()
	_run_for(float(cast.duration) + 0.02, step)
	_expect(is_equal_approx(float(center.hp), 100.0 - base * 1.6) and hits.size() == 2,
		"%s outward and single weaker return at step %s" % [IDS[index], step])
	var origin: Vector2 = cast.origin if index == 7 else cast.points[0]
	_expect(cast.pos.distance_to(origin) < 0.05 and _events_named("reversal").size() == 1,
		"%s returns to its original path start without a second cast" % IDS[index])

func _echo_source(index: int) -> void:
	_equip(index, &"echo")
	var first := _enemy(1.45 * DATA.UNIT)
	if index == 8:
		_enemy(150.0)
	_step(0)
	_run_for(0.9, 0.02)
	_expect(manager.echo.get("source") == IDS[index] and manager.echo.get("target") == first,
		"%s marks one surviving enemy" % IDS[index])
	var before: float = manager.runtimes[0].cooldown_left
	manager.echo_hit(&"sk_thunder_salt", first)
	_expect(manager.echo.is_empty() and is_equal_approx(manager.runtimes[0].cooldown_left, maxf(0, before - 1.0)),
		"%s can reclaim cooldown from another skill" % IDS[index])

func _enter_return_path(index: int) -> void:
	_equip(index, &"reversal")
	var original := _enemy(150.0)
	_step(0)
	var cast: Dictionary = manager.active[0]
	_step(cast.turn_at)
	var entrant := _enemy(150.0)
	original.body.position = Vector2(-210, -210)
	var original_hp: float = original.hp
	_run_for(cast.leg_duration + 0.06, .02)
	_expect(is_equal_approx(entrant.hp, 100.0 - manager.runtimes[0].damage() * 0.60)
		and is_equal_approx(original.hp, original_hp), "return checks current occupants along the trail")

func _burst_moths() -> void:
	_equip(1, &"burst")
	var main := _enemy(100)
	var nearby := _enemy(130)
	_step(0)
	_run_for(1.0, 0.02)
	_expect(is_equal_approx(main.hp, 70.0) and is_equal_approx(nearby.hp, 97.0)
		and effects.count("sk_alchemy_burst") == 1, "three moths share a single first-hit burst")

func _split_cast(rays: int) -> void:
	_equip(2, &"split")
	var ratio: float = [0.7, 1.0, 1.2][rays - 2]
	manager.rune_effects = {"rays":rays, "damage_scale":ratio}
	_enemy(80)
	_enemy(85, 3)
	_enemy(85, -3)
	var distant := _enemy(-145, -60)
	_step(0)
	var casts := _events_named("cast")
	_expect(casts.size() == rays and cast_count == 1, "one cast creates %d separate stamps" % rays)
	var seen: Array = []
	for event: Dictionary in casts:
		var branch: Dictionary = event.state
		_expect(not seen.has(branch.victim.body) and branch.center == branch.victim.body.position,
			"each copper mold starts directly above its own living target")
		seen.append(branch.victim.body)
	_expect(seen[0] == enemies[0].body and seen.has(distant.body), "main group is kept and the off-axis enemy has its own stamp")
	_step(0.44)
	for entry: Dictionary in enemies:
		_expect(is_equal_approx(entry.hp, 100.0 - 38.0 * ratio), "overlapping stamps only hit each enemy once")

func _split_few_targets() -> void:
	_equip(2, &"split")
	manager.rune_effects = {"rays":4, "damage_scale":1.2}
	_enemy(410)
	_enemy(170)
	var dead := _enemy(56)
	dead.hp = 0.0
	wall_x = 130.0
	_step(0)
	_expect(_events_named("cast").is_empty() and cast_count == 0, "ineligible targets do not start a split cast")
	var only := _enemy(80)
	_step(0)
	var casts := _events_named("cast")
	_expect(casts.size() == 1 and casts[0].state.victim == only, "one visible target gets one stamp at superior grade")
	_step(0.43)
	_expect(hits.size() == 1, "unused branches never stack on the sole target")

func _split_tracking() -> void:
	_equip(2, &"split")
	var moving := _enemy(100)
	var other := _enemy(-140)
	_step(0)
	var branches := _events_named("cast")
	var tracked: Dictionary = branches[0].state
	var other_branch: Dictionary = branches[1].state
	moving.body.position = Vector2(120, 60)
	_step(.15)
	_expect(tracked.center == moving.body.position and tracked.center == tracked.pos
		and Geometry2D.is_point_in_polygon(tracked.center, tracked.outline), "raised stamp follows its own target and shadow")
	var landing: Vector2 = tracked.center
	other.hp = 0.0
	_step(.10)
	var replacement := _enemy(landing.x, landing.y)
	moving.body.position += Vector2(0,110)
	_step(.18)
	_expect(tracked.center == landing and other_branch.center == Vector2(-140,0)
		and moving.hp == 100.0 and replacement.hp < 100.0, "once descending, impact uses the locked ground and a lost target does not steal another")

func _scales_bounce() -> void:
	_equip(10, &"bounce")
	var first := _enemy(100)
	var second := _enemy(158)
	player_hp = 60.0
	_step(0.59)
	_expect(first.hp < 100 and second.hp == 100 and is_equal_approx(player_hp, 66.0),
		"primary scales hit heals once before the bounce lands")
	_run_for(.5, .02)
	_expect(second.hp < 100 and is_equal_approx(player_hp, 66.0) and _events_named("flight").size() == 1,
		"second target takes a visible traveling bounce, without another heal")

func _reserve_cast(mode: String) -> void:
	_equip(6, &"reserve")
	var target := _enemy(128)
	_step(0)
	var remaining_hp := 100.0
	for amount: float in [2.0, 3.0]:
		var used := manager.mica_layers()
		_expect(manager.absorb_mica(amount, player) == amount and _events_named("reserve_release").size() == 4 - used,
			"each broken layer immediately launches one shard")
		_step(.04)
		_expect(target.hp == remaining_hp, "shard actually travels before impact")
		_run_for(.26, .02)
		remaining_hp -= 2.0 * amount
		_expect(target.hp == remaining_hp, "shard deals twice this layer's actual block")
	if mode == "out_of_range":
		target.body.position.x = 210
	elif mode == "wall":
		wall_x = 64
	manager.absorb_mica(99, player)
	_step(.01)
	if mode == "dead":
		target.hp = 0
	elif mode == "reset":
		manager.clear_active()
	_run_for(.6, .02)
	var shots := 2 if mode in ["out_of_range", "wall"] else 3
	var hp := 78.0 if mode == "normal" else (0.0 if mode == "dead" else 90.0)
	_expect(_events_named("reserve_release").size() == shots and is_equal_approx(target.hp, hp),
		"third shard uses the final block and respects %s" % mode)

func _reserve_retarget() -> void:
	_equip(6, &"reserve")
	var first := _enemy(78)
	_step(0)
	manager.absorb_mica(9.0, player)
	_run_for(.2, .02)
	first.body.position.x = 225.0
	manager.absorb_mica(9.0, player)
	var next := _enemy(88)
	manager.absorb_mica(1.0, player)
	_run_for(.35, .02)
	_expect(first.hp == 88.0 and next.hp == 98.0 and _events_named("reserve_release").size() == 2,
		"an empty search spends only that layer and the next guard targets the new nearest enemy")

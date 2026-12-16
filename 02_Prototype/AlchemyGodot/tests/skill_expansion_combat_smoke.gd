extends SceneTree

const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const STEP := .01

var failures: Array[String] = []
var emitted: Array[Dictionary] = []
var hits: Array[Dictionary] = []
var bodies: Array[Node2D] = []
var missing_health := 20.0

func _init() -> void:
	_thunder_salt()
	_fire_oil()
	_mercury_ring()
	_frost_powder()
	_wind_flask()
	_renewal_flask()
	_rune_behaviors()
	_bounce_flights()
	_bounce_quality_limits()
	_burst_quality_boundaries()
	_combined_runes()
	_pierce_flights()
	_test_lethal_salt_burst()
	_test_concurrent_clear()
	for body in bodies:
		body.free()
	if failures.is_empty():
		print("SKILL_EXPANSION_COMBAT_SMOKE_PASS")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)

func play_skill_fx(info: Dictionary) -> void:
	emitted.append(info)

func _record_hit(entry: Dictionary, damage: float, slow: float, factor: float, _color: Color) -> void:
	hits.append({"entry": entry, "damage": damage, "slow": slow, "factor": factor})

func _heal(amount: float) -> float:
	var recovered := minf(amount, missing_health)
	missing_health -= recovered
	return recovered

func _skill(id: StringName, split := false) -> SkillManager:
	emitted.clear()
	hits.clear()
	var manager := SkillManager.new()
	manager.setup(ABILITIES.ABILITY_SPLIT if split else ABILITIES.ABILITY_INITIAL, self)
	check(manager.add_skill(id), "unable to equip %s" % id)
	return manager

func _enemy(at: Vector2, elite := false, boss := false) -> Dictionary:
	var body := Node2D.new()
	body.position = at
	bodies.append(body)
	return {"body": body, "hp": 100.0, "elite": elite, "boss": boss}

func _run(manager: SkillManager, seconds: float, player: Vector2, enemies: Array, context: Dictionary = {}) -> void:
	for frame in roundi(seconds / STEP):
		manager.cast_equipped(STEP, player, enemies, _record_hit, context)

func _combined_runes() -> void:
	var manager := _skill(&"sk_thunder_salt")
	manager.active_runes = {&"burst":{"radius_scale":1.5}, &"bounce":{"extra_jumps":2}}
	var foes := [_enemy(Vector2(45, 0)), _enemy(Vector2(105, 0)), _enemy(Vector2(195, 0))]
	_run(manager, .85, Vector2.ZERO, foes)
	check(emitted.any(func(fx: Dictionary) -> bool: return fx.get("skill_id") == "sk_alchemy_burst"),
		"Lightning emits burst while bounce is equipped")
	check(hits.size() == 2 and hits.back().entry == foes[1], "Mixed runes produce only the direct hit and one splash")

func _thunder_salt() -> void:
	var ordinary := _enemy(Vector2(24, 0))
	var elite := _enemy(Vector2(200, 0), true)
	var manager := _skill(&"sk_thunder_salt")
	manager.cast_equipped(0.0, Vector2.ZERO, [], _record_hit)
	check(emitted.is_empty() and manager.runtimes[0].ready(), "empty range starts no lightning or cooldown")
	_run(manager, .32, Vector2.ZERO, [ordinary, elite])
	check(hits.size() == 1 and hits[0].entry == elite and is_equal_approx(hits[0].damage, 42.0), "lightning first targets elite and hits once at .32 s")

	manager = _skill(&"sk_thunder_salt", true)
	_run(manager, .32, Vector2.ZERO, [ordinary, elite])
	check(hits.size() == 1 and hits[0].entry == elite and is_equal_approx(hits[0].damage, 42), "unsupported split preserves lightning")
	check(_sides_for("cast") == [0], "unsupported toss has one trajectory")

	manager = _skill(&"sk_thunder_salt")
	manager.cast_equipped(0.0, Vector2.ZERO, [ordinary], _record_hit)
	ordinary.hp = 0.0
	_run(manager, .40, Vector2.ZERO, [ordinary, elite])
	check(hits.is_empty() and manager.active.is_empty(), "lost lightning target fizzles instead of retargeting")

func _fire_oil() -> void:
	var enemy := _enemy(Vector2(42, 0))
	var manager := _skill(&"sk_fire_oil", true)
	manager.cast_equipped(0.0, Vector2.ZERO, [enemy], _record_hit)
	check(manager.runtimes[0].ready(), "standing still does not fire oil")
	manager.cast_equipped(0.0, Vector2.ZERO, [enemy], _record_hit, {"moving": true})
	manager.cast_equipped(STEP, Vector2(56, 0), [enemy], _record_hit, {"moving": true})
	var patches := manager.active.filter(func(state: Dictionary) -> bool: return state.kind == "oil_patch")
	check(patches.size() == 4 and _sides_for("zone_start") == [-1, 1, -1, 1], "split oil leaves two distinct lanes")
	_run(manager, .45, Vector2(56, 0), [enemy])
	check(hits.size() == 1 and is_equal_approx(hits[0].damage, 8.0 * .7), "overlapping oil patches share one damage tick")
	_run(manager, .90, Vector2(56, 0), [enemy])
	check(hits.size() == 3, "split oil applies one tick per interval to this enemy")

	manager = _skill(&"sk_fire_oil")
	var oil := manager.runtimes[0]
	var point := Vector2(40, 0)
	manager._start_oil_patch(oil, point, 0, {})
	var interval := float(oil.value("tick_interval"))
	var neighbor := _enemy(point)
	var paid := func(victim: Dictionary, amount: float, _slow: float, _factor: float, _color: Color) -> float:
		victim.hp -= amount
		return amount
	var blocked := func(_victim, _amount, _slow, _factor, _color) -> float: return 0.0
	manager.cast_equipped(interval, point, [], paid)
	manager.cast_equipped(interval, point, [enemy], blocked)
	check(_sides_for("oil_flare").is_empty(), "empty and zero-damage oil ticks leave the bed dark")
	manager.cast_equipped(interval, point, [enemy, neighbor], paid)
	var waves := emitted.filter(func(fx): return fx.event == "oil_flare")
	check(enemy.hp < 100.0 and neighbor.hp < 100.0 and waves.size() == 1 and waves[0].target == point and waves[0].radius == oil.radius_px(),
		"one paid patch tick hitting two foes lights a single wave at the real patch center and radius")

func _mercury_ring() -> void:
	var enemy := _enemy(Vector2(100, 0))
	var manager := _skill(&"sk_mercury_ring", true)
	_run(manager, .21, Vector2.ZERO, [enemy])
	check(hits.is_empty(), "mercury does not damage before the front reaches the target")
	_run(manager, .35, Vector2(20, 0), [enemy])
	check(hits.size() == 1 and is_equal_approx(hits[0].damage, 26.0), "unsupported split preserves mercury pulse")
	check(_sides_for("zone_start") == [0], "one genuine mercury front")
	check(manager.active.is_empty(), "mercury states finish at maximum radius")

	manager = _skill(&"sk_mercury_ring")
	var blocked := _enemy(Vector2(50, 0))
	var resolve := func(victim: Dictionary, amount: float, _slow: float, _factor: float, _color: Color) -> float:
		if victim.body == blocked.body: return 0.0
		victim.hp -= amount
		return amount
	for frame in 56:
		manager.cast_equipped(STEP, Vector2.ZERO, [blocked, enemy], resolve)
	var splashes := emitted.filter(func(fx): return fx.event == "ring_hit")
	check(splashes.size() == 1 and splashes[0].target == enemy.body.position,
		"mercury splashes once at the paid contact, never at a blocked front")

func _frost_powder() -> void:
	var ordinary := _enemy(Vector2(60, 0))
	var elite := _enemy(Vector2(64, 0), true)
	var boss := _enemy(Vector2(70, 0), false, true)
	var manager := _skill(&"sk_frost_powder", true)
	manager.cast_equipped(0.0, Vector2.ZERO, [elite, boss], _record_hit)
	check(manager.runtimes[0].ready(), "ineligible targets do not consume frost cooldown")
	_run(manager, .20, Vector2.ZERO, [ordinary, elite, boss])
	check(is_equal_approx(ordinary.get("freeze_left", 0.0), .85 * .7), "split frost scales the freeze duration")
	check(not elite.has("freeze_left") and not boss.has("freeze_left") and hits.is_empty(), "frost affects briefly only ordinary enemies and deals no damage")

func _wind_flask() -> void:
	var ordinary := _enemy(Vector2(48, 0))
	var boss := _enemy(Vector2(65, 0), false, true)
	var manager := _skill(&"sk_wind_flask", true)
	manager.cast_equipped(0.0, Vector2.ZERO, [boss], _record_hit)
	check(manager.runtimes[0].ready(), "boss-only encounter does not consume wind cooldown")
	manager.cast_equipped(0.0, Vector2.ZERO, [ordinary, boss], _record_hit)
	check(is_equal_approx(ordinary.body.position.x, 48.0 + 64.0 * .9), "unsupported split preserves normal wind push")
	check(boss.body.position == Vector2(65, 0) and emitted.size() == 1 and hits.is_empty(), "wind ignores boss and displays one cone")

func _renewal_flask() -> void:
	var manager := _skill(&"sk_renewal_flask", true)
	var context := {"missing_health": 0.0, "heal": _heal, "facing": Vector2.RIGHT, "bounds": Rect2(-5, -5, 200, 200)}
	manager.cast_equipped(0.0, Vector2.ZERO, [], _record_hit, context)
	check(manager.runtimes[0].ready(), "full health skips renewal cast")
	context.missing_health = 20.0
	missing_health = 20.0
	_run(manager, .50, Vector2.ZERO, [], context)
	check(is_equal_approx(missing_health, 18.6), "one shared healing tick uses the split ratio")
	var centers: Array[Vector2] = []
	for item in emitted:
		if item.event == "zone_start":
			centers.append(item.target)
	check(_sides_for("zone_start") == [-1, 1] and centers.has(Vector2.ZERO) and centers.has(Vector2(80, 0)),
		"both pool starts are labeled and centers honor finite battle bounds")
	_run(manager, .50, Vector2(160, 0), [], context)
	check(is_equal_approx(missing_health, 18.6), "moving out of the fixed pools skips healing")
	missing_health = .5
	_run(manager, .50, Vector2.ZERO, [], context)
	check(missing_health == 0.0, "combined heal is capped by missing health")
	var pulses := _sides_for("heal").size()
	_run(manager, .50, Vector2.ZERO, [], context)
	check(pulses == 2 and _sides_for("heal").size() == pulses, "the two real pool heals pulse, the next full-health tick does not")

func _rune_behaviors() -> void:
	var a := _enemy(Vector2(80, 0))
	var b := _enemy(Vector2(90, 15))
	var m := _skill(&"sk_soul_needle")
	m.ability_id = &"burst"
	_run(m, .6, Vector2.ZERO, [a, b])
	check(hits.filter(func(h): return h.entry == a).size() == 3 and hits.filter(func(h): return h.entry == b).is_empty(),
		"three needles hit the primary without triggering burst")

	m = _skill(&"sk_spirit_gel")
	m.ability_id = &"bounce"
	_run(m, .4, Vector2.ZERO, [a, b])
	check(hits.size() == 2 and hits[1].entry == b, "gel bounces once to another enemy")

	m = _skill(&"sk_blast_flask")
	m.ability_id = &"echo"
	_run(m, .55, Vector2.ZERO, [a])
	check(not m.echo.is_empty() and m.echo.target == a, "blast leaves a mark on a surviving target")
	var original := m.runtimes[0]
	var cd_before := original.cooldown_left
	m.add_skill(&"sk_thunder_salt")
	_run(m, .34, Vector2.ZERO, [a])
	check(m.echo.is_empty() and is_equal_approx(original.cooldown_left, cd_before - 1.34),
		"another basic direct hit consumes a mark for exactly one second")
	m = _skill(&"sk_wind_flask")
	m.ability_id = &"echo"
	_run(m, .1, Vector2.ZERO, [a, b])
	check(hits.is_empty() and m.echo.get("target", {}) == a and m.echo.get("source", &"") == &"sk_wind_flask",
		"Wind marks the nearest pushed survivor without dealing contact damage")
	m = _skill(&"sk_wind_flask")
	m.ability_id = &"echo"
	a.anchored = true
	a.body.position = Vector2(60, 0)
	_run(m, .1, Vector2.ZERO, [a])
	check(m.echo.is_empty(), "An immovable target cannot receive a wind mark")

func _bounce_quality_limits() -> void:
	var foes := [_enemy(Vector2(45, 0)), _enemy(Vector2(110, 8)), _enemy(Vector2(180, 0)), _enemy(Vector2(250, 10))]
	for jumps in [1, 2, 3]:
		var manager := _skill(&"sk_spirit_gel")
		manager.ability_id = &"bounce"
		manager.rune_effects = {"extra_jumps": jumps}
		_run(manager, .9, Vector2.ZERO, foes)
		check(hits.size() == jumps + 1, "Bounce quality caps extra impacts at %d" % jumps)
		for index in range(1, hits.size()):
			check(hits[index].entry == foes[index] and is_equal_approx(hits[index].damage, hits[0].damage * .65),
				"Bounce uses a new nearest target and the original strike's damage basis")

func _until_first_hit(manager: SkillManager, foes: Array, context := {}) -> void:
	for frame in 80:
		manager.cast_equipped(STEP, Vector2.ZERO, foes, _record_hit, context)
		if not hits.is_empty():
			return

func _burst_quality_boundaries() -> void:
	for scale: float in [1.5, 1.7, 2.0]:
		var manager := _skill(&"sk_thunder_salt")
		manager.ability_id = &"burst"
		manager.rune_effects = {"radius_scale": scale}
		var center := Vector2(90, 0)
		var radius := 54.0 * scale
		var first := _enemy(center, true)
		var inside := _enemy(center + Vector2(radius - 1.0, 0))
		var outside := _enemy(center + Vector2(radius + 1.0, 0))
		_run(manager, .4, Vector2.ZERO, [first, inside, outside])
		check(hits.size() == 2 and hits[0].entry == first and hits[1].entry == inside,
			"Burst honors both sides of the %.1f× radius boundary" % scale)

func _bounce_flights() -> void:
	for id: StringName in [&"sk_spirit_gel"]:
		var manager := _skill(id)
		manager.ability_id = &"bounce"
		var first := _enemy(Vector2(55, 0))
		var second := _enemy(Vector2(124, 12))
		var third := _enemy(Vector2(148, 28))
		var foes := [third, second, first]
		_until_first_hit(manager, foes)
		var launches := emitted.filter(func(e): return e.event == "flight" and e.state.get("rune_flight", "") == "bounce")
		var contacts := emitted.filter(func(e): return e.event == "impact")
		check(launches.size() == 1 and contacts.size() == 1 and hits.size() == 1 and hits[0].entry == first,
			"primary hits before the bounce launches: " + id)
		if launches.size() != 1 or contacts.is_empty():
			continue
		var shot: Dictionary = launches[0].state
		var origin: Vector2 = launches[0].from
		check(origin == contacts[0].target and shot.pos == origin and shot.target == second,
			"new flight starts at the actual contact and chooses nearest reachable survivor: " + id)
		first.hp = 0
		foes.erase(first)
		_run(manager, .08, Vector2.ZERO, foes)
		check(hits.size() == 1 and shot.pos.distance_to(origin) > 0 and not shot.finished,
			"visible carrier moves without damage during first 80 ms: " + id)
		second.body.position += Vector2(4, 7)
		_run(manager, .42, Vector2.ZERO, foes)
		check(hits.size() == 2 and hits[1].entry == second and shot.finished and shot.pos == second.body.position,
			"only the selected moving target is hit upon arrival: " + id)
		if hits.size() == 2:
			check(is_equal_approx(hits[1].damage, hits[0].damage * .65) and hits[1].slow == hits[0].slow,
				"secondary uses its damage ratio and preserves the skill's slow: " + id)

		manager = _skill(id)
		manager.ability_id = &"bounce"
		first.hp = 100
		var wall_clip := func(start: Vector2, end: Vector2) -> Vector2:
			return start.lerp(end, (75.0 - start.x) / (end.x - start.x)) if end.x > 75.0 and start.x <= 75.0 else end
		var unreachable := _enemy(Vector2(240, 30))
		_run(manager, .8, Vector2.ZERO, [first, second, unreachable], {"clip_segment": wall_clip})
		check(hits.size() == 1 and not emitted.any(func(e): return e.get("state", {}).get("rune_flight", "") == "bounce"),
			"no secondary flight when all available enemies are unreachable: " + id)

		manager = _skill(id)
		manager.ability_id = &"bounce"
		var blocked := _enemy(Vector2(95, 0))
		var reachable := _enemy(Vector2(60, 69))
		foes = [blocked, reachable, first]
		var lethal_hits := func(entry: Dictionary, amount: float, slow: float, factor: float, color: Color):
			_record_hit(entry, amount, slow, factor, color)
			entry.hp = 0
			foes.erase(entry)
			if entry == reachable:
				manager.clear_active()
		for frame in 85:
			manager.cast_equipped(STEP, Vector2.ZERO, foes, lethal_hits, {"clip_segment": wall_clip})
		check(hits.size() == 2 and hits[0].entry == first and hits[1].entry == reachable and manager.active.is_empty(),
			"primary death preserves launch and a closer blocked enemy is skipped; secondary clear is final: " + id)
		first.hp = 100
		for reason in ["target lost", "new wall", "clear room", "out of range"]:
			manager = _skill(id)
			manager.ability_id = &"bounce"
			second.hp = 100
			second.body.position = Vector2(120, 10)
			foes = [first, second, third]
			_until_first_hit(manager, foes)
			var context := {}
			match reason:
				"target lost": second.hp = 0
				"new wall": context.clip_segment = wall_clip
				"clear room": manager.clear_active()
				"out of range": second.body.position = Vector2(340, 10)
			_run(manager, .7, Vector2.ZERO, foes, context)
			check(hits.size() == 1 and manager.active.is_empty(), "cancelled bounce cannot damage a third body: " + id + ", " + reason)

func _pierce_flights() -> void:
	for id: StringName in [&"sk_soul_needle"]:
		var first := _enemy(Vector2(65, 0))
		var second := _enemy(Vector2(110, 2))
		var third := _enemy(Vector2(145, 0))
		var side := _enemy(Vector2(75, 50))
		var foes := [third, side, first, second]
		for mode in ["open", "wall", "empty", "clear room"]:
			var manager := _skill(id)
			manager.ability_id = &"pierce"
			# Isolate one needle of the volley while retaining the equipped cast entry point.
			manager.runtimes[0].config.count = 1
			var context := {}
			if mode == "wall":
				context.bounds = Rect2(-10, -100, 105, 200)
			var enemies := [first, side] if mode == "empty" else foes
			_until_first_hit(manager, enemies, context)
			var flights := emitted.filter(func(e): return e.event == "flight")
			var starts := emitted.filter(func(e): return e.event == "pierce_start")
			check(flights.size() == 1 and starts.size() == 1 and hits.size() == 1,
				"only the original arrow/gel carrier exists on first contact: " + id + ", " + mode)
			if starts.size() != 1 or flights.size() != 1:
				continue
			var shot: Dictionary = flights[0].state
			var origin: Vector2 = starts[0].from
			check(is_same(shot, starts[0].state) and shot.direction.is_equal_approx(Vector2.RIGHT),
				"pierce preserves the exact same projectile and heading: " + id)
			if mode == "clear room":
				manager.clear_active()
			if mode == "open":
				for frame in 80:
					manager.cast_equipped(STEP, Vector2.ZERO, enemies, _record_hit, context)
					if hits.size() == 2:
						break
				check(hits.size() == 2 and hits[1].entry == second and not shot.finished,
					"first rear body is hit during flight before the carrier ends: " + id)
				if hits.size() == 2:
					check(is_equal_approx(hits[1].damage, hits[0].damage * .9) and hits[1].slow == hits[0].slow,
						"only the secondary ratio modifies the rear hit: " + id)
			var prior: Vector2 = shot.pos
			_run(manager, .65, Vector2.ZERO, enemies, context)
			if mode == "open" or mode == "empty":
				check(shot.finished and is_equal_approx(shot.pos.x, origin.x + 160.0) and shot.pos.x > prior.x and hits.size() == (2 if mode == "open" else 1),
					"penetration travels a full 160 pixels and leaves later bodies untouched: " + id + ", " + mode)
			elif mode == "wall":
				check(hits.size() == 1 and shot.finished and is_equal_approx(shot.pos.x, 95.0),
					"wall ends the carrier and protects a nearby body behind it: " + id)
			else:
				check(hits.size() == 1 and shot.finished and manager.active.is_empty(), "cleared pierce never revives: " + id)

# Lethal callbacks remove the direct victim from the live field before splash resolves.
func _test_lethal_salt_burst() -> void:
	var salt := _skill(&"sk_thunder_salt")
	salt.ability_id = &"burst"
	var first := _enemy(Vector2(90, 10), true)
	var nearby := _enemy(Vector2(115, 10))
	var far := _enemy(Vector2(173, 10))
	first.hp = 1.0
	nearby.hp = 2.0
	var alive: Array = [first, nearby, far]
	var damage := func(e: Dictionary, amount: float, _slow: float, _factor: float, _color: Color):
		e.hp -= amount
		if e.hp <= 0:
			alive.erase(e)
	for i in 40:
		salt.cast_equipped(STEP, Vector2.ZERO, alive, damage)
	var splash := emitted.filter(func(e): return e.skill_id == "sk_alchemy_burst")
	check(first.hp < 0 and nearby.hp < 0 and far.hp == 100 and alive == [far],
		"killing the primary lightning target still splashes nearby enemies at the death position")
	check(splash.size() == 1 and splash[0].target == Vector2(90,10) and splash[0].radius == 81.0,
		"lethal salt emits one splash with the real salt impact position and damage radius")
	salt = _skill(&"sk_thunder_salt")
	salt.ability_id = &"burst"
	salt.cast_equipped(.01, Vector2.ZERO, alive, damage)
	far.hp = 0
	alive.clear()
	salt.cast_equipped(.4, Vector2.ZERO, alive, damage)
	check(not emitted.any(func(e): return e.skill_id == "sk_alchemy_burst"), "salt cancelled in flight cannot explode")
	var alone := _enemy(Vector2(40, 0))
	alive.append(alone)
	salt.runtimes[0].cooldown_left = 0.0
	for i in 40:
		salt.cast_equipped(STEP, Vector2.ZERO, alive, damage)
	check(alone.hp == 58.0, "isolated salt target takes the primary hit only")
	salt = _skill(&"sk_thunder_salt")
	salt.ability_id = &"burst"
	var finish_room := func(_e, _damage, _slow, _factor, _color): salt.clear_active()
	for i in 40:
		salt.cast_equipped(STEP, Vector2.ZERO, alive, finish_room)
	check(not emitted.any(func(e): return e.skill_id == "sk_alchemy_burst"),
		"room cleanup inside the direct hit cancels stale derived effects")

func _test_concurrent_clear() -> void:
	for skill_id: StringName in [&"sk_gravity_stone", &"sk_corrosive_flask", &"sk_blast_flask", &"sk_mercury_ring"]:
		var m := _skill(&"sk_soul_needle")
		m.add_skill(skill_id)
		var first := _enemy(Vector2(80, 0))
		var second := _enemy(Vector2(85, 5))
		var foes := [first, second]
		# The long-lived volley supplies unrelated pending states processed after this skill.
		m._spawn_needles(m.runtimes[0], first, 1.0)
		for state in m.active:
			state.left = 9.0
		var skill := m.runtime_for(skill_id)
		if skill_id == &"sk_mercury_ring":
			m._start_mercury_ring(skill, Vector2.ZERO, skill.radius_px(), 0, 0.0)
		else:
			m._cast(skill, Vector2.ZERO, first, foes)
		var seen := []
		var lethal := func(e: Dictionary, _damage, _slow, _factor, _color):
			seen.append(e)
			e.hp = 0.0
			foes.erase(e)
			m.clear_active()
		for i in 100:
			m._update_active(STEP, Vector2.ZERO, foes, lethal)
		check(seen.size() == 1 and m.active.is_empty() and m.echo.is_empty(),
			"first lethal callback clears multiple simultaneous states without secondary effects: " + skill_id)

	# A reentrant room change may immediately queue a state from the next room.
	var room := _skill(&"sk_gravity_stone")
	var enemy := _enemy(Vector2(1, 0))
	var runtime := room.runtimes[0]
	room._spawn_projectile(runtime, Vector2.ZERO, enemy, "pull_on_hit")
	room._spawn_projectile(runtime, Vector2.ZERO, enemy, "pull_on_hit")
	var replacement := {"kind": "delayed_hit", "left": 7.0, "finished": false}
	var replace_room := func(e, _d, _s, _f, _c):
		e.hp = 0.0
		room.clear_active()
		room.active.append(replacement)
	room._update_active(.02, Vector2.ZERO, [enemy], replace_room)
	check(room.active.size() == 1 and room.active[0] == replacement and replacement.left == 7.0,
		"old reverse-index loop neither removes nor advances the replacement room state")

func _sides_for(event: String) -> Array[int]:
	var sides: Array[int] = []
	for item in emitted:
		if item.event == event:
			sides.append(int(item.split_side))
	return sides

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

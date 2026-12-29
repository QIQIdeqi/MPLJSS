extends RefCounted

const CELL := 64.0
const CATALOG := preload("res://scripts/skills/quality_rune_catalog.gd")

var source: Node2D
var _using_flask := false
var _decoy := {}
var _split := {}
var _response := {}
var _marks := {}
var _weakness := {}
var _delayed_slows := {}
var _propagate: Array[Dictionary] = []

func _bound_rank(q, host: String, rune: String, serial: int) -> int:
	var level: int = q.rank(host, rune, serial)
	if level > 0 and serial > 0:
		var cast: Dictionary = q.casts.get(serial, {})
		if cast.get(rune, {}).get("uid") != q._uid(str(cast.get("_owner", host)), rune):
			return 0
	return level

func clear(_q) -> void:
	source = null
	_using_flask = false
	_decoy.clear()
	_split.clear()
	_response.clear()
	_marks.clear()
	_weakness.clear()
	_delayed_slows.clear()
	_propagate.clear()

func detach(q, uid: String) -> void:
	for records in [_split, _response, _marks, _weakness, _delayed_slows]:
		for key in records.keys():
			if records[key].uid == uid:
				if records[key].has("fx"):
					records[key].fx.finished = true
				records.erase(key)
	if _decoy.get("uid") == uid:
		_end_shadow(q, false)
	elif _decoy.has("ring") and q.slowed.get("uid") == uid:
		_decoy.ring.finished = true
		_decoy.erase("ring")
	_propagate = _propagate.filter(func(work): return work.uid != uid)

func on_cast(q, host: String, effect: String, level: int) -> void:
	if effect == "shield" and q._claim_shared(q.shield, "film", host, 4.0):
		var strength := CATALOG.param("film", "strength", level)
		if q.shield.is_empty() or q.shield.end <= q.clock or strength >= q.shield.amount:
			_film(q, host, strength, CATALOG.param("film", "duration", level))
	elif effect == "slow_field" and q._claim_shared(q.slowed, "slowfield", host, 5.0):
		q._finish_visuals("slowfield")
		var duration := CATALOG.param("slowfield", "duration", level)
		q.slowed = q._ticket(host, "slowfield", duration)
		q.slowed.start = q.clock
		q.slowed.radius = duration * CELL
		q.slowed.scale = CATALOG.param("slowfield", "scale", level)
		q._player_fx("slowfield", q.slowed.uid, duration, {"radius":q.slowed.radius})
	elif effect == "retort" and CATALOG.CHART.base_id(host) == "sk_renewal_flask":
		_response[host] = q._ticket(host, "retort", 2.0)

func _film(q, host: String, strength: float, duration: float) -> void:
	q._finish_visuals("film")
	q.shield = q._ticket(host, "film", duration)
	q.shield.start = q.clock
	q.shield.amount = strength
	q._player_fx("film", q.shield.uid, duration)

func absorb_damage(q, amount: float, toward_source := Vector2.ZERO) -> float:
	_using_flask = false
	if amount <= 0.0:
		return amount
	var left := _block(q, amount, toward_source)
	if left > 0.0:
		var stored := _oldest(q, true)
		if not stored.is_empty():
			_using_flask = true
			_film(q, stored.host, stored.amount, 2.0)
			_spend(q, stored)
			left = _block(q, left, toward_source)
	return left

func _block(q, amount: float, toward: Vector2) -> float:
	if q.shield.is_empty() or q.shield.end <= q.clock:
		return amount
	var shield: Dictionary = q.shield
	var used := minf(amount, shield.amount)
	shield.amount -= used
	if shield.amount <= 0.0:
		q._finish_visuals("film", shield.uid)
		q.shield = {}
	if used > 0.0 and shield.get("rune", "film") == "film":
		q.trigger(shield.host, "film")
		q._player_fx("film_hit", shield.uid, 0.24, {"direction":toward.normalized()})
		retort(q, shield.host, 1.5 if used >= amount else 1.0)
	return amount - used

func can_store(q, host: String) -> bool:
	var level: int = q.rank(host, "store")
	if level <= 0:
		return false
	var stored: Dictionary = q.healing.get(q._uid(host, "store"), {})
	return stored.is_empty() or (level == 3 and not stored.has("next"))

func on_heal(q, host: String, amount: float, serial := 0, _base_amount := -1.0) -> float:
	if not is_instance_valid(q.field) or amount <= 0.0 or q.field.hp <= 0.0:
		return 0.0
	if CATALOG.CHART.base_id(host) != "sk_renewal_flask" and serial > 0:
		var cast: Dictionary = q.wave(serial)
		if cast.get("healing_paid", false):
			return 0.0
		cast.healing_paid = true
	var actual := 0.0
	if q.field.hp < q.field.max_health():
		actual = float(q.field.heal_player(amount))
		if actual > 0.0:
			q.on_primary_effect(host, serial)
	var owner := str(q.casts.get(serial, {}).get("_owner", q.borrowed_owner if host == q.borrowed_skill else host))
	var level: int = q.rank(host, "store", serial)
	var overflow := maxf(0.0, amount - actual)
	if overflow > 0.0 and level > 0:
		var uid: String = q._uid(owner, "store")
		if not uid.is_empty() and (serial == 0 or q.casts.get(serial, {}).get("store", {}).get("uid") == uid):
			_seal(q, owner, uid, serial, overflow * CATALOG.param("store","ratio",level))
	level = _bound_rank(q, host, "split", serial)
	if CATALOG.CHART.base_id(host) == "sk_renewal_flask" and level > 0:
		var supplies: Dictionary = _split.get(owner, {})
		if supplies.is_empty() or int(supplies.get("serial", -1)) < serial:
			var ticks := int(q.wave(serial).get("healing_ticks", 1))
			supplies = {"uid":q._uid(owner, "split"), "serial":serial, "charges":level, "amount":0.35 * amount * ticks, "ready":q.clock + 0.5}
			_split[owner] = supplies
	return actual

# One original cast can fill just one vial, including the individual ticks of a pool.
func _seal(q, host: String, uid: String, serial: int, overflow: float) -> void:
	var stored: Dictionary = q.healing.get(uid, {})
	var wave: Dictionary = q.wave(serial) if serial > 0 else {}
	for part in [stored, stored.get("next", {})]:
		if serial > 0 and part.get("serial") == serial:
			part.amount += overflow
			return
	if not can_store(q, host) or wave.get("sealed", false):
		return
	var vial := {"uid":uid, "host":host, "amount":overflow, "serial":serial, "time":q.clock}
	if stored.is_empty():
		q.healing[uid] = vial
	else:
		stored.next = vial
	wave.sealed = true
	q._player_fx("store", uid, 0.48)

func _oldest(q, with_film: bool) -> Dictionary:
	var first := {}
	for uid in q.healing.keys():
		var vial: Dictionary = q.healing[uid]
		if q._uid(vial.host, "store") != str(uid):
			q.healing.erase(uid)
			continue
		if with_film and q.rank(vial.host, "film") == 0:
			continue
		if first.is_empty() or vial.get("time", 0.0) < first.get("time", 0.0):
			first = vial
			first.uid = str(uid)
	return first

func _spend(q, vial: Dictionary) -> void:
	if vial.has("next"):
		q.healing[vial.uid] = vial.next
	else:
		q.healing.erase(vial.uid)
	q.trigger(vial.host, "store")
	q._finish_visuals("store", vial.uid)
	q._player_fx("store_heal", vial.uid, 0.48)

func on_player_hurt(q, lost: float) -> void:
	if lost <= 0.0 or q.field.hp <= 0.0:
		return
	for host in _response.keys():
		if CATALOG.CHART.base_id(host) == "sk_renewal_flask" and _response[host].end > q.clock:
			_response.erase(host)
			retort(q, host)
	if not _using_flask:
		var first := _oldest(q, false)
		if not first.is_empty() and q.field.heal_player(first.amount) > 0.0:
			_spend(q, first)
	_using_flask = false

func _split_recovery(q) -> void:
	if _split.is_empty() or q.cooldowns.get("split_heal", 0.0) > q.clock or not is_instance_valid(q.field):
		return
	for host in _split.keys():
		if not _split[host].has("amount") or q.field.hp <= 0.0 or q.field.hp >= q.field.max_health():
			continue
		var stock: Dictionary = _split[host]
		if stock.charges > 0 and stock.ready <= q.clock and q.field.heal_player(stock.amount) > 0.0:
			stock.charges -= 1
			q.cooldowns.split_heal = q.clock + 0.5
			q.trigger(host, "split")
			q._player_fx("store_heal", stock.uid, 0.48)
			break

# For armour and movement, consume a reserve only when the next legal action actually occurs.
func movement_ready(q, host: String) -> bool:
	return CATALOG.CHART.base_id(host) == "sk_feather_draught" and _split.get(host, {}).get("charges", 0) > 0 and _split[host].uid == q._uid(host, "split")

func movement_copy(q, host: String) -> Dictionary:
	if not movement_ready(q, host):
		return {}
	return {"skill_id":host, "serial":int(_split[host].get("serial", 0)), "reserve_motion":true,
		"power_factor":float(_split[host].get("power_factor", 1.0))}

func movement_scale(q, host: String, cast: Dictionary) -> float:
	var fraction := extra(q, host)
	if cast.get("reserve_motion", false):
		return fraction
	if q.rank(host, "split") > 0:
		extra(q, host, true)
		_split[host].serial = int(cast.get("serial", 0))
		_split[host].power_factor = float(cast.get("power_factor", 1.0))
	return 1.0 + fraction

func extra(q, host: String, fill := false) -> float:
	var level: int = q.rank(host, "split")
	if level == 0:
		return 0.0
	var left := int(_split.get(host, {}).get("charges", 0))
	if fill:
		_split[host] = {"uid":q._uid(host, "split"), "charges":level}
	elif left > 0:
		_split[host].charges -= 1
		q.trigger(host, "split")
		return 0.35
	return 0.0

func retort(q, host: String, factor := 1.0, near: Dictionary = {}) -> void:
	var level: int = q.rank(host, "retort")
	if level <= 0 or q.cooldowns.get("retort_" + host, 0.0) > q.clock:
		return
	var target := near
	if target.is_empty() and is_instance_valid(source):
		for e in q.enemies:
			if q._living(e) and e.body == source:
				target = e
				break
	if target.is_empty():
		var available: Array = q._near(q.hero, 4.0 * CELL)
		if available.is_empty():
			return
		target = available[0]
	var at: Vector2 = target.body.position
	var power := CATALOG.param("retort","damage",level) * factor
	q.cooldowns["retort_" + host] = q.clock + 0.5
	var uid: String = q._uid(host, "retort")
	q.trigger(host, "retort")
	q._show_fx("retort", uid, q.hero, at, 0.26, {"host":host})
	var paid: float = q._derived(target, power, false, host)
	if paid > 0.0:
		# The side sweep never opens another heal or refund. Do not feed this into on_heal.
		if q.rank(host, "heal_up") > 0 and is_instance_valid(q.field) and q.field.hp > 0.0 and q.field.hp < q.field.max_health():
			if q.field.heal_player(minf(6.0, paid * 0.25)) > 0.0:
				q.trigger(host, "heal_up")
		var stride: int = q.rank(host, "stride")
		if stride > 0 and q._refund(host, 0.0, 2.0 * CATALOG.param("stride","seconds",stride)):
			q.trigger(host, "stride")
	if level == 3:
		var forward: Vector2 = q.hero.direction_to(at)
		for secondary in q._near(at, CELL, [target]):
			if absf(forward.dot(secondary.body.position - at)) > 0.35 * CELL:
				continue
			q._show_fx("retort", uid, at, secondary.body.position, 0.16, {"host":host})
			q._derived(secondary, power * 0.5, false, host)

func immune(e: Dictionary, slow := false) -> bool:
	if e.get("control_immune", false) or e.get("boss", false):
		return true
	if slow:
		return bool(e.get("slow_immune", false))
	return e.get("elite", false) or e.get("anchored", false) or e.get("rewinding", false)

func _manager(q):
	return q.field.alchemy_system.skills if is_instance_valid(q.field) and q.field.get("alchemy_system") else null

func _clip(q, start: Vector2, goal: Vector2) -> Vector2:
	var manager = _manager(q)
	if manager == null:
		return goal
	var clip: Callable = manager.quality_context.get("clip_walk", Callable())
	return clip.call(start, goal) if clip.is_valid() else manager._flight_clip(start, goal)

func _slide(q, body: Node2D, goal: Vector2) -> bool:
	var start := body.position
	var end := _clip(q, start, goal)
	if body is CharacterBody2D and body.is_inside_tree():
		body.move_and_collide(end - start)
	else:
		body.position = end
	return not start.is_equal_approx(body.position)

func on_mobility(q, host: String, start: Vector2, serial := 0) -> void:
	if is_instance_valid(q.field) and is_instance_valid(q.field.player):
		q.hero = q.field.player.position
	if q.rank(host, "retort", serial) > 0:
		_response[host] = q._ticket(host, "retort", 1.0)
		_response[host].origin = start
		_near_pass(q, host)
	var level: int = q.rank(host, "decoy", serial)
	if level == 0:
		return
	_end_shadow(q, false)
	var duration := CATALOG.param("decoy","duration",level)
	_decoy = q._ticket(host, "decoy", duration)
	_decoy.pos = start
	_decoy.blocks = level
	for e in q._near(start, 3.0 * CELL):
		if not immune(e):
			q.shadows[e.body.get_instance_id()] = _decoy
			if q.shadows.size() == int(CATALOG.param("decoy","count",level)):
				break
	q._show_fx("decoy", _decoy.uid, start, start, duration)
	if q.slowed.get("host") == host and q.slowed.end > q.clock:
		_decoy.ring = q._show_fx("slowfield", _decoy.uid, start, start,
			minf(duration, q.slowed.end - q.clock), {"radius":q.slowed.radius * 0.5})

func _near_pass(q, host: String) -> void:
	var response: Dictionary = _response[host]
	var origin: Vector2 = response.origin
	response.origin = q.hero
	for e in q._near(q.hero, CELL + origin.distance_to(q.hero)):
		var pos: Vector2 = e.body.position
		var nearest := origin if origin.is_equal_approx(q.hero) else Geometry2D.get_closest_point_to_segment(pos, origin, q.hero)
		if pos.distance_squared_to(nearest) <= CELL * CELL:
			_response.erase(host)
			retort(q, host, 1.0, e)
			break

func _end_shadow(q, natural: bool) -> void:
	if _decoy.is_empty():
		return
	if natural and _decoy.level == 3:
		for e in q._near(_decoy.pos, CELL * 1.5):
			if not immune(e):
				var away: Vector2 = _decoy.pos.direction_to(e.body.position)
				_slide(q, e.body, e.body.position + away * (0.8 * CELL))
	if _decoy.has("ring"):
		_decoy.ring.finished = true
	q.shadows.clear()
	q._finish_visuals("decoy", _decoy.uid)
	_decoy = {}

func enemy_goal(q, e: Dictionary, default_goal: Vector2) -> Vector2:
	if q.shadows.is_empty() or not is_instance_valid(e.get("body")) or immune(e):
		return default_goal
	var shadow: Dictionary = q.shadows.get(e.body.get_instance_id(), CATALOG.EMPTY_INDEX)
	if shadow.is_empty() or shadow.end <= q.clock or default_goal.is_equal_approx(shadow.pos):
		return default_goal
	q.trigger(shadow.host, "decoy")
	return shadow.pos

func has_interceptor() -> bool:
	return not _decoy.is_empty() and _decoy.blocks > 0

func intercept(q, flying: Array, delta: float) -> void:
	if _decoy.is_empty() or _decoy.blocks <= 0:
		return
	for i in range(flying.size() - 1, -1, -1):
		var flight: Dictionary = flying[i]
		if flight.shot.get("uncancellable", false):
			continue
		var start: Vector2 = flight.pos
		var end: Vector2 = start + flight.direction * float(flight.speed) * minf(delta, flight.left) * float(q.projectile_speed_scale(start))
		end = flight.clip.call(start, end) if flight.has("clip") else q.field._clip_terrain_bolt(start, end)
		var nearest := start if start.is_equal_approx(end) else Geometry2D.get_closest_point_to_segment(_decoy.pos, start, end)
		if nearest.distance_to(_decoy.pos) <= 16.0:
			flight.owner.erase(flight.shot)
			if flight.has("pool"):
				flight.pool.release_shot(flight.shot)
			flying.remove_at(i)
			q.field.burst(nearest, Color("#96cbe2"))
			q.trigger(_decoy.host, "decoy")
			_decoy.blocks -= 1
			if _decoy.blocks == 0:
				return

func projectile_speed_scale(q, at: Vector2, existing_scale := 1.0) -> float:
	if q.slowed.is_empty() or q.slowed.end <= q.clock:
		return 1.0
	var radius := float(q.slowed.get("radius", CELL * 2.0))
	if q.hero.distance_squared_to(at) > radius * radius:
		if not _decoy.has("ring") or _decoy.host != q.slowed.host or at.distance_to(_decoy.pos) > radius * 0.5:
			return 1.0
	if not q.slowed.has("scale"):
		q.slowed.scale = CATALOG.param("slowfield", "scale", int(q.slowed.level))
	var factor: float = q.slowed.scale
	if factor >= existing_scale:
		return 1.0
	q.trigger(q.slowed.host, "slowfield")
	return factor

func enemy_speed_scale(q, e: Dictionary, existing_scale := 1.0) -> float:
	if q.slowed.is_empty() or not is_instance_valid(e.get("body")) or float(e.get("root_left", 0)) > 0 or float(e.get("freeze_left", 0)) > 0 or immune(e, true):
		return 1.0
	return projectile_speed_scale(q, e.body.position, existing_scale)

func targets_immune(q, host: String) -> bool:
	for rune in ["pin", "control_time", "spread", "shatter", "push_distance"]:
		if q.rank(host, rune) > 0:
			return true
	return false

func _fallback(q, host: String, serial: int, enemy: Dictionary, rune: String) -> void:
	var level := _bound_rank(q, host, rune, serial)
	if level <= 0:
		return
	var key: int = enemy.body.get_instance_id()
	var window := 2.0
	if CATALOG.CHART.base_id(host) == "sk_mist_flask":
		window *= float(q.power_factor(host))
	var weakness: Dictionary = _weakness.get(key, {})
	if weakness.is_empty() or weakness.end <= q.clock or weakness.level <= level:
		if weakness.has("fx"):
			weakness.fx.finished = true
		weakness = q._ticket(host, rune, window)
		weakness.serial = serial
		weakness.rune = rune
		_weakness[key] = weakness
		weakness.fx = q._show_fx("rune_crack", weakness.uid, enemy.body.position, enemy.body.position, window, {"target_body":enemy.body}, [enemy])
	q.trigger(host, rune, serial)

func before_hit(q, _host: String, serial: int, enemy: Dictionary, raw: float) -> float:
	if (_weakness.is_empty() and _marks.is_empty()) or not q._living(enemy) or raw <= 0.0:
		return raw
	var key: int = enemy.body.get_instance_id()
	if _marks.has(key):
		_marks[key].pending = serial
	var mark: Dictionary = _weakness.get(key, {})
	if mark.is_empty() or mark.end <= q.clock:
		return raw
	# A damage immunity frame must not spend a receipt. Confirm in on_hit.
	mark.pending = serial
	return raw * (1.1 + 0.05 * int(mark.level))

func _mark(q, host: String, serial: int, enemy: Dictionary) -> void:
	var level := _bound_rank(q, host, "shatter", serial)
	if level <= 0 or not q._living(enemy):
		return
	var key: int = enemy.body.get_instance_id()
	var wave: Dictionary = q.wave(serial)
	var issued: Dictionary = wave.get("cracked", {})
	if issued.has(key) or issued.size() >= 3:
		return
	issued[key] = true
	wave.cracked = issued
	var extended: int = q.rank(host, "control_time", serial)
	var duration := 2.5 * (1.0 + float(CATALOG.stat_bonus("control_time", extended)))
	var ticket: Dictionary = q._ticket(host, "shatter", duration)
	ticket.extended = extended > 0
	ticket.serial = serial
	ticket.enemy = enemy
	if _marks.has(key):
		# Gel applies a fresh slow during the strike. Preserve the older crack for that strike.
		var prior: Dictionary = _marks[key]
		if prior.get("pending", -1) == serial and prior.serial != serial:
			prior.erase("prior")
			ticket.prior = prior
		prior.fx.finished = true
	ticket.fx = q._show_fx("rune_crack", ticket.uid, enemy.body.position, enemy.body.position,
		duration, {"target_body":enemy.body}, [enemy])
	_marks[key] = ticket

func on_hit(q, _host: String, serial: int, enemy: Dictionary, actual: float) -> void:
	if (_weakness.is_empty() and _marks.is_empty()) or actual <= 0.0 or not is_instance_valid(enemy.get("body")):
		return
	var key: int = enemy.body.get_instance_id()
	if _weakness.get(key, {}).get("pending", -1) == serial:
		_weakness[key].fx.finished = true
		_weakness.erase(key)
	var mark: Dictionary = _marks.get(key, {})
	if mark.get("serial", -1) == serial and mark.has("prior"):
		var prior: Dictionary = mark.prior
		mark.erase("prior")
		mark = prior
	if mark.is_empty() or mark.end <= q.clock or mark.serial == serial:
		return
	if is_same(_marks[key], mark):
		_marks.erase(key)
	mark.fx.finished = true
	var at: Vector2 = enemy.body.position
	var level: int = mark.level
	var count := int(CATALOG.param("shatter","count",level))
	if mark.extended and maxf(float(enemy.get("freeze_left", 0)), maxf(float(enemy.get("root_left", 0)), float(enemy.get("slow_left", 0)))) > 0.5:
		count += 1
		q.trigger(mark.host, "control_time", mark.serial)
	var choices: Array = q._near(at, 3.0 * CELL, [enemy])
	choices = choices.filter(func(e): return _clip(q, at, e.body.position).distance_to(e.body.position) <= 1.0)
	if choices.is_empty() and q._living(enemy):
		choices.append(enemy)
	if level == 3:
		var hits: Dictionary = q.wave(serial).get("targets", {})
		var fresh := choices.filter(func(e): return not hits.has(e.body.get_instance_id()))
		choices = fresh + choices.filter(func(e): return hits.has(e.body.get_instance_id()))
	for e in choices.slice(0, count):
		if q._living(e):
			q._show_fx("shatter", mark.uid, at, e.body.position, 0.23)
			if q._derived(e, actual * CATALOG.param("shatter","ratio",level), true, mark.host) > 0.0:
				q.trigger(mark.host, "shatter", mark.serial)

func _slow(enemy: Dictionary, duration: float, fraction: float) -> void:
	var previous := float(enemy.get("slow_left", 0.0))
	enemy.slow_left = maxf(duration, previous)
	enemy.slow_factor = minf(float(enemy.get("slow_factor", 1.0)) if previous > 0.0 else 1.0, 1.0 - fraction)

# Defer until all native targets have been accounted for. A copied status never propagates again.
func status(q, host: String, serial: int, enemy: Dictionary, kind: String, duration: float,
		fraction := 0.0, payload: Dictionary = {}) -> void:
	if not q._living(enemy):
		return
	var resisted := kind in ["slow","freeze","push"] and immune(enemy, kind == "slow")
	if resisted:
		for rune in ["pin", "control_time", "spread"]:
			_fallback(q, host, serial, enemy, rune)
	_mark(q, host, serial, enemy)
	var level := _bound_rank(q, host, "spread", serial)
	if level <= 0 or resisted:
		return
	var wave: Dictionary = q.wave(serial)
	var native: Dictionary = wave.get_or_add("native_status", {})
	native[enemy.body.get_instance_id()] = true
	if wave.get("spread_taken", false):
		return
	wave.spread_taken = true
	var work: Dictionary = q._ticket(host, "spread")
	work.serial = serial
	work.pos = enemy.body.position
	work.kind = kind
	work.duration = duration
	work.fraction = fraction
	work.native = native
	work.payload = payload
	_propagate.append(work)

func _spread(q, work: Dictionary) -> void:
	var level: int = work.level
	var factor := CATALOG.param("spread","ratio",level)
	var count := 0
	var base := CELL * CATALOG.param("spread","radius",level)
	var area := _bound_rank(q, work.host, "area_up", work.serial)
	var expanded := base * (1.0 + CATALOG.stat_bonus("area_up", area))
	var reach := expanded
	if q.wave(work.serial).get("pulled", 0) > 0:
		var pull_level := _bound_rank(q, work.host, "pull", work.serial)
		if pull_level > 0:
			# A full native zone should not consume all opportunities to spread.
			reach = maxf(reach, _pull_radius(pull_level) + 0.5 * CELL)
	for e in q._near(work.pos, reach):
		var at: Vector2 = e.body.position
		if work.native.has(e.body.get_instance_id()) or _clip(q, work.pos, at).distance_to(at) > 1.0:
			continue
		var duration := float(work.duration) * factor
		if work.kind in ["slow","freeze","push"] and immune(e, work.kind == "slow"):
			_fallback(q, work.host, work.serial, e, "spread")
		elif work.payload.has("apply"):
			var apply: Callable = work.payload.get("apply", Callable())
			if not apply.is_valid():
				continue
			apply.call(e,duration,work.fraction)
		elif work.kind == "freeze":
			e.freeze_left = maxf(float(e.get("freeze_left", 0.0)), duration)
		else:
			_slow(e, duration, work.fraction)
		_mark(q, work.host, work.serial, e)
		q._show_fx("spread", work.uid, work.pos, at, 0.25)
		q.trigger(work.host, "spread", work.serial)
		if area > 0 and work.pos.distance_to(at) > base and is_equal_approx(reach, expanded):
			q.trigger(work.host, "area_up", work.serial)
		count += 1
		if count >= int(CATALOG.param("spread","count",level)):
			break

func on_displace(q, host: String, enemy: Dictionary, distance: float, serial := 0, unused := 0.0) -> void:
	if not q._living(enemy) or (distance <= 0.01 and unused <= 0.01):
		return
	var id: int = enemy.body.get_instance_id()
	if serial > 0:
		var paid: Dictionary = q.wave(serial).get_or_add("displacement", {})
		if paid.has(id):
			return
		paid[id] = true
	status(q, host, serial, enemy, "push", 1.0, 0.3)
	if immune(enemy):
		_block_in_direction(q, host, enemy, serial)
		return
	var level := _bound_rank(q, host, "pin", serial)
	var push := _bound_rank(q, host, "push_distance", serial)
	var extra_time := 0.4 if push == 3 and unused > 0.01 else 0.0
	if level > 0 and push > 0:
		extra_time = maxf(extra_time, minf(0.6, 0.2 * unused / CELL))
	var duration := CATALOG.param("pin","duration",level) + extra_time
	if duration <= 0.0:
		return
	if float(enemy.get("root_left", 0.0)) >= duration:
		return
	enemy.root_left = maxf(float(enemy.get("root_left", 0.0)), duration)
	var rune := "pin" if level > 0 else "push_distance"
	q.trigger(host, rune, serial)
	q._show_fx("pin", q._uid(host, rune), enemy.body.position, enemy.body.position,
		duration, {"target_body":enemy.body}, [enemy])
	if level == 3:
		_delayed_slows[id] = {"enemy":enemy, "uid":q._uid(host, "pin"), "end":q.clock + enemy.root_left}

func _block_in_direction(q, host: String, enemy: Dictionary, serial: int) -> void:
	var level := _bound_rank(q, host, "push_distance", serial)
	if level == 0 or not is_instance_valid(q.field) or q.field.get("web_shots") == null:
		return
	var wave: Dictionary = q.wave(serial)
	var remaining := level - int(wave.get("cancelled", 0))
	var direction: Vector2 = q.hero.direction_to(enemy.body.position)
	var pools := [q.field.web_shots]
	if is_instance_valid(q.field.boss):
		pools.append(q.field.boss.shots)
	for shots in pools:
		for shot in shots.duplicate():
			if remaining <= 0:
				return
			if shot.get("uncancellable", false) or shot.get("fade", -1.0) >= 0.0:
				continue
			var at: Vector2 = shot.point if shot.has("point") else q.field.actors.to_local(shot.position)
			if q.hero.direction_to(at).dot(direction) < 0.7 or at.distance_to(q.hero) > 5.0 * CELL:
				continue
			shots.erase(shot)
			if shot.has("_pool_owner") and q.field.get("combat_pool") != null:
				q.field.combat_pool.release_shot(shot)
			q.field.burst(at, Color("#9bcef3"))
			remaining -= 1
			wave.cancelled = level - remaining
			q.trigger(host, "push_distance", serial)

func _pull_radius(level: int) -> float:
	return CELL * CATALOG.param("pull","radius",level,3.0)

# Hollow blasts and forked paths must draw enemies onto their damage band.
# A trap receives the real radius and firing axis only once it has launched.
const RING_PULL := {12: .68, 54: 1.36, 84: .80, 133: 2.35}
const FORK_PULL := {24: .69, 63: .74, 93: .54}

func _pull_point(number: int, wave: Dictionary, center: Vector2, at: Vector2) -> Vector2:
	var extent := float(wave.get("gather_radius", 0.0))
	var axis: Vector2 = wave.get("aim_axis", Vector2.RIGHT)
	if RING_PULL.has(number):
		var dir := center.direction_to(at)
		if dir.is_zero_approx(): dir = axis
		return center + dir * (extent * float(RING_PULL[number]))
	if FORK_PULL.has(number):
		var side := axis.orthogonal()
		if side.dot(at - center) < 0: side = -side
		return center + side * (extent * float(FORK_PULL[number]))
	return center

func pull(q, host: String, serial: int, center: Vector2, step := 0) -> void:
	var level := _bound_rank(q, host, "pull", serial)
	if level <= 0:
		return
	var wave: Dictionary = q.wave(serial)
	var number: int = CATALOG.CHART.number(host)
	if (RING_PULL.has(number) or FORK_PULL.has(number)) and not wave.has("gather_radius"):
		return
	var steps: Dictionary = wave.get_or_add("pull_steps", {})
	if steps.has(step):
		return
	steps[step] = true
	# Copies share the wave. Track actual travel separately from the one-use damage bonus.
	var travel: Dictionary = wave.get_or_add("pull_travel", {})
	var moved := false
	if _bound_rank(q, host, "follow", serial) > 0 and _bound_rank(q, host, "trap", serial) == 0:
		center = q.hero
	var radius := _pull_radius(level)
	var distance := CELL * CATALOG.param("pull","distance",level)
	var candidates: Array = q._near(center, radius)
	var burst: int = q.rank(host, "burst", serial)
	if burst > 0:
		# Reserve the limited pull slots for targets which would actually miss the blast.
		var edge := CELL * CATALOG.param("burst","radius",burst)
		distance = maxf(distance, radius - edge + 0.01)
		var outside := candidates.filter(func(e): return center.distance_to(e.body.position) > edge)
		candidates = outside + candidates.filter(func(e): return center.distance_to(e.body.position) <= edge)
	for e in candidates:
		var at: Vector2 = e.body.position
		var id: int = e.body.get_instance_id()
		if immune(e):
			if at.distance_to(center) <= 0.75 * CELL and not wave.get("pull_weakness", {}).has(id):
				wave.get_or_add("pull_weakness", {})[id] = true
				_fallback(q, host, serial, e, "pull")
			continue
		if not travel.has(id) and travel.size() >= int(CATALOG.param("pull","count",level)):
			continue
		var spent := float(travel.get(id, 0.0))
		var remaining := distance - spent
		var destination := _pull_point(number, wave, center, at)
		if remaining <= 0.0 or at.is_equal_approx(destination):
			continue
		if is_instance_valid(q.field) and q.field.has_method("_loot_path_clear") and not q.field._loot_path_clear(center, at):
			continue
		if _slide(q, e.body, at.move_toward(destination, remaining)):
			if not travel.has(id):
				wave.get_or_add("pulled_ids", {})[id] = true
			travel[id] = spent + at.distance_to(e.body.position)
			moved = true
			q._show_fx("rune_pull", q._uid(host, "pull"), at, e.body.position, 0.18)
	wave.pulled = travel.size()
	if moved:
		q.trigger(host, "pull", serial)

func prepare_area(q, state: Dictionary, cast: Dictionary) -> void:
	var host: String = state.runtime.skill_id
	var serial := int(cast.get("serial", 0))
	if CATALOG.CHART.base_id(host) == "sk_mist_flask":
		state.shared_hits = q.wave(serial).get_or_add("mist_contacts", state.get("shared_hits", {}))
		if cast.get("_split", false):
			state.left *= 0.7
			state.duration = state.left
	var level := _bound_rank(q, host, "follow", serial)
	if level <= 0:
		return
	state.follow_offset = Vector2.ZERO
	if cast.get("_split", false):
		# Keep a stable axis for all satellite pools even if they targeted different enemies.
		var wave: Dictionary = q.wave(serial)
		var axis := float(wave.get_or_add("follow_axis", (Vector2(state.pos) - Vector2(q.hero)).angle()))
		var copies := maxi(1, int(q.split_count(host, serial)))
		var branch := maxi(0, int(cast.get("branch", 1)) - 1)
		state.follow_offset = Vector2.from_angle(axis + TAU * branch / copies) * (1.2 * float(state.radius))
	if _bound_rank(q, host, "trap", serial) > 0:
		# The remote bottle gets its first real tick before returning to the player.
		state.trap_hold = float(state.get("tick_left", 0.5))
	else:
		state.pos = _follow_point(q, state, q.hero + state.follow_offset)
	state.path_start = state.pos
	state.traces = []
	state.follow_uid = q._uid(host, "follow")
	state.trace_duration = 0.6 if level == 3 else 0.0
	if q.rank(host, "area_up", serial) > 0:
		state.trace_duration = 1.2 if level == 3 else 0.8
	state.final_hold = 0.5 if q.rank(host, "zone_time", serial) > 0 else 0.0
	var bonus := float(state.runtime.value("duration", state.left)) * CATALOG.param("follow","duration_bonus",level)
	if CATALOG.CHART.base_id(host) == "sk_mist_flask" and cast.get("_split", false):
		bonus *= 0.7
	state.left += bonus + float(state.final_hold)
	state.duration = state.left

func _follow_point(q, state: Dictionary, next: Vector2) -> Vector2:
	return next if Vector2(state.follow_offset).is_zero_approx() else _clip(q, q.hero, next)

func move_area(q, state: Dictionary, next: Vector2) -> void:
	if q._uid(state.runtime.skill_id, "follow") != state.follow_uid:
		for trace in state.traces:
			trace.fx.finished = true
		state.traces.clear()
		state.erase("follow_offset")
		return
	for index in range(state.traces.size() - 1, -1, -1):
		if state.traces[index].end <= q.clock:
			state.traces.remove_at(index)
	if state.left <= state.final_hold:
		return
	next = _follow_point(q, state, next)
	if not state.has("trap_hold") and state.has("family_cast"):
		var cast: Dictionary = state.family_cast
		cast.follow_distance = float(cast.get("follow_distance",0.0)) + Vector2(state.pos).distance_to(next)
	if state.has("trap_hold"):
		# A fissure resets its remaining life on contact. Keep the delay
		# on the elapsed clock so an eruption cannot teleport mid-sweep.
		var elapsed := float(state.get("age",float(state.duration)-float(state.left)))
		if elapsed + 0.00001 < float(state.trap_hold):
			return
		state.erase("trap_hold")
		state.path_start = next
	if state.trace_duration > 0.0:
		var start: Vector2 = state.path_start
		var step := 0.6 * CELL
		if start.distance_to(next) > 6.0 * step:
			start = next.move_toward(start, 5.0 * step)
		while start.distance_to(next) >= step:
			var fx: Dictionary = q._show_fx("rune_trace", state.follow_uid, start, start, state.trace_duration,
				{"radius":state.radius, "host":String(state.runtime.skill_id)})
			state.traces.append({"pos":start, "end":q.clock + state.trace_duration, "fx":fx})
			if state.traces.size() > 5:
				var removed: Dictionary = state.traces.pop_front()
				removed.fx.finished = true
			start = start.move_toward(next, step)
		state.path_start = start
	state.pos = next

func areas(q) -> Array:
	var result := []
	var manager = _manager(q)
	if manager == null:
		return result
	for state in manager.active:
		if not state.get("area",false) or not state.get("landed", false) or state.get("finished",false):
			continue
		var host: String = state.runtime.skill_id
		var number := int(state.get("number",0))
		# Use the active part of each pool. Waiting traps and the gap
		# between two tides have no liquid to pick up.
		if number in [88,98,100] and state.get("dim",false): continue
		if number in [82,92,93,97]:
			for i in range(1,state.points.size(),2):
				result.append({"host":host,"pos":state.points[i-1],"tip":state.points[i],"radius":state.width*.5})
		elif number in [83,87,96]:
			for point in state.points:
				result.append({"host":host,"pos":point,"radius":state.radius})
		elif number==99:
			if not state.has("bank_gone"):
				result.append({"host":host,"pos":state.pos,"radius":state.radius})
			for point in state.points:
				result.append({"host":host,"pos":point,"radius":state.wisp_radius})
		else:
			result.append({"host":host,"pos":state.pos,"radius":state.radius,"inner":state.get("inner",0.0)})
		for trace in state.get("traces", []):
			if trace.end > q.clock:
				result.append({"host":host, "pos":trace.pos, "radius":state.radius})
	return result

func tick(q, _delta: float) -> void:
	if _decoy.is_empty() and _response.is_empty() and _propagate.is_empty() \
			and _delayed_slows.is_empty() and _weakness.is_empty() and _marks.is_empty() and _split.is_empty():
		return
	if not _decoy.is_empty() and _decoy.end <= q.clock:
		_end_shadow(q, true)
	for host in _response.keys():
		if _response[host].end <= q.clock:
			_response.erase(host)
		elif CATALOG.CHART.base_id(host) == "sk_feather_draught":
			_near_pass(q, host)
	for work in _propagate:
		_spread(q, work)
	_propagate.clear()
	for id in _delayed_slows.keys():
		var slow: Dictionary = _delayed_slows[id]
		if slow.end <= q.clock:
			_delayed_slows.erase(id)
			if q._living(slow.enemy) and not immune(slow.enemy, true):
				_slow(slow.enemy, 1.0, 0.4)
	for id in _weakness.keys():
		if _weakness[id].end <= q.clock:
			_weakness.erase(id)
	for id in _marks.keys():
		var mark: Dictionary = _marks[id]
		if mark.end <= q.clock or not q._living(mark.enemy):
			mark.fx.finished = true
			_marks.erase(id)
	_split_recovery(q)

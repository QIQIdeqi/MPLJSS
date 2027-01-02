extends RefCounted

## Gameplay clock for two-stage relays, moving domains and synchronous joint strikes.
## The host owns combat stats, receipts, persistence and independent damage attribution.
const TRAITS := preload("res://scripts/family_hit_traits.gd")
const CONTOUR := preload("res://scripts/run/resonance_contour.gd")
const RULES := preload("res://scripts/run/quality_reactions.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const FUSION := preload("res://scripts/run/quality_fusion.gd")
const U := preload("res://data/skills/skill_data.gd").UNIT
const EXTRA := 2.0 / 3.0
const RELAY_FIRST := {"star":0.14, "tide":0.20, "crystal":0.18, "aether":0.22}
const RELAY_SECOND := {"star":0.48, "tide":0.34, "crystal":0.42, "aether":0.28}
const PULSES := {"star":0.29, "tide":0.22, "crystal":0.30, "aether":0.23}
const JOINT := {"star":0.68, "tide":0.54, "crystal":0.62, "aether":0.54}

var _host: WeakRef
var h:
	get: return _host.get_ref()
var _opened := false
var _currents: Array[Dictionary] = []

func setup(host) -> void:
	_host = weakref(host)
	_opened = false
	_currents.clear()

func tick(before: float, now: float) -> void:
	var strong := bool(h.recipe.get("strong", false))
	match h.mode:
		"relay":
			for i in (3 if strong else 2):
				var t := 6.4 if i == 2 else 4.0 * i
				if before < t and t <= now:
					_relay(i, false)
				if before < t + 0.75 and t + 0.75 <= now:
					_relay(i, true)
		"domain":
			var radius := (3.75 if strong else 3.25) * U
			if not _opened:
				_opened = true
				h.fx("domain_open", _player(), _player(), radius, 8.0)
			var cursor := maxf(before, 0.0)
			for i in 4:
				var t := 2.0 * i
				if before < t and t <= now:
					_advance_currents(t - cursor)
					_pulse(i, radius, strong)
					cursor = t
			_advance_currents(now - cursor)
		"joint":
			for i in 2:
				var t := 4.0 * i
				if before < t and t <= now:
					_joint(i, false)
				if before < t + 0.4 and t + 0.4 <= now:
					_joint(i, true)
			if strong and before < 4.75 and 4.75 <= now:
				_joint(2, true)

func _player() -> Vector2:
	return h.field.player.position

func _clip(start: Vector2, goal: Vector2) -> Vector2:
	if start.is_equal_approx(goal):
		return start
	var manager = h.skills()
	if manager != null:
		return manager.combo_rules.clip(manager.quality_context, start, goal)
	return goal

func _clear(start: Vector2, goal: Vector2) -> bool:
	return start.is_equal_approx(goal) or h.clear(start, goal)

func _members(size: int, skip: String = "") -> Array[String]:
	var result: Array[String] = []
	for id: String in h.recipe.members:
		var family := CATALOG.family(id)
		if family != skip and h.recipe.groups[family].size() == size:
			result.append(id)
	return result

static func _pos(enemy: Dictionary) -> Vector2:
	return enemy.body.position

static func _movable(enemy: Dictionary) -> bool:
	return not (enemy.get("elite", false) or enemy.get("boss", false) or enemy.get("anchored", false)
		or enemy.get("displacement_immune", false) or enemy.get("rewinding", false)
		or enemy.get("control_immune", false) or enemy.get("invulnerable", false))

func _move(enemy: Dictionary, goal: Vector2) -> void:
	if not _movable(enemy) or not FUSION.living(enemy):
		return
	var origin := _pos(enemy)
	if goal.is_equal_approx(origin):
		return
	var manager = h.skills()
	var clip_walk: Callable = manager.quality_context.get("clip_walk", Callable()) if manager != null else Callable()
	var end: Vector2 = clip_walk.call(origin, goal) if clip_walk.is_valid() else _clip(origin, goal)
	if enemy.body is CharacterBody2D and enemy.body.is_inside_tree():
		enemy.body.move_and_collide(end - origin)
	else:
		enemy.body.position = end

func _advance_currents(dt: float) -> void:
	if dt <= 0.0:
		return
	for i in range(_currents.size() - 1, -1, -1):
		var drift := _currents[i]
		var enemy: Dictionary = drift.enemy
		if not FUSION.living(enemy) or not _movable(enemy):
			_currents.remove_at(i)
			continue
		var at := _pos(enemy)
		var offset: Vector2 = drift.focus - at
		var step := minf(dt * U, drift.remaining)
		# Turn less on each step. The length of the curve never exceeds 0.8 tiles.
		var bend := float(drift.turn) * float(drift.remaining) / (0.8 * U)
		_move(enemy, at + (offset if offset.length() <= step else offset.normalized().rotated(bend) * step))
		drift.remaining -= step
		if drift.remaining <= 0.001 or offset.length() <= step:
			_currents.remove_at(i)

func _gather(hits: Array, focus: Vector2, limit: int, distance: float, swirl := false) -> bool:
	var used := 0
	for e: Dictionary in hits:
		if not _movable(e):
			continue
		var pos := _pos(e)
		if pos.is_equal_approx(focus):
			continue
		if swirl:
			_currents.append({"enemy":e, "focus":focus, "remaining":distance, "turn":0.40})
		else:
			_move(e, pos.move_toward(focus, distance))
		used += 1
		if used >= limit:
			break
	return used > 0

func _dense(points: Array, targets: Array, radius: float) -> Vector2:
	var best: Vector2 = points[0]
	var count := -1
	for p: Vector2 in points:
		var n := 0
		for enemy: Dictionary in targets:
			if p.distance_squared_to(_pos(enemy)) <= radius * radius:
				n += 1
		if n > count:
			best = p
			count = n
	return best

func _in_disk(enemies: Array, point: Vector2, radius: float) -> Array:
	var hits := []
	for e: Dictionary in enemies:
		if point.distance_squared_to(_pos(e)) <= radius * radius and _clear(point, _pos(e)):
			hits.append(e)
	return hits

func _in_beam(pos: Vector2, start: Vector2, end: Vector2, half_width: float) -> bool:
	var foot := CONTOUR.segment(pos, start, end)
	return foot.distance_squared_to(pos) <= half_width * half_width and _clear(foot, pos)

func _strike(hits: Array, mult: float, label: String) -> float:
	var total := 0.0
	for e: Dictionary in hits:
		total += float(h.hit(e, mult, label))
	return total

## Choose distinct targets at setup. Keep only the body ids and old positions across
## the delay. On a kill the nearest replacement takes over, never a second first hit.
func _relay_points(enemies: Array, finish: bool) -> Array[Vector2]:
	var old: Array = h.memo.get("relay", []) if finish else []
	var available := enemies.duplicate()
	var marks := []
	var points: Array[Vector2] = []
	var ids := _members(3)
	for i in ids.size():
		if available.is_empty() or (not old.is_empty() and i >= old.size()):
			break
		var target := {}
		var at: Vector2 = old[i].pos if i < old.size() else h.point(ids[i])
		if i < old.size():
			for e: Dictionary in available:
				if e.body.get_instance_id() == old[i].body_id:
					target = e
					break
		if target.is_empty():
			target = h.nearest(at, available)
		if target.is_empty():
			break
		points.append(_pos(target))
		marks.append({"pos":_pos(target), "body_id":target.body.get_instance_id()})
		available.erase(target)
	h.memo.relay = marks
	return points

func _relay(stage: int, finish: bool) -> void:
	var enemies: Array = h.enemies()
	if enemies.is_empty():
		return
	var points := _relay_points(enemies, finish)
	if points.is_empty():
		return
	var family := String(h.recipe.family)
	var pair := _members(2)
	var accent := CATALOG.family(pair[0])
	var origin := _player()
	var weight := EXTRA if stage == 2 else 1.0
	var radius := float({"star":1.35, "tide":2.25, "crystal":0.4, "aether":0.4}[family]) * U
	var amount := float(RELAY_SECOND[family] if finish else RELAY_FIRST[family])
	var focus := points[0]
	var hits := []
	if finish:
		# Give one origin to each catcher and hand the third to the closer of the two.
		var first: Vector2 = h.point(pair[0])
		var last: Vector2 = h.point(pair[1])
		points.sort_custom(func(a: Vector2, b: Vector2):
			return a.distance_to(first) - a.distance_to(last) < b.distance_to(first) - b.distance_to(last))
		if points.size() == 3 and points[1].distance_to(first) <= points[1].distance_to(last):
			var third := points[1]
			points[1] = points[2]
			points[2] = third
		focus = points[0]
	if finish and family == "tide":
		focus = _dense(points, enemies, radius)
		hits = _in_disk(enemies, focus, radius)
		if not _gather(hits, focus, 5, weight * U):
			amount = 0.42
	else:
		var lines := []
		for p in points:
			var face := _clip(p, p + origin.direction_to(p) * 0.45 * U) if family == "crystal" else p
			var end := origin
			if finish and family == "crystal":
				end = _clip(face, face + face.direction_to(origin) * 3.0 * U)
			lines.append([face, end])
		for e: Dictionary in enemies:
			var pos := _pos(e)
			var caught := false
			for i in points.size():
				if finish and family == "star":
					caught = pos.distance_to(points[i]) <= radius and _clear(points[i], pos)
				elif (finish and family in ["crystal", "aether"]) or (not finish and family == "tide"):
					caught = _in_beam(pos, lines[i][0], lines[i][1], 0.4 * U)
				else:
					caught = e.body.get_instance_id() == h.memo.relay[i].body_id
				if caught:
					hits.append(e)
					break
		if family == "crystal":
			for i in points.size():
				points[i] = lines[i][0]
	if hits.is_empty():
		hits.append(h.nearest(focus, enemies))
	h.fx("relay_hit" if finish else "relay_set", origin, focus, radius,
		0.48 if finish else 0.75, points, "", accent, stage)
	var actual := _strike(hits, weight * amount, "接力收招" if finish else "接力起势")
	if not finish:
		h.memo.relay_damage = actual
	elif family == "aether":
		h.heal((actual + float(h.memo.get("relay_damage", 0.0))) * 0.08, 0.04 * weight)

func _pulse(stage: int, radius: float, strong: bool) -> void:
	var enemies: Array = h.enemies()
	if enemies.is_empty():
		return
	var origin := _player()
	var family := String(h.recipe.family)
	var guide := _members(1)[stage % 2]
	var accent := CATALOG.family(guide)
	var mote := Vector2.from_angle(0.48 + 0.86 * stage * 2.0 + PI * (stage % 2))
	var start := origin
	var center: Vector2 = h.point(guide)
	var local := _in_disk(enemies, origin, radius)
	var points: Array[Vector2] = []
	var hits := []
	var form := ""
	var mult := float(PULSES[family])
	var weight := (4.0 / 3.0 if enemies.size() == 1 else 1.2) if strong else 1.0
	if local.is_empty():
		# Distant bosses remain valid. Only the narrow ray goes outside the domain.
		var nearest: Dictionary = h.nearest(origin, enemies)
		hits.append(nearest)
		center = _pos(nearest)
		start = origin.move_toward(center, radius)
		points.append(center)
		form = "line"
		if family == "tide" and not _movable(nearest):
			mult = 0.28
	else:
		var recent: Array[Vector2] = []
		for p: Vector2 in h.recent_points():
			if origin.distance_to(p) <= radius and _clear(origin, p) and not recent.has(p):
				recent.append(p)
		if center.distance_to(origin) > radius and not recent.is_empty():
			center = recent[0]
		var focus := _pos(h.nearest(center, local))
		match family:
			"star":
				for p in recent:
					if points.size() == 3:
						break
					points.append(p)
				if points.is_empty():
					var candidates := local.map(_pos)
					points.append(_dense(candidates, local, 1.35 * U))
				for e: Dictionary in local:
					for p in points:
						if _pos(e).distance_to(p) <= 1.35 * U and _clear(p, _pos(e)):
							hits.append(e)
							break
				if hits.is_empty():
					points.assign([focus])
					hits = _in_disk(local, focus, 1.35 * U)
				center = points[0]
			"tide":
				center = _dense(local.map(_pos), local, U) if recent.is_empty() else recent[0]
				hits = local
				if not _gather(hits, center, 5, 0.8 * U, true):
					mult = 0.28
				points.append(center)
			"crystal":
				# Chord through the chosen enemy, clipped on both sides of that enemy.
				var mirror := origin + mote * radius
				var ray := mirror.direction_to(focus)
				if ray.is_zero_approx():
					ray = -mote
				var length := maxf(0.0, 2.0 * (origin - mirror).dot(ray))
				start = _clip(focus, mirror)
				center = _clip(focus, mirror + ray * length)
				for e: Dictionary in local:
					if _in_beam(_pos(e), start, center, U * 0.425):
						hits.append(e)
				points.append(focus)
			"aether":
				center = focus
				local.sort_custom(func(a: Dictionary, b: Dictionary):
					return _pos(a).distance_squared_to(focus) < _pos(b).distance_squared_to(focus))
				hits = local.slice(0, 4)
				for e: Dictionary in hits:
					points.append(_pos(e))
	h.fx("domain_hit", start, center, radius, 0.56, points, form, accent, stage)
	var actual := _strike(hits, mult * weight, "领域反应")
	if family == "aether":
		h.heal(actual * 0.10, 0.02 * weight)

func _make_joint(enemies: Array, stage: int, secondary: Array[String]) -> Dictionary:
	var guide := _members(1)[0]
	var origin := _player()
	var aim: Vector2 = h.point(guide)
	var form := RULES.form(guide)
	# If an inactive helper offers only the player's feet, take an anchor from the
	# main pair. A stationary movement skill borrows the nearest enemy direction.
	if aim.is_equal_approx(origin) and form != "self":
		for id in h.recipe.groups[h.recipe.family]:
			aim = h.point(id)
			if not aim.is_equal_approx(origin):
				break
	var target: Dictionary = h.nearest(aim, enemies)
	var focus := _pos(target) if form in ["point", "chain"] or aim.is_equal_approx(origin) else aim
	if not _clear(origin, focus):
		focus = _pos(target)
	var other := Vector2.INF
	if form == "chain" and enemies.size() > 1:
		var others := enemies.duplicate()
		others.erase(target)
		other = _pos(h.nearest(focus, others))
	var motion := Vector2.ZERO
	if form == "path":
		var manager = h.skills()
		if manager != null:
			var context: Dictionary = manager.quality_context
			motion = Vector2(context.get("move_to", origin)) - Vector2(context.get("move_from", origin))
		if motion.is_zero_approx():
			motion = _pos(h.nearest(origin, enemies)) - origin
	var c := CONTOUR.create(guide, origin, focus, other, motion, _clip, stage)
	var mid: Vector2 = (c.start + c.end) * 0.5
	var normal := Vector2(c.start).direction_to(c.end).orthogonal()
	if normal.is_zero_approx():
		normal = origin.direction_to(mid).orthogonal()
	if normal.is_zero_approx():
		normal = Vector2.RIGHT
	for i in 2:
		var axis := normal if i == 0 else -normal
		var offset: Vector2 = h.point(secondary[i]) - mid
		# Constrain the borrowed directions to opposite sides of the contour.
		var side := (axis + offset.normalized() * 0.45).normalized()
		c.sides.append(_clip(mid, mid + side * maxf(1.25 * U, float(c.radius))))
	return c

func _joint(stage: int, finish: bool) -> void:
	var enemies: Array = h.enemies()
	if enemies.is_empty():
		return
	var family := String(h.recipe.family)
	var secondary := _members(2, family)
	var accent := CATALOG.family(secondary[0])
	if not finish or not h.memo.has("joint"):
		h.memo.joint = _make_joint(enemies, mini(stage, 1), secondary)
	var c: Dictionary = h.memo.joint
	if not finish:
		h.fx("joint_set", c.start, c.end, c.radius, 0.40, c.sides, c.form, accent, stage)
		return
	if c.form == "self" and stage != 2:
		var delta := _player() - Vector2(c.start)
		c.start = _player()
		c.end = c.start
		c.sides = [c.sides[0] + delta, c.sides[1] + delta]
	var weight := EXTRA if stage == 2 else 1.0
	var fringe := U if family == "tide" else (0.6 * U if family == "star" else 0.0)
	var hits := []
	var outer := []
	var pulls := []
	var mid: Vector2 = (c.start + c.end) * 0.5
	for e: Dictionary in enemies:
		var pos := _pos(e)
		var foot := CONTOUR.axis(c, pos)
		var gap := CONTOUR.gap(c, pos, foot)
		if gap > fringe + 0.001 or not _clear(foot, pos):
			continue
		if gap > 0.001 and family == "star":
			outer.append(e)
			continue
		hits.append(e)
		if family == "tide" and _movable(e) and not foot.is_equal_approx(pos) and pulls.size() < 6:
			pulls.append([e, pos.move_toward(foot, U)])
	if hits.is_empty() and (outer.is_empty() or c.form == "self" or enemies.size() == 1):
		# No target at the snapshot. Keep a single hit and show its true route.
		var target: Dictionary = h.nearest(mid, enemies)
		outer.erase(target)
		hits.append(target)
		h.fx("joint_hit", _player(), _pos(target), U * 0.25, 0.35, [], "line", accent, stage)
	else:
		h.fx("joint_hit", c.start, c.end, c.radius, 0.42, c.sides, c.form, accent, stage)
	match family:
		"star":
			_strike(hits, weight * JOINT.star, "烈焰合击")
			_strike(outer, weight * 0.30, "合击外沿")
		"tide":
			if stage != 2:
				for pull in pulls:
					_move(pull[0], pull[1])
			_strike(hits, weight * (0.65 if pulls.is_empty() else JOINT.tide), "潮门合流")
		"crystal":
			var count := 0
			for e: Dictionary in hits:
				var can_freeze: bool = _movable(e) and not e.get("freeze_immune", false)
				if can_freeze and stage != 2 and count < 3:
					TRAITS.apply_duration(e,"freeze",0.6)
					count += 1
				var mult := 0.69 if enemies.size() == 1 or not can_freeze else float(JOINT.crystal)
				h.hit(e, mult * weight, "晶棱重压")
		"aether":
			var total := _strike(hits, weight * JOINT.aether, "双脉归一")
			h.heal(total * (0.18 if hits.size() == 1 else 0.12), 0.05 * weight)

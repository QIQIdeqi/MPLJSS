extends RefCounted
## The cast owns its geometry and clock. Both renderers read the same state
## that resolves contacts, including the arc swept by the water whip.

const DATA := preload("res://data/skills/skill_data.gd")
const FLAME_JET := &"sk_carbon_paper" # Stable recipe and inventory key.
const LENS := &"sk_furnace_lens"
const DROP := &"sk_condensing_tube"
const WASH := &"sk_wash_bottle"
const BUBBLE := &"sk_flow_baffle" # Stable recipe and inventory key.
const BUBBLE_HOLD := 0.70
const SPRING := &"sk_crystal_spring"
const SHARD_STAR := &"sk_rift_wedge" # Preserve the recipe and saved loadout key.
const FORK := &"sk_tuning_fork"
const LAMP := &"combo_louver_lamp"
const RAIN := &"combo_rain_rack"
const GATE := &"combo_sluice_gate"
const SLAB := &"combo_tilting_slab"
const RECORD := &"combo_soul_record"

const BASE_IDS := [FLAME_JET, LENS, DROP, WASH, BUBBLE, SPRING, SHARD_STAR, FORK]
# Only one parent attempts the recipe, independently of equipment order.
const RECIPE_CASTERS := {FLAME_JET:LAMP, DROP:RAIN, WASH:GATE, SPRING:SLAB, FORK:RECORD}
const JET_ANGLE := 64.0 * PI / 180.0
const JET_ARC_STEPS := 12
const WASH_HIT := 0.15
const WASH_SWING := 0.15
const WASH_RETURN := WASH_HIT + WASH_SWING + 0.20
const WASH_SPRAY := 0.135
const AIR_TIME := 0.26


static func try_base(manager, runtime: SkillRuntime, origin: Vector2, enemies: Array, context: Dictionary) -> bool:
	if not BASE_IDS.has(runtime.skill_id):
		return false
	var reach: float = runtime.range_px() * manager.stat_factor(runtime, "cast_range")
	var area: float = manager.stat_factor(runtime, "area_up")
	if runtime.skill_id == WASH:
		reach *= area
	var s := _prepare(manager, runtime.skill_id, origin, reach, enemies, context, area)
	if s.is_empty() or not manager._begin_cast(runtime):
		return true
	s.runtime = runtime
	s.damage = runtime.damage()
	s.area_scale = area
	if origin.distance_to(s.target) > runtime.range_px():
		manager.stat_trigger(runtime, "cast_range", manager._family_cast)
	if manager.quality_mode and s.id == WASH:
		s.direct = s.target
		s.direct_reach = runtime.range_px()
		s.reverse_level = manager.rune_rank(s.id,"reversal",int(manager._family_cast.get("serial",0)))
	_start(manager, s, runtime.base.color, reach, runtime.radius_px() * area, context)
	return true


static func start_trap(manager, runtime: SkillRuntime, origin: Vector2, direction: Vector2,
		victim: Dictionary, cast: Dictionary, area_scale: float) -> void:
	var s := _cast_state(runtime.skill_id, origin, direction, [victim], PackedVector2Array([origin]))
	s.runtime = runtime
	s.family_cast = cast
	s.damage = float(cast.get("base_damage", runtime.damage()))
	s.trapped = true
	s.area_scale = area_scale
	var radius := 0.7 * DATA.UNIT if runtime.skill_id == SPRING else runtime.radius_px()
	_start(manager, s, runtime.base.color, runtime.range_px(), radius * area_scale, manager.quality_context)


static func try_recipe(manager, runtime: SkillRuntime, origin: Vector2, enemies: Array, context: Dictionary) -> void:
	var id: StringName = RECIPE_CASTERS.get(runtime.skill_id, &"")
	if id == &"" or not manager.combo_rules.ready(id):
		return
	var recipe := DATA.combo_by_id(id)
	var reach := float(recipe.range_units) * DATA.UNIT
	var s := _prepare(manager, id, origin, reach, enemies, context)
	if s.is_empty():
		return
	var power: float = manager.combo_rules.commit(id)
	if power <= 0.0:
		return
	s.damage = float(recipe.base_damage) * power
	_start(manager, s, recipe.color, reach, 0.0, context)


static func _choose(manager, origin: Vector2, reach: float, enemies: Array, context: Dictionary,
		excluded: Array) -> Dictionary:
	var best := {}
	var best_sq := INF
	for entry: Dictionary in enemies:
		if not manager._living(entry) or excluded.has(entry):
			continue
		var point: Vector2 = entry.body.position
		var distance := origin.distance_squared_to(point)
		if distance > reach * reach or distance >= best_sq:
			continue
		if manager.combo_rules.clear_path(context, origin, point):
			best = entry
			best_sq = distance
	return best


## Sliding angular window, including a group straddling -PI. Use only unobstructed targets.
static func _aim_jet(manager, origin: Vector2, reach: float, arc: float, enemies: Array, context: Dictionary) -> Dictionary:
	var bearings: Array[Dictionary] = []
	for enemy: Dictionary in enemies:
		if not manager._living(enemy):
			continue
		var offset: Vector2 = enemy.body.position - origin
		if offset.length_squared() > reach * reach or not manager.combo_rules.clear_path(context,origin,enemy.body.position):
			continue
		var angle := offset.angle() if not offset.is_zero_approx() else Vector2(context.get("facing", Vector2.DOWN)).angle()
		bearings.append({"bearing":angle,"enemy":enemy,"distance":offset.length_squared()})
	if bearings.is_empty():
		return {}
	bearings.sort_custom(func(a,b):return a.bearing < b.bearing)
	var n := bearings.size()
	var stop := 0
	var count := 0
	var closest := INF
	var center := 0.0
	var first := 0
	for i in n:
		var start := float(bearings[i].bearing)
		while stop < i+n:
			var next := float(bearings[stop%n].bearing) + (TAU if stop >= n else 0.0)
			if next - start > arc:
				break
			stop += 1
		if stop-i > count or (stop-i == count and bearings[i].distance < closest):
			count = stop-i
			closest = bearings[i].distance
			first = i
			center = 0.5 * (start + float(bearings[(stop-1)%n].bearing) + (TAU if stop > n else 0.0))
	var victim: Dictionary = bearings[first].enemy
	return _cast_state(FLAME_JET,origin,Vector2.from_angle(center),[victim],PackedVector2Array([victim.body.position]))


static func _prepare(manager, id: StringName, origin: Vector2, reach: float, enemies: Array, context: Dictionary, area := 1.0) -> Dictionary:
	if id == FLAME_JET:
		return _aim_jet(manager,origin,reach,JET_ANGLE*area,enemies,context)
	var locked: Array[Dictionary] = []
	var points := PackedVector2Array()
	for index in (3 if id == RECORD else 1):
		var target := _choose(manager, origin, reach, enemies, context, locked)
		if target.is_empty():
			break
		locked.append(target)
		points.append(target.body.position)
	if locked.is_empty():
		return {}
	var direction := origin.direction_to(points[0])
	if direction.is_zero_approx():
		direction = Vector2(context.get("facing", Vector2.DOWN)).normalized()
		if direction.is_zero_approx():
			direction = Vector2.DOWN
	return _cast_state(id, origin, direction, locked, points)


static func _cast_state(id: StringName, origin: Vector2, direction: Vector2, locked: Array, points: PackedVector2Array) -> Dictionary:
	return {"kind":"simple_family", "id":id, "origin":origin, "target":points[0], "direction":direction,
		"locked":locked, "targets":points, "runtime":null, "age":0.0, "finished":false, "resolved":false,
		"width":0.0, "length":0.0, "angle":0.0, "radius":0.0, "impact_at":0.06, "duration":0.42,
		"sweep_end":0.31, "hits":{}}


static func _start(manager, s: Dictionary, color: Color, reach: float, radius: float, context: Dictionary) -> void:
	var area := float(s.get("area_scale", 1.0))
	match s.id:
		FLAME_JET:
			s.angle = JET_ANGLE * area
			s.radius = reach
			s.impact_at = 0.05
			s.sweep_end = 0.32
			s.duration = 0.55
			s.front = 0.0
			var rays := PackedFloat32Array()
			for index in JET_ARC_STEPS+1:
				var axis := Vector2(s.direction).rotated(s.angle * (float(index)/JET_ARC_STEPS - 0.5))
				var tip: Vector2 = manager.combo_rules.clip(context,s.origin,s.origin+axis*reach)
				rays.append(Vector2(s.origin).distance_to(tip))
			s.ray_lengths = rays
		LENS:
			var start: Vector2 = s.origin
			var end: Vector2 = manager.combo_rules.clip(context, start, start + Vector2(s.direction) * reach)
			s.length = start.distance_to(end)
			s.width = 22.0 * area
			# The seal and every outgoing beam share the same aperture.
			s.lens_muzzle = start + Vector2(s.direction) * minf(42.0,minf(s.length*0.52,start.distance_to(s.target)*0.72))
			s.impact_at = 0.23
			s.duration = 0.56
			s.reach = reach
		SHARD_STAR:
			s.radius = radius
			s.impact_at = 0.30
			s.duration = 0.56
		DROP:
			s.radius = radius
			s.impact_at = 0.20
			s.duration = 0.50
		WASH:
			s.radius = reach
			s.width = 10.0 * area
			s.angle = PI / 3.0
			# Mirror the swept sector with the cast. Positive rotation points up on the left.
			s.sweep_side = -1.0 if s.direction.x < -0.001 else 1.0
			s.impact_at = WASH_HIT
			s.sweep_end = WASH_HIT + WASH_SWING
			s.duration = s.sweep_end + WASH_SPRAY
			if int(s.get("reverse_level",0)) > 0:
				s.duration = WASH_RETURN + WASH_SWING + WASH_SPRAY
		BUBBLE:
			# One captive and one delayed strike. Immune enemies carry the
			# bubble with them until it bursts, without losing movement.
			var captive: Dictionary = s.locked[0]
			s.impact_at = BUBBLE_HOLD
			if manager.quality_mode:
				# The first effect is the capture, not the delayed pop. Spread uses
				# the positions and pull receipt from this wave's initial capture.
				manager.try_pull(s.runtime, manager._family_cast, captive.body.position)
				manager.quality_freeze(s.runtime, manager._family_cast, captive, BUBBLE_HOLD)
			elif not captive.get("rewinding", false) and not captive.get("anchored", false) \
					and not captive.get("boss", false) and not captive.get("elite", false):
				captive.freeze_left = maxf(float(captive.get("freeze_left", 0.0)), BUBBLE_HOLD)
			s.duration = s.impact_at + 0.27
		LAMP:
			s.radius = reach
			s.angle = deg_to_rad(80.0)
		SPRING, FORK:
			s.radius = radius
			s.impact_at = 0.09
		RAIN, GATE, SLAB:
			match s.id:
				RAIN:
					s.width = 154.0
					s.length = 90.0
				GATE:
					s.width = 160.0
					s.length = 44.0
				SLAB:
					s.width = 120.0
					s.length = 84.0
			s.impact_at = 0.14 if s.id == SLAB else 0.16
			s.duration = 0.52
		RECORD:
			s.impact_at = 0.10
	if s.get("trapped", false):
		s.impact_at = 0.18
	if s.id == SPRING and manager.quality_mode:
		s.lift_duration = 0.6 * manager.stat_factor(s.runtime, "control_time", s.get("family_cast", manager._family_cast))
		s.duration = maxf(s.duration, float(s.impact_at) + float(s.lift_duration))
	manager._add_active(s)
	if is_instance_valid(manager.field) and manager.field.has_method("play_skill_fx"):
		var payload := {"skill_id":s.id, "event":"cast", "from":s.origin, "color":color, "state":s}
		for key in ["origin", "target", "direction", "width", "length", "radius", "angle", "targets", "impact_at", "duration", "sweep_end"]:
			payload[key] = s[key]
		manager.field.play_skill_fx(payload)


static func advance(manager, s: Dictionary, delta: float, enemies: Array, apply_hit: Callable, context: Dictionary) -> bool:
	var previous := float(s.age)
	s.age = minf(float(s.duration), previous + delta)
	if manager.quality_mode and s.id in [SHARD_STAR, DROP, SPRING, FORK] and s.age >= s.impact_at - 0.12 and not s.resolved:
		manager.try_pull(s.runtime, s.family_cast, s.target)
	if s.id == BUBBLE:
		if not s.resolved:
			var captive: Dictionary = s.locked[0]
			if not manager._living(captive) or not enemies.has(captive):
				return true
			s.target = captive.body.position
			if s.age >= s.impact_at:
				s.resolved = true
				manager._hit(s.runtime, captive, apply_hit, 1.0, 0.0, 0.0, true, s.damage)
		return s.age >= s.duration
	if s.id == FLAME_JET:
		var progress := clampf(inverse_lerp(s.impact_at,s.sweep_end,s.age),0.0,1.0)
		s.front = lerpf(minf(16.0,s.radius),s.radius,progress)
	elif s.id == LENS and not s.resolved:
		# Follow the caster until ignition, then freeze the optical axis during the afterglow.
		if is_instance_valid(context.get("player")):
			s.origin = context.player.position
		if manager._living(s.locked[0]):
			s.target = s.locked[0].body.position
		if not Vector2(s.origin).is_equal_approx(s.target):
			s.direction = Vector2(s.origin).direction_to(s.target)
		var end: Vector2 = manager.combo_rules.clip(context,s.origin,s.origin+s.direction*s.reach)
		s.length = Vector2(s.origin).distance_to(end)
	if s.id == RECORD and not s.resolved:
		for index in s.locked.size():
			if manager._living(s.locked[index]):
				s.targets[index] = s.locked[index].body.position
		s.target = s.targets[0]
	if s.id == WASH:
		if is_instance_valid(context.get("player")):
			s.grip_at = context.player.position
		if manager.quality_mode and s.has("direct") and not s.get("direct_done", false):
			# Follow the target with the overhead tip, without rotating the sweep sector.
			if s.age < s.impact_at:
				if manager._living(s.locked[0]):
					s.direct = s.locked[0].body.position
			else:
				s.direct_done = true
				var primary: Dictionary = manager.nearest_enemy(s.origin, s.direct_reach, enemies)
				if not primary.is_empty():
					s.direct = primary.body.position
					manager._hit(s.runtime, primary, apply_hit, 12.0 / 18.0)
	if not s.resolved and s.age >= s.impact_at:
		var candidates: Array = s.locked if s.id == RECORD else enemies.duplicate()
		if manager.quality_mode and (s.id != FLAME_JET or not s.has("divisor")):
			var full := s.duplicate(false)
			full.age = s.sweep_end if s.id == WASH else s.age
			if s.id == FLAME_JET:
				# All depths of the same jet share one damage split, even after the first kill.
				full.front = s.radius
			var contact := candidates.filter(func(e): return manager._living(e) and _touches(manager,full,e.body.position,0.0,context))
			if s.get("trapped", false):
				var center: Vector2 = s.target
				contact.sort_custom(func(a,b): return center.distance_squared_to(a.body.position) < center.distance_squared_to(b.body.position))
				candidates = contact
				if s.id == SPRING and not contact.is_empty():
					s.spring_target = contact[0]
			s.divisor = maxi(1,mini(3,contact.size()))
			s.family_cast.share = float(s.divisor) / maxi(1,contact.size())
		for entry: Dictionary in candidates:
			if not manager._living(entry):
				continue
			if s.id == RECORD and not enemies.has(entry):
				continue
			var key: int = entry.body.get_instance_id()
			if s.hits.has(key) or not _touches(manager, s, entry.body.position, previous, context):
				continue
			s.hits[key] = true
			var extra := float(s.get("area_scale", 1.0)) > 1.0 and not _touches(manager, s, entry.body.position, previous, context, true)
			_hit(manager, s, entry, apply_hit, context, extra)
			if s.finished:
				return true
		s.resolved = s.id not in [WASH,FLAME_JET] or s.age >= s.sweep_end
	if manager.quality_mode and s.id == WASH and int(s.get("reverse_level",0)) > 0 \
			and s.age >= WASH_RETURN and previous < WASH_RETURN + WASH_SWING:
		var projected := s.duplicate(false)
		projected.returning = true
		var reverse: Dictionary = s.get("reverse_hits",{})
		for entry in enemies.duplicate():
			if not manager._living(entry) or reverse.has(entry.body.get_instance_id()):
				continue
			if _touches(manager,projected,entry.body.position,previous,context):
				reverse[entry.body.get_instance_id()] = true
				var ratio: float = [0.0,0.6,0.75,0.9][s.reverse_level]
				var raw: float = s.runtime.damage() * ratio / int(s.get("divisor",1))
				manager.quality_runes.paths.native_damage(manager.quality_runes,s,entry,raw)
		s.reverse_hits = reverse
	if s.has("lifted"):
		_animate_lifts(s)
	if manager.quality_mode and s.get("pin_target", {}) != {} and s.age >= minf(float(s.duration), float(s.impact_at) + float(s.lift_duration)):
		if manager.quality_runes != null and manager._living(s.pin_target):
			manager.quality_runes.support.on_displace(manager.quality_runes, s.runtime.skill_id,
				s.pin_target, 1.0, int(s.family_cast.get("serial", 0)))
		s.erase("pin_target")
	return s.age >= s.duration


static func _touches(manager, s: Dictionary, point: Vector2, previous: float, context: Dictionary, original := false) -> bool:
	var start: Vector2 = s.target
	var axis: Vector2 = s.direction
	if s.id in [FLAME_JET, LENS, LAMP, WASH, RECORD]:
		start = s.origin
	var offset := point - start
	var along := offset.dot(axis)
	var across := absf(offset.cross(axis))
	var size_divisor := float(s.get("area_scale", 1.0)) if original else 1.0
	match s.id:
		FLAME_JET:
			if offset.length_squared() > s.front*s.front or absf(axis.angle_to(offset)) > s.angle*0.5/size_divisor + 0.0001:
				return false
		RAIN, GATE, SLAB:
			if absf(along) > s.length * 0.5 / size_divisor or across > s.width * 0.5 / size_divisor:
				return false
		LENS:
			if along < -0.01 or along > s.length + 0.01 or across > s.width * 0.5 / size_divisor:
				return false
		DROP, SPRING, FORK, SHARD_STAR:
			if offset.length() > s.radius / size_divisor:
				return false
		LAMP, WASH:
			if offset.length() > s.radius / size_divisor:
				return false
			var angle := axis.angle_to(offset) if not offset.is_zero_approx() else 0.0
			if s.id == WASH:
				angle *= float(s.sweep_side)
				if s.get("returning", false):
					angle = float(s.angle) - angle
				var radial := offset.length() / float(s.radius)
				var start_angle := 0.0 if original else _wash_angle(s, previous, radial)
				var end_angle := float(s.angle) if original else _wash_angle(s, s.age, radial)
				# Sweep the whole angular interval on long frames.
				var half_width := 0.5 * float(s.width) / size_divisor
				var spread := atan2(half_width, maxf(offset.length(), half_width))
				if angle < start_angle - spread or angle > end_angle + spread:
					return false
			elif absf(angle) > s.angle * 0.5:
				return false
	return manager.combo_rules.clear_path(context, start, point)


# Keep a short lead at the wrist. The tip straightens at peak speed.
# Both passes use this curve for the mesh and the whole swept interval.
static func wash_phase(t: float, radial: float) -> float:
	# Hold the taut line on contact, then follow through with the wrist.
	var drive := smoothstep(0.24, 0.80, t)
	return drive + drive * (1.0 - drive) * (0.38 - 0.91 * smoothstep(0.32, 0.95, radial))


static func _wash_angle(s: Dictionary, age: float, radial: float) -> float:
	var start := WASH_RETURN if s.get("returning", false) else WASH_HIT
	return s.angle * wash_phase((age - start) / WASH_SWING, radial)


static func _hit(manager, s: Dictionary, entry: Dictionary, apply_hit: Callable, context: Dictionary, expanded_only: bool) -> void:
	if s.runtime != null:
		var step := 1 if s.get("direct_done", false) else 0
		var dealt: float = manager._hit(s.runtime, entry, apply_hit, 1.0 / int(s.get("divisor",1)), 0.0, 0.0, true, s.damage, step)
		if dealt > 0.0 and expanded_only:
			manager.stat_trigger(s.runtime, "area_up", s.family_cast)
	else:
		var combo_damage: Callable = context.get("combo_damage", Callable())
		if combo_damage.is_valid():
			if combo_damage.call(s.id, entry, s.damage) != true:
				return
		else:
			var receipt: Variant = apply_hit.call(entry, s.damage, 0.0, 1.0, DATA.combo_by_id(s.id).color)
			if receipt != null and float(receipt) <= 0.0:
				return
		if not s.finished:
			manager.combo_rules.direct_hit(s.id, entry)
	if s.finished or not manager._living(entry):
		return
	if entry.get("boss", false) or entry.get("elite", false) or entry.get("anchored", false) or entry.get("rewinding", false) or entry.get("control_immune", false):
		if manager.quality_mode and s.id == SPRING:
			manager.quality_freeze(s.runtime, s.family_cast, entry, 0.6)
		return
	match s.id:
		SLAB:
			var body: Node2D = entry.body
			var desired := body.position + Vector2(s.direction).orthogonal() * 64.0
			var walk: Callable = context.get("clip_walk", Callable())
			var end: Vector2 = walk.call(body.position, desired) if walk.is_valid() else manager.combo_rules.clip(context, body.position, desired)
			if body is CharacterBody2D and body.is_inside_tree():
				body.move_and_collide(end - body.position)
			else:
				body.position = end
		SPRING:
			if manager.quality_mode:
				if s.get("lift_one", false) or (s.has("spring_target") and not is_same(entry, s.spring_target)):
					return
				s.lift_one = true
				if manager.quality_freeze(s.runtime, s.family_cast, entry, 0.6) <= 0.0:
					return
				s.pin_target = entry
			else:
				entry.freeze_left = maxf(float(entry.get("freeze_left", 0.0)), AIR_TIME)
			var art := (entry.body as Node2D).get_node_or_null("Art") as Sprite2D
			if art != null:
				if not s.has("lifted"):
					s.lifted = []
				s.lifted.append({"art":art, "entry":entry, "base_y":art.position.y, "last_y":art.position.y})


static func _animate_lifts(s: Dictionary) -> void:
	var airtime := maxf(0.001, float(s.get("lift_duration", AIR_TIME)))
	var t := clampf((float(s.age) - float(s.impact_at)) / airtime, 0.0, 1.0)
	for lift: Dictionary in s.lifted:
		var art: Sprite2D = lift.art if is_instance_valid(lift.art) else null
		if art == null or float(lift.entry.hp) <= 0.0:
			continue
		if not is_equal_approx(art.position.y, lift.last_y):
			lift.base_y = art.position.y
		art.position.y = float(lift.base_y) - 18.0 * sin(PI * t)
		lift.last_y = art.position.y
	if t >= 1.0:
		s.erase("lifted")


static func release_lifts(s: Dictionary) -> void:
	for lift: Dictionary in s.get("lifted", []):
		if is_instance_valid(lift.art) and float(lift.entry.hp) > 0.0 and is_equal_approx(lift.art.position.y, lift.last_y):
			lift.art.position.y = lift.base_y
	s.erase("lifted")

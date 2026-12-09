extends RefCounted
## The cast owns its geometry and clock. Both renderers read the same state
## that resolves contacts, including the arc actually traversed by the wash jet.

const DATA := preload("res://data/skills/skill_data.gd")
const PAPER := &"sk_carbon_paper"
const LENS := &"sk_furnace_lens"
const DROP := &"sk_condensing_tube"
const WASH := &"sk_wash_bottle"
const BAFFLE := &"sk_flow_baffle"
const SPRING := &"sk_crystal_spring"
const WEDGE := &"sk_rift_wedge"
const WAX := &"sk_effigy_wax"
const FORK := &"sk_tuning_fork"
const LAMP := &"combo_louver_lamp"
const RAIN := &"combo_rain_rack"
const GATE := &"combo_sluice_gate"
const SLAB := &"combo_tilting_slab"
const RECORD := &"combo_soul_record"

const BASE_IDS := [PAPER, LENS, DROP, WASH, BAFFLE, SPRING, WEDGE, WAX, FORK]
# Only one parent attempts the recipe, independently of equipment order.
const RECIPE_CASTERS := {PAPER:LAMP, DROP:RAIN, WASH:GATE, SPRING:SLAB, WAX:RECORD}
const SWEEP_END := 0.31
const AIR_TIME := 0.26


static func try_base(manager, runtime: SkillRuntime, origin: Vector2, enemies: Array, context: Dictionary) -> bool:
	if not BASE_IDS.has(runtime.skill_id):
		return false
	var s := _prepare(manager, runtime.skill_id, origin, runtime.range_px(), enemies, context)
	if s.is_empty() or not manager._begin_cast(runtime):
		return true
	s.runtime = runtime
	s.damage = runtime.damage()
	if manager.quality_mode and s.id == WASH:
		s.direct = s.target
		s.reverse_level = manager.rune_rank(s.id,"reversal",int(manager._family_cast.get("serial",0)))
	_start(manager, s, runtime.base.color, runtime.range_px(), runtime.radius_px(), context)
	return true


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
		priority: bool, excluded: Array) -> Dictionary:
	var best := {}
	var best_rank := -1
	var best_sq := INF
	for entry: Dictionary in enemies:
		if not manager._living(entry) or excluded.has(entry):
			continue
		var point: Vector2 = entry.body.position
		var distance := origin.distance_squared_to(point)
		if distance > reach * reach:
			continue
		var rank := int(priority and (entry.get("boss", false) or entry.get("elite", false)))
		if rank < best_rank or (rank == best_rank and distance >= best_sq):
			continue
		if manager.combo_rules.clear_path(context, origin, point):
			best = entry
			best_sq = distance
			best_rank = rank
	return best


static func _prepare(manager, id: StringName, origin: Vector2, reach: float, enemies: Array, context: Dictionary) -> Dictionary:
	var locked: Array[Dictionary] = []
	var points := PackedVector2Array()
	for index in (3 if id == RECORD else 1):
		var target := _choose(manager, origin, reach, enemies, context, id == WAX, locked)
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
	return {"kind":"simple_family", "id":id, "origin":origin, "target":points[0], "direction":direction,
		"locked":locked, "targets":points, "runtime":null, "age":0.0, "finished":false, "resolved":false,
		"width":0.0, "length":0.0, "angle":0.0, "radius":0.0, "impact_at":0.06, "duration":0.42,
		"sweep_end":SWEEP_END, "hits":{}}


static func _start(manager, s: Dictionary, color: Color, reach: float, radius: float, context: Dictionary) -> void:
	match s.id:
		PAPER:
			s.width = 128.0
			s.length = 26.0
		LENS, WEDGE:
			var start: Vector2 = s.origin if s.id == LENS else s.target
			var length := reach if s.id == LENS else 120.0
			var end: Vector2 = manager.combo_rules.clip(context, start, start + Vector2(s.direction) * length)
			s.length = start.distance_to(end)
			s.width = 22.0 if s.id == LENS else 28.0
		DROP:
			s.radius = radius
			s.impact_at = 0.20
			s.duration = 0.50
		WASH:
			s.radius = reach
			s.width = 10.0
			s.angle = PI / 3.0
			s.impact_at = 0.07
			s.duration = 0.49
		BAFFLE, LAMP:
			s.radius = reach
			s.angle = deg_to_rad(100.0 if s.id == BAFFLE else 80.0)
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
		WAX, RECORD:
			s.impact_at = 0.10
	if s.id == WASH and int(s.get("reverse_level",0)) > 0:
		s.duration += 0.4
	if s.id == SPRING and manager.quality_mode:
		s.duration = maxf(s.duration, float(s.impact_at) + 0.6)
	manager._add_active(s)
	if is_instance_valid(manager.field) and manager.field.has_method("play_skill_fx"):
		var payload := {"skill_id":s.id, "event":"cast", "from":s.origin, "color":color, "state":s}
		for key in ["origin", "target", "direction", "width", "length", "radius", "angle", "targets", "impact_at", "duration", "sweep_end"]:
			payload[key] = s[key]
		manager.field.play_skill_fx(payload)


static func advance(manager, s: Dictionary, delta: float, enemies: Array, apply_hit: Callable, context: Dictionary) -> bool:
	var previous := float(s.age)
	s.age = minf(float(s.duration), previous + delta)
	if s.id in [WAX, RECORD] and not s.resolved:
		for index in s.locked.size():
			if manager._living(s.locked[index]):
				s.targets[index] = s.locked[index].body.position
		s.target = s.targets[0]
	if manager.quality_mode and s.id == WASH and s.has("direct") and not s.get("direct_done", false) and s.age >= s.impact_at:
		s.direct_done = true
		var primary: Dictionary = manager.nearest_enemy(s.origin, s.radius, enemies)
		if not primary.is_empty():
			manager._hit(s.runtime, primary, apply_hit, 12.0 / 18.0)
	if not s.resolved and s.age >= s.impact_at:
		var candidates: Array = s.locked if s.id in [WAX, RECORD] else enemies.duplicate()
		if manager.quality_mode:
			var full := s.duplicate(false)
			full.age = SWEEP_END if s.id == WASH else s.age
			var contact := candidates.filter(func(e): return manager._living(e) and _touches(manager,full,e.body.position,0.0,context))
			s.divisor = maxi(1,mini(3,contact.size()))
			s.family_cast.share = float(s.divisor) / maxi(1,contact.size())
		for entry: Dictionary in candidates:
			if not manager._living(entry):
				continue
			if s.id in [WAX, RECORD] and not enemies.has(entry):
				continue
			var key: int = entry.body.get_instance_id()
			if s.hits.has(key) or not _touches(manager, s, entry.body.position, previous, context):
				continue
			s.hits[key] = true
			_hit(manager, s, entry, apply_hit, context)
			if s.finished:
				return true
		s.resolved = s.id != WASH or s.age >= SWEEP_END
	if manager.quality_mode and s.id == WASH and int(s.get("reverse_level",0)) > 0 and s.age >= 0.50:
		var projected := s.duplicate(false)
		projected.age = maxf(s.impact_at, SWEEP_END - (float(s.age)-0.5))
		var old_angle := maxf(s.impact_at, SWEEP_END - maxf(0.0, previous-0.5))
		var reverse: Dictionary = s.get("reverse_hits",{})
		for entry in enemies.duplicate():
			if not manager._living(entry) or reverse.has(entry.body.get_instance_id()):
				continue
			var from_angle := projected.age as float
			projected.age = old_angle
			if _touches(manager,projected,entry.body.position,from_angle,context):
				reverse[entry.body.get_instance_id()] = true
				var ratio: float = [0.0,0.6,0.75,0.9][s.reverse_level]
				if manager._hit(s.runtime,entry,apply_hit,ratio / int(s.get("divisor",1)),0.0,0.0,false) > 0.0:
					manager.quality_runes.trigger(s.id,"reversal",int(s.family_cast.serial))
			projected.age = from_angle
		s.reverse_hits = reverse
	if s.has("lifted"):
		_animate_lifts(s)
	if manager.quality_mode and s.get("pin_target", {}) != {} and s.age >= minf(float(s.duration), float(s.impact_at) + 0.6):
		if manager.quality_runes != null and manager._living(s.pin_target):
			manager.quality_runes.on_displace(s.runtime.skill_id, s.pin_target, 1.0)
		s.erase("pin_target")
	return s.age >= s.duration


static func _touches(manager, s: Dictionary, point: Vector2, previous: float, context: Dictionary) -> bool:
	var start: Vector2 = s.target
	var axis: Vector2 = s.direction
	if s.id in [LENS, LAMP, BAFFLE, WASH, WAX, RECORD]:
		start = s.origin
	var offset := point - start
	var along := offset.dot(axis)
	var across := absf(offset.cross(axis))
	match s.id:
		PAPER, RAIN, GATE, SLAB:
			if absf(along) > s.length * 0.5 or across > s.width * 0.5:
				return false
		LENS, WEDGE:
			if along < -0.01 or along > s.length + 0.01 or across > s.width * 0.5:
				return false
		DROP, SPRING, FORK:
			if offset.length_squared() > s.radius * s.radius:
				return false
		LAMP, BAFFLE, WASH:
			if offset.length_squared() > s.radius * s.radius:
				return false
			var angle := axis.angle_to(offset) if not offset.is_zero_approx() else 0.0
			if s.id == WASH:
				var start_angle := _wash_angle(s, previous)
				var end_angle := _wash_angle(s, s.age)
				# Sweep the whole angular interval on long frames.
				var half_width := 0.5 * float(s.width)
				var spread := atan2(half_width, maxf(offset.length(), half_width))
				if angle < start_angle - spread or angle > end_angle + spread:
					return false
			elif absf(angle) > s.angle * 0.5:
				return false
	return manager.combo_rules.clear_path(context, start, point)


static func _wash_angle(s: Dictionary, age: float) -> float:
	return s.angle * clampf(inverse_lerp(s.impact_at, SWEEP_END, age), 0.0, 1.0)


static func _hit(manager, s: Dictionary, entry: Dictionary, apply_hit: Callable, context: Dictionary) -> void:
	if s.runtime != null:
		manager._hit(s.runtime, entry, apply_hit, 1.0 / int(s.get("divisor",1)), 0.0, 0.0, true, s.damage)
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
	if s.finished or not manager._living(entry) or entry.get("boss", false) or entry.get("elite", false) \
			or entry.get("anchored", false) or entry.get("rewinding", false):
		return
	match s.id:
		BAFFLE, SLAB:
			if manager.quality_mode and s.id == BAFFLE:
				if int(s.get("pushed",0)) < 2 and manager.quality_move(s.runtime, s.family_cast, entry, Vector2(s.direction).orthogonal() * DATA.UNIT) > 0.0:
					s.pushed = int(s.get("pushed",0)) + 1
				return
			var body: Node2D = entry.body
			var distance := 44.0 if s.id == BAFFLE else 64.0
			var desired := body.position + Vector2(s.direction).orthogonal() * distance
			var walk: Callable = context.get("clip_walk", Callable())
			var end: Vector2 = walk.call(body.position, desired) if walk.is_valid() else manager.combo_rules.clip(context, body.position, desired)
			if body is CharacterBody2D and body.is_inside_tree():
				body.move_and_collide(end - body.position)
			else:
				body.position = end
		SPRING:
			if manager.quality_mode:
				if s.get("lift_one", false):
					return
				s.lift_one = true
				manager.quality_freeze(s.runtime, s.family_cast, entry, 0.6)
				s.pin_target = entry
			else:
				entry.freeze_left = maxf(float(entry.get("freeze_left", 0.0)), AIR_TIME)
			var art := (entry.body as Node2D).get_node_or_null("Art") as Sprite2D
			if art != null:
				if not s.has("lifted"):
					s.lifted = []
				s.lifted.append({"art":art, "entry":entry, "base_y":art.position.y, "last_y":art.position.y})


static func _animate_lifts(s: Dictionary) -> void:
	var t := clampf((float(s.age) - float(s.impact_at)) / AIR_TIME, 0.0, 1.0)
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

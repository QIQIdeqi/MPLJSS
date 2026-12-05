extends RefCounted
## One optional encounter at a time. References to enemies are held by field, not saved.
const C := preload("res://scripts/world_events/catalog.gd")
const Placement := preload("res://scripts/world_events/placement.gd")
const Presentation := preload("res://scripts/world_events/presentation.gd")
const Fountain := preload("res://scripts/world_events/loot_fountain.gd")
const DISCOVERY := 298.0
const USE_RADIUS := 72.0
const FIRST_WALK := Vector2(16.2, 18.8)
const NEXT_WALK := Vector2(24.0, 34.0)
const ACTIVE_LIMIT := 100.0
const DEFEND_TIME := 25.0
const MAX_BUFF := 3
const MAX_MOBS := 6
const DEFENSE_PROP := preload("res://art/crates.png")
enum State { NONE, OFFERED, ACTIVE, RESULT }

var field: Node2D
var view: Node2D
var fountain: Fountain
var pool: Array
var rng := RandomNumberGenerator.new()
var state := State.NONE
var used := {}
var deck: Array = []
var previous_kind := -1
var next_instance := 0
var center := Vector2.ZERO
var kind := -1
var coord := Vector2i.ZERO
var walked := 0.0
var distance_due := 0.0
var retry_seconds := 0.0
var last_position := Vector2.ZERO
var heading := Vector2.ZERO
var elapsed := 0.0
var result_left := 0.0
var discovered := false
var result := ""
var targets: Array[Vector2] = []
var done: Array[bool] = []
var armed: Array[bool] = []
var tokens: Array[Vector2] = []
var kill_count := 0
var objective_hp := 100.0
var objective_art: Sprite2D
var waves := 0
var elite_live := false
var buffs := 0
var support_charge := 0.0

func setup(source: Node2D) -> void:
	field = source
	pool = C.POOLS.get(field.level_id, [])
	if pool.is_empty():
		return
	rng.seed = field.infinite_layout.seed_value ^ 0x574f524c
	last_position = field.player.position
	reset_distance(true)
	view = Presentation.new()
	view.runtime = self
	var interface := field.get_node("Interface")
	interface.add_child(view)
	fountain = Fountain.new()
	fountain.field = field
	interface.add_child(fountain)

func reset_distance(first: bool) -> void:
	var interval := FIRST_WALK if first else NEXT_WALK
	# Baseline speed is intentional: boosts shorten the walk, and time AFK never counts.
	distance_due = rng.randf_range(interval.x, interval.y) * field.player.WALK_SPEED
	walked = 0.0
	retry_seconds = 0.0

func tick(delta: float) -> void:
	if pool.is_empty():
		return
	if is_instance_valid(fountain):
		fountain.advance(delta)
	var at: Vector2 = field.player.position
	var step := at - last_position
	last_position = at
	if state == State.NONE:
		if field.player.walked_this_frame and step.length() > 0.1 and step.length() <= 80.0 and delta > 0.0:
			walked += step.length()
			heading = heading.lerp(step.normalized(), minf(1.0, delta * 6.0)).normalized()
			retry_seconds -= delta
			if walked >= distance_due and retry_seconds <= 0.0:
				var point := Placement.choose(field, heading, used, rng)
				if point.is_finite():
					offer(point)
				else:
					retry_seconds = 0.4
	elif state == State.OFFERED:
		if not field.infinite_layout.active_chunks.has(coord) or at.distance_to(center) > 900.0:
			if discovered:
				used[coord] = true
			state = State.NONE
			reset_distance(not discovered and next_instance == 1)
		elif not discovered and at.distance_to(center) <= DISCOVERY:
			discovered = true
	elif state == State.ACTIVE:
		if not field.infinite_layout.active_chunks.has(coord) or at.distance_to(center) > 620.0:
			finish(false, "已离开事件范围")
		else:
			elapsed += delta
			if elapsed >= ACTIVE_LIMIT:
				finish(false, "事件超时")
			else:
				tick_mechanic()
	elif state == State.RESULT:
		result_left -= delta
		if result_left <= 0.0:
			state = State.NONE
			reset_distance(false)

func next_kind() -> int:
	if deck.is_empty():
		deck = pool.duplicate()
		for i in range(deck.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swapped: int = deck[j]
			deck[j] = deck[i]
			deck[i] = swapped
		if deck.size() > 1 and deck.back() == previous_kind:
			deck.push_front(deck.pop_back())
	previous_kind = deck.pop_back()
	return previous_kind

func offer(at: Vector2) -> void:
	next_instance += 1
	center = at
	coord = field.chunk_at(at)
	kind = next_kind()
	discovered = false
	state = State.OFFERED

func interact() -> bool:
	var at: Vector2 = field.player.position
	if state == State.OFFERED and at.distance_to(center) <= USE_RADIUS:
		start()
		return true
	if state != State.ACTIVE:
		return false
	if kind == C.Kind.INTERACT or kind == C.Kind.ALTARS:
		var index := closest_pending(at, targets)
		if index >= 0:
			done[index] = true
			if all_finished():
				if kind == C.Kind.INTERACT:
					finish(true)
				elif not elite_live:
					elite_live = spawn_group(center, 1, "elite", -1, 2.5) == 1
			return true
	elif kind == C.Kind.RECOVER:
		var index := closest_pending(at, tokens, false)
		if index >= 0:
			tokens.remove_at(index)
			if kill_count == 3 and tokens.is_empty():
				finish(true)
			return true
	return false

func closest_pending(at: Vector2, points: Array[Vector2], check_done := true) -> int:
	var best := -1
	var distance := USE_RADIUS + 0.001
	for i in points.size():
		var d := points[i].distance_to(at)
		if (not check_done or not done[i]) and d < distance:
			distance = d
			best = i
	return best

func all_finished() -> bool:
	return not done.has(false)

func start() -> void:
	discovered = true
	used[coord] = true
	state = State.ACTIVE
	elapsed = 0.0
	waves = 0
	kill_count = 0
	objective_hp = 100.0
	buffs = 0
	support_charge = 0.0
	elite_live = false
	targets.clear()
	done.clear()
	armed.clear()
	tokens.clear()
	if kind == C.Kind.DEFEND:
		objective_art = field.make_sprite(DEFENSE_PROP, center, Vector2(55, 53), 0.4)
	match kind:
		C.Kind.INTERACT, C.Kind.SECTORS, C.Kind.ALTARS:
			var count := 2 if kind == C.Kind.ALTARS else 3
			var rotation := rng.randf() * TAU
			var radius := 102.0 if kind == C.Kind.SECTORS else 122.0
			for i in count:
				targets.append(center + Vector2.from_angle(rotation + TAU * i / count) * radius)
				done.append(false)
				armed.append(false)
		C.Kind.WAVES, C.Kind.DEFEND, C.Kind.RECOVER, C.Kind.EMPOWERED:
			tick_mechanic()

func tick_mechanic() -> void:
	match kind:
		C.Kind.WAVES:
			if mobs().is_empty() and waves < 2:
				if spawn_group(center, 3 + waves, "wave", -1, 0.86) > 0:
					waves += 1
		C.Kind.SECTORS:
			for i in targets.size():
				if not armed[i] and field.player.position.distance_to(targets[i]) <= 69.0:
					armed[i] = spawn_group(targets[i], 2, "sector", i, 0.92) == 2
		C.Kind.ALTARS:
			if all_finished() and not elite_live:
				elite_live = spawn_group(center, 1, "elite", -1, 2.5) == 1
		C.Kind.RECOVER:
			if waves == 0:
				waves = int(spawn_group(center, 3, "carrier", -1, 0.9) == 3)
		C.Kind.DEFEND:
			if elapsed >= DEFEND_TIME:
				finish(true)
			elif waves < 3 and elapsed >= waves * 8.0 and spawn_group(center, 2, "raider") == 2:
				waves += 1
		C.Kind.EMPOWERED:
			if not elite_live:
				if spawn_group(center, 2, "support", -1, 0.72) == 2:
					elite_live = spawn_group(center, 1, "elite", -1, 3.4) == 1
				support_charge = elapsed + 4.0
			elif elapsed >= support_charge and buffs < MAX_BUFF:
				support_charge = elapsed + 4.0
				var elite := mobs("elite")
				if not elite.is_empty() and not mobs("support").is_empty():
					buffs += 1
					var entry: Dictionary = elite[0]
					var body: Node2D = entry.body
					body.configure_difficulty(float(entry.event_base_damage) * (1.0 + 0.22 * buffs), body.speed_multiplier + 0.045)
					entry.hp = minf(entry.max_hp, float(entry.hp) + float(entry.max_hp) * 0.1)
					field.burst(body.position, Color("#dd94ed"))

func mobs(role := "") -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entry: Dictionary in field.enemies:
		if entry.get("world_event", -1) == next_instance and (role.is_empty() or entry.event_role == role):
			found.append(entry)
	return found

func spawn_group(site: Vector2, count: int, role: String, sector := -1, hp_scale := 1.0) -> int:
	var live := mobs().size()
	if live + count > MAX_MOBS:
		return 0
	var start_angle := rng.randf() * TAU
	var roster: Array = C.ROSTER[field.level_id]
	var new_group: Array[Dictionary] = []
	for i in count:
		var radius := 107.0 if sector < 0 else 44.0
		if role == "elite" and kind == C.Kind.ALTARS:
			radius = 0.0
		var at := site + Vector2.from_angle(start_angle + TAU * i / count) * radius
		var monster: int = 0 if role == "raider" else (roster[1] if role == "elite" else roster[(i + waves) % roster.size()])
		var row = field.enemy_config.row_for_kind(monster)
		var entry: Dictionary = field.add_enemy_at(row, at, hp_scale)
		if entry.is_empty():
			for pending in new_group:
				field.enemies.erase(pending)
				pending.body.queue_free()
			return 0
		entry.merge({"world_event": next_instance, "event_role": role, "event_sector": sector,
			"event_base_damage": entry.body.damage_multiplier})
		new_group.append(entry)
	return count

func raid_target(entry: Dictionary) -> bool:
	return state == State.ACTIVE and entry.get("world_event", -1) == next_instance and entry.get("event_role") == "raider"

func hit_objective(amount: float, _direction: Vector2) -> void:
	if state != State.ACTIVE or field.player.position.distance_to(center) > 620.0:
		return
	objective_hp = maxf(0.0, objective_hp - amount * 0.6)
	field.burst(center, Color("#e59e71"))
	if objective_hp <= 0.0:
		finish(false, "守卫目标已损毁")

func enemy_defeated(entry: Dictionary, at: Vector2) -> void:
	if state != State.ACTIVE or entry.get("world_event", -1) != next_instance:
		return
	kill_count += 1
	match kind:
		C.Kind.WAVES:
			if waves == 2 and mobs().is_empty():
				finish(true)
		C.Kind.SECTORS:
			var i: int = entry.event_sector
			var remaining := mobs("sector").any(func(other: Dictionary) -> bool: return other.event_sector == i)
			if not remaining:
				done[i] = true
			if all_finished():
				finish(true)
		C.Kind.RECOVER:
			# Recovery point must be in the already validated arena, even if the carrier chased far.
			tokens.append(at if at.distance_to(center) <= Placement.ARENA - 20.0 else center)
		C.Kind.ALTARS, C.Kind.EMPOWERED:
			if entry.event_role == "elite":
				finish(true)

func mastery() -> bool:
	match kind:
		C.Kind.DEFEND: return objective_hp >= 70.0
		C.Kind.EMPOWERED: return buffs <= 1
		_: return elapsed <= C.MASTERY_SECONDS[kind]

func finish(success: bool, reason := "") -> void:
	if state != State.ACTIVE:
		return
	state = State.RESULT
	result_left = 3.5
	var mastered := success and mastery()
	result = "精通达成" if mastered else ("事件完成" if success else reason)
	if is_instance_valid(objective_art):
		objective_art.queue_free()
		objective_art = null
	for entry in mobs():
		field.enemies.erase(entry)
		entry.body.queue_free()
	tokens.clear()
	if success:
		_reward_fountain(mastered)
		if field.on_world_event_completed(coord, center):
			result += " · Boss 门已出现"
		elif field.boss_gate_progress and field.boss_gate_progress.completed.size() == 1:
			result += " · 完成更多世界事件可找到 Boss 门"

func _reward_fountain(mastered: bool) -> void:
	var materials: Array = C.REWARDS[field.level_id]
	var payout: Array[String] = [String(materials[0]), String(materials[0])]
	if mastered:
		payout.append(String(materials[1]))
	# No use of the field/encounter random generators here: cosmetic scatter
	# must not change the next event, enemy drops or checkpoint sequence.
	var seed := int(field.infinite_layout.seed_value) ^ (next_instance * 7334147) \
		^ (roundi(center.x) * 397) ^ roundi(center.y)
	var rewards := Fountain.plan_rewards(center, payout, seed)
	for unit: Dictionary in rewards:
		field.spawn_event_reward(center, unit.landing, unit.material_id, unit.delay, unit.airtime, unit.peak_height)
	if is_instance_valid(fountain):
		fountain.play(center, rewards, seed)

# Quick Alchemy has the existing in-run checkpoint. Do not resurrect a partially played encounter.
func checkpoint() -> Dictionary:
	return {"used_chunks": used.keys(), "previous_kind": previous_kind,
		"deck": deck.duplicate(), "instance": next_instance, "rng_state": rng.state}

func restore_checkpoint(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	for chunk in snapshot.get("used_chunks", []):
		if chunk is Vector2i:
			used[chunk] = true
	previous_kind = int(snapshot.get("previous_kind", -1))
	deck.assign(Array(snapshot.get("deck", [])).filter(func(value: Variant) -> bool: return pool.has(value)))
	next_instance = maxi(0, int(snapshot.get("instance", 0)))
	rng.state = int(snapshot.get("rng_state", rng.state))
	reset_distance(next_instance == 0)

func objective() -> String:
	var complete := done.count(true)
	match kind:
		C.Kind.INTERACT: return "激活机关  %d / 3" % complete
		C.Kind.WAVES: return "击败事件敌人  %d / 7" % kill_count
		C.Kind.SECTORS: return "清剿区域  %d / 3" % complete
		C.Kind.ALTARS: return "解除外围祭坛  %d / 2" % complete if complete < 2 else "击败中央精英"
		C.Kind.RECOVER: return "击败携带者  %d / 3   ·   回收  %d / 3" % [kill_count, kill_count - tokens.size()]
		C.Kind.DEFEND: return "耐久  %d%%   ·   坚守 %d 秒" % [ceili(objective_hp), ceili(maxf(0.0, DEFEND_TIME - elapsed))]
		C.Kind.EMPOWERED: return "击败事件首领   ·   强化  %d / %d" % [buffs, MAX_BUFF]
	return ""

func mastery_label() -> String:
	match kind:
		C.Kind.DEFEND: return "精通：目标保留至少 70% 耐久"
		C.Kind.EMPOWERED: return "精通：首领强化不超过 1 层"
	return "精通：剩余 %d 秒" % ceili(maxf(0.0, C.MASTERY_SECONDS[kind] - elapsed)) if elapsed <= C.MASTERY_SECONDS[kind] else "精通时限已过"

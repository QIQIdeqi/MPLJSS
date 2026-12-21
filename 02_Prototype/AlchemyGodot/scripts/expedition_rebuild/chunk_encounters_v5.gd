extends "res://scripts/expedition_lab/encounters.gd"
## Geography is stable, combat remains the project's existing pack/XP system.
const WILDS_PRESSURE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const LANES := preload("res://scripts/expedition_rebuild/spawn_lanes_v5.gd")
const FEED_GAP := 0.31
const ARRIVAL_WAIT := 0.70
const WILDS_LIVE_CAP := 54
const DISENGAGE_RANGE := 1050.0
const DISENGAGE_SECONDS := 0.45
const REGROUP_SECONDS := 65.0
const PULSE_ROUTE_RADIUS := 10.0
const PULSE_ROUTE_STEP := 8.0
const PULSE_ROUTE_ELBOW := 124.0
const RETURN_SAFE_GAP := 52.0
const RETURN_SCAN_INTERVAL := 0.25
var _travel_anchor := Vector2.INF
var _heading := Vector2.ZERO
var _planning: LANES
var _chunk_groups := {}
var _dormant := {}
var _residence := {}
var _pulse_ids := {}
var _pulse_probe_offsets := PackedVector2Array()
var _sleeping_members: Dictionary = {}
var _combat_key := Vector2i.ZERO
var _combat_key_valid := false
var _resume_retry := 0.0
var _combat_clock := 0.0
var _detached_groups: Dictionary = {}

func setup(source: Node, map: Dictionary) -> void:
	super.setup(source,map)
	_travel_anchor = Vector2.INF
	_heading = Vector2.ZERO
	_chunk_groups.clear()
	_dormant.clear()
	_pulse_ids.clear()
	_residence.clear()
	_sleeping_members.clear()
	_detached_groups.clear()
	_combat_clock = 0.0
	_combat_key = Vector2i.ZERO
	_combat_key_valid = false
	_resume_retry = 0.0
	_pulse_probe_offsets.clear()
	for i in 8:
		_pulse_probe_offsets.append(Vector2.from_angle(TAU * float(i) / 8.0) * PULSE_ROUTE_RADIUS)

func advance(delta: float) -> void:
	if delta<=0.0 or not is_instance_valid(field) or not is_instance_valid(field.player) or field.enemy_config==null:
		return
	_reap_owned()
	var key: Vector2i = field.chunk_at(field.player.position)
	sync_active_chunk(key)
	if _sleeping_members.has(key):
		_resume_retry -= delta
		if _resume_retry <= 0.0:
			_resume_chunk_members(key)
	_combat_clock += delta
	_cull_disengaged(key)
	var pos: Vector2 = field.player.position
	if not _travel_anchor.is_finite() or _travel_anchor.distance_squared_to(pos) > 320.0 ** 2:
		_heading = Vector2.ZERO
		_travel_anchor = pos
	elif _travel_anchor.distance_squared_to(pos) >= 24.0 ** 2:
		_heading = _travel_anchor.direction_to(pos)
		_travel_anchor = pos
	_pulse(key,delta)
	super.advance(delta)

func sync_active_chunk(key: Vector2i) -> void:
	if _combat_key_valid and _combat_key == key:
		return
	if _residence.has(_combat_key):
		_residence[_combat_key].erase("feed")
	_combat_key = key
	_combat_key_valid = true
	_resume_chunk_members(key)


func suspend_surface() -> void:
	# A deliberate portal transition is not an overworld seam. The dungeon
	# is a separate instance; hibernate surface actors before the teleport.
	for entry: Dictionary in field.enemies.duplicate():
		if not entry.get("boss", false):
			_hibernate_member(entry)
	for key: Vector2i in _detached_groups.keys():
		_release_chunk_groups(key)
	_combat_key_valid = false


func _in_fight(entry: Dictionary, player_at: Vector2) -> bool:
	var body = entry.get("body")
	if not is_instance_valid(body) or not body is ENEMY:
		return false
	if body.state != ENEMY.State.CHASE or body.hurt_left > 0.0 or entry.has("spawn_grace_left") \
			or entry.get("anchored", false) or entry.get("rewinding", false) \
			or float(entry.get("freeze_left", 0.0)) > 0.0 or float(entry.get("root_left", 0.0)) > 0.0 \
			or (field.crystal_recipes != null and field.crystal_recipes.holds(entry)):
		return true # Windup, hits, recovery and an in-flight gameplay hold.
	if player_at.distance_squared_to(body.position) <= DISENGAGE_RANGE ** 2:
		return true
	if is_instance_valid(field.hd_view) and is_instance_valid(field.hd_view.world_view):
		var world = field.hd_view.world_view
		if is_instance_valid(world.camera):
			var target: Vector3 = world.world_at(body.position) + Vector3.UP * .28
			if not world.camera.is_position_behind(target):
				var at: Vector2 = world.camera.unproject_position(target)
				if at.is_finite() and field.get_viewport_rect().grow(92.0).has_point(at):
					return true
	return false


func _cull_disengaged(key: Vector2i) -> void:
	var hero: Vector2 = field.player.position
	for entry: Dictionary in field.enemies.duplicate():
		var body = entry.get("body")
		if entry.get("boss", false) or entry.has("world_event") or not is_instance_valid(body) or not body is ENEMY:
			continue # The event runtime owns its range, quotas and failure cleanup.
		var at_home := _member_home(entry) == key
		var ambient := String(entry.get("expedition_group", "")).ends_with(":ambient")
		if (at_home and not ambient) or _in_fight(entry, hero):
			entry.erase("wilds_disengaged_at")
			continue
		if not entry.has("wilds_disengaged_at"):
			entry.wilds_disengaged_at = _combat_clock
		elif _combat_clock - float(entry.wilds_disengaged_at) >= DISENGAGE_SECONDS:
			_hibernate_member(entry)
	for old: Vector2i in _detached_groups.keys():
		if not _has_live_home_members(old):
			_release_chunk_groups(old)


func keep_combat_tiles(keys: Array[Vector2i]) -> void:
	# Only preserve geometry under still-live combatants. Their original
	# authored spawn chunk does not need to remain mounted after they follow.
	for entry: Dictionary in field.enemies:
		if entry.get("boss", false):
			continue
		var body: Node2D = entry.get("body")
		if is_instance_valid(body):
			var key: Vector2i = field.chunk_at(body.position)
			if key not in keys and field.chunks.has(key):
				keys.append(key)


func _hibernate_member(entry: Dictionary) -> void:
	var body: Node2D = entry.get("body")
	if is_instance_valid(body) and owned_enemies.has(entry) and not String(entry.expedition_group).ends_with(":ambient"):
		var live: Array = _sleeping_members.get_or_add(_member_home(entry), [])
		live.append({"group":entry.expedition_group, "kind":entry.expedition_kind, "elite":entry.elite,
			"slot":entry.expedition_slot, "position":body.position, "origin":entry.wilds_spawn_anchor,
			"hp":entry.hp, "max_hp":entry.max_hp, "damage":body.damage_multiplier, "speed":body.speed_multiplier})
	_retire_member(entry)
	owned_enemies.erase(entry)


func _has_live_home_members(key: Vector2i) -> bool:
	for entry: Dictionary in owned_enemies:
		if is_instance_valid(entry.body) and _member_home(entry) == key:
			return true
	return false


func _member_home(entry: Dictionary) -> Vector2i:
	var body: Node2D = entry.get("body")
	var at: Vector2 = body.position if is_instance_valid(body) else field.player.position
	if entry.has("world_event") and field.world_events:
		return field.world_events.coord
	return entry.get("wilds_home_chunk", field.chunk_at(at))


func _retire_member(entry: Dictionary) -> void:
	var body: Node2D = entry.get("body")
	field.enemies.erase(entry)
	if not is_instance_valid(body):
		return
	if field.alchemy_system and field.alchemy_system.skills:
		field.alchemy_system.skills.discard_brittle_mark(entry)
	ARRIVAL.retire(entry)
	body.hide()
	body.queue_free()


func _resume_chunk_members(key: Vector2i) -> void:
	_resume_retry = RETURN_SCAN_INTERVAL
	if not _sleeping_members.has(key) or not _chunk_groups.has(key):
		return
	var waiting: Array[Dictionary] = []
	var hero: Vector2 = field.player.position
	for saved: Dictionary in _sleeping_members[key]:
		var group: Dictionary = _groups.get(saved.group, {})
		if group.is_empty() or group.state != "active" or saved.hp <= 0.0:
			continue
		var at := _resume_position(saved, group, key, hero)
		if not at.is_finite():
			waiting.append(saved)
			continue
		var entry := _spawn(group, at, saved.kind, saved.elite, false, saved.slot)
		if entry.is_empty():
			waiting.append(saved)
			continue
		entry.hp = saved.hp
		entry.max_hp = saved.max_hp
		entry.wilds_spawn_anchor = saved.origin
		entry.body.configure_difficulty(saved.damage, saved.speed)
	if waiting.is_empty():
		_sleeping_members.erase(key)
	else:
		_sleeping_members[key] = waiting


func _resume_position(saved: Dictionary, group: Dictionary, key: Vector2i, hero: Vector2) -> Vector2:
	for at: Vector2 in [saved.position, saved.origin, group.center]:
		if _valid_resume_position(at, key, hero):
			return at
	for i in 8:
		var n := Vector2.from_angle(TAU * float(posmod(i + int(saved.slot), 8)) / 8.0)
		var at: Vector2 = saved.origin + n * 66.0
		if _valid_resume_position(at, key, hero):
			return at
	return Vector2.INF


func _valid_resume_position(at: Vector2, key: Vector2i, hero: Vector2) -> bool:
	if not at.is_finite() or at.distance_squared_to(hero) < RETURN_SAFE_GAP ** 2 or field.chunk_at(at) != key or not field.lab_can_walk(at, 10.0):
		return false
	for entry: Dictionary in owned_enemies:
		if is_instance_valid(entry.body) and at.distance_squared_to(entry.body.position) < 26.0 ** 2:
			return false
	return true


func _nearby(group: Dictionary, at: Vector2) -> bool:
	return (not group.has("wilds_key") or group.wilds_key == field.chunk_at(at)) and super._nearby(group, at)


func _spawn(group: Dictionary, at: Vector2, kind: int, elite: bool, arrival: bool, slot: int) -> Dictionary:
	var entry := super._spawn(group, at, kind, elite, arrival, slot)
	if not entry.is_empty():
		entry.wilds_home_chunk = group.get("wilds_key", field.chunk_at(at))
		entry.wilds_spawn_anchor = at
	return entry


func local_pressure(key: Vector2i, level: int) -> Dictionary:
	return WILDS_PRESSURE.ambient(level,float(_residence.get(key,{}).get("age",0.0)))

func _lanes(hero: Vector2) -> LANES:
	var key: Vector2i = field.chunk_at(hero)
	var lane := LANES.new()
	lane.setup(field.chunks[key], field._chunk_space[key], hero, _heading)
	var rt = field.world_events
	if rt and rt.state in [rt.State.ACTIVE, rt.State.OFFERED]:
		lane.reserved.append(rt.center)
		for point: Vector2 in rt.targets:
			lane.reserved.append(point)
	return lane

# Revalidate authored warnings at materialization. Never move a telegraph.
func _positions(group: Dictionary, player_at: Vector2, count: int) -> Array[Vector2]:
	_planning = _lanes(player_at)
	var result := super._positions(group,player_at,count)
	_planning = null
	return result

func _spawn_wave(group: Dictionary, point_of_view: Vector2) -> bool:
	_planning = _lanes(point_of_view)
	var spawned := super._spawn_wave(group,point_of_view)
	_planning = null
	return spawned

func _valid_position(at: Vector2, player_at: Vector2, chosen: Array) -> bool:
	if _planning != null and not _planning.allowed(at):
		return false
	if not super._valid_position(at, player_at, chosen):
		return false
	if _planning != null:
		for entry: Dictionary in field.enemies:
			if entry.has("world_event") and is_instance_valid(entry.body) and at.distance_squared_to(entry.body.position) < SPACING ** 2:
				return false
		return _reachable_pulse(player_at,at,_pulse_floor(player_at))
	return true

func spawn_timed_elite(roller: RandomNumberGenerator) -> Dictionary:
	var hero: Vector2 = field.player.position
	var key: Vector2i = field.chunk_at(hero)
	if not _pulse_ids.has(key) or owned_enemies.size() >= WILDS_LIVE_CAP:
		return {}
	# Use a roaming slot, never an authored pack or a world-event objective.
	var group: Dictionary = _groups[_pulse_ids[key]]
	var points := _pulse_positions(group.rect, hero, 1, roller, _lanes(hero))
	if points.is_empty():
		return {}
	return _spawn(group, points[0], ENEMY.Kind.SKELETON, true, true, 0)

func _pulse(key: Vector2i, delta: float) -> void:
	if not _pulse_ids.has(key):
		return
	# Residency is cumulative within the expedition, including unload/return.
	# Only a long absence can partially refill a safe region; menus do not count.
	var now: float = field.run_time
	var memory: Dictionary = _residence.get_or_add(key,{"age":0.0,"next":ARRIVAL_WAIT,"serial":0,"spawned":0,"last_visit":now})
	var away := now-float(memory.last_visit)
	# Let a player who tried the frontier regroup on safer ground. Never
	# reset a discovered region to its fresh entry rush or reward seam dancing.
	if away >= REGROUP_SECONDS and float(memory.age)>48.0 and field.level>=field.terrain_level_for(key):
		memory.age=maxf(48.0,float(memory.age)-minf(24.0,away*.28))
		memory.next=minf(float(memory.next),2.4)
	memory.last_visit=now
	memory.age=minf(WILDS_PRESSURE.DRAINED_AT,float(memory.age)+delta)
	memory.next-=delta
	var feeding: bool = memory.has("feed") and memory.next > 0.0
	if memory.next > 0.0:
		if not feeding:
			return
		memory.feed.wait -= delta
		if memory.feed.wait > 0.0:
			return
	var plan := local_pressure(key,field.level)
	var pressure := 1.0
	if field.world_events and field.world_events.state==field.world_events.State.ACTIVE:
		# Event mobs have their own large budget and do not borrow ordinary
		# spawns. A few existing ambient attackers remain, not a second horde.
		pressure=field.world_events.ambient_admission_scale() if field.world_events.has_method("ambient_admission_scale") else .54
	var local_count := 0
	var player_at: Vector2 = field.player.position
	for entry: Dictionary in owned_enemies:
		var body: Node2D = entry.get("body")
		if is_instance_valid(body) and (field.chunk_at(body.position)==key or player_at.distance_squared_to(body.position)<410.0*410.0):
			local_count+=1
	# A narrow road spends the SAME batch over short sub-pulses. No debt
	# crosses a scheduled wave, a boundary or a changed event pressure.
	var room := mini(roundi(int(plan.cap)*pressure)-local_count, WILDS_LIVE_CAP-owned_enemies.size()-2)
	var batch := maxi(1,roundi(int(plan.batch)*pressure))
	var serial := int(memory.serial)
	var offset := 0
	if feeding:
		if pressure != memory.feed.pressure:
			memory.erase("feed")
			return
		batch = memory.feed.left
		serial = memory.feed.serial
		offset = memory.feed.offset
	else:
		memory.next = float(plan.interval)/sqrt(pressure)
	memory.erase("feed")
	var count := mini(batch,room)
	if count <= 0:
		return
	var lane := _lanes(player_at)
	var take := lane.burst_size(count)
	if take < count:
		memory.feed = {"left":count-take, "offset":offset+take, "wait":FEED_GAP, "serial":serial, "pressure":pressure}
	if not feeding:
		memory.serial += 1
	var group: Dictionary = _groups[_pulse_ids[key]]
	var roller := RandomNumberGenerator.new()
	roller.seed = hash([_seed,key,serial,batch,"lanes"])
	var points := _pulse_positions(group.rect,player_at,take,roller,lane)
	# Terrain rejection and delayed batches must not reroll the enemy mix.
	roller.seed = hash([_seed,key,serial,"ambience"])
	for skip in offset:
		roller.randf()
	for i in points.size():
		var row = field.enemy_config.pick_row(field.level,roller.randf())
		if row==null:
			continue
		var entry := _spawn(group,points[i],int(row.kind),false,true,offset+i)
		if not entry.is_empty():
			memory.spawned+=1
	if points.is_empty() and not feeding:
		memory.next=minf(float(memory.next),1.65)

func _pulse_positions(rect: Rect2, hero: Vector2, count: int, roller: RandomNumberGenerator, lane: LANES = null) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	var heading := roller.randf()*TAU
	var inset := rect.grow(-26.0)
	# One immutable floor mask per pulse. Disjoint/seam legs retain the
	# World Field query rather than assuming the neighboring chunk is ready.
	var floor_mask := _pulse_floor(hero)
	var nearby: Array[Vector2] = []
	for entry: Dictionary in field.enemies:
		var mob: Node2D = entry.get("body")
		if is_instance_valid(mob) and mob.position.distance_squared_to(hero)<600.0*600.0:
			nearby.append(mob.position)
	var attempt := 0
	for chance in count*15+20:
		var p: Vector2
		if lane:
			p = lane.candidate(roller,positions.size() + int(attempt > 12),attempt)
			attempt += 1
			if not lane.allowed(p):
				continue
		else:
			var bearing := heading+roller.randf_range(-.72,.72)+((chance%2)*1.85) if chance<count*6 else roller.randf()*TAU
			p = hero+Vector2.from_angle(bearing)*roller.randf_range(224.0,414.0)
		if not inset.has_point(p) or not _valid_position(p,hero,positions):
			continue
		if nearby.any(func(other: Vector2) -> bool: return p.distance_squared_to(other)<36.0*36.0):
			continue
		if not _reachable_pulse(hero,p,floor_mask):
			continue
		positions.append(p)
		attempt = 0
		if positions.size()>=count:
			break
	return positions

func _pulse_floor(hero: Vector2) -> Dictionary:
	var spaces: Variant = field.get("_chunk_space")
	if not spaces is Dictionary:
		return {}
	var mask: RefCounted = spaces.get(field.chunk_at(hero))
	if mask == null:
		return {}
	return {"cells":mask.cells, "dims":mask.dims, "cell":mask.cell, "origin":mask.origin}


func _reachable_pulse(hero: Vector2, point: Vector2, floor_mask: Dictionary = {}) -> bool:
	# A short checked bend is sufficient around a fence; do not spawn waves
	# behind an inaccessible island or on the other side of a river bank.
	if _pulse_leg_clear(hero, point, floor_mask):
		return true
	var n := hero.direction_to(point).orthogonal()
	for side in [-1.0,1.0]:
		var elbow := hero.lerp(point,.47)+n*float(side)*PULSE_ROUTE_ELBOW
		if _pulse_leg_clear(hero, elbow, floor_mask) and _pulse_leg_clear(elbow, point, floor_mask):
			return true
	return false


func _pulse_leg_clear(a: Vector2, b: Vector2, floor_mask: Dictionary) -> bool:
	if floor_mask.is_empty() or not a.is_finite() or not b.is_finite():
		return field._clip_line(a,b,PULSE_ROUTE_RADIUS).is_equal_approx(b)
	var origin: Vector2 = floor_mask.origin
	var dims: Vector2i = floor_mask.dims
	var cell: float = floor_mask.cell
	var limit := origin + Vector2(dims) * cell
	var low := a.min(b) - Vector2.ONE * PULSE_ROUTE_RADIUS
	var high := a.max(b) + Vector2.ONE * PULSE_ROUTE_RADIUS
	# The exact legacy clip uses all loaded masks on a cross-chunk leg.
	if low.x < origin.x or low.y < origin.y or high.x >= limit.x or high.y >= limit.y:
		return field._clip_line(a,b,PULSE_ROUTE_RADIUS).is_equal_approx(b)
	var cells: PackedByteArray = floor_mask.cells
	var w := dims.x
	var steps := maxi(1, ceili(a.distance_to(b) / PULSE_ROUTE_STEP))
	var last_index := -1
	var neighborhood_open := false
	var reachable := a
	for i in range(1, steps + 1):
		var at := a.lerp(b, float(i) / float(steps))
		var tile := Vector2i(((at - origin) / cell).floor())
		var index := tile.y * w + tile.x
		if index != last_index:
			last_index = index
			if cells[index] == 0:
				return reachable.is_equal_approx(b)
			# Radius is smaller than one tile. If all adjacent cells are
			# clear, the eight legacy radius checks cannot hit any solid.
			neighborhood_open = cell >= PULSE_ROUTE_RADIUS and tile.x > 0 and tile.y > 0 \
				and tile.x + 1 < dims.x and tile.y + 1 < dims.y \
				and (cells[index - w - 1] & cells[index - w] & cells[index - w + 1] \
					& cells[index - 1] & cells[index + 1] \
					& cells[index + w - 1] & cells[index + w] & cells[index + w + 1]) != 0
		if not neighborhood_open:
			for probe: Vector2 in _pulse_probe_offsets:
				var p := Vector2i((((at + probe) - origin) / cell).floor())
				if cells[p.y * w + p.x] == 0:
					return reachable.is_equal_approx(b)
		reachable = at
	return reachable.is_equal_approx(b)

func _recipe(group: Dictionary) -> Array[int]:
	var out := super._recipe(group)
	if not group.elite and group.has("wilds_key"):
		var coefficient := float(local_pressure(group.wilds_key,field.level).freshness)
		out.resize(maxi(2,roundi(float(out.size())*lerpf(.30,1.0,coefficient))))
	return out

func add_chunk(key: Vector2i, chunk: Dictionary, gate: Dictionary) -> void:
	_detached_groups.erase(key)
	if _chunk_groups.has(key):
		return
	var ids: Array[String] = []
	var spots: Array = chunk.get("combat_sites", [])
	for i in spots.size():
		var mark: Variant = spots[i]
		var at: Vector2 = mark if mark is Vector2 else mark.get("position", mark.get("center",Vector2.INF))
		if not at.is_finite() or not field.lab_can_walk(at,28.0):
			continue
		if not gate.is_empty() and at.distance_to(gate.position) < 270.0:
			continue
		if key == Vector2i.ZERO and at.distance_to(field.spawn_position) < 155.0:
			continue
		var id := "%s:%s:pack:%d" % [key.x,key.y,i]
		var profile: String = String(mark.get("profile",chunk.biome)) if mark is Dictionary else String(chunk.biome)
		var width := 480.0 if profile not in ["pass","corridor","choke"] else 340.0
		var is_elite: bool = bool(mark.get("elite",false)) if chunk.get("major_event",false) and mark is Dictionary else (i==3 and posmod(hash([key,_seed]),3)!=0)
		_register(id, "bulwark" if is_elite else profile, Rect2(at-Vector2.ONE*width*.5,Vector2.ONE*width),at,is_elite,false)
		ids.append(id)
		_groups[id]["wilds_key"]=key
	var pulse := "%d:%d:ambient" % [key.x,key.y]
	var bounds: Rect2 = chunk.bounds
	_register(pulse,"wilds_ambient",bounds,bounds.get_center(),false,false)
	_groups[pulse].state="cleared" # Not an authored spot: only _pulse may populate it.
	_groups[pulse].wilds_key = key
	_pulse_ids[key]=pulse
	ids.append(pulse)
	_chunk_groups[key] = ids
	if _dormant.has(key):
		for id: String in _dormant[key]:
			if _groups.has(id):
				_groups[id].merge(_dormant[key][id], true)
		_dormant.erase(key)

func retire_chunk(key: Vector2i) -> void:
	if not _chunk_groups.has(key):
		return
	_reap_owned()
	if _has_live_home_members(key):
		_detached_groups[key] = true
		return
	_release_chunk_groups(key)


func _release_chunk_groups(key: Vector2i) -> void:
	_detached_groups.erase(key)
	var ids: Array = _chunk_groups.get(key, [])
	var pulse: String = _pulse_ids.get(key,"")
	var saved := {}
	for id: String in ids:
		var group: Dictionary = _groups.get(id, {})
		if id != pulse and not group.is_empty() and (group.state != "idle" or group.wave != 0):
			var state: String = group.state
			if state == "warning":
				state = "idle" if group.wave == 0 else "rest"
			saved[id] = {"state":state, "wave":group.wave, "remaining":group.remaining, "alive":group.alive,
				"level":group.level, "recipe":group.recipe.duplicate()}
		_groups.erase(id)
		elite_states.erase(id)
	if not saved.is_empty():
		_dormant[key] = saved
	_pulse_ids.erase(key)
	_chunk_groups.erase(key)

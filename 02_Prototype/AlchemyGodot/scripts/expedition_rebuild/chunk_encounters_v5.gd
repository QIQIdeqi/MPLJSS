extends "res://scripts/expedition_lab/encounters.gd"
## Geography is stable, combat remains the project's existing pack/XP system.
const WILDS_PRESSURE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const LANES := preload("res://scripts/expedition_rebuild/spawn_lanes_v5.gd")
const FRONTIER := preload("res://scripts/expedition_rebuild/frontier_route_v5.gd")
const FLOW := preload("res://scripts/expedition_rebuild/route_flow_v5.gd")
const PURSUIT_SITES := preload("res://scripts/expedition_rebuild/pursuit_sites_v5.gd")
const PURSUIT := preload("res://scripts/expedition_rebuild/pursuit_clock_v5.gd")
const FEED_GAP := 0.31
const ARRIVAL_WAIT := 0.70
const WILDS_LIVE_CAP := 54
const ENTRY_LIMIT := 8.0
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
var flow := FLOW.new()
var frontier := FRONTIER.new()
var _heading_time := 0.0

func setup(source: Node, map: Dictionary) -> void:
	super.setup(source,map)
	flow = FLOW.new()
	frontier = FRONTIER.new()
	_heading_time = -10.0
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
	var visible := _cull_outside_view(key)
	var pos: Vector2 = field.player.position
	if not _travel_anchor.is_finite() or _travel_anchor.distance_squared_to(pos) > 320.0 ** 2:
		_heading = Vector2.ZERO
		_travel_anchor = pos
	elif _travel_anchor.distance_squared_to(pos) >= 24.0 ** 2:
		_heading = _travel_anchor.direction_to(pos)
		_heading_time = _combat_clock
		_travel_anchor = pos
	if field.route_flow_enabled:
		_advance_route(key, pos, delta, visible)
	else:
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


func _cull_outside_view(key: Vector2i) -> int:
	# Use the same camera projection for replacements and retirement. Only
	# NEW arrivals can cross the outside band toward us. No return-to-home AI.
	var visible := 0
	var sight := PURSUIT_SITES.Sight.new(field)
	if field.enemies.size() >= 48:
		sight.prepare_center(field.player.position)
	for entry: Dictionary in field.enemies.duplicate():
		var body = entry.get("body")
		if entry.get("boss", false) or not is_instance_valid(body) or not body is ENEMY or entry.hp <= 0:
			continue
		if entry.has("pursuit_until") and (_member_home(entry) != key or flow.in_event):
			body.pursuing = false
			entry.pursuit_until = -1.0
			entry.erase("wilds_enter_by")
		if sight.contains(body.position):
			visible += 1
			entry.erase("wilds_enter_by")
			if entry.has("world_event"):
				entry.event_seen = true
			continue
		if float(entry.get("wilds_enter_by", -1.0)) > _combat_clock:
			continue
		if entry.has("world_event"):
			# An unvisited squad and a raid on a fixed objective have their
			# own targets. Never turn walking away into an event victory.
			if not entry.get("event_seen",false):
				continue
			if entry.event_role == "raider" and not sight.contains(entry.event_anchor):
				continue
			if entry.event_role != "escort":
				if not _replace_event_target(entry,key):
					continue
				visible += 1
		_retire_member(entry)
		defeat(entry) # Only bookkeeping in the encounter, never combat rewards.
	for old: Vector2i in _detached_groups.keys():
		if not _has_live_home_members(old):
			_release_chunk_groups(old)
	return visible


func _replace_event_target(entry: Dictionary, key: Vector2i) -> bool:
	if not field.world_events or not field.chunks.has(key) or _combat_clock < entry.get("entry_retry",0.0):
		return false
	entry.entry_retry = _combat_clock + .25
	var hero: Vector2 = field.player.position
	var roller := RandomNumberGenerator.new()
	roller.seed = hash([_seed,entry.world_event,entry.event_sector,entry.body.position,_combat_clock])
	var points := _pulse_positions(field.chunks[key].bounds,hero,1,roller,_lanes(hero),Vector2.ZERO,true)
	if points.is_empty():
		return false
	var at: Vector2 = points[0]
	if entry.has("event_foot_radius") and not field.lab_can_walk(at,entry.event_foot_radius):
		return false
	return field.world_events.reissue_target(entry,at)


func keep_combat_tiles(keys: Array[Vector2i]) -> void:
	# A combatant can only retain an already mounted tile. When the view
	# covers all mounted tiles there is nothing for the crowd to add.
	var covered := true
	for key: Vector2i in field.chunks:
		if key not in keys:
			covered = false
			break
	if covered:
		return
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
	field.retire_enemy(entry)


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
	if field.route_flow_enabled and group.state != "warning" and not flow.allow_pack():
		return false
	return (not group.has("wilds_key") or group.wilds_key == field.chunk_at(at)) and super._nearby(group, at)


func _arm(group: Dictionary, at: Vector2) -> bool:
	# Keep an existing warning, but do not re-arm it if its spot becomes illegal.
	if field.route_flow_enabled and not flow.allow_pack():
		group.state = "idle" if group.wave == 0 else "rest"
		group.points.clear()
		return false
	var armed := super._arm(group, at)
	if armed and field.route_flow_enabled:
		flow.discover(group.id)
	return armed


func _spawn(group: Dictionary, at: Vector2, kind: int, elite: bool, arrival: bool, slot: int) -> Dictionary:
	var entry := super._spawn(group, at, kind, elite, arrival, slot)
	if not entry.is_empty():
		entry.wilds_home_chunk = group.get("wilds_key", field.chunk_at(at))
		entry.wilds_spawn_anchor = at
		if not PURSUIT_SITES.on_screen(field, at):
			entry.wilds_enter_by = _combat_clock + ENTRY_LIMIT
		if elite and field.route_flow_enabled and not String(group.id).ends_with(":ambient"):
			flow.sweep.apply_elite_at_birth(entry)
	return entry


func local_pressure(key: Vector2i, level: int) -> Dictionary:
	return WILDS_PRESSURE.ambient(level,float(_residence.get(key,{}).get("age",0.0)))

func _lanes(hero: Vector2) -> LANES:
	var key: Vector2i = field.chunk_at(hero)
	var lane := LANES.new()
	lane.setup(field.chunks[key], field._chunk_space[key], hero, _heading)
	for mark: Dictionary in field.seen_bosses.values():
		lane.reserved.append(mark.position)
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

func _pack_load() -> int:
	if not field.route_flow_enabled:
		return super._pack_load()
	if flow.intro_kills >= 0:
		# Camps share the tutorial budget, including monsters still walking in.
		return maxi(0, MAX_LIVE - (flow.population_target() - owned_enemies.size()))
	# A full camera should not block authored camps, especially their elite.
	var authored := 0
	for entry in owned_enemies:
		if not entry.has("ambient_batch") and not entry.has("pursuit_until"):
			authored += 1
	return maxi(authored, MAX_LIVE - (WILDS_LIVE_CAP - owned_enemies.size()))


func _spawn_wave(group: Dictionary, point_of_view: Vector2) -> bool:
	# A warning may have started before a nearby event took over.
	if flow.intro_kills >= 0 and (flow.in_event or flow.charging):
		return false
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
	var member := _spawn(group, points[0], ENEMY.Kind.SKELETON, true, true, 0)
	if field.route_flow_enabled and not member.is_empty():
		flow.timed_elite()
	return member

func _visit(key: Vector2i, delta: float) -> Dictionary:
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
	return memory


# Saved trips without an outdoor pacing version keep the old, per-chunk clock.
func _pulse(key: Vector2i, delta: float) -> void:
	if not _pulse_ids.has(key):
		return
	var memory := _visit(key, delta)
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
	_emit_pulse(key, memory, plan, feeding, pressure)


func _advance_route(key: Vector2i, hero: Vector2, delta: float, visible: int) -> void:
	if not _pulse_ids.has(key):
		return
	var memory := _visit(key, delta)
	var rt = field.world_events
	if rt and rt.state == rt.State.ACTIVE:
		flow.begin_event()
	elif flow.in_event:
		# A discarded encounter (e.g. a forced retreat) cannot leave the
		# surface suspended. Successful finishes are reported by events_v5.
		flow.finish_event(false)
	elif rt and rt.state == rt.State.OFFERED and hero.distance_squared_to(rt.center) <= rt.USE_RADIUS ** 2:
		flow.discover(rt.talent_site_key())
	flow.travel(hero, field)
	flow.enter(key, int(field.terrain_level_for(key)) - int(field.level))
	_observe_gathering(hero)
	flow.charging = field.field_events != null and field.field_events.charging
	var low_hp: bool = field.hp < field.max_health() * .30
	var nearby := 0
	for entry: Dictionary in owned_enemies:
		if not entry.get("elite", false) and not entry.has("spawn_grace_left") \
				and is_instance_valid(entry.get("body")) and hero.distance_squared_to(entry.body.position) <= 180.0 ** 2:
			nearby += 1
	flow.step(delta, nearby)
	flow.advance_ground(delta)
	var paused := flow.blocked() or flow.watching_mine or flow.landing_left > FLOW.EPS
	var stressed := low_hp or flow.recent_injuries()
	flow.sweep.pause_sampling(stressed or paused)
	var unsafe := flow.recent_injuries() or (low_hp and nearby >= 4)
	# One rear wave per chunk for this expedition, even after a return.
	# Keep the underlying clock running through a change of home.
	var hold_rear: bool = paused or field.portal_ready or not field.seen_bosses.is_empty() or flow.pursued_chunks.has(key)
	if flow.intro_kills < 0 and flow.pursuit.step(key, delta, hold_rear, flow.phase, unsafe):
		if _launch_pursuit(key):
			flow.pursuit.launched()
			flow.pursued_chunks[key] = true
	# Pursuers arrive in addition to the regular population. As they enter
	# the view, they count toward the same target until the surplus dies off.
	if flow.intro_kills >= 0 or flow.local_target() < FLOW.PEAK:
		# Count off-screen arrivals and reserve slots for pending camp warnings.
		visible = maxi(visible, owned_enemies.size()) + warning_points.size()
	var plan := flow.refill_plan(visible, low_hp, nearby)
	if not plan.is_empty():
		var before := owned_enemies.size()
		_emit_pulse(key, memory, plan, false, 1.0)
		if owned_enemies.size() == before:
			flow.defer_blocked_refill()


func _launch_pursuit(key: Vector2i) -> bool:
	if owned_enemies.size() + PURSUIT.COUNT > WILDS_LIVE_CAP - 2:
		return false
	var occupied: Array[Vector2] = []
	for enemy: Dictionary in field.enemies:
		if is_instance_valid(enemy.get("body")):
			occupied.append(enemy.body.position)
	var site := PURSUIT_SITES.new().choose(field, key, occupied)
	if site.is_empty():
		return false
	# Start together, outside the camera. No stagger, grace freeze or delayed
	# reinforcements. Both melee species still have to telegraph each strike.
	var group: Dictionary = _groups[_pulse_ids[key]]
	var started: Array[Dictionary] = []
	flow.spawning_pursuit = true
	for i in PURSUIT.COUNT:
		var kind := ENEMY.Kind.BAT if i % 3 == 1 else ENEMY.Kind.SKELETON
		var member := _spawn(group, site.points[i], kind, false, false, i)
		if member.is_empty():
			break
		member.pursuit_until = _combat_clock + ENTRY_LIMIT
		started.append(member)
	flow.spawning_pursuit = false
	if started.size() != PURSUIT.COUNT:
		for member in started:
			_hibernate_member(member)
		return false
	return true


func _observe_gathering(hero: Vector2) -> void:
	flow.watching_mine = false
	var gathering = field.quality_gathering
	if gathering == null or flow.in_event:
		return
	for i in mini(gathering.sites.size(), gathering.material_ids.size()):
		var site: Dictionary = gathering.sites[i]
		if not site.has("position") or site.get("harvested",false):
			continue
		var gap := hero.distance_squared_to(site.position)
		if i == 1 and gathering.first_trip and gap <= gathering.WATCH_RADIUS ** 2:
			flow.watching_mine = not gathering._clear_vein()
		if gathering.material_ids[i] == gathering.target and gap <= gathering.REACH ** 2:
			flow.discover("tracked:%d" % i)


func _route_flank(key: Vector2i, hero: Vector2) -> Vector2:
	var rt = field.world_events
	if not rt or flow.watching_mine or field.portal_ready:
		return Vector2.ZERO
	if field.boss_gate_progress and field.boss_gate_progress.completed.has(key):
		return Vector2.ZERO
	for site: Dictionary in rt._chunks.get(key, []):
		if not site.has("route_exit") or not site.get("resolved",false) or int(site.get("kind",-1)) < 0 or rt._spent.has(site.id):
			continue
		var ahead: Vector2 = site.position - hero
		if ahead.length_squared() < 320.0 ** 2 or ahead.length_squared() > 760.0 ** 2:
			continue
		if field.terrain_level_for(key + Vector2i(site.route_dir)) - field.level >= 2:
			continue
		var axis := ahead.normalized()
		if _combat_clock - _heading_time <= .8 and absf(axis.dot(_heading)) > .6:
			continue
		if _pulse_leg_clear(hero, site.position, _pulse_floor(hero)):
			return axis
	return Vector2.ZERO


func _flank_pair(hero: Vector2, axis: Vector2, inset: Rect2, lane: LANES, count: int,
		nearby: Array[Vector2], mask: Dictionary) -> Array[Vector2]:
	var chosen: Array[Vector2] = []
	for depth in [238.0, 304.0, 366.0]:
		if chosen.size() + 2 > mini(4, count >> 1):
			break
		var pair: Array[Vector2] = []
		for side in [-1.0, 1.0]:
			var at: Vector2 = hero + axis * depth + axis.orthogonal() * side * 94.0
			if not inset.has_point(at) or not lane.allowed(at) or not _valid_position(at, hero, chosen):
				break
			if nearby.any(func(other: Vector2) -> bool: return at.distance_squared_to(other) < SPACING ** 2):
				break
			if not _pulse_leg_clear(hero, at, mask):
				break
			pair.append(at)
		if pair.size() == 2:
			chosen.append_array(pair)
	return chosen


func _emit_pulse(key: Vector2i, memory: Dictionary, plan: Dictionary, feeding: bool, pressure: float) -> void:
	var index := int(plan.get("index", -1))
	var player_at: Vector2 = field.player.position
	var room := WILDS_LIVE_CAP - owned_enemies.size() - 2
	if index < 0:
		# Only old saves use the resident pack limit and pending narrow feeds.
		var local_count := 0
		for entry: Dictionary in owned_enemies:
			var body: Node2D = entry.get("body")
			if is_instance_valid(body) and (field.chunk_at(body.position)==key or player_at.distance_squared_to(body.position)<410.0*410.0):
				local_count += 1
		room = mini(room, roundi(int(plan.cap)*pressure)-local_count)
	var batch := int(plan.batch) if index >= 0 else maxi(1,roundi(int(plan.batch)*pressure))
	var serial := int(memory.serial)
	var offset := 0
	if feeding:
		if pressure != memory.feed.pressure:
			memory.erase("feed")
			return
		batch = memory.feed.left
		serial = memory.feed.serial
		offset = memory.feed.offset
	elif index < 0:
		memory.next = float(plan.interval)/sqrt(pressure)
	memory.erase("feed")
	var count := mini(batch,room)
	if count <= 0:
		return
	var lane := _lanes(player_at)
	var take := lane.burst_size(count)
	if index < 0 and take < count:
		memory.feed = {"left":count-take, "offset":offset+take, "wait":FEED_GAP, "serial":serial, "pressure":pressure}
	if not feeding:
		memory.serial += 1
	var group: Dictionary = _groups[_pulse_ids[key]]
	var roller := RandomNumberGenerator.new()
	roller.seed = hash([_seed,key,serial,batch,"lanes"])
	var flank := Vector2.ZERO
	var share := 0.0
	var across: LANES
	if index >= 0 and not flow.guide_active() and not flow.watching_mine:
		frontier.update(field, key, player_at, _heading)
		share = flow.forward_share()
		if frontier.gate.is_finite():
			share = maxf(share, .8)
			if frontier.axis.is_zero_approx() or frontier.gate.distance_squared_to(player_at) < FRONTIER.GATE_BUFFER ** 2:
				return
		if frontier.axis.is_zero_approx():
			# Never guess a path through a wall while waiting for navigation.
			if share >= 1.0:
				return
			share = 0.0
		else:
			if not lane.narrow and share > 0.0:
				lane.axis = lane.axis.slerp(frontier.axis, share)
			across = _forward_neighbor(key, player_at)
	if share == 0.0 and index >= 2 and not feeding and count >= 4 and not flow.flank_used and not lane.narrow:
		flank = _route_flank(key, player_at)
	var points := _pulse_positions(group.rect,player_at,take,roller,lane,flank,index >= 0,share,across)
	# Terrain rejection and delayed batches must not reroll the enemy mix.
	roller.seed = hash([_seed,key,serial,"ambience"])
	for skip in offset:
		roller.randf()
	for i in points.size():
		var row = field.enemy_config.pick_row(field.level,roller.randf())
		if row==null:
			continue
		flow.spawn_batch = index
		var home: Vector2i = field.chunk_at(points[i])
		var owner: Dictionary = group if home == key else _groups[_pulse_ids[home]]
		var entry := _spawn(owner,points[i],int(row.kind),false,true,offset+i)
		flow.spawn_batch = -1
		if not entry.is_empty():
			memory.spawned+=1
	if index < 0 and points.is_empty() and not feeding:
		memory.next=minf(float(memory.next),1.65)

# Share the same slots across a live, traversable seam. No new terrain,
# remote actors, or stronger next-ring mobs imported into the landing zone.
func _forward_neighbor(key: Vector2i, hero: Vector2) -> LANES:
	var next := frontier.next_key
	if next == key or not _pulse_ids.has(next) or not field.chunks.has(next):
		return null
	if field.terrain_level_for(next) - field.level >= 2:
		return null
	if not frontier.gate.is_finite() and flow.has_visited(next):
		return null
	var neighbor: Dictionary = field.chunks[next]
	if not neighbor.bounds.grow(390.0).has_point(hero):
		return null
	var lane := LANES.new()
	lane.setup(neighbor, field._chunk_space[next], hero, frontier.axis)
	lane.axis = frontier.axis
	return lane


func _pulse_positions(rect: Rect2, hero: Vector2, count: int, roller: RandomNumberGenerator, lane: LANES = null,
		flank := Vector2.ZERO, prefer_visible := false, share := 0.0, across: LANES = null) -> Array[Vector2]:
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
	if lane != null and not flank.is_zero_approx():
		positions = _flank_pair(hero, flank, inset, lane, count, nearby, floor_mask)
		flow.flank_used = not positions.is_empty()
	var attempt := 0
	var sight := PURSUIT_SITES.Sight.new(field, -12.0)
	var tries := count*15+20
	for chance in tries:
		var p: Vector2
		# Knockback against a wall can leave every forward candidate blocked.
		# Sample other shoulders, keeping the walking line and event pads clear.
		var fallback := prefer_visible and chance >= tries / 3.0
		if across and not fallback and chance % 3 != 2:
			# Forward shoulders only. A cross-chunk chase has no pathfinder,
			# so it needs a clear straight line all the way to the player.
			var side := -1.0 if chance % 2 else 1.0
			p = hero + across.axis * roller.randf_range(226.0, 402.0) + across.axis.orthogonal() * side * roller.randf_range(58.0, 156.0)
			if not across.allowed(p) or not sight.contains(p):
				continue
			if p.distance_squared_to(frontier.gate) < FRONTIER.GATE_BUFFER ** 2 or not _valid_position(p,hero,positions):
				continue
			if not field._clip_line(p,hero,PULSE_ROUTE_RADIUS).is_equal_approx(hero):
				continue
			positions.append(p)
			if positions.size() >= count:
				break
			continue
		if fallback:
			p = hero + Vector2.from_angle(heading + chance * 2.399963) * roller.randf_range(224.0, 414.0)
			if not lane.allowed(p, true):
				continue
		elif lane:
			p = lane.candidate(roller,positions.size() + int(attempt > 12),attempt)
			attempt += 1
			if not lane.allowed(p):
				continue
		else:
			var bearing := heading+roller.randf_range(-.72,.72)+((chance%2)*1.85) if chance<count*6 else roller.randf()*TAU
			p = hero+Vector2.from_angle(bearing)*roller.randf_range(224.0,414.0)
		if prefer_visible and not sight.contains(p):
			# At high zoom the long axis of the fan may leave the view.
			# Try a nearer rank on the same side without encroaching on the
			# 224 px reaction gap. Revalidate the new point against the lane.
			p = hero + hero.direction_to(p) * roller.randf_range(224.0, 266.0)
			if not lane.allowed(p, fallback) or not sight.contains(p):
				continue
		if share > 0.0:
			# No fallback behind the player when a shoulder is obstructed.
			var heading_dot := hero.direction_to(p).dot(frontier.axis)
			if heading_dot < lerpf(-1.0,.35,share) or p.distance_squared_to(frontier.gate) < FRONTIER.GATE_BUFFER ** 2:
				continue
			if absf((p - hero).cross(frontier.axis)) < 52.0 * share:
				continue
		if not inset.has_point(p) or not _valid_position(p,hero,positions):
			continue
		if nearby.any(func(other: Vector2) -> bool: return p.distance_squared_to(other)<36.0*36.0):
			continue
		if not _reachable_pulse(hero,p,floor_mask) and not (fallback and _short_detour(hero,p,lane)):
			continue
		positions.append(p)
		attempt = 0
		if positions.size()>=count:
			break
	return positions

func _short_detour(hero: Vector2, point: Vector2, lane: LANES) -> bool:
	# Use the already-built chase grid for corners requiring multiple turns.
	# Never create a grid or request a chunk from the refill loop.
	var routes: Dictionary = field._chunk_nav.get(field.chunk_at(hero), {})
	var finder: AStarGrid2D = routes.get(8.0)
	if finder == null:
		return false
	var space := lane.space
	var path := finder.get_id_path(space.point_cell(point), space.point_cell(hero))
	return not path.is_empty() and (path.size()-1)*space.cell <= hero.distance_to(point)*2.0 + 96.0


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

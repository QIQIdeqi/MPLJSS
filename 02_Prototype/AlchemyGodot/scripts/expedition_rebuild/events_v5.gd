extends "res://scripts/world_events/runtime.gd"
## A chunk supplies permanent event opportunities. Proximity changes presentation,
## never the opportunity's coordinate, type or consumed state.

const WILDS_PRESSURE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const EVENT_ELITE := preload("res://scripts/expedition_rebuild/event_elite_v5.gd")
const WILDS_EVENT_INK := preload("res://scripts/expedition_rebuild/event_enemy_ink_v5.gd")
const BIG_SPACE := preload("res://scripts/expedition_rebuild/major_territory_v5.gd")
const REVEAL_RANGE := 830.0
const KEEP_RANGE := 950.0
const EDGE_BUFFER := 108.0
const STREAMED_ACTIVITY_RANGE := 860.0
const MAJOR_ACTIVITY_MARGIN := 345.0
const OTHER_EVENT_HANDOFF := 94.0
const WILDS_SHIELD_MULTIPLIER := 2.0
const OUTER_SPAWN_LIMIT := 500.0
const OUTER_SPAWN_SHOULDER := 104.0
const SUPPORT_PAD_CLEARANCE := 14.0
const SECTOR_LEASH := 318.0
# These spans apply only to terrain-owned encounters. Ordinary sites and
# legacy maps keep all previously verified timers.
const MAJOR_LIMITS := {
	C.Kind.SECTORS: Vector2(115.0,185.0),
	C.Kind.EMPOWERED: Vector2(90.0,155.0),
}
const MIN_SITE_RADIUS := 110.0
const PRIME := 0x4576456e
const PROFILE_KINDS := {
	"open": [C.Kind.WAVES, C.Kind.RECOVER, C.Kind.DEFEND],
	"grove": [C.Kind.DEFEND, C.Kind.RECOVER, C.Kind.WAVES],
	"ford": [C.Kind.DEFEND, C.Kind.WAVES],
	"defense": [C.Kind.DEFEND, C.Kind.WAVES, C.Kind.RECOVER],
	"ruins": [C.Kind.INTERACT, C.Kind.ALTARS, C.Kind.DEFEND],
	"altar": [C.Kind.ALTARS, C.Kind.INTERACT],
	"sectors": [C.Kind.SECTORS],
	"yard": [C.Kind.SECTORS, C.Kind.WAVES, C.Kind.RECOVER],
	"ambush": [C.Kind.RECOVER, C.Kind.WAVES],
}

var _chunks: Dictionary = {}
var _spent: Dictionary = {}
var _known: Dictionary = {}
var _current: Dictionary = {}
var _visible_sites: Array[Dictionary] = []
var _suspended := false
var _support_armed: Array[bool] = []
var _opening_patrol_placed := false


func set_chunk_sites(key: Vector2i, specs: Array) -> void:
	var sites: Array[Dictionary] = []
	var ids := {}
	for input in specs:
		if not input is Dictionary:
			continue
		var at: Variant = input.get("position", Vector2.INF)
		var local_id := String(input.get("id", ""))
		var radius := float(input.get("radius", 220.0))
		if not at is Vector2 or not at.is_finite() or local_id.is_empty() or ids.has(local_id) or radius < MIN_SITE_RADIUS:
			continue
		ids[local_id] = true
		var token := "%d:%d/%s" % [key.x, key.y, local_id]
		var supplied: Variant = input.get("kind", -1)
		var datum := {"id":token, "chunk":key, "position":at, "radius":radius,
			"profile":String(input.get("profile","open")).to_lower(),
			"preferred":int(supplied) if supplied is int else -1, "resolved":false,
			"major":bool(input.get("major",false)), "bounds":input.get("bounds",Rect2()),
			"placements":input.get("placements",[]).duplicate(),
			"hub_radius":float(input.get("hub_radius",360.0)), "pad_radius":float(input.get("pad_radius",350.0))}
		var remembered: Dictionary = _known.get(token, {})
		if remembered.get("position", Vector2.INF) == at and remembered.has("kind"):
			datum.kind = remembered.kind
			datum.mechanisms = remembered.get("mechanisms", []).duplicate()
			datum.resolved = true
		sites.append(datum)
	_chunks[key] = sites


func retire_chunk(key: Vector2i) -> void:
	_chunks.erase(key)
	_visible_sites = _visible_sites.filter(func(site: Dictionary) -> bool: return site.chunk != key)
	if _current.is_empty() or _current.chunk != key:
		return
	if state == State.ACTIVE:
		finish(false, "已离开事件范围")
	elif state == State.OFFERED:
		_clear_offer()


func set_suspended(value: bool) -> void:
	if _suspended == value:
		return
	_suspended = value
	if value:
		if state == State.ACTIVE:
			finish(false, "已离开事件范围")
		_clear_offer()
		_visible_sites.clear()


func registered_sites() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sites: Array in _chunks.values():
		for site: Dictionary in sites:
			out.append(site.duplicate(true))
	return out


func markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in _known:
		var entry: Dictionary = _known[id].duplicate()
		entry.state = _spent.get(id, "available")
		if entry.get("major",false):
			entry.label=C.TITLES[int(entry.kind)]+" · 大型"
		out.append(entry)
	return out


func revealed_sites() -> Array[Dictionary]:
	return _visible_sites


func _event_presentation() -> Node2D:
	return WILDS_EVENT_INK.new()

func _pressure_plan() -> Dictionary:
	return WILDS_PRESSURE.event(field.level,_is_major())

func _catalog_level() -> StringName:
	return field.level_id if C.ROSTER.has(field.level_id) else &"greyford_01"


func _event_seed() -> int:
	return int(field.terrain_seed)


func reset_distance(_first: bool) -> void:
	distance_due = 0.0
	walked = 0.0
	retry_seconds = 0.0


func _near_screen(at: Vector2, keep: bool) -> bool:
	var hero: Vector2 = field.player.position
	var limit := KEEP_RANGE if keep else REVEAL_RANGE
	if hero.distance_squared_to(at) > limit * limit:
		return false
	# Headless uses gameplay distances, but display builds use the actual
	# camera projection so zoom and tilt cannot make a new marker pop mid-view.
	if not is_instance_valid(field.hd_view):
		return true
	var projection: Vector2 = field.hd_view.screen_at(at)
	if not projection.is_finite():
		return false
	var camera = field.hd_view.world_view.camera
	if camera.is_position_behind(field.hd_view.world_view.world_at(at)):
		return false
	return field.get_viewport_rect().grow(EDGE_BUFFER + (45.0 if keep else 0.0)).has_point(projection)


func tick(delta: float) -> void:
	if not is_instance_valid(field):
		return
	if is_instance_valid(fountain):
		fountain.advance(delta)
	if _suspended:
		return
	var at: Vector2 = field.player.position
	_sync_visible(at)
	match state:
		State.NONE, State.OFFERED:
			_offer_nearest()
		State.ACTIVE:
			if _is_major():
				var world: Rect2 = _current.bounds
				_advance_attempt(delta, _chunks.has(coord) and world.has_point(at) and BIG_SPACE.clearance(_current,at)<=MAJOR_ACTIVITY_MARGIN and not _at_peripheral_event(at), INF)
			else:
				_advance_attempt(delta, _chunks.has(coord), activity_range())
		State.RESULT:
			result_left -= delta
			if result_left <= 0.0:
				_clear_offer()
				_offer_nearest()



func activity_range() -> float:
	return STREAMED_ACTIVITY_RANGE


func _at_peripheral_event(at: Vector2) -> bool:
	for entry: Dictionary in _chunks.get(coord,[]):
		if not entry.major and not _spent.has(entry.id) and at.distance_to(entry.position) <= OTHER_EVENT_HANDOFF:
			return true
	return false


func _offer_nearest() -> void:
	# Only the nearest available site owns the existing floating F label
	# and direction arrow; atlas markers are independent of this focus.
	if _visible_sites.is_empty():
		_clear_offer()
	elif _current.is_empty() or _visible_sites[0].id != _current.id:
		_select(_visible_sites[0])


func _sync_visible(at: Vector2) -> void:
	_visible_sites.clear()
	var near: Array[Dictionary] = []
	for sites: Array in _chunks.values():
		for site: Dictionary in sites:
			if _spent.has(site.id) or not _near_screen(site.position, site.id == _current.get("id", "")):
				continue
			if not site.resolved:
				_resolve_chunk_profiles(sites)
			if int(site.kind) >= 0:
				near.append(site)
				_known[site.id] = {"id":site.id, "chunk":site.chunk, "position":site.position,
					"kind":site.kind, "mechanisms":site.mechanisms.duplicate(), "major":site.major}
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left := at.distance_squared_to(a.position)
		var right := at.distance_squared_to(b.position)
		return String(a.id) < String(b.id) if is_equal_approx(left, right) else left < right)
	_visible_sites = near


func _select(site: Dictionary) -> void:
	_current = site
	next_instance += 1
	center = site.position
	coord = site.chunk
	kind = int(site.kind)
	rng.seed = hash([_event_seed(), site.id, PRIME])
	discovered = true
	state = State.OFFERED
	interaction.clear()


func _clear_offer() -> void:
	interaction.clear()
	_current = {}
	discovered = false
	state = State.NONE


func _resolve_chunk_profiles(sites: Array) -> void:
	# Assign in authored order, not in the order the camera first reveals
	# each socket. Use each compatible type once before repeating locally.
	var use := {}
	for site: Dictionary in sites:
		if not site.resolved:
			_resolve_profile(site,use)
		var id := int(site.kind)
		if id>=0:
			use[id]=int(use.get(id,0))+1


func _resolve_profile(site: Dictionary, use: Dictionary = {}) -> void:
	site.resolved = true
	site.kind = -1
	site.mechanisms = []
	if not _can_walk(site.position, 24.0):
		return
	if bool(site.major):
		_resolve_major(site)
		return
	var choices: Array = PROFILE_KINDS.get(site.profile, PROFILE_KINDS.open).duplicate()
	var step := posmod(hash([site.id, _event_seed()]), choices.size())
	var order: Array[int] = []
	if site.preferred >= 0 and site.preferred < C.TITLES.size():
		order.append(site.preferred)
	for i in choices.size():
		var k: int = choices[(step+i)%choices.size()]
		if not order.has(k):
			order.append(k)
	# Rank compatible types by local use, then stable seed order. A specified
	# type is still first choice and the fallback remains available.
	var rank := {}
	for i in order.size():
		rank[order[i]]=i
	order.sort_custom(func(a: int,b: int) -> bool:
		if site.preferred in [a,b]:
			return a==site.preferred and b!=site.preferred
		var ca := int(use.get(a,0))
		var cb := int(use.get(b,0))
		return rank[a]<rank[b] if ca==cb else ca<cb)
	if not order.has(C.Kind.WAVES):
		order.append(C.Kind.WAVES)
	for proposal: int in order:
		if proposal == C.Kind.ALTARS and not _can_walk(site.position, EVENT_ELITE.CLEARANCE):
			continue
		var points: Array[Vector2] = []
		if Placement.has_spaced_sites(proposal):
			points = _fixed_mechanisms(site, proposal)
			if points.is_empty():
				continue
		var check_at: Array[Vector2] = [site.position]
		if proposal == C.Kind.SECTORS:
			check_at = points
		var viable := true
		for point: Vector2 in check_at:
			if _find_pack(site, point, _max_initial_pack(proposal), proposal == C.Kind.SECTORS, [], Vector2.INF).is_empty():
				viable = false
				break
		if not viable:
			continue
		site.kind = proposal
		site.mechanisms = points
		return


func _resolve_major(site: Dictionary) -> void:
	var proposal: int = site.preferred
	if not MAJOR_LIMITS.has(proposal) or site.placements.size()!=3:
		return
	# Dedicated layouts never roll a substitute encounter. Both sector waves
	# and all three reserve squads get actual floor validation at top rank.
	var points: Array[Vector2] = []
	for v: Vector2 in site.placements:
		if not _can_walk(v,43.0) or not (site.bounds as Rect2).grow(-80).has_point(v):
			return
		var budget := WILDS_PRESSURE.event(18,true)
		var upper: int = budget.sector if proposal==C.Kind.SECTORS else ceili(float(budget.support)/3.0)
		if _find_pack(site,v,upper,proposal==C.Kind.SECTORS,[],Vector2.INF).is_empty():
			return
		points.append(v)
	site.kind=proposal
	site.mechanisms=points


func _is_major() -> bool:
	return bool(_current.get("major",false))


func mastery_limit() -> float:
	return MAJOR_LIMITS[kind].x if _is_major() and MAJOR_LIMITS.has(kind) else super.mastery_limit()


func active_limit() -> float:
	return MAJOR_LIMITS[kind].y if _is_major() and MAJOR_LIMITS.has(kind) else super.active_limit()


func offer_caption() -> String:
	return "开启大型事件" if _is_major() and state == State.OFFERED else super.offer_caption()


func navigation_target() -> Vector2:
	if state != State.ACTIVE or not _is_major() or kind != C.Kind.SECTORS:
		return center
	var at: Vector2 = field.player.position
	var best := INF
	var nearest := center
	for i in targets.size():
		if done[i]:
			continue
		var d: float = at.distance_squared_to(targets[i])
		if d<best:
			nearest=targets[i]
			best=d
	return nearest


func active_objective_markers() -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	if state != State.ACTIVE or not _is_major():
		return marks
	if kind == C.Kind.SECTORS:
		for i in targets.size():
			if not done[i]:
				marks.append({"position":targets[i],"label":"分区 %d" % [i+1]})
	elif kind == C.Kind.EMPOWERED:
		for i in _support_armed.size():
			if not _support_armed[i] or mobs("support").any(func(e: Dictionary) -> bool: return e.event_sector==i):
				marks.append({"position":_current.mechanisms[i],"label":"援兵 %d" % [i+1]})
	return marks


func support_charge_delay(first: bool) -> float:
	if _is_major() and kind==C.Kind.EMPOWERED:
		return 32.0 if first else 18.0
	return super.support_charge_delay(first)


func spawn_group(site: Vector2, count: int, role: String, sector := -1, hp_scale := 1.0) -> int:
	var placed := super.spawn_group(site,count,role,sector,hp_scale)
	if _is_major() and role=="sector" and placed>0:
		for entry: Dictionary in mobs("sector"):
			if entry.event_sector==sector:
				entry.expedition_area=Rect2(site-Vector2.ONE*SECTOR_LEASH,Vector2.ONE*SECTOR_LEASH*2.0)
	return placed


func _support_damage_per_stack() -> float:
	return EVENT_ELITE.SUPPORT_DAMAGE_PER_STACK


func _is_event_elite(role: String) -> bool:
	return role == "elite" and kind in [C.Kind.ALTARS, C.Kind.EMPOWERED]


func _configure_event_member(entry: Dictionary, row: Resource, member_role: String) -> void:
	var elite := _is_event_elite(member_role)
	var common_hp := 0.0
	if elite:
		var ordinary_event_stats: Dictionary = field.enemy_config.event_stats_for(row, field.level)
		var ordinary_field_stats: Dictionary = field.enemy_config.ordinary_stats_for(row, field.level)
		common_hp = float(ordinary_field_stats.hp) * WILDS_PRESSURE.common_hp_scale(row.kind, field.level, false)
		entry.hp = EVENT_ELITE.health(float(ordinary_event_stats.hp), common_hp, kind == C.Kind.EMPOWERED)
		# Keep the nearest comparator honest: a normal Wilds skeleton at
		# this rank, not the easier campaign or the raw resource numbers.
		var common_attack := float(ordinary_field_stats.damage_multiplier) * WILDS_PRESSURE.ordinary_attack_scale(field.level)
		entry.body.configure_difficulty(common_attack, entry.body.speed_multiplier)
		entry.body.configure_event_elite(EVENT_ELITE.BODY_SCALE, EVENT_ELITE.ATTACK_FACTOR)
		entry.event_foot_radius = entry.body.footprint_radius()
		entry.event_hit_radius = entry.event_foot_radius
	elif field.has_method("wilds_event_hp_multiplier"):
		entry.hp = float(entry.hp) * field.wilds_event_hp_multiplier(entry.body.kind)
	if field.has_method("apply_wilds_event_terrain"):
		var nominal_hp: float = entry.hp
		field.apply_wilds_event_terrain(entry)
		if elite:
			entry.hp = EVENT_ELITE.health_after_terrain(entry.hp, nominal_hp, common_hp)
	entry.max_hp = entry.hp
	entry.event_base_damage = entry.body.damage_multiplier


func _group_spawn_points(site: Vector2, count: int, role: String, occupied: Array[Vector2]) -> Array[Vector2]:
	if not _is_event_elite(role):
		return super._group_spawn_points(site, count, role, occupied)
	if kind == C.Kind.ALTARS and _can_walk(center, EVENT_ELITE.CLEARANCE):
		return super._group_spawn_points(site, count, role, occupied)
	# The fallback also keeps already-discovered altar sites from getting
	# stuck if an older save remembers a center without enough clearance.
	return _find_pack(_current, site, count, false, occupied, field.player.position,
		rng.randf() * TAU, Vector2.ZERO, EVENT_ELITE.CLEARANCE)


func _spawn_leader(role: String, escort_count: int, hp_scale: float) -> bool:
	if not _is_major() or kind!=C.Kind.EMPOWERED:
		return super._spawn_leader(role,escort_count,hp_scale)
	# Three distinct support detachments occupy the approaches; the leader
	# starts from the main court. Segment flags make spawn retries idempotent.
	for i in _support_armed.size():
		if not _support_armed[i]:
			var squad := floori(float(escort_count)/3.0)+int(i<posmod(escort_count,3))
			_support_armed[i]=spawn_group(_current.mechanisms[i],squad,role,i,.76)==squad
	if _support_armed.has(false):
		return false
	escorts_spawned=true
	elite_live=spawn_group(center,1,"elite",-1,hp_scale)==1
	return elite_live


func _event_rewards(mastered: bool) -> Array[String]:
	var payout := super._event_rewards(mastered)
	if _is_major():
		payout.append_array(payout.duplicate())
	return payout


func _max_initial_pack(k: int) -> int:
	var plan := WILDS_PRESSURE.event(18,false)
	match k:
		C.Kind.INTERACT: return plan.mechanism_patrol
		C.Kind.WAVES: return Pressure.wave_size(1,plan)
		C.Kind.SECTORS: return plan.sector
		C.Kind.DEFEND: return plan.raider
		C.Kind.RECOVER: return plan.recovery
		C.Kind.ALTARS: return maxi(plan.altar_sentries,plan.altar_escort)
		C.Kind.EMPOWERED: return plan.support+1
	return 1


func _fixed_mechanisms(site: Dictionary, k: int) -> Array[Vector2]:
	var count := 2 if k == C.Kind.ALTARS else 3
	var cap := 375.0 if k == C.Kind.ALTARS else (328.0 if k == C.Kind.SECTORS else 495.0)
	var bounds := _site_spawn_bounds(site)
	var claims: Array[Dictionary] = []
	if bounds.has_area():
		claims = _spawn_shoulder_claims(site)
	var clear_radius := float(site.radius)
	var free_shoulder := 86.0 if bounds.has_area() and k!=C.Kind.SECTORS else 0.0
	var max_radius := minf(clear_radius + free_shoulder - (108.0 if k==C.Kind.SECTORS else 16.0),cap)
	if max_radius < 122.0:
		return []
	var start := posmod(hash([site.id, _event_seed(), k]), 24)
	# Try the wide layouts first, and reserve actual walkable approaches.
	# A constrained valley may settle for the old footprint, never a point
	# separated by a wall, on a private encounter pad or outside the chunk.
	for shrink: float in [1.0, 0.89, 0.78, 0.67, 0.56]:
		var arm := maxf(122.0,max_radius*shrink)
		for turn in 24:
			var theta := float(start + turn) * TAU / 24.0
			var points: Array[Vector2] = []
			for i in count:
				var at: Vector2 = site.position + Vector2.from_angle(theta+float(i)*TAU/count)*arm
				if bounds.has_area() and not bounds.grow(-32.0).has_point(at):
					break
				if arm>clear_radius-25.0 and bounds.has_area() and not _in_spawn_shoulder(site,at,claims):
					break
				if not _can_walk(at,32.0) or not _lane_clear(site.position,at,16.0):
					break
				points.append(at)
			if points.size()==count:
				return points
	return []


func _mechanic_sites() -> Array[Vector2]:
	var result: Array[Vector2] = []
	result.assign(_current.get("mechanisms", []))
	return result


func start() -> void:
	if state != State.OFFERED or _current.is_empty() or field.player.position.distance_to(center) > USE_RADIUS:
		return
	_opening_patrol_placed = false
	_support_armed.clear()
	if _is_major() and kind==C.Kind.EMPOWERED:
		_support_armed.assign([false,false,false])
	super.start()
	if state == State.ACTIVE:
		_spent[_current.id] = "active"
		_visible_sites = _visible_sites.filter(func(site: Dictionary) -> bool: return site.id != _current.id)
		if kind in [C.Kind.INTERACT, C.Kind.ALTARS]:
			tick_mechanic()


func tick_mechanic() -> void:
	super.tick_mechanic()
	# The mechanism channel, not these patrols, still decides completion.
	# Use the shared committed-pack path so they get the normal marker, AI
	# budget and cleanup. Placement retries do not restart the objectives.
	if state != State.ACTIVE or _opening_patrol_placed or elapsed < spawn_retry_at:
		return
	if kind == C.Kind.INTERACT:
		_opening_patrol_placed = spawn_group(center, pressure_budget.mechanism_patrol, "patrol", -1, 0.76) > 0
	elif kind == C.Kind.ALTARS and not all_finished():
		_opening_patrol_placed = spawn_group(center, pressure_budget.altar_sentries, "sentry", -1, 0.82) > 0


func finish(success: bool, reason := "") -> void:
	if state == State.ACTIVE and not _current.is_empty():
		if success:
			_spent[_current.id] = "completed"
		else:
			_spent.erase(_current.id)
	super.finish(success, reason)


func _on_event_retry() -> void:
	pass # The reusable socket is already registered, or restored with its chunk.


func _on_event_success() -> void:
	pass # V5 exploration, never event completions, places the area's Boss doors.


func _can_walk(at: Vector2, radius: float) -> bool:
	if field.has_method("lab_can_walk"):
		return field.lab_can_walk(at, radius)
	return field.active_map_bounds().grow(-radius).has_point(at)


func _lane_clear(from: Vector2, to: Vector2, radius: float) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / 15.0))
	for i in range(1, steps + 1):
		if not _can_walk(from.lerp(to, float(i) / steps), radius):
			return false
	return true


func _spawn_scan_radius() -> float:
	return OUTER_SPAWN_LIMIT + 32.0


func _defense_damage_scale() -> float:
	# The shared value is a normalized percentage (HUD and 70% mastery).
	# At identical enemy damage, the Wilds target survives twice as long.
	return super._defense_damage_scale() / WILDS_SHIELD_MULTIPLIER


func _recovery_position(at: Vector2) -> Vector2:
	# More distant carriers should still drop at the kill when reachable,
	# not appear to drop nothing and silently move the item to the center.
	var leash := minf(activity_range() - USE_RADIUS, _spawn_scan_radius())
	var bounds := _site_spawn_bounds(_current)
	if at.distance_to(center) <= leash and (not bounds.has_area() or bounds.has_point(at)) \
			and _can_walk(at, 12.0) and _lane_clear(center, at, 12.0):
		return at
	return center


func _site_spawn_bounds(site: Dictionary) -> Rect2:
	if field.has_method("_chunk_bounds") and site.has("chunk"):
		var bounds: Rect2 = field._chunk_bounds(site.chunk)
		return bounds.grow(-18.0)
	return Rect2()


func _spawn_shoulder_claims(site: Dictionary) -> Array[Dictionary]:
	var claims: Array[Dictionary] = []
	var key: Vector2i = site.get("chunk", Vector2i.ZERO)
	for other: Dictionary in _chunks.get(key, []):
		if other.id == site.id:
			continue
		claims.append(other)
	if field.has_method("_chunk_bounds"):
		var gate: Dictionary = field.boss_gates.get(key, {})
		if not gate.is_empty():
			claims.append({"position":gate.position, "radius":100.0})
		var terrain: Dictionary = field.chunks.get(key, {})
		for elite: Dictionary in terrain.get("combat_sites", []):
			claims.append(elite)
	return claims


func _in_spawn_shoulder(site: Dictionary, point: Vector2, claims: Array[Dictionary]) -> bool:
	for other: Dictionary in claims:
		if other.get("major", false):
			if not BIG_SPACE.allows(other, point, 18.0, 40.0):
				return false
		elif point.distance_squared_to(other.position) < (float(other.radius) + 20.0) ** 2:
			return false
	return point.distance_to(site.position) <= OUTER_SPAWN_LIMIT


func _find_pack(site: Dictionary, at: Vector2, count: int, sector: bool, occupied: Array,
		hero: Vector2, spin := 0.0, preferred := Vector2.ZERO, clearance := 14.0) -> Array[Vector2]:
	var major := bool(site.get("major", false))
	var at_center: bool = at.is_equal_approx(site.position)
	var bounds := _site_spawn_bounds(site)
	var legacy_cap := minf(212.0 if sector else 340.0, float(site.radius) - 17.0)
	var legacy_min := minf(145.0 if sector else 220.0, legacy_cap * 0.69)
	var outer_cap := minf(OUTER_SPAWN_LIMIT, float(site.radius) - 17.0 + (OUTER_SPAWN_SHOULDER if bounds.has_area() else 0.0))
	if major:
		var pad_radius: float = site.hub_radius if at_center else site.pad_radius
		outer_cap = minf(300.0 if sector else 350.0, pad_radius - SUPPORT_PAD_CLEARANCE)
	elif sector:
		outer_cap = minf(286.0, outer_cap)
	var outer_min := minf(218.0 if sector else 346.0, outer_cap * 0.74)
	var claims: Array[Dictionary] = []
	if bounds.has_area() and not major:
		claims = _spawn_shoulder_claims(site)
	var result: Array[Vector2] = []
	# Fall back to the old footprint when terrain actually has no outer
	# shoulder. Never shorten the old hero clearance or accept a partial pack.
	for tier in 2:
		var limit := outer_cap if tier == 0 else legacy_cap
		var floor_radius := outer_min if tier == 0 else legacy_min
		var hero_gap := minf(146.0, legacy_cap * 0.69)
		var spacing := clearance + 9.0
		if limit <= 65.0:
			continue
		result.clear()
		for row in 8:
			for j in 28:
				var angle := spin + float(posmod(j * 11, 28)) * TAU / 28.0 + float(row) * 0.126
				var direction := Vector2.from_angle(angle)
				var bias: Vector2 = site.position.direction_to(at) if major and not at_center else preferred
				if not bias.is_zero_approx() and bias.dot(direction) < (0.02 if tier == 0 else (-0.52 if sector else -1.0)):
					continue
				var fraction := float(row) / 7.0 if tier == 0 else float(posmod(row * 5, 8)) / 7.0
				if tier == 0:
					fraction = minf(1.0, fraction + float(posmod(j * 7, 17)) / 145.0)
				var point := at + direction * lerpf(limit, floor_radius, fraction)
				if bounds.has_area() and not bounds.has_point(point):
					continue
				if point.distance_squared_to(site.position) > float(site.radius) ** 2:
					if tier != 0 or not bounds.has_area() or major or not _in_spawn_shoulder(site, point, claims):
						continue
				if tier == 0 and major and BIG_SPACE.clearance(site,point) > 0.0:
					continue
				if hero.is_finite() and hero.distance_squared_to(point) < hero_gap ** 2:
					continue
				if occupied.any(func(other: Vector2) -> bool: return point.distance_squared_to(other) < spacing ** 2) \
						or result.any(func(other: Vector2) -> bool: return point.distance_squared_to(other) < spacing ** 2):
					continue
				if _can_walk(point, clearance) and _lane_clear(at, point, clearance - 2.0):
					result.append(point)
					if result.size() == count:
						return result
	return []


func _spawn_points(site: Vector2, count: int, sector: bool, occupied: Array[Vector2], preferred: Vector2) -> Array[Vector2]:
	return _find_pack(_current, site, count, sector, occupied, field.player.position, rng.randf() * TAU, preferred)


func _reward_landing(origin: Vector2, intended: Vector2, occupied: Array[Vector2]) -> Vector2:
	var delta := intended - origin
	for factor: float in [1.0, 0.82, 0.58, 0.33]:
		for angle: float in [0.0, 0.34, -0.34, 0.72, -0.72, 1.2, -1.2, PI]:
			var p := origin + delta.rotated(angle) * factor
			if not occupied.any(func(other: Vector2) -> bool: return p.distance_squared_to(other) < 17.0 ** 2) 					and _can_walk(p, 11.0) and _lane_clear(origin, p, 9.0):
				return p
	return origin


func checkpoint() -> Dictionary:
	return {"used_predefined_sites": _spent.duplicate(), "known_predefined_sites": _known.duplicate(true),
		"instance": next_instance}


func restore_checkpoint(snapshot: Dictionary) -> void:
	_clear_offer()
	_spent.clear()
	_known.clear()
	var used_saved: Variant = snapshot.get("used_predefined_sites", {})
	for key in used_saved:
		if key is String:
			var outcome: String = used_saved.get(key, "completed") if used_saved is Dictionary else "completed"
			if outcome == "completed":
				_spent[key] = outcome
	var known_saved: Variant = snapshot.get("known_predefined_sites", {})
	if known_saved is Dictionary:
		for key in known_saved:
			var entry: Variant = known_saved[key]
			if key is String and entry is Dictionary and entry.get("position") is Vector2 and entry.get("chunk") is Vector2i:
				_known[key] = entry.duplicate()
	next_instance = maxi(0, int(snapshot.get("instance", 0)))

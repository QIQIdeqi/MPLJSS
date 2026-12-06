extends "res://scripts/world_events/runtime.gd"
## A chunk supplies permanent event opportunities. Proximity changes presentation,
## never the opportunity's coordinate, type or consumed state.

const WILDS_PRESSURE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const WILDS_EVENT_INK := preload("res://scripts/expedition_rebuild/event_enemy_ink_v5.gd")
const BIG_SPACE := preload("res://scripts/expedition_rebuild/major_territory_v5.gd")
const REVEAL_RANGE := 830.0
const KEEP_RANGE := 950.0
const EDGE_BUFFER := 108.0
const STREAMED_ACTIVITY_RANGE := 690.0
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
				_advance_attempt(delta, _chunks.has(coord) and world.has_point(at) and BIG_SPACE.clearance(_current,at)<=295.0, INF)
			else:
				_advance_attempt(delta, _chunks.has(coord), STREAMED_ACTIVITY_RANGE)
		State.RESULT:
			result_left -= delta
			if result_left <= 0.0:
				_clear_offer()
				_offer_nearest()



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
		var points: Array[Vector2] = []
		if Placement.has_spaced_sites(proposal):
			points = _fixed_mechanisms(site, proposal)
			if points.is_empty():
				continue
		if proposal != C.Kind.INTERACT:
			var check_at: Array[Vector2] = points
			if proposal != C.Kind.SECTORS:
				check_at = []
				check_at.append(site.position)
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
				entry.expedition_area=Rect2(site-Vector2(275,275),Vector2(550,550))
	return placed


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
		C.Kind.WAVES: return Pressure.wave_size(1,plan)
		C.Kind.SECTORS: return plan.sector
		C.Kind.DEFEND: return plan.raider
		C.Kind.RECOVER: return plan.recovery
		C.Kind.ALTARS: return plan.altar_escort
		C.Kind.EMPOWERED: return plan.support+1
	return 1


func _fixed_mechanisms(site: Dictionary, k: int) -> Array[Vector2]:
	var count := 2 if k == C.Kind.ALTARS else 3
	var max_radius: float = minf(float(site.radius) - (110.0 if k == C.Kind.SECTORS else 40.0),
		Placement.INTERACT_RING if k == C.Kind.INTERACT else Placement.ALTAR_SITE_RING)
	if max_radius < 122.0:
		return []
	var start := posmod(hash([site.id, _event_seed(), k]), 24)
	for shrink: float in [1.0, 0.82, 0.69]:
		var arm := maxf(122.0, max_radius * shrink)
		for turn in 18:
			var theta := float(start + turn) * TAU / 24.0
			var mechanisms: Array[Vector2] = []
			for i in count:
				var at: Vector2 = site.position + Vector2.from_angle(theta + float(i) * TAU / count) * arm
				if not _can_walk(at, 32.0) or not _lane_clear(site.position, at, 16.0):
					break
				mechanisms.append(at)
			if mechanisms.size() == count:
				return mechanisms
	return []


func _mechanic_sites() -> Array[Vector2]:
	var result: Array[Vector2] = []
	result.assign(_current.get("mechanisms", []))
	return result


func start() -> void:
	if state != State.OFFERED or _current.is_empty() or field.player.position.distance_to(center) > USE_RADIUS:
		return
	_support_armed.clear()
	if _is_major() and kind==C.Kind.EMPOWERED:
		_support_armed.assign([false,false,false])
	super.start()
	if state == State.ACTIVE:
		_spent[_current.id] = "active"
		_visible_sites = _visible_sites.filter(func(site: Dictionary) -> bool: return site.id != _current.id)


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


func _find_pack(site: Dictionary, at: Vector2, count: int, sector: bool, occupied: Array,
		hero: Vector2, spin := 0.0, preferred := Vector2.ZERO) -> Array[Vector2]:
	var out: Array[Vector2] = []
	# Wide sites keep the original long wind-up distance. A compact terrain
	# socket uses a shorter ring but never teleports a pack onto the player.
	var cap := minf(340.0, float(site.radius) - 17.0)
	if sector:
		cap = minf(212.0, cap)
	var minimum := minf(145.0 if sector else 220.0, cap * 0.69)
	var hero_gap := minf(146.0, cap * 0.69)
	if cap <= 65.0:
		return out
	for row in 8:
		# Alternate outside and inside sweeps rather than taking a full cluster
		# from one arc. A fixed rotor makes acceptance repeatable.
		var range_ratio := float(posmod(row * 5, 8)) / 7.0
		var distance := lerpf(cap, minimum, range_ratio)
		for j in 28:
			var angle := spin + float(posmod(j * 11, 28)) * TAU / 28.0 + float(row) * 0.126
			var direction := Vector2.from_angle(angle)
			if sector and not preferred.is_zero_approx() and preferred.dot(direction) < -0.52:
				continue
			var p := at + direction * distance
			if p.distance_squared_to(site.position) > float(site.radius) ** 2:
				continue
			if hero.is_finite() and hero.distance_squared_to(p) < hero_gap * hero_gap:
				continue
			if occupied.any(func(other: Vector2) -> bool: return p.distance_squared_to(other) < 23.0 ** 2) 					or out.any(func(other: Vector2) -> bool: return p.distance_squared_to(other) < 23.0 ** 2):
				continue
			if _can_walk(p, 14.0) and _lane_clear(at, p, 12.0):
				out.append(p)
				if out.size() == count:
					return out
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

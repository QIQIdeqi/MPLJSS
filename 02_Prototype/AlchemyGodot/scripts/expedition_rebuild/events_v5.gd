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
const PROFILE_PREFETCH_RANGE := REVEAL_RANGE + 420.0
const PROFILE_IMMEDIATE_RANGE := 180.0
const PROFILE_WORKERS := 2
const RECENT_PROFILE_CHUNKS := 16
const PACK_RESERVES := 8
const RESERVE_SEARCH_LIMIT := 24
const GRID := preload("res://scripts/expedition_rebuild/grid_space.gd")
const STREAMED_ACTIVITY_RANGE := 860.0
const MAJOR_ACTIVITY_MARGIN := 345.0
const OTHER_EVENT_HANDOFF := 94.0
const WILDS_SHIELD_MULTIPLIER := 3.0
const OUTER_SPAWN_LIMIT := 500.0
const OUTER_SPAWN_SHOULDER := 104.0
const SUPPORT_PAD_CLEARANCE := 14.0
const PACE := preload("res://scripts/expedition_rebuild/event_pace_v02.gd")
const MAJOR_LIMITS := PACE.MAJOR_WINDOWS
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
var _root_id:=""
var _spent: Dictionary = {}
var _known: Dictionary = {}
var _current: Dictionary = {}
var _visible_sites: Array[Dictionary] = []
var _suspended := false
var _awaiting_deposit:=false
var _support_armed: Array[bool] = []
var _opening_patrol_placed := false
var _profile_jobs: Dictionary = {}
var _recent_packs: Dictionary = {}
var _pack_jobs: Dictionary = {}
var _pack_answers: Dictionary = {}
var _pack_epoch := 0
var _profile_generation := 0
# Detached planning instance only: copied masks/claims, never uses scene data.
var _profile_geometry: Dictionary = {}


func setup(source: Node2D) -> void:
	super.setup(source)
	source.tree_exiting.connect(_join_profile_jobs)


func _join_profile_jobs() -> void:
	for pending: Dictionary in _profile_jobs.values() + _pack_jobs.values():
		WorkerThreadPool.wait_for_task_completion(pending.task)
	_profile_jobs.clear()
	_pack_jobs.clear()
	_pack_answers.clear()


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
		# Freeze the campaign pool into the socket before handing it to a worker.
		# Unbounded Wilds keeps its own full biome pool and dedicated major sites.
		if is_instance_valid(field) and C.POOLS.has(field.level_id):
			var allowed: Array = [C.Kind.INTERACT] if _investigation() else C.POOLS[field.level_id]
			datum.allowed = allowed.duplicate()
			# Avoid a run of identical recovery or lantern tasks on open ground.
			# Give adjacent regions different first choices, consistent across
			# streaming order, saved visits and worker-thread planning.
			if field.level_id in [&"manor_03",&"pilgrimage_04",&"capital_05"] and not datum.major and datum.preferred<0:
				var phase:=posmod(hash([_event_seed(),field.level_id])+key.x-key.y,allowed.size())
				datum.regional_order=allowed.slice(phase)+allowed.slice(0,phase)
			if datum.major and not allowed.has(datum.preferred):
				datum.major = false
				datum.preferred = -1
		for property in ["route_dir", "route_exit", "route_distance", "route_original"]:
			if input.has(property):
				datum[property] = input[property]
		var remembered: Dictionary = _known.get(token, {})
		if datum.has("route_original") and remembered.get("position") == datum.route_original.position:
			_restore_route_origin(datum)
			at = datum.position
		if remembered.get("position", Vector2.INF) == at and remembered.has("kind") and (not datum.has("allowed") or datum.allowed.has(remembered.kind)) and remembered.get("major", false) == datum.major:
			datum.kind = remembered.kind
			datum.mechanisms = remembered.get("mechanisms", []).duplicate()
			datum.resolved = true
			var recent: Dictionary = _recent_packs.get(key, {}).get(token, {})
			if recent.get("kind", -1) == datum.kind and recent.get("position", Vector2.INF) == at:
				datum.spawn_packs = recent.spawn_packs
				datum.elite_pack = recent.elite_pack
		sites.append(datum)
	if key==Vector2i.ZERO and is_instance_valid(field):
		if field.level_id==&"greyford_01":
			_prefer_return_sample(sites)
		elif field.level_id in [&"trade_road_02",&"manor_03"] and field.get("quality_gathering"):
			var note:="rut" if field.level_id==&"trade_road_02" else "bloom"
			if not field.save.has_section_key(Assay.NOTES,note+"0") and not field.save.has_section_key(Assay.NOTES,note+"1"):
				_prefer_sample(sites,false)
	_profile_generation += 1
	for site: Dictionary in sites:
		site.profile_generation = _profile_generation
	_chunks[key] = sites


# Keep every socket and the original random terrain. Prefer one legal
# rack in the starting chunk without turning the rest of the map into racks.
func _prefer_return_sample(sites:Array) -> void:
	_root_id=""
	var g=field.get("quality_gathering")
	if not g or g.first_trip or _investigation() or tried_sites.has("seep"): return
	if not (g.errand or g.revisit): return
	_prefer_sample(sites,true)

# A first visit may favour one free socket. Keep every fixed encounter,
# all authored positions and the planner's geometry fallback.
func _prefer_sample(sites:Array,rack:bool) -> void:
	var closest:Dictionary={}
	var best:=INF
	for site:Dictionary in sites:
		if not rack and (site.preferred>=0 or site.resolved): continue
		if site.major or _spent.has(site.id): continue
		if site.resolved and int(site.kind)!=C.Kind.INTERACT: continue
		var distance:float=site.position.distance_squared_to(field.spawn_position)
		if distance<best:
			best=distance
			closest=site
	if closest.is_empty(): return
	closest.preferred=C.Kind.INTERACT
	if rack: _root_id=closest.id

func return_sample() -> Vector2:
	if _root_id.is_empty() or tried_sites.has("seep") or _spent.has(_root_id): return Vector2.INF
	for site:Dictionary in _chunks.get(Vector2i.ZERO,[]):
		if site.id==_root_id and site.resolved and int(site.get("kind",-1))==C.Kind.INTERACT:
			return site.position
	return Vector2.INF


## First-trip helpers can keep exploring after collecting dew: a new chapter
## must not keep offering the old chapter's cached encounters until reload.
func enter_investigation_phase() -> void:
	if not _investigation():
		return
	if state == State.OFFERED:
		_clear_offer()
	_visible_sites.clear()
	for id: String in _known.keys():
		if not _spent.has(id) and int(_known[id].get("kind", -1)) != C.Kind.INTERACT:
			_known.erase(id)
	for key: Vector2i in _chunks.keys():
		# set_chunk_sites issues a fresh planning generation. Late async profiles
		# are rejected, the completion ledger and any live attempt are untouched.
		set_chunk_sites(key, field.chunks[key].get("sites", []))


func retire_chunk(key: Vector2i) -> void:
	var saved := {}
	for site: Dictionary in _chunks.get(key, []):
		if site.has("spawn_packs"):
			saved[site.id] = {"position":site.position, "kind":site.kind, "spawn_packs":site.spawn_packs,
				"elite_pack":site.get("elite_pack", [])}
	if not saved.is_empty():
		_recent_packs.erase(key)
		_recent_packs[key] = saved
		while _recent_packs.size() > RECENT_PROFILE_CHUNKS:
			_recent_packs.erase(_recent_packs.keys()[0])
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
		if field.has_method("talent_site_caption"):
			entry.label = String(entry.get("label", C.TITLES[int(entry.kind)])) + field.talent_site_caption(id)
		out.append(entry)
	return out


func revealed_sites() -> Array[Dictionary]:
	return _visible_sites


func _event_presentation() -> Node2D:
	return WILDS_EVENT_INK.new()

func _pressure_plan() -> Dictionary:
	var plan := WILDS_PRESSURE.event(field.level,_is_major())
	# The windbreak funnels every raider straight onto the lamp. Three per
	# entry are enough for a full wave without five simultaneous free hits.
	if kind==C.Kind.DEFEND and field.level_id==&"pilgrimage_04":
		plan.raider=maxi(3,int(plan.raider)-2)
	return plan

func _catalog_level() -> StringName:
	return field.level_id if C.ROSTER.has(field.level_id) else &"greyford_01"


func _event_seed() -> int:
	return int(_profile_geometry.seed) if not _profile_geometry.is_empty() else int(field.terrain_seed)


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
	if camera.is_position_behind(field.hd_view.world_view.surface_at(at)):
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
	_harvest_profiles()
	_harvest_pack_jobs()
	_prefetch_profiles(at)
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


func activity_outline() -> PackedVector2Array:
	if not _is_major():
		return super.activity_outline()
	var exclusions: Array[Vector2] = []
	for entry: Dictionary in _chunks.get(coord, []):
		if not entry.major and not _spent.has(entry.id):
			exclusions.append(entry.position)
	return BIG_SPACE.outline(_current, MAJOR_ACTIVITY_MARGIN, exclusions, OTHER_EVENT_HANDOFF)


func _at_peripheral_event(at: Vector2) -> bool:
	for entry: Dictionary in _chunks.get(coord,[]):
		if not entry.major and not _spent.has(entry.id) and at.distance_to(entry.position) <= OTHER_EVENT_HANDOFF:
			return true
	return false


func _offer_nearest() -> void:
	# Only the nearest available site owns F. Map discovery is independent.
	if _visible_sites.is_empty():
		_clear_offer()
	elif _current.is_empty() or _visible_sites[0].id != _current.id:
		_select(_visible_sites[0])


func quiet_offer() -> bool:
	if state != State.OFFERED or _is_major() or not is_instance_valid(field) or not field.has_method("_route_event_changed"):
		return false
	var gathering = field.quality_gathering
	return field.route_flow_enabled and not _investigation() and not (gathering and gathering.first_trip) and not (white_root_site() and not tried_sites.has("seep"))


func _restore_route_origin(site: Dictionary) -> void:
	site.merge(site.route_original, true)
	for property in ["route_dir", "route_exit", "route_distance", "route_original"]:
		site.erase(property)


func _sync_visible(at: Vector2) -> void:
	_visible_sites.clear()
	var near: Array[Dictionary] = []
	for sites: Array in _chunks.values():
		for site: Dictionary in sites:
			if _spent.has(site.id):
				continue
			if not site.resolved and site.has("route_original") and at.distance_squared_to(site.route_original.position) <= PROFILE_IMMEDIATE_RANGE ** 2:
				_resolve_chunk_profiles(sites)
			if not _near_screen(site.position, site.id == _current.get("id", "")):
				continue
			if not site.resolved:
				# Ordinary approach gives the worker time to finish; a dev
				# teleport or fast seam crossing must still allow immediate F.
				if not field.has_method("_chunk_bounds") or at.distance_squared_to(site.position) <= PROFILE_IMMEDIATE_RANGE ** 2:
					_resolve_chunk_profiles(sites)
					if not _near_screen(site.position, false):
						continue
				else:
					continue
			if int(site.kind) >= 0:
				near.append(site)
				_known[site.id] = {"id":site.id, "chunk":site.chunk, "position":site.position,
					"kind":site.kind, "mechanisms":site.mechanisms.duplicate(), "major":site.major}
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left := at.distance_squared_to(a.position)
		var right := at.distance_squared_to(b.position)
		return String(a.id) < String(b.id) if is_equal_approx(left, right) else left < right)
	if field.has_method("talent_discover_site"):
		for site in near:
			field.talent_discover_site(String(site.id))
	_visible_sites = near


func talent_site_key() -> String:
	return String(_current.get("id", ""))

func _select(site: Dictionary) -> void:
	_pack_epoch += 1
	_pack_answers.clear()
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



func _harvest_profiles() -> void:
	for key: Vector2i in _profile_jobs.keys():
		var pending: Dictionary = _profile_jobs[key]
		if not WorkerThreadPool.is_task_completed(pending.task):
			continue
		WorkerThreadPool.wait_for_task_completion(pending.task)
		_profile_jobs.erase(key)
		var sites: Array = _chunks.get(key, [])
		if sites.is_empty() or sites[0].profile_generation != pending.generation:
			continue # chunk retired or reloaded while the worker owned the copy
		var planned: Array = pending.planner._chunks[key]
		for i in sites.size():
			var result: Dictionary = planned[i]
			if not sites[i].resolved:
				if sites[i].has("route_original") and not result.has("route_original"):
					_restore_route_origin(sites[i])
				sites[i].resolved = result.resolved
				sites[i].kind = result.kind
				sites[i].mechanisms = result.mechanisms
			if sites[i].position == result.position and sites[i].kind == result.kind and not sites[i].has("spawn_packs") and result.has("spawn_packs"):
				sites[i].spawn_packs = result.spawn_packs
				sites[i].elite_pack = result.get("elite_pack", [])


func _prefetch_profiles(hero: Vector2) -> void:
	if _profile_jobs.size() >= PROFILE_WORKERS or not field.has_method("_chunk_bounds"):
		return
	var priority: Array[Dictionary] = []
	for key: Vector2i in _chunks:
		if _profile_jobs.has(key):
			continue
		var d := INF
		for site: Dictionary in _chunks[key]:
			if (not site.resolved or (int(site.kind) >= 0 and not site.has("spawn_packs"))) and not _spent.has(site.id):
				d = minf(d, hero.distance_squared_to(site.position))
				if site.has("route_original"):
					d = minf(d, hero.distance_squared_to(site.route_original.position))
		if d <= PROFILE_PREFETCH_RANGE ** 2:
			priority.append({"key":key, "d":d})
	priority.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.d < b.d)
	for item: Dictionary in priority:
		if _profile_jobs.size() >= PROFILE_WORKERS:
			break
		var key: Vector2i = item.key
		var geometry := _snapshot_profile_geometry(key)
		if geometry.is_empty():
			continue
		var planner := _detached_planner(key, geometry)
		var copy: Array = planner._chunks[key]
		var generation: int = copy[0].profile_generation
		var task := WorkerThreadPool.add_task(planner._resolve_chunk_profiles.bind(copy), false, "Wilds event placement")
		_profile_jobs[key] = {"task":task, "planner":planner, "generation":generation}


func _detached_planner(key: Vector2i, geometry: Dictionary) -> RefCounted:
	# Worker carries a fresh planner with no field, view, signals or Nodes.
	var planner: RefCounted = load("res://scripts/expedition_rebuild/events_v5.gd").new()
	planner._profile_geometry = geometry
	planner._chunks[key] = _chunks[key].duplicate(true)
	return planner


func _snapshot_profile_geometry(key: Vector2i) -> Dictionary:
	var snapshot: Dictionary = {}
	# An outer point stays in its own chunk, but radius checks can straddle
	# seams. Clone only loaded adjacent masks and match field.lab_can_walk.
	var loaded_spaces: Variant = field.get("_chunk_space")
	if not loaded_spaces is Dictionary:
		return {}
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var k := key + Vector2i(dx, dy)
			var source: RefCounted = loaded_spaces.get(k)
			if source == null:
				continue
			var detached := GRID.new()
			detached.cells = source.cells
			detached.dims = source.dims
			detached.origin = source.origin
			detached.cell = source.cell
			snapshot[k] = detached
	if not snapshot.has(key):
		return {}
	var bounds: Rect2 = field._chunk_bounds(key)
	var reserved: Array = field.chunks.get(key, {}).get("combat_sites", []).duplicate(true)
	var gate: Dictionary = field.boss_gates.get(key, {})
	if not gate.is_empty():
		reserved.append({"position":gate.position, "radius":100.0})
	return {"spaces":snapshot, "bounds":bounds.grow(-18.0), "span":bounds.size.x,
		"reserved":reserved, "seed":_event_seed()}


func _resolve_chunk_profiles(sites: Array) -> void:
	# Assign in authored order, not in the order the camera first reveals
	# each socket. Use each compatible type once before repeating locally.
	var use := {}
	for site: Dictionary in sites:
		if not site.resolved:
			_resolve_profile(site,use)
			if site.kind < 0 and site.has("route_original"):
				_restore_route_origin(site)
				_resolve_profile(site,use)
		elif int(site.kind) >= 0 and not site.has("spawn_packs"):
			_rebuild_remembered_pack(site)
		var id := int(site.kind)
		if id>=0:
			use[id]=int(use.get(id,0))+1


func _rebuild_remembered_pack(site: Dictionary) -> void:
	# Atlas saves intentionally contain no geometry. Retain the known encounter
	# type and recreate its static pack from current streamed floor data.
	var proposal: int = site.kind
	var is_sector := proposal == C.Kind.SECTORS
	var anchors: Array[Vector2] = [site.position]
	if is_sector or (site.major and proposal == C.Kind.EMPOWERED):
		anchors.assign(site.mechanisms)
	var amount := _max_initial_pack(proposal)
	if site.major:
		var budget := WILDS_PRESSURE.event(18, true)
		amount = int(budget.sector) if is_sector else ceili(float(budget.support) / 3.0)
	var packs := {}
	for point: Vector2 in anchors:
		var pack := _prepare_spawn_pack(site, point, amount, is_sector)
		if not pack.is_empty():
			packs[point] = _guard_reserves(site, point, amount, pack) if proposal == C.Kind.DEFEND else pack
	site.spawn_packs = packs
	_prepare_elite_pack(site)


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
	if site.has("allowed"):
		var allowed: Array = site.allowed
		for i in range(order.size()-1, -1, -1):
			if not allowed.has(order[i]): order.remove_at(i)
		# A thematic normal-site substitute still needs actual walkable sockets,
		# valid spawns and space for an elite. Never leak the Wilds WAVES fallback.
		for candidate: int in allowed:
			if not order.has(candidate): order.append(candidate)
		if site.has("regional_order") and site.preferred<0:
			# Keep the authored quantity, valid geometry and local variety.
			var rotation:Array=site.regional_order
			order.sort_custom(func(a:int,b:int) -> bool:
				var ca:=int(use.get(a,0))
				var cb:=int(use.get(b,0))
				return rotation.find(a)<rotation.find(b) if ca==cb else ca<cb)
	elif not order.has(C.Kind.WAVES):
		order.append(C.Kind.WAVES)
	for proposal: int in order:
		if proposal in [C.Kind.ALTARS, C.Kind.EMPOWERED] and not _can_walk(site.position, EVENT_ELITE.CLEARANCE):
			continue
		var points: Array[Vector2] = []
		if Placement.has_spaced_sites(proposal):
			points = _fixed_mechanisms(site, proposal)
			if points.is_empty():
				continue
		var check_at: Array[Vector2] = [site.position]
		if proposal == C.Kind.SECTORS:
			check_at = points
		var validated := {}
		for point: Vector2 in check_at:
			var pack := _prepare_spawn_pack(site, point, _max_initial_pack(proposal), proposal == C.Kind.SECTORS)
			if pack.is_empty():
				break
			validated[point] = _guard_reserves(site, point, _max_initial_pack(proposal), pack) if proposal == C.Kind.DEFEND else pack
		if validated.size() != check_at.size():
			continue
		if proposal == C.Kind.EMPOWERED and _prepare_spawn_pack(site, site.position, 1, false, EVENT_ELITE.CLEARANCE).is_empty():
			continue
		site.kind = proposal
		site.mechanisms = points
		site.spawn_packs = validated
		_prepare_elite_pack(site)
		return


func _resolve_major(site: Dictionary) -> void:
	var proposal: int = site.preferred
	if not MAJOR_LIMITS.has(proposal) or site.placements.size()!=3:
		return
	# Dedicated layouts never roll a substitute encounter. Both sector waves
	# and all three reserve squads get actual floor validation at top rank.
	var points: Array[Vector2] = []
	var validated := {}
	for v: Vector2 in site.placements:
		if not _can_walk(v,43.0) or not (site.bounds as Rect2).grow(-80).has_point(v):
			return
		var budget := WILDS_PRESSURE.event(18,true)
		var upper: int = budget.sector if proposal==C.Kind.SECTORS else ceili(float(budget.support)/3.0)
		var pack := _prepare_spawn_pack(site,v,upper,proposal==C.Kind.SECTORS)
		if pack.is_empty():
			return
		validated[v] = pack
		points.append(v)
	site.kind=proposal
	site.mechanisms=points
	site.spawn_packs = validated
	_prepare_elite_pack(site)


func _guard_reserves(site: Dictionary, at: Vector2, amount: int, first: Array[Vector2]) -> Array[Vector2]:
	# A defender may leave earlier raiders alive, unlike the kill-before-next
	# wave event. Reserve distinct, non-overlapping outer positions for all
	# three timed waves without adding any monsters or changing their clock.
	for i in range(1, Pressure.RAID_COUNT):
		var spin := float(i) * 2.39996
		var extra := _scan_pack(site, at, amount, false, first, Vector2.INF, spin, Vector2.ZERO, 14.0, 4)
		if extra.is_empty():
			extra = _scan_pack(site, at, 1, false, first, Vector2.INF, spin, Vector2.ZERO, 14.0, amount+3)
		first.append_array(extra)
	return first


func _prepare_elite_pack(site: Dictionary) -> void:
	if site.kind == C.Kind.EMPOWERED:
		site.elite_pack = _prepare_spawn_pack(site, site.position, 1, false, EVENT_ELITE.CLEARANCE)


func ambient_admission_scale() -> float:
	# Only new background reinforcements are metered. Already active enemies
	# finish their real combat logic. The event and all regions keep full XP.
	if _is_major(): return 0.10
	# Three formed raider waves already threaten the lamp; do not also feed
	# the narrow windbreak at the default open-field rate.
	if kind==C.Kind.DEFEND and field.level_id==&"pilgrimage_04": return 0.22
	if kind==C.Kind.ALTARS: return 0.25
	if kind==C.Kind.EMPOWERED: return 0.35
	return 0.54


func uses_streamed_objectives() -> bool: return true
func uses_large_objectives() -> bool: return _is_major()

func _is_major() -> bool:
	return bool(_current.get("major",false))


func mastery_limit() -> float:
	return PACE.window(kind,_is_major()).x


func active_limit() -> float:
	return PACE.window(kind,_is_major()).y


func offer_caption() -> String:
	return "开启大型事件" + _compass_caption() if _is_major() and state == State.OFFERED else super.offer_caption()


func channel_seconds() -> float:
	# Checking the two vials at the rack is not a third cold collection.
	if reporting() and (assay.get("site")=="seep" or white_root_site()): return 1.0
	return super.channel_seconds()

func reporting() -> bool:
	return state==State.ACTIVE and _awaiting_deposit

func navigation_target() -> Vector2:
	if reactive_ground() and not reporting():
		var here:Vector2=field.player.position
		var nearest_index:=closest_pending(here,targets,true,INF)
		if nearest_index>=0: return targets[nearest_index]
	if state==State.ACTIVE and _is_major() and kind==C.Kind.EMPOWERED and not elite_live:
		var at:Vector2=field.player.position
		var outer:=focus_enemy(at)
		return _approach_waypoint(at,outer) if outer.is_finite() else center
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
	return _approach_waypoint(at,nearest)


# The three pads can share a central court without sharing a walkable border.
# Aim along the court if a straight bearing between pads would abandon the event.
# Do not widen/cancel the actual perimeter, the hand-off, or the chase boundaries.
func _approach_waypoint(here:Vector2, goal:Vector2) -> Vector2:
	if not _is_major() or here.distance_to(goal)<245.0 or here.distance_to(center)<245.0:
		return goal
	var steps:=ceili(here.distance_to(goal)/64.0)
	for n in range(1,steps):
		var probe:=here.lerp(goal,float(n)/float(steps))
		if BIG_SPACE.clearance(_current,probe)>MAJOR_ACTIVITY_MARGIN-96.0 or _at_peripheral_event(probe):
			return center
	return goal


func field_step(here:Vector2, key:String) -> Dictionary:
	if state==State.ACTIVE and _awaiting_deposit:
		if not interaction.is_empty(): return {"text":"正在核对记录 · 保持不动"}
		if here.distance_to(center)<=USE_RADIUS: return {"text":"松开移动键 · 停稳 %d 秒自动核对"%int(channel_seconds())}
		return {"text":"回中央%s停步 %d 秒"%[RegionStories.OBJECTS.get(field.level_id,"金标"),int(channel_seconds())],"offset":center-here}
	var step:=super.field_step(here,key)
	if state==State.ACTIVE and _is_major() and step.has("offset"):
		var dest:=here+Vector2(step.offset)
		var via:=_approach_waypoint(here,dest)
		if not via.is_equal_approx(dest):
			step.offset=via-here
			step.text="沿中央通路前往目标"
	return step


func active_objective_markers() -> Array[Dictionary]:
	var marks: Array[Dictionary] = []
	if state != State.ACTIVE: return marks
	if reactive_ground():
		if _awaiting_deposit:
			marks.append({"position":center,"label":"停步核对" if assay.site=="seep" else "回"+RegionStories.OBJECTS[field.level_id]})
		else:
			for i in targets.size():
				if not done[i]: marks.append({"position":targets[i],"label":_probe_name()+" %d"%(i+1)})
		return marks
	if not _is_major(): return marks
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
		return 15.0 if first else 10.0
	return super.support_charge_delay(first)


# An unfinished objective cannot be solved by taking it off camera. Put
# its remaining health on a fresh arrival, with no kill or loot event.
func reissue_target(old: Dictionary, at: Vector2) -> bool:
	if state != State.ACTIVE or old.world_event != next_instance:
		return false
	var row = field.enemy_config.row_for_kind(old.body.kind)
	var next: Dictionary = field.add_enemy_at(row,at,1.0,false,true)
	if next.is_empty():
		return false
	for key in ["world_event","event_role","event_sector","event_anchor","event_base_damage",
			"hp","max_hp","wilds_terrain_level","event_foot_radius","event_hit_radius","_sweep_boosted"]:
		if old.has(key):
			next[key] = old[key]
	next.body.configure_difficulty(old.body.damage_multiplier, old.body.speed_multiplier)
	if _is_event_elite(old.event_role):
		next.body.configure_event_elite(EVENT_ELITE.FOOTPRINT_SCALE, EVENT_ELITE.ATTACK_FACTOR)
	EnemyArrival.begin(next)
	return true


func _support_damage_per_stack() -> float:
	return EVENT_ELITE.SUPPORT_DAMAGE_PER_STACK


func _pick_group_kind(roster: Array, role: String, slot: int) -> int:
	# The capital's leader retains its original row for regional stat scaling.
	if role=="elite" and kind==C.Kind.EMPOWERED and _is_major() and field.level_id==&"capital_05":
		return int(roster[0])
	return super._pick_group_kind(roster,role,slot)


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
		# Scale against the same ordinary Wilds row before switching to calf actions.
		var common_attack := float(ordinary_field_stats.damage_multiplier) * WILDS_PRESSURE.ordinary_attack_scale(field.level)
		entry.body.configure_difficulty(common_attack, entry.body.speed_multiplier)
		entry.body.configure_event_elite(EVENT_ELITE.FOOTPRINT_SCALE, EVENT_ELITE.ATTACK_FACTOR)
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
	if elite and field.get("route_flow_enabled") and field.get("encounter") != null:
		field.encounter.flow.sweep.apply_elite_at_birth(entry)
	entry.event_base_damage = entry.body.damage_multiplier


func _group_spawn_points(site: Vector2, count: int, role: String, occupied: Array[Vector2]) -> Array[Vector2]:
	if not _is_event_elite(role):
		return super._group_spawn_points(site, count, role, occupied)
	if kind == C.Kind.ALTARS and _can_walk(center, EVENT_ELITE.CLEARANCE):
		return super._group_spawn_points(site, count, role, occupied)
	# The fallback also keeps already-discovered altar sites from getting
	# stuck if an older save remembers a center without enough clearance.
	return _spawn_from_plan(site, count, false, occupied, Vector2.ZERO, EVENT_ELITE.CLEARANCE)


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
	# Three outlying squads are a real objective, not scenery to ignore by
	# bursting the boss at the opening frame. Break two lines to draw it out; the third can still buff it.
	var standing:={}
	for escort:Dictionary in mobs("support"): standing[int(escort.event_sector)]=true
	if standing.size()>=2: return false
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
	var cap := 295.0 if k == C.Kind.ALTARS else (328.0 if k == C.Kind.SECTORS else 495.0)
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
	_awaiting_deposit=false
	_support_armed.clear()
	if _is_major() and kind==C.Kind.EMPOWERED:
		_support_armed.assign([false,false,false])
	super.start()
	if state == State.ACTIVE:
		if field.has_method("_route_event_changed"):
			field._route_event_changed(true)
		_spent[_current.id] = "active"
		_visible_sites = _visible_sites.filter(func(site: Dictionary) -> bool: return site.id != _current.id)
		if kind in [C.Kind.INTERACT, C.Kind.ALTARS]:
			tick_mechanic()


func _on_probes_complete() -> void:
	_awaiting_deposit=true
	field.burst(center,Color("#f2cd83"))


func _resolve_extra_channel(completed:Dictionary) -> void:
	if completed.action=="report" and _awaiting_deposit:
		_awaiting_deposit=false
		finish(true)


func interaction_point() -> Vector2:
	if _awaiting_deposit and interaction.get("action","")=="report" and interaction.get("instance",-1)==next_instance:
		return center
	return super.interaction_point()


func objective() -> String:
	if state==State.ACTIVE and _awaiting_deposit:
		if assay.get("site")=="seep": return "回取样架停步 1 秒 · 装瓶带进粮仓"
		if white_root_site(): return "回取样架停步 1 秒 · 核对记录"
		if reactive_ground(): return "回%s旁停步 %d 秒"%[RegionStories.OBJECTS[field.level_id],int(channel_seconds())]
		return "记录齐了 · 回%s旁停步"%RegionStories.OBJECTS.get(field.level_id,"标记")
	if state==State.ACTIVE and _is_major() and kind==C.Kind.EMPOWERED and not elite_live:
		var standing:={}
		for e:Dictionary in mobs("support"): standing[int(e.event_sector)]=true
		return "切断两路增援，引出首领  %d / 2"%clampi(3-standing.size(),0,2)
	return super.objective()


func tick_mechanic() -> void:
	if _awaiting_deposit and interaction.is_empty() and field.player.position.distance_to(center)<=USE_RADIUS and not field.player.ordinary_motion:
		_begin_interaction("report",-1,center)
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
	_pack_answers.clear()
	if state == State.ACTIVE and not _current.is_empty():
		if field.has_method("_route_event_changed"):
			field._route_event_changed(false, success)
		if success:
			_spent[_current.id] = "completed"
		else:
			_spent.erase(_current.id)
	super.finish(success, reason)


func _on_event_retry() -> void:
	pass # The reusable socket is already registered, or restored with its chunk.


func _on_event_success() -> void:
	# Story regions retain their event ledger and quest/gate feedback; free
	# Wilds still discovers gates by exploration, never by event completions.
	if C.POOLS.has(field.level_id):
		super._on_event_success()


func _can_walk(at: Vector2, radius: float) -> bool:
	if not _profile_geometry.is_empty():
		if not _snapshot_open(at):
			return false
		if radius > 0.01:
			for i in 8:
				if not _snapshot_open(at + Vector2.from_angle(TAU * float(i) / 8.0) * radius):
					return false
		return true
	if field.has_method("lab_can_walk"):
		return field.lab_can_walk(at, radius)
	return field.active_map_bounds().grow(-radius).has_point(at)


func _snapshot_open(at: Vector2) -> bool:
	if not at.is_finite():
		return false
	var key := Vector2i((at / float(_profile_geometry.span)).floor())
	var space: RefCounted = _profile_geometry.spaces.get(key)
	return space != null and space.contains(at)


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
	var scale := super._defense_damage_scale() / WILDS_SHIELD_MULTIPLIER
	return scale * 0.66 if field.level_id==&"pilgrimage_04" else scale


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
	if not _profile_geometry.is_empty():
		return _profile_geometry.bounds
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
	if not _profile_geometry.is_empty():
		claims.append_array(_profile_geometry.reserved)
	elif field.has_method("_chunk_bounds"):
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
	return _scan_pack(site, at, count, sector, occupied, hero, spin, preferred, clearance, 0)


func _prepare_spawn_pack(site: Dictionary, at: Vector2, count: int, sector: bool, clearance := 14.0) -> Array[Vector2]:
	# Keep the full original viability test, plus a short reserve tail for
	# points covered by the player or regular monsters when the event begins.
	var bias: Vector2 = site.position.direction_to(at) if sector else Vector2.ZERO
	if not bias.is_zero_approx() and not site.major:
		var directional := _scan_pack(site, at, count, sector, [], Vector2.INF, 0.0, bias, clearance, PACK_RESERVES)
		if not directional.is_empty():
			return directional
	return _scan_pack(site, at, count, sector, [], Vector2.INF, 0.0, Vector2.ZERO, clearance, PACK_RESERVES)


func _scan_pack(site: Dictionary, at: Vector2, count: int, sector: bool, occupied: Array,
		hero: Vector2, spin: float, preferred: Vector2, clearance: float, reserves: int) -> Array[Vector2]:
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
		var reserve_candidates := 0
		for row in 8:
			for j in 28:
				if result.size() >= count:
					reserve_candidates += 1
					if reserve_candidates > RESERVE_SEARCH_LIMIT:
						return result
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
					if result.size() == count + reserves:
						return result
		if result.size() >= count:
			return result
	return []


func _spawn_points(site: Vector2, count: int, sector: bool, occupied: Array[Vector2], preferred: Vector2) -> Array[Vector2]:
	return _spawn_from_plan(site, count, sector, occupied, preferred)


func _spawn_from_plan(at: Vector2, count: int, sector: bool, occupied: Array[Vector2],
		preferred: Vector2, clearance := 14.0) -> Array[Vector2]:
	var spin := rng.randf() * TAU
	var cached := _consume_spawn_pack(at, count, sector, occupied, preferred, spin, clearance)
	if cached.size() == count:
		return cached
	# Crowding can block every prepared arrangement. A detached worker does
	# the exact fallback search; the existing spawn retry leaves quotas,
	# support flags and event state untouched until a full group is admitted.
	if not field.has_method("_chunk_bounds"):
		return _find_pack(_current, at, count, sector, occupied, field.player.position, spin, preferred, clearance)
	var key := [_pack_epoch, at, count, sector, preferred, clearance]
	if _pack_answers.has(key):
		var answer: Array = _pack_answers[key]
		_pack_answers.erase(key)
		var whole := _filter_spawn_pack(answer, at, count, sector, occupied, Vector2.ZERO, 0.0, clearance)
		if whole.size() == count:
			return whole
	if not _pack_jobs.has(key) and _pack_jobs.size() < PROFILE_WORKERS:
		var chunk: Vector2i = _current.chunk
		var geometry := _snapshot_profile_geometry(chunk)
		if not geometry.is_empty():
			var planner := _detached_planner(chunk, geometry)
			var source := _current.duplicate(true)
			var buffer: Array = []
			var task := WorkerThreadPool.add_task(planner._solve_replacement.bind(source, at, count, sector,
				occupied.duplicate(), field.player.position, spin, preferred, clearance, buffer), false, "Wilds occupied spawn fallback")
			_pack_jobs[key] = {"task":task, "planner":planner, "buffer":buffer}
	return []


func _solve_replacement(site: Dictionary, at: Vector2, count: int, sector: bool, occupied: Array,
		hero: Vector2, spin: float, preferred: Vector2, clearance: float, buffer: Array) -> void:
	buffer.assign(_find_pack(site, at, count, sector, occupied, hero, spin, preferred, clearance))


func _harvest_pack_jobs() -> void:
	for key: Array in _pack_jobs.keys():
		var pending: Dictionary = _pack_jobs[key]
		if not WorkerThreadPool.is_task_completed(pending.task):
			continue
		WorkerThreadPool.wait_for_task_completion(pending.task)
		_pack_jobs.erase(key)
		if state == State.ACTIVE and _pack_epoch == int(key[0]):
			_pack_answers[key] = pending.buffer


func _consume_spawn_pack(at: Vector2, count: int, sector: bool, occupied: Array[Vector2],
		preferred: Vector2, spin: float, clearance := 14.0) -> Array[Vector2]:
	var pack: Array = _current.get("spawn_packs", {}).get(at, []) if clearance == 14.0 else _current.get("elite_pack", [])
	return _filter_spawn_pack(pack, at, count, sector, occupied, preferred, spin, clearance)


func _filter_spawn_pack(pack: Array, at: Vector2, count: int, sector: bool, occupied: Array[Vector2],
		preferred: Vector2, spin: float, clearance: float) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if pack.size() < count:
		return result
	var hero: Vector2 = field.player.position
	var gap := minf(146.0, minf(212.0 if sector else 340.0, float(_current.radius) - 17.0) * 0.69)
	var major: bool = _current.get("major", false)
	var bias := Vector2.ZERO if major else preferred
	var guard_rows := kind == C.Kind.DEFEND and clearance == 14.0 and pack.size() > count
	var first_limit := mini(pack.size(), _max_initial_pack(C.Kind.DEFEND) + PACK_RESERVES) if guard_rows and waves == 0 else pack.size()
	var start := int(spin / TAU * first_limit)
	var spacing_sq := (clearance + 9.0) ** 2
	for i in pack.size():
		var index := posmod(start + i, first_limit) if i < first_limit else i
		var point: Vector2 = pack[index]
		# Prepared sectors favor outward sites. Tight terrain can use the
		# original near-tier cone rather than rerunning a complete scan.
		if not bias.is_zero_approx() and bias.dot(at.direction_to(point)) < -0.52:
			continue
		if hero.distance_squared_to(point) < gap * gap:
			continue
		if occupied.any(func(other: Vector2) -> bool: return point.distance_squared_to(other) < spacing_sq):
			continue
		result.append(point)
		if result.size() == count:
			return result
	return []


func _reward_landing(origin: Vector2, intended: Vector2, occupied: Array[Vector2]) -> Vector2:
	var delta := intended - origin
	for factor: float in [1.0, 0.82, 0.58, 0.33]:
		for angle: float in [0.0, 0.34, -0.34, 0.72, -0.72, 1.2, -1.2, PI]:
			var p := origin + delta.rotated(angle) * factor
			if not occupied.any(func(other: Vector2) -> bool: return p.distance_squared_to(other) < 17.0 ** 2) 					and _can_walk(p, 11.0) and _lane_clear(origin, p, 9.0):
				return p
	return origin


func checkpoint() -> Dictionary:
	var record := {"used_predefined_sites": _spent.duplicate(), "known_predefined_sites": _known.duplicate(true),
		"instance": next_instance}
	if is_instance_valid(field) and C.POOLS.has(field.level_id):
		record.tried_sites = tried_sites.duplicate()
	return record


func restore_checkpoint(snapshot: Dictionary) -> void:
	tried_sites.clear()
	if is_instance_valid(field) and C.POOLS.has(field.level_id) and snapshot.get("tried_sites") is Dictionary:
		for key in snapshot.tried_sites:
			if Assay.SITES.has(key): tried_sites[key] = true
	_pack_epoch += 1
	_pack_answers.clear()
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

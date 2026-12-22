extends RefCounted
## A hint can claim one quiet beat, never an enemy, discovery or reward.
const FIELD_ENEMY := preload("res://scripts/field_enemy.gd")
const WATCH_MAX := 6.0
const DURATION := 0.8
const OBSERVE := 0.8
const PROBE := 0.2
const RANGE_MIN := 160.0
const RANGE_MAX := 560.0
var _clock := 0.0
var _quiet_until := 0.0
var _watch_start := -10.0
var _equipped := {}
var _waiting := {}
var _runes: WeakRef
var _shown := {}
var _times: Array[float] = []
var _window := ""
var _candidate := {}
var _start := Vector2.ZERO
var _observed := 0.0
var _next_probe := 0.0
var _moving_at := 0.0
var _last := Vector2.INF
var _played_window := ""
var _active := {}
var _started := 0.0
var _was_blocked := false

func setup(field, saved: Dictionary) -> void:
	_clock = float(saved.get("clock", 0.0))
	_shown = saved.get("shown", {}).duplicate()
	_times.assign(saved.get("times", []))
	_played_window = saved.get("window", "")
	_quiet_until = float(saved.get("quiet", 0.0))
	_moving_at = _clock
	if not field.quality_battle:
		return
	var q = field.quality_battle.runes
	_runes = weakref(q)
	_equipped = _equipment(q)
	q.changed.connect(_changed)
	q.effect_observed.connect(_effect)
	field.quality_battle.reacted.connect(_resonance)
	field.quality_rune_panel.visibility_changed.connect(_panel_changed.bind(field))
	# A cast in the saved fight cannot reappear in the restored scene.
	if saved.get("waiting", false):
		hold(clampf(float(saved.get("remaining", 0.0)), 0.0, WATCH_MAX))

func snapshot() -> Dictionary:
	return {"clock":_clock, "shown":_shown.duplicate(), "times":_times.duplicate(),
		"window":_played_window, "quiet":_quiet_until, "waiting":not _waiting.is_empty(),
		"remaining":_watch_start + WATCH_MAX - _clock}

func _equipment(q) -> Dictionary:
	var result := {}
	for host in q.slots:
		for uid in q.slots[host]:
			if q.instances.has(uid):
				var rec: Dictionary = q.instances[uid]
				result[uid] = {"host":host, "rune":rec.rune, "level":rec.level}
	return result

func _changed() -> void:
	var q = _runes.get_ref()
	var now := _equipment(q)
	for uid in _waiting.keys():
		if not now.has(uid) or now[uid] != _equipped.get(uid):
			_waiting.erase(uid)
	for uid in now:
		if now[uid] != _equipped.get(uid):
			_watch_start = _clock
			_waiting[uid] = q.cast_sequence
			hold(2.5)
	_equipped = now
	q.observe_equipment = not _waiting.is_empty()

func _effect(host: String, rune: String, serial: int) -> void:
	if rune == "burst":
		hold(0.48)
	if _waiting.is_empty():
		return
	var q = _runes.get_ref()
	var uid: String = q._uid(host, rune)
	if not _waiting.has(uid):
		return
	if serial > 0:
		var record: Dictionary = q.casts.get(serial, {})
		var item: Dictionary = record.get(rune, {})
		if serial <= int(_waiting[uid]) or record.get("_host") != host or item.get("uid") != uid or item.get("level") != _equipped[uid].level:
			return
	elif rune not in ["film","stride","gather","extract","retort","decoy","slowfield","store","link","overflow"]:
		return
	_waiting.erase(uid)
	q.observe_equipment = not _waiting.is_empty()
	hold(minf(1.2, _watch_start + WATCH_MAX - _clock))

func _panel_changed(field) -> void:
	field.route_cue.clear()
	hold(0.6)

func _resonance() -> void:
	hold(0.85)

func hold(seconds: float) -> void:
	_quiet_until = maxf(_quiet_until, _clock + seconds)
	_active.clear()
	_candidate.clear()

func _advance_clock(delta: float) -> void:
	_clock += delta
	if not _waiting.is_empty() and _clock + 0.000001 >= _watch_start + WATCH_MAX:
		_waiting.clear()
		_runes.get_ref().observe_equipment = false
	while not _times.is_empty() and _clock - _times[0] >= 60.0:
		_times.pop_front()

func _available() -> bool:
	return _clock >= _quiet_until and _waiting.is_empty() and _times.size() < 2 and (_times.is_empty() or _clock - _times.back() >= 24.0)

func _hazard(field, at: Vector2) -> bool:
	var flying := 0
	for pool: Array in [field.pickups, field.material_drops]:
		for drop: Dictionary in pool:
			if drop.get("magnet_speed", 0.0) > 0.0:
				flying += 1
				if flying >= 4:
					return true
	var near := 0
	for e: Dictionary in field.enemies:
		if not is_instance_valid(e.get("body")) or e.get("hp", 0) <= 0.0:
			continue
		if not e.get("windup", {}).is_empty() or (e.body is FIELD_ENEMY and e.body.committing_attack()):
			return true
		if e.has("spawn_grace_left"):
			continue
		var dist := at.distance_squared_to(e.body.position)
		if dist < 72.0 ** 2:
			return true
		if dist <= 180.0 ** 2:
			near += 1
			if near > 2:
				return true
	for shot: Dictionary in field.web_shots:
		var start: Vector2 = field.actors.to_local(shot.position)
		var end: Vector2 = start + shot.direction * minf(240.0, float(shot.remaining) * 340.0)
		if Geometry2D.get_closest_point_to_segment(at, start, end).distance_squared_to(at) < 44.0 ** 2:
			return true
	for patch: Dictionary in field.spore_patches:
		if at.distance_to(field.actors.to_local(patch.position)) < 100.0:
			return true
	return false

func _on_screen(field, p: Vector2) -> bool:
	var viewport: Rect2 = field.get_viewport_rect()
	var pos: Vector2
	if is_instance_valid(field.hd_view):
		pos = field.hd_view.screen_at(p)
	else:
		pos = field.actors.get_global_transform_with_canvas() * p
	return pos.is_finite() and viewport.grow(-minf(viewport.size.x, viewport.size.y)*0.06).has_point(pos)

func _clear(field, at: Vector2, to: Vector2, height := .10) -> bool:
	var distance := at.distance_to(to)
	if distance < RANGE_MIN or distance > RANGE_MAX or not _on_screen(field,to) or not field._clip_line(at,to,10.0).is_equal_approx(to):
		return false
	if not is_instance_valid(field.hd_view):
		return true
	var world = field.hd_view.world_view
	var eye: Vector3 = world.camera.get_camera_transform().origin
	var target: Array[Vector3] = [world.surface_at(to) + Vector3.UP * height]
	# Reuse scenery's voxel test, without changing any object's opacity.
	var art = field._chunk_art.get(field.chunk_at(to))
	if not is_instance_valid(art):
		return false
	for group in art.projection.mesh_groups:
		if group.blocks(eye, target):
			return false
	return true

# A blind bend may show local debris, never an off-screen event indicator.
# Only use an already loaded navigation grid. Do not request a new chunk.
func _bend(field, at: Vector2, key: Vector2i, goal: Vector2, id: String) -> Dictionary:
	var grid: AStarGrid2D = field._chunk_nav.get(key,{}).get(8.0)
	if not grid or at.distance_to(goal) > 960.0:
		return {}
	var space = field._chunk_space[key]
	var a: Vector2i = space.point_cell(at)
	var b: Vector2i = space.point_cell(goal)
	if not grid.is_in_boundsv(a) or not grid.is_in_boundsv(b):
		return {}
	var path := grid.get_point_path(a,b)
	for i in range(mini(path.size()-2,14),5,-1):
		var point := path[i]
		if _clear(field, at, point):
			return {"id":id,"position":point,"kind":-1,"direction":at.direction_to(point),"chunk":key}
	return {}

func _choose(field, at: Vector2) -> Dictionary:
	var ev = field.world_events
	var key: Vector2i = field.chunk_at(at)
	if field.chunks.get(key,{}).get("major_event",false):
		return {}
	var gathering = field.quality_gathering
	if gathering and not gathering.target.is_empty():
		for i in mini(gathering.material_ids.size(), gathering.sites.size()):
			var s: Dictionary = gathering.sites[i]
			if gathering.material_ids[i] == gathering.target and not s.get("harvested",false) and s.has("position") and at.distance_to(s.position) < RANGE_MAX:
				# Tracking already has a local label. Do not stack a second lead.
				return {}
	var done: bool = field.boss_gate_progress != null and field.boss_gate_progress.completed.has(key)
	if not done:
		for site: Dictionary in ev._visible_sites:
			if site.chunk != key or not site.has("route_exit") or ev._spent.has(site.id) or _shown.has(site.id):
				continue
			if field.terrain_level_for(key + Vector2i(site.route_dir)) - field.level >= 2:
				continue
			if _clear(field, at, site.position,.44):
				return {"id":site.id, "position":site.position, "kind":site.kind, "direction":Vector2(site.route_dir), "chunk":key}
			var bend := _bend(field,at,key,site.position,site.id)
			if not bend.is_empty():
				return bend
	for site: Dictionary in ev._chunks.get(key,[]):
		if not site.has("route_exit") or not (done or ev._spent.get(site.id) == "completed") or _shown.has(site.id):
			continue
		var neighbor: Vector2i = key + site.route_dir
		if not field.chunks.has(neighbor) or field.encounter.flow.has_visited(neighbor) or field.terrain_level_for(neighbor) - field.level >= 2:
			continue
		var along := Vector2(site.route_dir) * 60.0
		var next: Vector2 = site.route_exit + along
		if not field._clip_line(site.route_exit-along,next,12.0).is_equal_approx(next):
			continue
		var bend := _bend(field,at,key,site.route_exit-along,site.id)
		if not bend.is_empty():
			bend.neighbor = neighbor
			return bend
	# Show a real opening only if the other side is loaded and safe. A seam
	# toward a known goal never grants that goal's discovery or reveals a type.
	var chunk: Dictionary = field.chunks.get(key,{})
	var best := {}
	var nearest := INF
	for dir: Vector2i in chunk.get("seams",{}):
		var adjacent := key + dir
		if not field.chunks.has(adjacent) or field.terrain_level_for(adjacent) - field.level >= 2:
			continue
		if field.encounter.flow.has_visited(adjacent):
			continue
		var seam: Dictionary = chunk.seams[dir]
		var id := "exit/" + str(seam.token)
		var to: Vector2 = seam.position - Vector2(dir)*60.0
		var beyond: Vector2 = seam.position + Vector2(dir)*60.0
		if _shown.has(id) or at.distance_to(to) >= nearest or not _clear(field, at, to):
			continue
		if not field._clip_line(to,beyond,12.0).is_equal_approx(beyond):
			continue
		nearest = at.distance_to(to)
		best = {"id":id, "position":to, "kind":-1, "direction":Vector2(dir), "chunk":key, "neighbor":adjacent}
	return best

func _still_visible(field, cue: Dictionary, at: Vector2) -> bool:
	if cue.chunk != field.chunk_at(at) or not _on_screen(field, cue.position):
		return false
	if cue.kind < 0:
		return field.chunks.has(cue.get("neighbor",cue.chunk))
	for site: Dictionary in field.world_events._visible_sites:
		if site.id == cue.id:
			return true
	return false

func _play(field, at: Vector2) -> Dictionary:
	if _active.is_empty():
		return {}
	var elapsed := _clock - _started
	if elapsed >= DURATION or not _still_visible(field, _active, at) or at.distance_to(_active.position) < 110.0:
		_active.clear()
		return {}
	_active.progress = elapsed / DURATION
	_active.strength = sin(PI * float(_active.progress))
	return _active

func tick(field, delta: float) -> Dictionary:
	if not field.stage_active or field.ended or not field.arena_gate.is_empty() or field.world_controls_blocked() or field.get_tree().paused or field.player.locked:
		_active.clear()
		_was_blocked = true
		return {}
	if _was_blocked:
		hold(0.6)
		_was_blocked = false
	_advance_clock(delta)
	var flow = field.encounter.flow
	var here: Vector2 = field.player.position
	if not _last.is_finite() or here.distance_to(_last) > 3.0:
		_last = here
		_moving_at = _clock
	var recovering: bool = flow.recovery_left > 0.0
	var window := str(flow.cycle) + ("e" if recovering else "w")
	if _window != window:
		_window = window
		_candidate.clear()
		_active.clear()
	var ev = field.world_events
	if field.quality_battle and (field.quality_battle.impact_time_left > 0.0 or not field.quality_battle.windup_visual.is_empty()):
		hold(0.6)
	var interacting: bool = field.field_events != null and field.field_events.charging
	if not ev or not field.route_sites_enabled or field._level_alchemy_pending or interacting \
			or flow.in_event or flow.watching_mine or flow.landing_left > 0.0 or field.nearest_gate \
			or (field.portal_ready and (recovering or field.boss_gate_reveal_age < 2.0)) \
			or (ev.state == ev.State.OFFERED and (not ev.quiet_offer() or here.distance_to(ev.center) <= ev.USE_RADIUS)):
		_active.clear()
		_candidate.clear()
		return {}
	var t: float = 4.0 - flow.recovery_left if recovering else flow.phase
	var first := 2.0 if recovering else 16.6
	var last := 3.2 if recovering else 19.0
	if t < first - OBSERVE or (flow.blocked() and not recovering) or (_active.is_empty() and (t > last or _played_window == window)):
		return {}
	if _active.is_empty() and (not _available() or _clock - _moving_at > 5.0 or _clock < _next_probe):
		return {}
	if _hazard(field,here):
		hold(0.6)
		return {}
	if not _active.is_empty():
		return _play(field,here)
	_next_probe = _clock + PROBE - 0.00001
	if _candidate.is_empty():
		_candidate = _choose(field,here)
		_start = here
		_observed = _clock
		return {}
	if not _still_visible(field, _candidate, here):
		_candidate.clear()
		return {}
	var movement := here - _start
	var dir := _start.direction_to(_candidate.position)
	var away := here.distance_to(_candidate.position) - _start.distance_to(_candidate.position)
	if away > 96.0 or (_clock - _observed + 0.00001 >= OBSERVE and movement.length() > 48.0):
		_played_window = window
		if movement.dot(dir) < movement.length()*0.5:
			_shown[_candidate.id] = true
		return {}
	if t < first or _clock - _observed + 0.00001 < OBSERVE or not _clear(field, here, _candidate.position,.44 if _candidate.kind >= 0 else .10):
		return {}
	_played_window = window
	_shown[_candidate.id] = true
	_times.append(_clock)
	_started = _clock
	_active = _candidate
	_candidate = {}
	return _play(field, here)

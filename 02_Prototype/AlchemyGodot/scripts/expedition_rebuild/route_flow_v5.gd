extends RefCounted
## One clock for the entire surface. An event consumes ordinary slots in time,
## but cannot age a stationary player's tier or earn multiple promotions.
const PRESSURE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const SWEEP := preload("res://scripts/expedition_rebuild/sweep_pressure_v5.gd")
const PURSUIT := preload("res://scripts/expedition_rebuild/pursuit_clock_v5.gd")
const SCHEDULE := [0.7, 4.0, 7.0, 10.5]
const PEAK := 30
const INTRO_STEP := 5
const REFILL_INTERVAL := [0.07, 0.06, 0.04, 0.05]
const REFILL_BURST := [10, 12, 14, 16]
const GROUP_HP := [1.0, 1.0, 1.05, 1.10]
const HP := [0.90, 1.0, 1.12, 0.75]
const DAMAGE := [0.90, 1.0, 1.0, 0.85]
const SPEED := [0.90, 1.0, 1.05, 1.05]
const HARVEST := 16.0
const DURATION := 20.0
const MAX_DURATION := 22.0
const CELL := 24.0
const NEW_GROUND := 480.0
const EPS := 0.000001
# Occupied slots gradually move to the next stretch of new ground. No debt
# accrues while idle: crossing a boundary cannot replay missed refills.
const FULL_PRESSURE := 12.5
const CLEAR_AFTER := 32.0
const FORWARD_AFTER := 6.0
const FORWARD_ONLY := 19.0
const LOOT_RADIUS_CELLS := 18 # 432 px, just beyond the usual 414 px fan.

var stagnant := 0.0
var pursued_chunks := {}
var _loot_center := Vector2i.ZERO
var _new_stretch := false

var cycle := 0
var intro_kills := -1
var returning_start := false
var phase := 0.0
var tier := 1
var recovery_left := 0.0
var landing_left := 0.0
var in_event := false
var spawn_batch := -1
var flank_used := false
var watching_mine := false
var charging := false
var sweep := SWEEP.new()
var pursuit := PURSUIT.new()
var spawning_pursuit := false

var _promote := false
var _no_progress := 0
var _protect_tier := false
var _cancelled := false
var _xp := false
var _elite := false
var _refill_left := 0.0
var _latest_hit := -10.0
var _prior_hit := -10.0
var _clock := 0.0
var _arrivals := {}
var _discoveries := {}
var _cells := {}
var _anchor := Vector2i.ZERO
var _last := Vector2i.ZERO
var _moving := false
var _distance := 0.0

func begin_event() -> void:
	if in_event:
		return
	in_event = true
	_cancelled = true
	_protect_tier = true
	_elite = false
	_xp = false
	_moving = false
	recovery_left = 0.0


func finish_event(success: bool) -> void:
	if not in_event:
		return
	in_event = false
	if success:
		_promote = true
		_next_cycle(0.0)
		recovery_left = 4.0


func has_visited(key: Vector2i) -> bool:
	return _arrivals.has(key)


func enter(key: Vector2i, gap: int) -> void:
	if _arrivals.has(key):
		return
	_arrivals[key] = true
	if key != Vector2i.ZERO and gap >= 2:
		landing_left = 3.0


func discover(id: String) -> void:
	if not id.is_empty() and not in_event and not _discoveries.has(id):
		_discoveries[id] = true
		_promote = true


# Only mark cells the player actually walked through. Streaming, camera,
# teleportation and a detour inside a timed event cannot fill the meter.
func travel(at: Vector2, field: Node = null) -> void:
	var cell := Vector2i((at / CELL).floor())
	if in_event:
		_moving = false
		return
	if _moving and cell == _last:
		return
	if not _moving or _last.distance_squared_to(cell) > 2:
		_new_stretch = false
		_anchor = cell
		_moving = true
		_last = cell
		_cells[cell] = true
		return
	var step := _last.distance_to(cell) * CELL
	_last = cell
	var fresh := not _cells.has(cell)
	if fresh:
		_cells[cell] = true
		_distance = minf(NEW_GROUND, _distance + step)
	if _distance >= NEW_GROUND and _far_enough(cell, field):
		_anchor = cell
		_distance = 0.0
		_promote = true
		_new_stretch = true
	# A lap collecting scattered loot may cross twenty new cells. Keep the
	# tier promotion, but release its pressure only on new ground beyond
	# this patch. Re-crossing an old edge does not unlock a second burst.
	if fresh and _new_stretch and (stagnant < HARVEST or cell.distance_squared_to(_loot_center) >= LOOT_RADIUS_CELLS ** 2):
		stagnant = 0.0
		_new_stretch = false


func _far_enough(cell: Vector2i, field: Node) -> bool:
	# A straight-line distance of ten cells is already a lower bound. For
	# folded paths check only the small neighborhood reachable in <10 steps.
	if _anchor.distance_squared_to(cell) >= 100:
		return true
	if cell == _anchor or not is_instance_valid(field):
		return false
	var frontier: Array[Vector2i] = [_anchor]
	var visited := {_anchor:true}
	for i in 9:
		var next: Array[Vector2i] = []
		for origin in frontier:
			for dir: Vector2i in [Vector2i.UP,Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT]:
				var neighbor := origin + dir
				if neighbor == cell:
					return false
				if not visited.has(neighbor):
					visited[neighbor] = true
					if field.lab_can_walk((Vector2(neighbor)+Vector2.ONE*.5)*CELL):
						next.append(neighbor)
		frontier = next
	return true


func _next_cycle(start: float) -> void:
	if not in_event:
		if _promote:
			tier = mini(tier + 1, 3)
			_no_progress = 0
		elif not _protect_tier:
			_no_progress += 1
			if _no_progress >= 2:
				tier = maxi(tier - 1, 0)
		_promote = false
	_protect_tier = in_event
	cycle += 1
	phase = maxf(0.0, start)
	_xp = false
	_cancelled = false
	_elite = false
	flank_used = false


func record_hit() -> void:
	_prior_hit = _latest_hit
	_latest_hit = _clock


func timed_elite() -> void:
	if not in_event and recovery_left <= 0.0 and phase < float(SCHEDULE[-1]):
		_elite = true


func step(delta: float, near_count: int) -> int:
	# A dropped frame consumes missed slots instead of replaying a burst.
	if delta <= 0.0:
		return -1
	_clock += delta
	_refill_left = maxf(0.0, _refill_left-delta)
	landing_left = maxf(0.0, landing_left-delta)
	if recovery_left > 0.0:
		var elapsed := minf(recovery_left, delta)
		recovery_left -= elapsed
		delta -= elapsed
		if delta <= EPS:
			return -1
	_protect_tier = _protect_tier or watching_mine or charging
	var before := phase
	phase += delta
	while phase + EPS >= DURATION:
		var end := DURATION
		if before >= DURATION or (not in_event and near_count > 6):
			end = MAX_DURATION if in_event or near_count > 6 else before
		if phase + EPS < end:
			break
		_next_cycle(phase-end)
		before = 0.0
	if blocked():
		return -1
	if before + EPS < HARVEST and phase + EPS >= HARVEST:
		_xp = true
	if phase + EPS >= HARVEST:
		return -1
	for i in range(SCHEDULE.size()-1, -1, -1):
		if before + EPS < SCHEDULE[i] and phase + EPS >= SCHEDULE[i]:
			return i
	return -1


func blocked() -> bool:
	return in_event or charging or recovery_left > EPS or _cancelled


func begin_departure(profile: ConfigFile) -> void:
	# last_id is written only by the successful inventory + checkpoint transaction.
	if not profile.get_value("entry", "guided_start", false):
		return
	returning_start = not String(profile.get_value("entry", "last_id", "")).is_empty()
	if not returning_start:
		intro_kills = 0


# Keep the first departure's 5/10/... teaching steps, including resumes.
# At the final step the regular clearing rule can safely take over.
func guide_active() -> bool:
	return intro_kills >= 0 and intro_kills < PEAK - INTRO_STEP


func advance_ground(delta: float) -> void:
	if not (blocked() or guide_active() or watching_mine or landing_left > EPS):
		if stagnant < HARVEST and stagnant + delta >= HARVEST:
			_loot_center = _last
			_new_stretch = false
		stagnant = minf(CLEAR_AFTER, stagnant + delta)


func forward_share() -> float:
	return smoothstep(FORWARD_AFTER, FORWARD_ONLY, stagnant)


func local_target() -> int:
	var peak := population_target()
	if stagnant <= FULL_PRESSURE:
		return peak
	if phase + EPS >= HARVEST:
		return 0
	return roundi(peak * (1.0 - smoothstep(FULL_PRESSURE, CLEAR_AFTER, stagnant)))


func population_target() -> int:
	if intro_kills >= 0:
		return mini(PEAK, INTRO_STEP + intro_kills - intro_kills % INTRO_STEP)
	if returning_start and cycle == 0 and phase < SCHEDULE[1]:
		return 10
	return PEAK


func record_ambient_kill() -> bool:
	if intro_kills < 0 or intro_kills >= PEAK - INTRO_STEP or in_event or charging:
		return false
	intro_kills += 1
	return intro_kills % INTRO_STEP == 0


func allow_pack() -> bool:
	return population_target() == PEAK and not blocked() and phase + EPS < HARVEST and landing_left <= EPS and pursuit.approach_left <= EPS


func recent_injuries() -> bool:
	return _clock - _prior_hit <= 3.0 + EPS


func collect_xp() -> bool:
	return _xp and not blocked() and phase < HARVEST+2.0-EPS


func attack_slots(base: Vector2i, level_id: StringName) -> Vector2i:
	if in_event:
		return base
	if cycle == 0 and level_id == &"pilgrimage_04":
		base.x = mini(base.x,2)
	if recovery_left > EPS or phase + EPS >= HARVEST:
		base.x = maxi(1,base.x-1)
	base.y = mini(base.x,base.y)
	return base


func chase_scale() -> float:
	# In the trough, open a gap even if the previous wave survived. Leave
	# strike timings, enemy shots, telegraphs and rune timers untouched.
	if in_event:
		return 1.0
	if recovery_left > EPS:
		return .65
	var rest := maxf(smoothstep(HARVEST - 0.5, HARVEST + 0.6, phase),
		1.0 - smoothstep(0.0, 1.6, phase) if cycle > 0 else 0.0)
	return lerpf(1.0, .45, rest)


func refill_plan(visible: int, low_hp: bool, nearby: int) -> Dictionary:
	# An empty screen after a big hit gets several quick arrivals. Recount
	# before each one instead of banking extra spawns for the next area.
	var deficit := local_target() - visible
	if deficit <= 0 or _refill_left > EPS or in_event or charging or recovery_left > EPS or landing_left > EPS:
		return {}
	if cycle == 0 and phase + EPS < SCHEDULE[0]:
		return {}
	var index := 0
	for i in range(1, SCHEDULE.size()):
		if phase + EPS >= SCHEDULE[i]:
			index = i
	var amount := int(REFILL_BURST[1 if watching_mine else tier])
	var interval := float(REFILL_INTERVAL[index])
	if deficit > 10:
		interval *= .5
	if phase + EPS >= HARVEST:
		interval *= 1.5
	if low_hp or recent_injuries() or nearby >= 12:
		amount = mini(amount, 6)
		interval = maxf(interval, .09)
	if _elite:
		amount = amount >> 1
		_elite = false
	# Replace isolated kills on the next tick. Throttle burst replacements,
	# particularly while a player is repeatedly taking damage.
	_refill_left = 0.0 if deficit <= 3 else interval
	if stagnant > FULL_PRESSURE:
		_refill_left = maxf(_refill_left, lerpf(.15, .85, smoothstep(FULL_PRESSURE, CLEAR_AFTER, stagnant)))
	return {"batch":mini(amount,deficit), "index":index}


func defer_blocked_refill() -> void:
	# Don't repeat a failed search every physics tick on a blocked crossing.
	_refill_left = .20


func multipliers(key: Vector2i, level: int, index: int) -> Vector3:
	var area := PRESSURE.terrain_level(key)
	var mods := PRESSURE.terrain_modifiers(area, level)
	if maxi(absi(key.x), absi(key.y)) == 1:
		mods = mods.min(Vector2(1.30, 1.10))
	var bonus := 1.0 if watching_mine or area - level >= 2 else float(GROUP_HP[tier])
	var speed := float(SPEED[index])
	if area > level:
		speed = minf(1.0, speed)
	var wave_hp := float(HP[index])
	if watching_mine or area - level >= 2:
		wave_hp = minf(wave_hp, 1.0)
	return Vector3(mods.x*bonus*wave_hp,mods.y*DAMAGE[index],speed)


func apply_ambient(entry: Dictionary, key: Vector2i, level: int) -> void:
	var scales := multipliers(key, level, spawn_batch)
	entry.hp *= scales.x
	entry.max_hp = entry.hp
	sweep.apply_at_birth(entry)
	entry.wilds_terrain_level = PRESSURE.terrain_level(key)
	entry.ambient_batch = spawn_batch
	entry.ambient_cycle = cycle
	entry.ambient_tier = 1 if watching_mine else tier
	var body = entry.body
	body.configure_difficulty(body.damage_multiplier*scales.y, body.speed_multiplier*scales.z)


func snapshot() -> Dictionary:
	return {"cycle":cycle, "phase":phase, "tier":tier, "recovery":recovery_left, "landing":landing_left,
		"stagnant":stagnant, "pursued_chunks":pursued_chunks.keys(),
		"loot_center":_loot_center, "new_stretch":_new_stretch,
		"intro_kills":intro_kills, "returning_start":returning_start,
		"sweep":sweep.snapshot(), "pursuit":pursuit.snapshot(),
		"progress":_promote, "idle":_no_progress, "protect":_protect_tier, "cancel":_cancelled, "xp":_xp,
		"flank":flank_used, "elite":_elite, "clock":_clock, "hits":Vector2(_prior_hit,_latest_hit),
		"refill_left":_refill_left, "arrivals":_arrivals.keys(), "discoveries":_discoveries.keys(),
		"cells":_cells.keys(), "anchor":_anchor, "last":_last, "moving":_moving, "distance":_distance}


func restore(data: Dictionary) -> void:
	if data.is_empty():
		return
	sweep.restore(data.get("sweep",{}))
	intro_kills = clampi(int(data.get("intro_kills", -1)), -1, PEAK - INTRO_STEP)
	returning_start = bool(data.get("returning_start", false))
	pursuit.restore(data.get("pursuit",{}))
	stagnant = clampf(float(data.get("stagnant", 0.0)), 0.0, CLEAR_AFTER)
	_loot_center = data.get("loot_center", data.get("last",Vector2i.ZERO))
	_new_stretch = data.get("new_stretch", false)
	pursued_chunks.clear()
	for key: Vector2i in data.get("pursued_chunks", []):
		pursued_chunks[key] = true
	if pursuit.sent > 0 and not data.has("pursued_chunks"):
		pursued_chunks[pursuit.home] = true
	cycle = maxi(0,int(data.get("cycle",0)))
	phase = clampf(float(data.get("phase",0.0)),0.0,MAX_DURATION)
	tier = clampi(int(data.get("tier",1)),0,3)
	recovery_left = float(data.get("recovery",0.0))
	landing_left = float(data.get("landing",0.0))
	_promote = data.get("progress",false)
	_no_progress = int(data.get("idle",0))
	_protect_tier = data.get("protect",false)
	_cancelled = data.get("cancel",false)
	_xp = data.get("xp",false)
	flank_used = data.get("flank",false)
	_elite = data.get("elite",false)
	_clock = float(data.get("clock",0.0))
	var hits: Vector2 = data.get("hits",Vector2(-10,-10))
	_prior_hit = hits.x
	_latest_hit = hits.y
	_refill_left = clampf(float(data.get("refill_left",0)),0.0,.3)
	_arrivals.clear()
	_discoveries.clear()
	_cells.clear()
	for key in data.get("arrivals",[]):
		_arrivals[key] = true
	for id in data.get("discoveries",[]):
		_discoveries[id] = true
	for cell in data.get("cells",[]):
		_cells[cell] = true
	_anchor = data.get("anchor",Vector2i.ZERO)
	_last = data.get("last",Vector2i.ZERO)
	_moving = data.get("moving",false)
	_distance = float(data.get("distance",0.0))

extends "res://scripts/skills/distillery_motion.gd"

const RECIPE := preload("res://scripts/skills/ability_recipe.gd")
const U := 64.0
const ARMOR := preload("res://scripts/skills/crystal_armor.gd")
const FORMS := ["ball","bottle","wall","hammer","ray","drop","line","ball","field","field",
	"spike","stone","shard","ray","guard","shot","ball","line","heal","wind"]
const LIFE := [1.5,1.5,2.4,1.3,0.81,1.25,1.8,2.8,2.4,2.6,1.1,2.2,1.8,0.32,6.0,1.6,2.6,1.6,2.2,2.4]

static func _targets(m, at: Vector2, reach: float, enemies: Array, one := false) -> Array:
	var list: Array = []
	var distances := PackedFloat64Array()
	var nearest := -1
	var best := INF
	var tied := false
	var range_sq := reach * reach
	for e: Dictionary in enemies:
		if not m._living(e):
			continue
		var dist := at.distance_squared_to(e.body.position)
		if not (dist <= range_sq):
			continue
		if one:
			if dist < best:
				best = dist
				nearest = list.size()
				tied = false
			elif dist == best:
				tied = true
		list.append(e)
		distances.append(dist)
	# Keep the original sort order for ties. Only skip sorting when the
	# unique nearest target is reachable, and never trace the same ray twice.
	var tested_first := one and nearest >= 0 and not tied
	if tested_first:
		var point: Vector2 = list[nearest].body.position
		if m._flight_clip(at, point).distance_squared_to(point) <= 1.0:
			return [list[nearest]]
	# Preserve the original comparison and insertion order, including ties.
	# Avoid reading two Node2D positions on every comparator call.
	var order := range(list.size())
	order.sort_custom(func(a: int, b: int): return distances[a] < distances[b])
	if one:
		for i in range(int(tested_first), list.size()):
			var e: Dictionary = list[order[i]]
			var pos: Vector2 = e.body.position
			if m._flight_clip(at,pos).distance_squared_to(pos)<=1.0: return [e]
		return []
	var visible: Array = []
	for i in range(order.size()-1,-1,-1):
		var e: Dictionary = list[order[i]]
		var point: Vector2 = e.body.position
		if m._flight_clip(at,point).distance_squared_to(point)<=1.0:
			visible.append(e)
	visible.reverse()
	return visible



static func _can_plant(m, context: Dictionary, origin: Vector2, at: Vector2) -> bool:
	var bounds: Rect2 = context.get("bounds", Rect2())
	if bounds.has_area() and not bounds.has_point(at):
		return false
	if not _ground_allowed(context, origin, at) or m._flight_clip(origin, at).distance_squared_to(at) > 0.04:
		return false
	var legal: Callable = context.get("gate_walk_clear", Callable())
	if legal.is_valid():
		return bool(legal.call(origin, at))
	var clear: Callable = context.get("valid_combo_ground", Callable())
	if clear.is_valid() and not clear.call(at):
		return false
	var walk: Callable = context.get("clip_walk", Callable())
	return not walk.is_valid() or Vector2(walk.call(origin, at)).distance_squared_to(at) <= 0.04

# Approach only supplies a bearing. Test short player-relative offsets, never
# snap the trap to a victim. Keep its runway empty where the terrain allows.
static func _intercept(m, origin: Vector2, bearing: Vector2, index: int, radius: float) -> Vector2:
	var line := index in [28,29,108]
	var offset := (1.45 if line else (1.0 if index in [88,98] else 1.32))*U
	# Do not place a line beyond an enemy already fighting in melee.
	var limit := INF
	for enemy in m.quality_enemies:
		if not m._living(enemy): continue
		var delta: Vector2 = enemy.body.position-origin
		if delta.dot(bearing)>0 and absf(delta.dot(bearing.orthogonal()))<24:
			limit = minf(limit,delta.dot(bearing)-16.0)
	var best := origin
	var best_gap := -INF
	for scale in [1.0,.62,.32,0.0]:
		if scale>0.0 and scale*offset>limit: continue
		var spot := origin+bearing*offset*float(scale)
		var gap := INF
		for enemy in m.quality_enemies:
			if not m._living(enemy): continue
			var delta: Vector2 = enemy.body.position-spot
			if line:
				var half := radius*(1.8 if index==108 else 1.0)
				var off := maxf(0.0,absf(delta.dot(bearing.orthogonal()))-half)
				gap = minf(gap, Vector2(delta.dot(bearing),off).length()-23.0)
			else:
				gap = minf(gap,delta.length()-radius)
		if gap<=best_gap or not _can_plant(m,m.quality_context,origin,spot): continue
		if gap>=14.0: return spot
		best_gap = gap
		best = spot
	return best

static func repeat_cast(m, s: Dictionary, origin: Vector2, enemies: Array, context: Dictionary) -> bool:
	var rt: SkillRuntime = s.runtime
	if not m.has_skill(rt.skill_id):
		return true
	m._repeat_cast = true
	m._repeat_chase = bool(s.get("kill_chain",false))
	m._repeat_branch = int(s.get("branch",0))
	m._family_cast = s.family_cast
	if not m._repeat_chase:
		var old: Dictionary = m.quality_runes.casts.get(s.family_cast.get("serial",0),{})
		if old.get("split",{}).get("uid","?")!=m.quality_runes._uid(rt.skill_id,"split"):
			m._repeat_cast = false
			m._repeat_branch = 0
			return true
		var choices := _targets(m,origin,rt.range_px()*m.stat_factor(rt,"cast_range"),enemies)
		var n := int(m._repeat_branch)
		if choices.size()>n:
			enemies = choices.slice(n)
	try_cast(m,rt,origin,enemies,context)
	m._repeat_cast = false
	m._repeat_chase = false
	m._repeat_branch = 0
	return true

# Pick a lane only once, before _begin_cast. A scattered pack should not
# divert a piercing shot into a lone straggler. Prefer the nearest on ties.
static func _crystal_lane(at: Vector2, choices: Array, reach: float, width: float) -> Dictionary:
	if choices.size()<3: return choices[0]
	# _targets already sorted these by distance and removed blocked enemies.
	var offsets: Array[Vector2] = []
	for e in choices: offsets.append(e.body.position-at)
	var best: Dictionary = choices[0]
	var score := -1.0
	for i in mini(12,offsets.size()):
		var axis := offsets[i].normalized()
		if axis.is_zero_approx(): continue
		var weight := 0.0
		for delta in offsets:
			if axis.dot(delta)<0.0 or absf(axis.cross(delta))>width: continue
			weight += 1.0 + .25*(1.0-delta.length_squared()/(reach*reach))
		if weight>score:
			best = choices[i]
			score = weight
	return best

static func _halo_limit(radius: float, reach: float) -> float:
	return minf(radius*3.35,124.0)*reach/(6.0*U)

# Roll around the caster, favouring legal placements whose rim cuts a pack.
# Empty space is allowed. Never snap the centre onto a monster or move it again.
static func _halo_center(m, at: Vector2, radius: float, reach: float, aim: Vector2) -> Vector2:
	var offsets: Array[Vector2] = []
	var outer := 2.8*radius+9.0
	var inner := 1.95*radius
	var limit := _halo_limit(radius,reach)
	for e in m.quality_enemies:
		if m._living(e) and at.distance_squared_to(e.body.position)<=(limit+outer)**2:
			offsets.append(e.body.position-at)
	var choice := at
	var score := -1.0
	var angle := randf()*TAU
	for i in 16:
		var v := Vector2.from_angle(angle+i*2.39996)*limit*randf_range(.36,1.0)
		# Two extra angles cover the very outside edge of the search
		# radius, where a uniformly random centre often misses a lone foe.
		if i>=14 and aim.length()>inner:
			var along := clampf(aim.length()-radius*2.34,limit*.38,limit)
			v = aim.normalized().rotated(randf_range(-.12,.12))*along
		var weight := randf()
		for delta in offsets:
			var dist := v.distance_squared_to(delta)
			if dist>=inner*inner and dist<=outer*outer: weight += 1.0
		if weight>score and _can_plant(m,m.quality_context,at,at+v):
			choice = at+v
			score = weight
	return choice

# Choose all the roots before the first hit. Skip enemies already covered by
# a root, so an overlapping pack cannot consume all three eruptions.
static func _thorn_sites(manager, first: Vector2, radius: float) -> Array[Vector2]:
	var sites: Array[Vector2] = [first]
	while sites.size()<3:
		var last := sites[-1]
		var nearest := Vector2.INF
		var distance := (radius*4.25)**2
		for e in manager.quality_enemies:
			if not manager._living(e): continue
			var point: Vector2 = e.body.position
			var gap := last.distance_squared_to(point)
			if gap>distance: continue
			var covered := false
			for site in sites:
				if site.distance_squared_to(point)<=(radius+9.0)**2:
					covered = true
					break
			if covered or not _ground_allowed(manager.quality_context,last,point): continue
			if manager._flight_clip(last,point).distance_squared_to(point)>1.0: continue
			distance = gap
			nearest = point
		if not nearest.is_finite(): break
		sites.append(nearest)
	return sites

static func try_cast(manager, skill: SkillRuntime, start: Vector2, foes: Array, context: Dictionary, delta := 0.0) -> bool:
	var index := int(skill.base.number)
	var host := String(skill.skill_id)
	var scheduled: bool = not manager._repeat_cast and skill.base.has("cast_when")
	var previous := skill.prepared_for
	if scheduled:
		skill.prepared_for = 0.0
		if not RECIPE.permits(skill.base.cast_when,context):
			return false
	if index in [195,198] or (index >= 141 and index <= 150):
		for pending in manager.active:
			var same_guard: bool = pending.get("form") == "guard" and pending.number == index
			if (same_guard or pending.get("runtime") == skill) and not pending.get("finished",false):
				return false
	var self_cast := index >= 181 or (index >= 141 and index <= 150)
	var runes = manager.quality_runes
	var reach: float = skill.range_px() * manager.stat_factor(skill,"cast_range")
	if index == 42: reach *= .76
	if index == 43: reach *= 1.25
	if index == 172: reach *= .76
	if index == 102: reach *= .86
	var aim_scale := 1.0
	if index in [101,109,110,133,168] and runes != null:
		aim_scale = runes.paths.projectile_factors(runes,host,0).x
	if index in [109,168]: reach *= manager.stat_factor(skill,"area_up")*aim_scale
	if index == 132: reach *= .84
	if index > 180 and index <= 190 and float(context.get("missing_health",1.0)) <= 0 and not manager.has_store_slot(host):
		return false
	var victim := {}
	if not self_cast:
		var group_aim: bool = not manager._repeat_cast and index in [101,102,105,110,111,112,113,114,115,116,117,119,120,121,122,125,126,130,131,132,134,135,137,138,140]
		var search := reach
		if index==133:
			var radius: float = skill.radius_px()*manager.stat_factor(skill,"area_up")*aim_scale
			search = minf(reach,_halo_limit(radius,reach)+radius*2.8)
		var wire: bool = index==6 and manager.rune_rank(host,"pierce")>0
		var tracking: bool = index==1 and manager.rune_rank(host,"tracking")>0
		var locked: bool = tracking and not runes.fire_lock.is_empty()
		var guided_orb := index in [161,162,163,164,166,167,169,170]
		var farthest: bool = wire or ((tracking or guided_orb) and manager.rune_rank(host,"pierce")>0)
		# Authored locks and pierce policies keep precedence over optional initial aim.
		farthest = farthest or (not locked and skill.base.get("target_order","native") == "far")
		var options := _targets(manager,start,search,foes,not group_aim and index!=160 and not farthest and not locked)
		if not options.is_empty():
			victim = options.back() if farthest else options[0]
			if locked:
				for candidate in options:
					if is_same(candidate,runes.fire_lock):
						victim = candidate
						break
			if index==160:
				# Prefer the nearest wounded target. Do not steer after launch.
				for e in options:
					if preload("res://scripts/skills/ether_needle.gd").wounded(e):
						victim = e
						break
			if group_aim:
				var lane := 19.0 if index>=131 else (26.0 if index<=110 else 37.0)
				if index in [101,110]:
					lane = 9.0+.31*skill.radius_px()*aim_scale*manager.stat_factor(skill,"area_up")
				victim = _crystal_lane(start,options,reach,lane)
		elif index not in SETUPS:
			return false
	var aim: Vector2 = context.get("facing",Vector2.RIGHT) if victim.is_empty() else start.direction_to(victim.body.position)
	if scheduled and not RECIPE.prepare(manager,skill,previous,delta,start,aim):
		return false
	if not manager._begin_cast(skill,aim):
		return false
	var cast: Dictionary = manager._family_cast
	if not manager._repeat_cast:
		skill.config.cast_index = int(skill.config.get("cast_index",0)) + 1
	cast.cycle = skill.config.get("cast_index",1)
	if not victim.is_empty() and start.distance_to(victim.body.position) > skill.range_px():
		manager.stat_trigger(skill,"cast_range",cast)
	_launch(manager,skill,start,victim,reach)
	return true

static func _launch(manager, skill: SkillRuntime, start: Vector2, victim: Dictionary, reach: float) -> void:
	var index := int(skill.base.number)
	var group := floori((index - 1) / 10.0)
	var cast: Dictionary = manager._family_cast
	var host := String(skill.skill_id)
	var runes = manager.quality_runes
	var serial := int(cast.get("serial",0))
	var goal: Vector2 = start if victim.is_empty() else victim.body.position
	var axis := start.direction_to(goal)
	if axis.is_zero_approx(): axis = manager.quality_context.get("facing",Vector2.RIGHT)
	if axis.is_zero_approx(): axis = Vector2.RIGHT
	var factors := Vector2.ONE
	if runes != null:
		factors = runes.paths.projectile_factors(runes,host,serial)
	var radius: float = skill.radius_px() * manager.stat_factor(skill,"area_up",cast)
	if scales_extent(index, group): radius *= factors.x
	# Aim at a damaging rim/rail instead of placing a solitary target in a hole.
	var ring_offset := float({12:.68,54:1.42,84:.81}.get(index,0.0))*radius
	var rail := float({14:.61,93:.54}.get(index,0.0))*radius
	if ring_offset>0 or rail>0:
		var shift := axis.orthogonal()*maxf(ring_offset,rail)
		var spot: Vector2 = manager._flight_clip(goal,goal+shift)
		if spot.distance_to(goal)<shift.length()*.94: spot = manager._flight_clip(goal,goal-shift)
		goal = spot
	# Choose a bearing once. A close target must not curl the path back toward us.
	if index in SETUPS:
		goal = _intercept(manager,start,axis.normalized(),index,radius)
	elif index == 133:
		goal = _halo_center(manager,start,radius,reach,goal-start)
	elif index in [26,96,168]:
		goal = start
	elif index==16:
		var distance := minf(reach,maxf(2.6*U,start.distance_to(goal)+radius*.8))
		goal = manager._flight_clip(start,start+axis*distance)
	elif index in FIXED_PATHS:
		goal = start+axis*reach
	var speed: float = maxf(1.0, float(skill.value("speed"))) * manager.stat_factor(skill,"shot_speed",cast)
	var moving: bool = manager.quality_context.get("moving",false)
	var life := float(skill.value("duration", LIFE[group]))
	var projectile := group in [0,7,11,12,15,16] and index!=168
	speed *= factors.y
	var area := group in [2,8,9] or index == 186
	if projectile: life = maxf(life, reach/speed+.42)
	match index:
		2: life = reach / (speed*.56) + .1
		5: life = 1.05/factors.y
		155,165: life = maxf(life,reach/speed+.55)
		7,9,18,78,80,118,128,129,168,169: life = 3.0
		39: life = 2.1
		58: life = 1.62
		38,48,69,108,109,139: life = 1.55
		55: life = maxf(life,.31+reach*factors.y/speed)
		94: life *= 1.45
		137: life = .46
		138,140: life = .8
		188: life = 5.0
		187,189,190,200: life = 5.6
		192: life = 1.05
		194: life = 3.9
	var form: String = FORMS[group]
	var travel := 0.0
	if index == 18:
		# A short toss still needs a visible arc.
		var speed_ratio := speed/maxf(1.0,float(skill.value("speed")))
		var airtime := clampf(start.distance_to(goal)/float(skill.value("speed")),.36,.55)
		travel = airtime/speed_ratio
	elif group in [1,8,9] and index != 20:
		travel = clampf(start.distance_to(goal)*factors.y/speed,.24 if group==8 else .13,.55)/factors.y
		if index == 19: travel *= .65
	if index==6: form = "fuse"
	if index==99: life *= .73
	if index in [168,186]: form = "field"
	if group in [14,18,19]: life *= manager.resonance_factor(skill,"duration",cast)
	var native_life := life
	if area:
		life += preload("res://scripts/skills/quality_rune_catalog.gd").stat_bonus("zone_time",manager.rune_rank(host,"zone_time",serial))
	if group==11: life = maxf(life,reach/(speed*.72)+.85)
	# Keep the slower projectile alive until the end of its actual path.
	if factors.y < 1.0:
		match index:
			6: life = maxf(life,.2+.78*float(skill.value("speed"))/speed)
			7,9,78,128,129,169: life = maxf(life,reach/speed+1.5)
			122,125,126: life = maxf(life,reach/(speed*.79)+.15)
			152: life = maxf(life,reach/(speed*.69)+.15)
	if index==118: life += .65
	if group==6:
		if index==68: life = maxf(life,reach*factors.y/speed+.55)/factors.y
		elif index==70: life = maxf(life,reach*1.7/speed+.1)
		else: life = maxf(life,reach/speed+.55)
	var state: Dictionary = manager.projectile_pool.acquire_shot() if projectile and manager.projectile_pool else {}
	state.kind = "projectile" if projectile else "distill"
	state.form = form
	state.number = index
	state.group = group
	state.runtime = skill
	state.origin = start
	state.birth = manager.quality_origin
	state.pos = goal if area and travel == 0 else start
	state.goal = goal
	state.age = 0.0
	state.left = life
	state.duration = life
	state.travel = travel
	state.elapsed = 0.0
	state.target = victim
	state.axis = axis
	state.dir = axis
	state.direction = axis
	state.radius = radius
	state.extent = radius
	if index==44: state.rail_offset = axis.orthogonal()*2.0*radius
	state.width = 12.0*factors.x
	state.speed = speed
	state.body_scale = factors.x
	state.velocity_scale = factors.y
	state.speed_ratio = speed/maxf(1.0,float(skill.value("speed")))
	state.power = 1.0
	state.height = 0.0
	state.progress = 0.0
	state.points = []
	state.finished = false
	state.dim = false
	state.reach = reach
	state.area = area
	state.touched = {}
	state.count = 0
	state.phase = 0
	state.next = .14 if index == 47 else 0.0
	state.moving = moving
	state.facing = manager.quality_context.get("facing",axis)
	if index==86:
		var drift: Vector2 = state.facing if moving else axis
		state.drift = axis if drift.is_zero_approx() else drift.normalized()
	state.injury = manager.injury_count
	state.bolts = manager.bolt_count
	state.cycle = cast.cycle
	state.native_life = native_life
	state.still = 0.0
	state.generation = manager._battle_generation
	if index == 106:
		state.radius = radius*.68
		state.sites = _thorn_sites(manager,goal,state.radius)
	elif index in [109,168]:
		# These spells have only a radial reach. Both range and area extend it.
		state.radius = reach
	if index in [1,2,5,6] and runes != null:
		preload("res://scripts/skills/fire_routes.gd").prepare(state,runes,host,serial)
	if index==159:
		state.radial = start.distance_to(goal)<=reach*.35
	if index == 83:
		# Lock the three landing points at cast time. A small crowd can
		# receive multiple vials, but overlapping pools share one hit tick.
		var choices := _targets(manager,start,reach,manager.quality_enemies)
		var spots: Array[Vector2] = []
		var longest := 0.0
		while spots.size() < 3 and not choices.is_empty():
			var picked: Dictionary = choices.pop_at(randi_range(0, choices.size()-1))
			if spots.is_empty(): state.target = picked
			spots.append(picked.body.position)
			longest = maxf(longest,start.distance_to(spots[-1]))
		if spots.is_empty(): spots.append(goal)
		var unique := spots.size()
		while spots.size()<3: spots.append(spots[spots.size()%unique])
		state.spots = spots
		goal = spots[0]
		state.goal = goal
		if travel > 0.0:
			state.travel = clampf(longest*factors.y/speed,.24,.55)/factors.y
		else:
			state.pos = goal
		if start != goal:
			axis = start.direction_to(goal)
			state.dir = axis
			state.axis = axis
			state.direction = axis
	if index == 10:
		var pulse_radius := radius*factors.x
		var near := 0
		for e in manager.quality_enemies:
			if manager._living(e) and start.distance_to(e.body.position) <= pulse_radius: near += 1
		state.nova = near >= 2
	if group == 14:
		state.layers = 2 if index == 143 else 1
		state.reform = 0.0
		state.plate = float(skill.value("shield"))
		state.origin_plate = state.plate
		state.next = .75
		if runes != null:
			runes.support.extra(runes,host,true)
		manager.resonance_event(skill,cast,"guard",state.plate*state.layers)
	if group == 19:
		state.gain = runes.support.movement_scale(runes,host,cast) if runes != null else 1.0
		if skill.base.has("origin_action"):
			state.gain *= float(skill.value("movement_factor",1.0))
		if runes != null: runes.support.on_mobility(runes,host,start,serial)
	if runes != null:
		runes.wave(serial).pull_radius = radius
		runes.wave(serial).aim_axis = axis
	manager._add_active(state)
	manager._emit_fx(skill,"distill",start,goal,state)

static func absorb(manager,state: Dictionary,amount: float,at: Vector2,toward: Vector2) -> float:
	return ARMOR.absorb(manager,state,amount,at,toward)

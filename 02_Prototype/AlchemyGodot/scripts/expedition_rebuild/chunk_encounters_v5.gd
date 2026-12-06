extends "res://scripts/expedition_lab/encounters.gd"
## Geography is stable, combat remains the project's existing pack/XP system.
const WILDS_PRESSURE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const ARRIVAL_WAIT := 0.70
const WILDS_LIVE_CAP := 54
const RETIRE_PULSE_RANGE := 1050.0
const REGROUP_SECONDS := 65.0
var _chunk_groups := {}
var _dormant := {}
var _residence := {}
var _pulse_ids := {}

func setup(source: Node, map: Dictionary) -> void:
	super.setup(source,map)
	_chunk_groups.clear()
	_dormant.clear()
	_pulse_ids.clear()
	_residence.clear()

func advance(delta: float) -> void:
	if delta<=0.0 or not is_instance_valid(field) or not is_instance_valid(field.player) or field.enemy_config==null:
		return
	_reap_owned()
	_retire_distant_pulses(field.player.position)
	_pulse(field.chunk_at(field.player.position),delta)
	super.advance(delta)

func _retire_distant_pulses(at: Vector2) -> void:
	for i in range(owned_enemies.size()-1,-1,-1):
		var e := owned_enemies[i]
		if not String(e.expedition_group).ends_with(":ambient"):
			continue
		if e.body.position.distance_squared_to(at)>RETIRE_PULSE_RANGE*RETIRE_PULSE_RANGE:
			field.enemies.erase(e)
			e.body.queue_free()
			owned_enemies.remove_at(i)

func local_pressure(key: Vector2i, level: int) -> Dictionary:
	return WILDS_PRESSURE.ambient(level,float(_residence.get(key,{}).get("age",0.0)))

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
	if memory.next>0.0:
		return
	var plan := local_pressure(key,field.level)
	var pressure := 1.0
	if field.world_events and field.world_events.state==field.world_events.State.ACTIVE:
		# Event mobs have their own large budget and do not borrow ordinary
		# spawns. A few existing ambient attackers remain, not a second horde.
		pressure=.54
	var local_count := 0
	var player_at: Vector2 = field.player.position
	for entry: Dictionary in owned_enemies:
		var body: Node2D = entry.get("body")
		if is_instance_valid(body) and (field.chunk_at(body.position)==key or player_at.distance_squared_to(body.position)<410.0*410.0):
			local_count+=1
	var count := mini(maxi(1,roundi(int(plan.batch)*pressure)),maxi(0,roundi(int(plan.cap)*pressure)-local_count))
	count=mini(count,maxi(0,WILDS_LIVE_CAP-owned_enemies.size()-2))
	memory.next=float(plan.interval)/sqrt(pressure)
	if count<=0:
		return
	var group: Dictionary = _groups[_pulse_ids[key]]
	var roller := RandomNumberGenerator.new()
	roller.seed=hash([_seed,key,int(memory.serial),"ambience"])
	memory.serial+=1
	var points := _pulse_positions(group.rect,player_at,count,roller)
	for i in points.size():
		var row = field.enemy_config.pick_row(field.level,roller.randf())
		if row==null:
			continue
		var entry := _spawn(group,points[i],int(row.kind),false,true,i)
		if not entry.is_empty():
			memory.spawned+=1
	if points.is_empty():
		memory.next=minf(float(memory.next),1.65)

func _pulse_positions(rect: Rect2, hero: Vector2, count: int, roller: RandomNumberGenerator) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	var heading := roller.randf()*TAU
	var inset := rect.grow(-26.0)
	var nearby: Array[Vector2] = []
	for entry: Dictionary in field.enemies:
		var mob: Node2D = entry.get("body")
		if is_instance_valid(mob) and mob.position.distance_squared_to(hero)<600.0*600.0:
			nearby.append(mob.position)
	for chance in count*15+20:
		var bearing := heading+roller.randf_range(-.72,.72)+((chance%2)*1.85) if chance<count*6 else roller.randf()*TAU
		var p := hero+Vector2.from_angle(bearing)*roller.randf_range(224.0,414.0)
		if not inset.has_point(p) or not _valid_position(p,hero,positions):
			continue
		if nearby.any(func(other: Vector2) -> bool: return p.distance_squared_to(other)<36.0*36.0):
			continue
		if not _reachable_pulse(hero,p):
			continue
		positions.append(p)
		if positions.size()>=count:
			break
	return positions

func _reachable_pulse(hero: Vector2, point: Vector2) -> bool:
	# A short checked bend is sufficient around a fence; do not spawn waves
	# behind an inaccessible island or on the other side of a river bank.
	if field._clip_line(hero,point,10.0).is_equal_approx(point):
		return true
	var n := hero.direction_to(point).orthogonal()
	for side in [-1.0,1.0]:
		var elbow := hero.lerp(point,.47)+n*float(side)*124.0
		if field._clip_line(hero,elbow,10.0).is_equal_approx(elbow) and field._clip_line(elbow,point,10.0).is_equal_approx(point):
			return true
	return false

func _recipe(group: Dictionary) -> Array[int]:
	var out := super._recipe(group)
	if not group.elite and group.has("wilds_key"):
		var coefficient := float(local_pressure(group.wilds_key,field.level).freshness)
		out.resize(maxi(2,roundi(float(out.size())*lerpf(.30,1.0,coefficient))))
	return out

func add_chunk(key: Vector2i, chunk: Dictionary, gate: Dictionary) -> void:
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
	_pulse_ids[key]=pulse
	ids.append(pulse)
	_chunk_groups[key] = ids
	if _dormant.has(key):
		restore(_dormant[key])
		_dormant.erase(key)

func retire_chunk(key: Vector2i) -> void:
	if not _chunk_groups.has(key):
		return
	var ids: Array = _chunk_groups[key]
	var pulse: String = _pulse_ids.get(key,"")
	var recent := snapshot()
	var carry := {"groups":{},"live":[]}
	for id: String in ids:
		if id!=pulse and recent.groups.has(id) and (recent.groups[id].state != "idle" or recent.groups[id].wave != 0):
			carry.groups[id] = recent.groups[id]
		_groups.erase(id)
		elite_states.erase(id)
	for record: Dictionary in recent.live:
		if record.group in ids and record.group!=pulse:
			carry.live.append(record)
	for i in range(owned_enemies.size()-1,-1,-1):
		var entry := owned_enemies[i]
		if entry.get("expedition_group","") in ids:
			field.enemies.erase(entry)
			if is_instance_valid(entry.body):
				entry.body.queue_free()
			owned_enemies.remove_at(i)
	if not carry.groups.is_empty():
		_dormant[key] = carry
	_pulse_ids.erase(key)
	_chunk_groups.erase(key)

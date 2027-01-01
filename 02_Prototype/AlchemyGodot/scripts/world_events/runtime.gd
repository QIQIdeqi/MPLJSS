extends RefCounted
## One optional encounter at a time. References to enemies are held by field, not saved.
const ROOT_GROUND=preload("res://scripts/world_events/root_ground.gd")
const Assay=preload("res://scripts/world_events/assay.gd")
var assay:Dictionary={}
var pending_assay:Dictionary={}
var tried_sites:Dictionary={}
var signal_lit:=false
var rush_until:=0.0

# Ordinary late-campaign salvage only. React during this encounter, then
# bind the nearby drops at key-down. A later kill is never picked up for free.
var _reaction_start:=-1

func _reactions() -> int:
	return field.quality_battle.pair_hits+field.quality_battle.beat

func hot_recovery() -> bool:
	if state!=State.ACTIVE or kind!=C.Kind.RECOVER or _reaction_start<0: return false
	if interaction.has("nearby"): return true
	return interaction.is_empty() and _reactions()>_reaction_start

func _salvage_name() -> String:
	if not is_instance_valid(field): return "遗物"
	return {&"manor_03":"种匣",&"pilgrimage_04":"灯芯盒",&"capital_05":"文书"}.get(field.level_id,"遗物")

func reactive_ground() -> bool:
	return state==State.ACTIVE and assay.get("site") in ["seep","rut","bloom"]

func sampling_cold() -> bool:
	return reactive_ground() and assay.action=="trace" and interaction.get("action") in ["activate","report"]

# The last pollinated flower feeds the next ones, then the planter.
# Use the same segment for sparks, ink and contact.
func trail_start() -> Vector2:
	return assay.get("pollen",center)

func trail_end(i:int) -> Vector2:
	if not assay.has("pollen"): return targets[i]
	if not done[i]: return targets[i]
	return center if all_finished() and targets[i]==trail_start() else trail_start()

func frozen_site(i:int) -> bool:
	return not done[i] or (assay.site=="bloom" and i!=assay.resolved_target)

# Frost protects the unpicked sites. A heat trail joins each site to the rack.
# Once all samples are ready, the last walk back remains part of the choice.
func root_contact(foe:Dictionary, foot:Vector2) -> void:
	if foe.has("root_touched") or not reactive_ground(): return
	var cold:bool=assay.action=="trace"
	var hit:=cold and all_finished() and ROOT_GROUND.touches(true,center,center,foot)
	if not hit:
		for i in targets.size():
			if cold and not frozen_site(i): continue
			if ROOT_GROUND.touches(cold,trail_start(),trail_end(i),foot):
				hit=true
				break
	if not hit: return
	var kit=field.quality_battle
	if ROOT_GROUND.touch(foe,cold,("sk_mist_flask" if cold else "sk_firewall") in kit.active):
		if cold: kit.root_ice_hits+=1
		field.burst(foot,ROOT_GROUND.ICE if cold else ROOT_GROUND.FIRE)
		if not assay.get("contact",false):
			assay.contact=true
			field.ground_receipt("霜阵冻住了追兵" if cold else "已沾火星 · 追击引爆",ROOT_GROUND.ICE if cold else ROOT_GROUND.FIRE,foot)

func root_rush() -> bool:
	if state!=State.ACTIVE: return false
	if assay.get("site")=="rut" and assay.action=="haste":
		for point in targets:
			if ROOT_GROUND.touches(false,center,point,field.player.position): return true
	return elapsed<rush_until

func channel_seconds() -> float:
	return 1.0 if assay.get("action")=="haste" or hot_recovery() else INTERACTION_SECONDS

func choose_assay(instance:int,slot:int) -> bool:
	if state!=State.OFFERED or next_instance!=instance or interaction_offer().get("id")!="event_open": return false
	var key:=Assay.site(self)
	if key=="" or tried_sites.has(key) or slot not in [-1,0,1]: return false
	pending_assay=Assay.option(key,slot,field.quality_battle.active)
	start()
	pending_assay={}
	if state!=State.ACTIVE: return false
	tried_sites[key]=true
	return true

const BOUNDARY := preload("res://scripts/world_events/boundary.gd")
const RegionStories := preload("res://scripts/world_events/region_stories.gd")
const C := preload("res://scripts/world_events/catalog.gd")
const KarmaDraw := preload("res://scripts/world_events/karma_draw.gd")
const Pressure := preload("res://scripts/world_events/pressure.gd")
const Placement := preload("res://scripts/world_events/placement.gd")
const Presentation := preload("res://scripts/world_events/presentation.gd")
const ChannelHUD := preload("res://ui/story_ui/event_channel_hud.gd")
const Fountain := preload("res://scripts/world_events/loot_fountain.gd")
const EnemyArrival := preload("res://scripts/world_events/enemy_arrival_fx.gd")
const EnemyRow := preload("res://levels/enemy_spawn_row.gd")
const DISCOVERY := 298.0
const USE_RADIUS := 72.0
const INTERACTION_SECONDS := 3.0
const FIRST_WALK := Vector2(16.2, 18.8)
const NEXT_WALK := Vector2(24.0, 34.0)
const OFFER_RETIRE_DISTANCE := 1190.0
const ACTIVE_LIMIT := 100.0
const ACTIVITY_RANGE := 620.0
const DEFEND_TIME := 25.0
const MAX_BUFF := 3
const DEFENSE_PROP := preload("res://art/crates.png")
enum State { NONE, OFFERED, ACTIVE, RESULT }

var field: Node2D
var view: Node2D
var channel: ChannelHUD
var fountain: Fountain
var pool: Array
var rng := RandomNumberGenerator.new()
var state := State.NONE
var _retry_sites: Dictionary = {}
var _retry_selected := false
var used := {}
var visited_cells := {}
var karma_draw := KarmaDraw.new()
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
var interaction: Dictionary = {}
var result := ""
var targets: Array[Vector2] = []
var done: Array[bool] = []
var armed: Array[bool] = []
var tokens: Array[Vector2] = []
var kill_count := 0
var carrier_kills := 0
var pressure_budget: Dictionary = Pressure.plan(1)
var escorts_spawned := false
var attack_slots_left := 0
var spawn_retry_at := 0.0
var objective_hp := 100.0
var stone_patch_used := false
var objective_art: Sprite2D
var waves := 0
var elite_live := false
var buffs := 0
var support_charge := 0.0

func setup(source: Node2D) -> void:
	field = source
	pool = C.POOLS.get(_catalog_level(), [])
	if pool.is_empty():
		return
	rng.seed = _event_seed() ^ 0x574f524c
	karma_draw.setup(pool, _event_seed() ^ String(_catalog_level()).hash())
	last_position = field.player.position
	visited_cells[Placement.visit_cell(last_position)] = true
	reset_distance(true)
	view = _event_presentation()
	view.runtime = self
	var interface := field.get_node("Interface")
	interface.add_child(view)
	channel = ChannelHUD.new()
	channel.runtime = self
	# The projected bar sits above the scene, not above the interface itself.
	interface.add_child(channel)
	fountain = Fountain.new()
	fountain.field = field
	interface.add_child(fountain)

# Provisioning is a policy; mechanics, UI and reward rules are shared.
func _event_presentation() -> Node2D:
	return Presentation.new()

func _pressure_plan() -> Dictionary:
	return Pressure.plan(field.level)

func _catalog_level() -> StringName:
	return &"greyford_01" if field.level_id==&"patrol_c02" else field.level_id

func _event_seed() -> int:
	return int(field.infinite_layout.seed_value)

func _mechanic_sites() -> Array[Vector2]:
	return Placement.plan_sites(field, center, kind, rng.randi_range(0, Placement.INTERACT_ROTATIONS - 1))

func _spawn_points(site: Vector2, count: int, sector: bool, occupied: Array[Vector2], preferred: Vector2) -> Array[Vector2]:
	return Placement.group_points(field, site, count, sector, rng.randf() * TAU, occupied, preferred)

func _spawn_scan_radius() -> float:
	return 380.0

func activity_outline() -> PackedVector2Array:
	return BOUNDARY.segments([BOUNDARY.circle(center, activity_range())])

func pursuit_areas() -> Array[Rect2]:
	# Normal event mobs leave with the event, not at a second distance.
	return []

func activity_range() -> float:
	return ACTIVITY_RANGE

# Only loose orbs already dropped during the first hunt. Keep walls, flight and pickup checks.
func gathers_orbs() -> bool:
	if kind!=C.Kind.INTERACT or not _investigation(): return false
	return (state==State.ACTIVE and not interaction.is_empty()) or (state==State.RESULT and all_finished() and not done.is_empty())

func _defense_damage_scale() -> float:
	# An early road encounter has neither the altar upgrades nor a full rack.
	return Pressure.RAIDER_STRIKE_SCALE * (0.5 if assay.get("action")=="glue" else 1.0) * (0.75 if field.level_id==&"trade_road_02" else 1.0)

func _can_patch() -> bool:
	if kind!=C.Kind.DEFEND or state!=State.ACTIVE or not is_instance_valid(field) or field.level_id!=&"trade_road_02" or stone_patch_used or objective_hp>75.0:
		return false
	var gathering=field.get("quality_gathering")
	return gathering!=null and gathering.road and gathering._road_sampled()

func _investigation() -> bool:
	if not is_instance_valid(field) or field.level_id!=&"greyford_01": return false
	var g=field.get("quality_gathering")
	return g!=null and g.errand and not g.first_trip and not field.save.get_value("trial","retry",false)

func white_root_site() -> bool:
	return kind==C.Kind.INTERACT and Assay.site(self)=="seep"

func name_for_site() -> String:
	if not is_instance_valid(field): return C.TITLES[kind]
	if field.level_id==&"patrol_c02":
		if field.town_done(&"c02_cleared"): return "哨兵的换药" if kind==C.Kind.INTERACT else "扫清伏兵"
		return "哨兵的求援" if kind==C.Kind.INTERACT else "解救巡逻队"
	var page := region_incident()
	return String(page[0]) if not page.is_empty() else C.TITLES[kind]

func region_incident() -> Array:
	if not is_instance_valid(field): return []
	return RegionStories.incident(field.level_id,kind,white_root_site(),uses_streamed_objectives(),uses_large_objectives())

func uses_streamed_objectives() -> bool: return false
func uses_large_objectives() -> bool: return false

# The physical landmark exists only while this exact offer can be played.
# A completed/failed site must never keep an interactive-looking marker.
func region_prop_visible() -> bool:
	return is_instance_valid(field) and RegionStories.OBJECTS.has(field.level_id) \
		and discovered and (state == State.OFFERED or state == State.ACTIVE)


func _probe_name() -> String:
	if not is_instance_valid(field): return "机关"
	match field.level_id:
		&"patrol_c02": return "路标"
		&"trade_road_02": return "车辙"
		&"manor_03": return "夜灯花"
		&"pilgrimage_04": return "灯龛"
	return "渗漏点" if white_root_site() else "机关"

func _probe_verb() -> String:
	if kind!=C.Kind.INTERACT: return "激活"
	match _probe_name():
		"车辙": return "比对"
		"夜灯花": return "授粉"
		"灯龛": return "点亮"
		"路标": return "辨认"
		"渗漏点": return "查验"
	return "激活"

func _probe_feedback(index:int) -> void:
	if kind!=C.Kind.INTERACT: return
	var findings:Array=[]
	match field.level_id:
		&"manor_03": findings=["花粉在指尖跳动。","隔着树篱，另一朵花也亮了。","三朵花一齐绽开，花心里藏着菌丝。"]
		&"patrol_c02": findings=["刻痕很新，刀口还没干。","同样的记号。小队从这里撤走了。","最后一支箭指向林间，远处有人呼救。"]
		&"trade_road_02": findings=["车辙里沾着银灰色石粉。","轮印在这里拐了个弯。","蛛丝上也有石粉。商队遇袭了！"]
		&"greyford_01":
			if white_root_site():
				findings=["黑斑也长在石缝里。","试剂冒泡了，雾气来自地下。","样本齐了 · 回取样架停步核对" if uses_streamed_objectives() else "样本齐了，黑雾正往一处汇聚。"]
				if assay.get("action")=="haste":
					rush_until=elapsed+2.5
					field._hero_receipt("热滴疾行 +30%",Color("ffbd72"),field.player.position)
					if not assay.has("axis"): field.burst(targets[index],ROOT_GROUND.FIRE)
				elif assay.get("action")=="trace":
					findings[1]="白根结霜了，站稳时伤害减半。"
	if assay.get("site")=="bloom" and assay.action=="haste":
		assay.pollen=targets[index]
		rush_until=elapsed+2.5
		field._hero_receipt("花火回到种植盆" if all_finished() else "花火接力 · 疾行 +30%",ROOT_GROUND.FIRE,targets[index])
	if assay.get("site")=="seep" and not assay.has("axis"):
		assay.axis=center.direction_to(targets[index])
		var side:=ROOT_GROUND.direction(assay.axis)
		var ground:="霜阵" if assay.action=="trace" else "火线"
		field.show_pickup_notice("首株在%s · 装瓶后，粮仓%s侧会生出%s"%[side,side,ground])
		print("ROOT_FIRST ",assay.action," ",side," ",assay.axis)
	elif not findings.is_empty():
		field.show_pickup_notice(findings[clampi(done.count(true)-1,0,2)])
		field.burst(targets[index],ROOT_GROUND.FIRE if assay.get("action")=="haste" else ROOT_GROUND.ICE)


func _recovery_position(at: Vector2) -> Vector2:
	return at if at.distance_to(center) <= Placement.ARENA - 20.0 else center

func _reward_landing(origin: Vector2, intended: Vector2, occupied: Array[Vector2]) -> Vector2:
	return Placement.payout_landing(field, origin, intended, occupied)

func _on_event_success() -> void:
	var repeated:bool=field.get("boss_gate_progress")!=null and field.boss_gate_progress.completed.has(coord)
	if field.on_world_event_completed(coord, center):
		result += " · Boss 门已出现"
	elif field.level_id==&"patrol_c02":
		if field.patrol_safe():
			result_left=5.0
			field.clear_webs()
			field.clear_combat_effects()
		result="找到队长了！他还活着。" if field.patrol_safe() else "哨兵指向林子。沿路找下一处动静。"
		if field.patrol_safe() and field.town_done(&"c02_cleared"): result="哨道上的伏兵清干净了。"
	elif field.get("quality_gathering") and field.quality_gathering.errand and not field.quality_gathering.first_trip:
		if field.quality_gathering.guided_departure():
			result += " · 药包已收好，随时可以回村交药"
		else:
			result += " · 首领门已显形" if field.portal_ready else " · 雾中传来了回响"
	elif field.get("quality_gathering") and field.quality_gathering.first_trip:
		result += " · 药屋委托的矿皮已可采集" if not field.quality_gathering.sites[1].get("harvested",false) else " · 继续寻找露水"
	elif field.level_id==&"trade_road_02" and field.get("quality_gathering") and field.quality_gathering.road and field.quality_gathering._road_sampled():
		if not field.portal_ready:
			result+=" · 本区已计，奖励照收。请去下一区" if repeated else " · 本区已计，还需调查 %d 区"%maxi(0,field.road_goal()-field.boss_gate_progress.completed.size())
	elif field.boss_gate_progress and not field.portal_ready:
		if repeated:
			result+=" · 本区已计，奖励照收。换区才推进"
		else:
			result+=" · 已调查 %d 区，前往下一区"%field.boss_gate_progress.completed.size()

func reset_distance(first: bool) -> void:
	var interval := FIRST_WALK if first else NEXT_WALK
	# Baseline speed is intentional: boosts shorten the walk, and time AFK never counts.
	distance_due = rng.randf_range(interval.x, interval.y) * field.player.WALK_SPEED
	if field.level_id==&"patrol_c02":
		distance_due *= 0.38 if first else 0.5
		if not first and signal_lit:
			distance_due *= 0.5
			signal_lit=false
	elif field.level_id==&"trade_road_02" and field.get("save") and field.save.get_value("trial","road_retry",false) and first:
		distance_due *= 0.5
	walked = 0.0
	retry_seconds = 0.0

func tick(delta: float) -> void:
	if pool.is_empty():
		return
	if is_instance_valid(fountain):
		fountain.advance(delta)
	if field.level_id==&"patrol_c02" and field.patrol_safe():
		result_left-=delta
		if result_left<=0.0 and not field.ended: field.finish(true)
		return
	var at: Vector2 = field.player.position
	var step := at - last_position
	last_position = at
	# This is the traversal memory for offer placement, not the encounter
	# distance counter. Standing/dashing never counts toward spawning speed.
	visited_cells[Placement.visit_cell(at)] = true
	if state == State.NONE:
		if _offer_near_retry(at):
			return
		if field.player.walked_this_frame and step.length() > 0.1 and step.length() <= 80.0 and delta > 0.0:
			walked += step.length()
			heading = heading.lerp(step.normalized(), minf(1.0, delta * 6.0)).normalized()
			retry_seconds -= delta
			if walked >= distance_due and retry_seconds <= 0.0:
				var next_kind := peek_next_kind()
				var point := Placement.choose(field, heading, used, rng, Placement.ARENA, visited_cells, next_kind)
				if point.is_finite():
					offer(point)
				else:
					retry_seconds = 0.4
	elif state == State.OFFERED:
		if not field.infinite_layout.active_chunks.has(coord) or at.distance_to(center) > OFFER_RETIRE_DISTANCE:
			interaction.clear()
			if discovered and not _retry_selected:
				used[coord] = true
			_retry_selected = false
			state = State.NONE
			reset_distance(not discovered and next_instance == 1)
		elif not discovered and at.distance_to(center) <= DISCOVERY:
			discovered = true
			_talent_discover()
	elif state == State.ACTIVE:
		_advance_attempt(delta, field.infinite_layout.active_chunks.has(coord), activity_range())
	elif state == State.RESULT:
		result_left -= delta
		if result_left <= 0.0:
			state = State.NONE
			reset_distance(false)
			_offer_near_retry(at)

func _advance_attempt(delta: float, chunk_loaded: bool, radius: float) -> void:
	if not chunk_loaded or field.player.position.distance_squared_to(center) > radius * radius:
		finish(false, "已离开事件范围")
		return
	elapsed = minf(elapsed + maxf(0.0, delta), active_limit())
	# A survival objective completes at exactly DEFEND_TIME, including
	# when a simulation step would otherwise cross the mastery deadline.
	if kind == C.Kind.DEFEND and elapsed >= DEFEND_TIME:
		elapsed = DEFEND_TIME
		tick_mechanic()
		return
	if elapsed >= active_limit():
		finish(false, "事件超时")
	else:
		tick_mechanic()
		_tick_interaction(delta)

func _offer_near_retry(at: Vector2) -> bool:
	var selected: Dictionary = {}
	var best := DISCOVERY * DISCOVERY
	for site: Dictionary in _retry_sites.values():
		if not field.infinite_layout.active_chunks.has(site.chunk):
			continue
		var distance := at.distance_squared_to(site.position)
		if distance <= best:
			best = distance
			selected = site
	if selected.is_empty():
		return false
	interaction.clear()
	next_instance += 1
	center = selected.position
	coord = selected.chunk
	kind = selected.kind
	discovered = true
	_talent_discover()
	_retry_selected = true
	state = State.OFFERED
	return true

func _on_event_retry() -> void:
	_retry_sites[center] = {"chunk":coord,"kind":kind,"position":center}

func peek_next_kind() -> int:
	if _investigation(): return C.Kind.INTERACT
	if field.level_id==&"patrol_c02":
		return C.Kind.INTERACT if field.boss_gate_progress.completed.is_empty() else C.Kind.WAVES
	return karma_draw.peek()

func offer(at: Vector2) -> void:
	_retry_selected = false
	interaction.clear()
	next_instance += 1
	center = at
	coord = field.chunk_at(at)
	kind = peek_next_kind() if field.level_id==&"patrol_c02" or _investigation() else karma_draw.take()
	discovered = false
	state = State.OFFERED

## Only an existing encounter may advertise a location; a result uses the
## normal result banner and no longer occupies the navigation channels.
func has_navigation_marker() -> bool:
	return (state == State.OFFERED or state == State.ACTIVE) and kind >= 0 and kind < C.TITLES.size()

func navigation_target() -> Vector2:
	return center

func talent_site_key() -> String:
	return "%s:%d:%d:%d" % [field.level_id, roundi(center.x), roundi(center.y), kind]

func _talent_discover() -> void:
	if field.has_method("talent_discover_site"):
		field.talent_discover_site(talent_site_key())

func _compass_caption() -> String:
	return field.talent_site_caption(talent_site_key()) if discovered and field.has_method("talent_site_caption") else ""

func offer_caption() -> String:
	# Do not spoil the selected encounter until the player opens the event.
	if state==State.OFFERED:
		var key:=Assay.site(self)
		if key!="" and not tried_sites.has(key): return "滴试 · "+str(Assay.SITES[key][0])
	return "开启事件" + _compass_caption() if state == State.OFFERED else ""

## Query the same nearest actionable target for the HUD and F. The click
## path revalidates it; a moving player cannot activate a stale button.
func interaction_offer() -> Dictionary:
	if not interaction.is_empty():
		return {}
	var at: Vector2 = field.player.position
	if state == State.OFFERED and at.distance_to(center) <= USE_RADIUS:
		return {"id":"event_open", "label":offer_caption(), "point":center}
	if state != State.ACTIVE or (field.player.dodge > 0.0 and not field.player.forced_motion):
		return {}
	if _can_patch() and at.distance_to(center)<=USE_RADIUS:
		return {"id":"stone_patch","label":"石粉修补","point":center}
	if kind == C.Kind.INTERACT or kind == C.Kind.ALTARS:
		var index := closest_pending(at, targets)
		if index >= 0:
			return {"id":"activate", "label":_probe_verb(), "point":targets[index], "index":index}
	elif kind == C.Kind.RECOVER:
		var index := closest_pending(at, tokens, false)
		if index >= 0:
			return {"id":"recover", "label":"余温回收" if hot_recovery() else "回收", "point":tokens[index], "index":index}
	return {}

func interact() -> bool:
	# Repeated F consumes the event action without resetting the active channel.
	if not interaction.is_empty():
		return true
	var offer := interaction_offer()
	if offer.is_empty():
		return false
	if offer.id=="stone_patch":
		stone_patch_used=true
		objective_hp=minf(100.0,objective_hp+30.0)
		field.burst(center,Color("#70eed9"))
		field.show_pickup_notice("石粉封住裂缝 · 药箱耐久恢复至 %d%%，石样仍可寻门"%ceili(objective_hp))
		return true
	if offer.id == "event_open":
		if Assay.inspect(self): return true
		start()
		return state == State.ACTIVE
	return _begin_interaction(offer.id, offer.index, offer.point)

func _begin_interaction(action: String, index: int, point: Vector2) -> bool:
	if field.player.dodge > 0.0 and not field.player.forced_motion:
		return false
	var warm:=action=="recover" and hot_recovery()
	# An F press can arrive between key-up and the next physics sample.
	interaction = {"action":action, "index":index, "point":point, "elapsed":0.0,
		"instance":next_instance,"released":field.player.ordinary_motion and _movement_released()}
	if warm:
		var at:Vector2=field.player.position
		interaction.nearby=tokens.filter(func(item:Vector2): return at.distance_to(item)<=USE_RADIUS)
	return true

## Keep the same object selected by F, independent of knockback or a nearer object.
## If that object retires, neither the bar nor the completion may jump to another one.
func interaction_point() -> Vector2:
	if interaction.is_empty() or interaction.instance != next_instance:
		return Vector2.INF
	var point: Vector2 = interaction.point
	match interaction.action:
		"activate":
			var index: int = interaction.index
			if state == State.ACTIVE and kind in [C.Kind.INTERACT, C.Kind.ALTARS] \
				and index >= 0 and index < targets.size() and index < done.size() and targets[index] == point and not done[index]:
				return point
		"recover":
			if state == State.ACTIVE and kind == C.Kind.RECOVER and tokens.has(point):
				return point
	return Vector2.INF

func _movement_released() -> bool:
	return Input.get_vector("move_left","move_right","move_up","move_down").is_zero_approx() and not Input.is_action_pressed("dodge")

func _tick_interaction(delta: float) -> void:
	if interaction.is_empty():
		return
	# Use actual voluntary movement, not HP loss or forced hit displacement.
	# A cancelled channel changes no target, timer, reward or event step.
	var displaced_by_damage: bool = field.player.forced_motion or field.player.knockback_time > 0.0
	if not interaction_point().is_finite() or field.player.dead:
		interaction.clear()
		return
	var released:bool=interaction.get("released",false)
	if released: interaction.erase("released")
	if not displaced_by_damage and (field.player.ordinary_motion or field.player.dodge>0.0):
		if released and field.player.dodge<=0.0 and _movement_released():
			return # One stale frame grants no progress and cannot restart the grace.
		interaction.clear()
		return
	interaction.elapsed = minf(channel_seconds(), float(interaction.elapsed) + maxf(0.0, delta))
	if float(interaction.elapsed) < channel_seconds() - 0.00001:
		return
	var completed := interaction
	interaction = {}
	if completed.instance != next_instance:
		return
	var index: int = completed.index
	match completed.action:
		"activate":
			if state == State.ACTIVE and index >= 0 and index < done.size() and not done[index]:
				done[index] = true
				_probe_feedback(index)
				if all_finished():
					if kind == C.Kind.INTERACT:
						_on_probes_complete()
					else:
						tick_mechanic()
		"recover":
			var token := tokens.find(completed.point)
			if state == State.ACTIVE and token >= 0:
				tokens.remove_at(token)
				if completed.has("nearby"):
					var batch:Array=completed.nearby
					batch.erase(completed.point)
					for other:Vector2 in batch:
						if other in tokens:
							tokens.erase(other)
							field.burst(other,Color("ffba62"))
					field.burst(completed.point,Color("ffba62"))
				if carrier_kills == Pressure.RECOVERY_ITEMS and tokens.is_empty():
					finish(true)

		_:
			_resolve_extra_channel(completed)

func _on_probes_complete() -> void:
	finish(true)

func _resolve_extra_channel(_completed:Dictionary) -> void:
	pass

# Use the same pending list as the interaction. The compass keeps the event centre.
# Only enemies tied to this instance can finish its objective. Keep ordinary
# spawns out of the bearing and the overhead mark.
func focus_enemy(here:Vector2,sector:=-1) -> Vector2:
	if not is_instance_valid(field) or state!=State.ACTIVE: return Vector2.INF
	if kind not in [C.Kind.SECTORS,C.Kind.WAVES,C.Kind.RECOVER,C.Kind.EMPOWERED,C.Kind.DEFEND,C.Kind.ALTARS]:
		return Vector2.INF
	var nearest:=Vector2.INF
	var score:=INF
	for entry in field.enemies:
		if entry.get("world_event",-1)!=next_instance or not is_instance_valid(entry.body): continue
		if sector>=0 and entry.get("event_sector",-1)!=sector: continue
		if kind==C.Kind.RECOVER and entry.event_role!="carrier": continue
		if kind==C.Kind.EMPOWERED and entry.event_role!="support": continue
		var point:Vector2=entry.body.position
		var d:=point.distance_squared_to(center if kind==C.Kind.DEFEND else here)
		if d<score:
			score=d
			nearest=point
	return nearest

func _target_step(here:Vector2,caption:String,sector:=-1) -> Dictionary:
	var target:=focus_enemy(here,sector)
	if not target.is_finite(): return {}
	var step:={"text":caption}
	if here.distance_to(target)>150 and center.distance_to(target)<activity_range()-40:
		step.offset=target-here
	return step

func field_step(here:Vector2, key:String) -> Dictionary:
	if state!=State.ACTIVE: return {}
	if sampling_cold(): return {"text":"冷滴护身 · 站稳时伤害减半"}
	if not interaction.is_empty() and gathers_orbs(): return {"text":"保持静止 · 试剂正吸引附近的经验球"}
	if interaction.has("nearby"): return {"text":"借余温收回%s ×%d · 请站稳"%[_salvage_name(),interaction.nearby.size()]}
	if not interaction.is_empty(): return {"text":"正在"+("回收" if interaction.action=="recover" else _probe_verb())+" · 站稳，移动会中断"}
	if _can_patch():
		if here.distance_to(center)<=USE_RADIUS: return {"text":"按 %s 用石粉修补药箱 · 限一次"%key}
		return {"text":"回药箱旁用石粉修补","offset":center-here}
	if kind==C.Kind.WAVES: return _target_step(here,"击退金标伏兵")
	if kind==C.Kind.DEFEND: return _target_step(here,"拦住靠近物资的袭击者")
	if kind==C.Kind.EMPOWERED: return _target_step(here,"先击倒为首领增援的魔物")
	if kind==C.Kind.RECOVER and tokens.is_empty():
		var caption:="击倒携带%s的魔物"%_salvage_name()
		if _reaction_start>=0:
			if hot_recovery(): caption+=" · 余温已生效"
			elif field.quality_battle.active.size()==5: caption+=" · 共鸣可加速回收"
			elif preload("res://scripts/trial_battle.gd").can_react(field.quality_battle.active): caption+=" · 双药反应可加速回收"
		return _target_step(here,caption)
	var collect:=kind==C.Kind.RECOVER
	if not collect and kind not in [C.Kind.INTERACT,C.Kind.ALTARS,C.Kind.SECTORS]: return {}
	var points:=tokens if collect else targets
	var i:=closest_pending(here,points,not collect,INF)
	if i<0: return {}
	var to:Vector2=points[i]-here
	if kind==C.Kind.SECTORS:
		var active_guard:=_road_guard()
		if active_guard>=0: i=active_guard
		if armed[i]:
			var threat:=_target_step(here,"击败金标守卫",i)
			return threat if not threat.is_empty() else {"text":"击败清剿区内的事件敌人"}
		return {"text":"靠近清剿区","offset":to}
	var item:=_salvage_name() if collect else ("祭坛" if kind==C.Kind.ALTARS else _probe_name())
	if collect and hot_recovery():
		if to.length()>USE_RADIUS: return {"text":"药剂还有余温 · 靠近"+item,"offset":to}
		var amount:=tokens.filter(func(p:Vector2): return here.distance_to(p)<=USE_RADIUS).size()
		return {"text":"余温 · 按 %s 回收%s ×%d · 站稳 1 秒"%[key,item,amount]}
	if to.length()<=USE_RADIUS:
		return {"text":"停步按 %s %s%s · 站稳 %d 秒"%[key,"回收" if collect else _probe_verb(),item,int(channel_seconds())]}
	return {"text":item,"offset":to}

func _road_guard() -> int:
	if is_instance_valid(field) and field.level_id==&"trade_road_02":
		for i in armed.size():
			if armed[i] and not done[i]: return i
	return -1

func closest_pending(at: Vector2, points: Array[Vector2], check_done := true, radius:=USE_RADIUS+0.001) -> int:
	var best := -1
	var distance := radius
	for i in points.size():
		var d := points[i].distance_to(at)
		if (not check_done or not done[i]) and d < distance:
			distance = d
			best = i
	return best

func all_finished() -> bool:
	return not done.has(false)

func start() -> void:
	if state != State.OFFERED:
		return
	var sites: Array[Vector2] = []
	if Placement.has_spaced_sites(kind):
		# Pick only from the checked orientations. Terrain is deterministic
		# even when part of the encounter spans a streamed chunk seam.
		sites = _mechanic_sites()
		if sites.is_empty():
			return
	interaction.clear()
	discovered = true
	_talent_discover()
	used[coord] = true
	state = State.ACTIVE
	_reaction_start=-1
	if kind==C.Kind.RECOVER and not uses_large_objectives() and field.has_method("is_campaign_stream") and field.quality_battle and field.level_id in [&"manor_03",&"pilgrimage_04",&"capital_05"]:
		_reaction_start=_reactions()
	if field.has_method("candidate_audio_event"):
		field.candidate_audio_event(true)
	assay=pending_assay
	rush_until=0.0
	elapsed = 0.0
	waves = 0
	result = ""
	result_left = 0.0
	support_charge = 0.0
	_retry_selected = false
	kill_count = 0
	carrier_kills = 0
	pressure_budget = _pressure_plan()
	stone_patch_used=false
	if kind==C.Kind.DEFEND and field.level_id==&"trade_road_02":
		pressure_budget.raider=maxi(1,int(pressure_budget.raider)-1)
	if kind==C.Kind.SECTORS and field.level_id==&"trade_road_02":
		pressure_budget.sector=maxi(1,int(pressure_budget.sector)-1)
	escorts_spawned = false
	attack_slots_left = 0
	spawn_retry_at = 0.0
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
			for site in sites:
				targets.append(site)
				done.append(false)
				armed.append(false)
	Assay.apply(self)
	if kind in [C.Kind.WAVES,C.Kind.DEFEND,C.Kind.RECOVER,C.Kind.EMPOWERED]:
		tick_mechanic()

func tick_mechanic() -> void:
	if kind == C.Kind.DEFEND and elapsed >= DEFEND_TIME:
		finish(true)
		return
	if elapsed < spawn_retry_at:
		return
	match kind:
		C.Kind.WAVES:
			if mobs().is_empty() and waves < Pressure.WAVE_COUNT:
				if spawn_group(center, Pressure.wave_size(waves, pressure_budget), "wave", -1, 0.86) > 0:
					waves += 1
		C.Kind.SECTORS:
			for i in targets.size():
				if _road_guard()>=0: break
				if not armed[i] and field.player.position.distance_to(targets[i]) <= 69.0:
					armed[i] = spawn_group(targets[i], int(pressure_budget.sector), "sector", i, 0.92) > 0
		C.Kind.ALTARS:
			if all_finished() and not elite_live:
				_spawn_leader("escort", int(pressure_budget.altar_escort), 2.5)
		C.Kind.RECOVER:
			if waves == 0 and spawn_group(center, int(pressure_budget.recovery), "carrier", -1, 0.9) > 0:
				waves = 1
		C.Kind.DEFEND:
			if waves < Pressure.RAID_COUNT and elapsed >= waves * 8.0 and spawn_group(center, int(pressure_budget.raider), "raider") > 0:
				waves += 1
		C.Kind.EMPOWERED:
			if not elite_live:
				if _spawn_leader("support", int(pressure_budget.support), 3.4):
					support_charge = elapsed + support_charge_delay(true)
			elif elapsed >= support_charge and buffs < MAX_BUFF:
				support_charge = elapsed + support_charge_delay(false)
				var elite := mobs("elite")
				if not elite.is_empty() and not mobs("support").is_empty():
					buffs += 1
					var entry: Dictionary = elite[0]
					var body: Node2D = entry.body
					body.configure_difficulty(float(entry.event_base_damage) * (1.0 + _support_damage_per_stack() * buffs), body.speed_multiplier + 0.045)
					entry.hp = minf(entry.max_hp, float(entry.hp) + float(entry.max_hp) * 0.1)
					field.burst(body.position, Color("#dd94ed"))

func support_charge_delay(first: bool) -> float:
	return Pressure.CHARGE_FIRST if first else Pressure.CHARGE_REPEAT

func _support_damage_per_stack() -> float:
	return 0.22

func _spawn_leader(role: String, escort_count: int, hp_scale: float) -> bool:
	if not escorts_spawned:
		escorts_spawned = spawn_group(center, escort_count, role, -1, 0.72) > 0
	if escorts_spawned:
		elite_live = spawn_group(center, 1, "elite", -1, hp_scale) == 1
	return elite_live

func mobs(role := "") -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entry: Dictionary in field.enemies:
		if entry.get("world_event", -1) == next_instance and (role.is_empty() or entry.event_role == role):
			found.append(entry)
	return found

func spawn_group(site: Vector2, count: int, role: String, sector := -1, hp_scale := 1.0) -> int:
	var active := mobs()
	if active.size() + count > int(pressure_budget.live_cap):
		return 0
	var roster: Array = C.ROSTER[_catalog_level()]
	var occupied: Array[Vector2] = []
	var scan_sq := _spawn_scan_radius() ** 2
	for entry: Dictionary in field.enemies:
		if is_instance_valid(entry.body) and entry.body.position.distance_squared_to(site) < scan_sq:
			occupied.append(entry.body.position)
	var points := _group_spawn_points(site, count, role, occupied)
	if points.size() != count:
		spawn_retry_at = elapsed + 0.25
		return 0

	# A placement is all-or-nothing: no invisible partial groups or kill quotas.
	var new_group: Array[Dictionary] = []
	for i in count:
		var monster := _pick_group_kind(roster, role, i)
		var row = field.enemy_config.row_for_kind(monster)
		var member_role := "escort" if role == "carrier" and i >= Pressure.RECOVERY_ITEMS else role
		var entry: Dictionary = field.add_enemy_at(row, points[i], hp_scale, false, true)
		if entry.is_empty():
			for pending in new_group:
				field.enemies.erase(pending)
				field.retire_enemy(pending)
			spawn_retry_at = elapsed + 0.25
			return 0
		entry.hp = minf(float(entry.hp), Pressure.health_ceiling(member_role, field.level, field.basic_bolt_damage()))
		if assay.get("action")=="scorch" and role=="wave": entry.hp*=0.6
		entry.max_hp = entry.hp
		entry.merge({"world_event": next_instance, "event_role": member_role, "event_sector": sector,
			"event_base_damage": entry.body.damage_multiplier, "event_anchor": site})
		_configure_event_member(entry, row, member_role)
		new_group.append(entry)
	for entry in new_group:
		EnemyArrival.begin(entry)
	return count

func _group_spawn_points(site: Vector2, count: int, role: String, occupied: Array[Vector2]) -> Array[Vector2]:
	var points: Array[Vector2] = []
	if role == "elite" and kind == C.Kind.ALTARS:
		# The sealed center is a fixed objective, not a random pack location.
		# If the player is standing on it, wait for a step clear of the seal.
		if field.player.position.distance_to(center) >= 75.0:
			points.append(center)
	else:
		var preferred := center.direction_to(site) if role == "sector" else Vector2.ZERO
		points = _spawn_points(site, count, role == "sector", occupied, preferred)
	return points

func _configure_event_member(entry: Dictionary, _row: Resource, member_role: String) -> void:
	if member_role == "elite":
		entry.body.set_farm_elite()

func _pick_group_kind(roster: Array, role: String, slot: int) -> int:
	if role == "raider":
		return 0 # Melee that can actually damage the guarded object.
	if role == "elite":
		return int(roster[1])
	var index := (slot + waves) % roster.size()
	if EnemyRow.is_ranged(roster[index]) and slot % 3 != 0:
		# Keep melee as the bulk of the group where the region provides it.
		for candidate: int in roster:
			if not EnemyRow.is_ranged(candidate):
				return candidate
	return int(roster[index])

func refresh_attack_budget() -> void:
	if state != State.ACTIVE:
		return
	var committed := 0
	for entry in mobs():
		if entry.event_role != "elite" and is_instance_valid(entry.body) and entry.body.committing_attack():
			committed += 1
	attack_slots_left = maxi(0, int(int(pressure_budget.attack_slots)) - committed)

func reserve_attack() -> bool:
	if attack_slots_left <= 0:
		return false
	attack_slots_left -= 1
	return true

func raid_target(entry: Dictionary) -> bool:
	return state == State.ACTIVE and entry.get("world_event", -1) == next_instance and entry.get("event_role") == "raider"

func hit_objective(amount: float, _direction: Vector2) -> void:
	if state != State.ACTIVE or field.player.position.distance_to(center) > activity_range():
		return
	objective_hp = maxf(0.0, objective_hp - amount * _defense_damage_scale())
	field.burst(center, Color("#e59e71"))
	if objective_hp <= 0.0:
		finish(false, "守卫目标已损毁")

func enemy_defeated(entry: Dictionary, at: Vector2) -> void:
	if state != State.ACTIVE or entry.get("world_event", -1) != next_instance:
		return
	kill_count += 1
	match kind:
		C.Kind.WAVES:
			if waves == Pressure.WAVE_COUNT and mobs().is_empty():
				finish(true)
		C.Kind.SECTORS:
			var i: int = entry.event_sector
			var remaining := mobs("sector").any(func(other: Dictionary) -> bool: return other.event_sector == i)
			if not remaining:
				done[i] = true
			if all_finished():
				finish(true)
		C.Kind.RECOVER:
			if entry.event_role == "carrier":
				carrier_kills += 1
				# Keep tokens discoverable in the validated arena even if a carrier died far out.
				tokens.append(_recovery_position(at))
		C.Kind.ALTARS, C.Kind.EMPOWERED:
			if entry.event_role == "elite":
				finish(true)

func active_limit() -> float:
	return ACTIVE_LIMIT


func mastery_limit() -> float:
	match kind:
		C.Kind.DEFEND: return DEFEND_TIME
		C.Kind.EMPOWERED: return Pressure.EMPOWERED_MASTERY_TIME
	if kind in range(C.MASTERY_SECONDS.size()):
		return float(C.MASTERY_SECONDS[kind])
	return 0.0


func mastery() -> bool:
	if elapsed > mastery_limit() or (elapsed >= mastery_limit() and kind != C.Kind.DEFEND):
		return false
	match kind:
		C.Kind.DEFEND: return objective_hp >= 70.0
		C.Kind.EMPOWERED: return buffs <= 1
	return true


func finish(success: bool, reason := "") -> void:
	if state != State.ACTIVE:
		return
	interaction.clear()
	state = State.RESULT
	result_left = 3.5
	var mastered := success and mastery()
	result = "精通达成" if mastered else ("事件完成" if success else reason)
	if is_instance_valid(objective_art):
		objective_art.queue_free()
		objective_art = null
	for entry in mobs():
		EnemyArrival.depart(field, entry.body)
		field.enemies.erase(entry)
		field.retire_enemy(entry)
	tokens.clear()
	if success:
		_retry_sites.erase(center)
		_reward_fountain(mastered)
		if field.has_method("talent_complete_site"):
			field.talent_complete_site(talent_site_key(), kind != C.Kind.INTERACT)
			result += _compass_caption()
		_on_event_success()
		Assay.collect(self)
	else:
		# The socket survives; the attempt does not. No partial objectives,
		# enemies, interaction progress, or elapsed time can be carried back.
		_on_event_retry()
		_reset_failed_attempt()
	if field.has_method("candidate_audio_event"):
		field.candidate_audio_event(false,success)


func _reset_failed_attempt() -> void:
	targets.clear()
	done.clear()
	armed.clear()
	elapsed = 0.0
	kill_count = 0
	carrier_kills = 0
	escorts_spawned = false
	attack_slots_left = 0
	spawn_retry_at = 0.0
	objective_hp = 100.0
	waves = 0
	elite_live = false
	buffs = 0
	support_charge = 0.0


func _event_rewards(mastered: bool) -> Array[String]:
	return C.payout(_catalog_level(), mastered)

func _reward_fountain(mastered: bool) -> void:
	var payout := _event_rewards(mastered)
	payout = field.loot_budget.event_rewards(field.run_time, payout, uses_large_objectives())
	# No use of the field/encounter random generators here: cosmetic scatter
	# must not change the next event, enemy drops or checkpoint sequence.
	var seed := _event_seed() ^ (next_instance * 7334147) \
		^ (roundi(center.x) * 397) ^ roundi(center.y)
	var rewards := Fountain.plan_rewards(center, payout, seed)
	var occupied: Array[Vector2] = []
	for unit: Dictionary in rewards:
		var landing := _reward_landing(center, unit.landing, occupied)
		if not landing.is_equal_approx(center):
			unit.bearing = center.angle_to_point(landing)
		unit.landing = landing
		occupied.append(landing)
		field.spawn_event_reward(center, unit.landing, unit.material_id, unit.delay, unit.airtime, unit.peak_height)
	if is_instance_valid(fountain):
		fountain.play(center, rewards, seed)

# Quick Alchemy has the existing in-run checkpoint. Do not resurrect a partially played encounter.
func checkpoint() -> Dictionary:
	var saved_retries := _retry_sites.duplicate(true)
	if state == State.ACTIVE:
		saved_retries[center] = {"chunk":coord,"kind":kind,"position":center}
	return {"tried_sites":tried_sites.duplicate(),"used_chunks": used.keys(), "visited_cells": visited_cells.keys(),
		"karma_draw": karma_draw.checkpoint(), "instance": next_instance, "rng_state": rng.state,
		"retry_sites": saved_retries.values()}

func restore_checkpoint(snapshot: Dictionary) -> void:
	tried_sites.clear()
	if snapshot.get("tried_sites") is Dictionary:
		for key in snapshot.tried_sites:
			if Assay.SITES.has(key): tried_sites[key]=true
	interaction.clear()
	_retry_sites.clear()
	_retry_selected = false
	for site: Variant in snapshot.get("retry_sites", []):
		if site is Dictionary and site.get("position") is Vector2 and site.position.is_finite() \
				and site.get("chunk") is Vector2i and int(site.get("kind",-1)) in range(C.TITLES.size()):
			_retry_sites[site.position] = site.duplicate()
	if snapshot.is_empty():
		return
	for chunk in snapshot.get("used_chunks", []):
		if chunk is Vector2i:
			used[chunk] = true
	for cell in snapshot.get("visited_cells", []):
		if cell is Vector2i:
			visited_cells[cell] = true
	next_instance = maxi(0, int(snapshot.get("instance", 0)))
	rng.state = int(snapshot.get("rng_state", rng.state))
	var saved_draw: Variant = snapshot.get("karma_draw", {})
	karma_draw.restore(saved_draw if saved_draw is Dictionary else {}, int(snapshot.get("previous_kind", -1)), rng.state)
	reset_distance(next_instance == 0)

func objective() -> String:
	var complete := done.count(true)
	match kind:
		C.Kind.INTERACT:
			if assay.get("site")=="seep":
				if assay.has("resolved_target"): return "冷封 1 处 · 手动查验 %d / 2"%maxi(0,complete-1)
				return "沿橙色根脉查验 %d / 3 · 每处 1 秒"%complete
			return "查验%s  %d / 3" % [_probe_name(),complete]
		C.Kind.WAVES: return "击败事件敌人  %d / %d" % [kill_count, Pressure.wave_total(pressure_budget)]
		C.Kind.SECTORS: return "清剿区域  %d / 3" % complete
		C.Kind.ALTARS: return "解除外围祭坛  %d / 2" % complete if complete < 2 else "击败中央精英"
		C.Kind.RECOVER: return "击败携带者  %d / %d   ·   回收  %d / %d" % [carrier_kills, Pressure.RECOVERY_ITEMS, carrier_kills - tokens.size(), Pressure.RECOVERY_ITEMS]
		C.Kind.DEFEND: return "耐久  %d%%   ·   坚守 %d 秒" % [ceili(objective_hp), ceili(maxf(0.0, DEFEND_TIME - elapsed))]
		C.Kind.EMPOWERED: return "击败事件首领   ·   强化  %d / %d" % [buffs, MAX_BUFF]
	return ""

func hard_timer_label() -> String:
	return "事件剩余  %d 秒" % ceili(maxf(0.0, active_limit() - elapsed))


func mastery_label() -> String:
	var remaining := mastery_limit() - elapsed
	if remaining <= 0.0:
		return ""
	var timer := "精通剩余  %d 秒" % ceili(remaining)
	match kind:
		C.Kind.DEFEND: return timer + "   ·   耐久 ≥70%"
		C.Kind.EMPOWERED: return timer + "   ·   强化 ≤1 层"
	return timer

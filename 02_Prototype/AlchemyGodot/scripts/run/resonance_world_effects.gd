extends RefCounted

const FUSION := preload("res://scripts/run/quality_fusion.gd")
const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
const MOVABLE := ["sk_mist_flask","sk_corrosive_flask"]
const HEAL_POOL := "sk_renewal_flask"
const FROST := "sk_frost_powder"
const COPY_LANDINGS := ["sk_condensing_tube", "sk_crystal_spring", "sk_geode_jaws",
	"sk_copper_stamp", "sk_tuning_fork"]
const COPIES := [FROST,HEAL_POOL,"sk_mist_flask","sk_corrosive_flask","sk_blast_flask",
	"sk_condensing_tube","sk_thunder_salt","sk_soul_needle",
	"sk_spirit_gel","sk_geode_jaws","sk_brittle_mark","sk_tuning_fork","sk_crystal_spring","sk_copper_stamp"]
var host: WeakRef
var copies: Array = []

func persist() -> Array:
	# A field transition unloads floor objects. Only player-owned resources travel.
	return []

func restore(_data: Array) -> void:
	copies.clear()

func can_store(id: String) -> bool:
	return supports_copy(id,true)

static func supports_copy(id: String, storing: bool) -> bool:
	return id in COPIES and (storing or id != HEAL_POOL)

func _near(point: Vector2, radius: float, excluded: Dictionary = {}) -> Array:
	var list := []
	var e = host.get_ref()
	for enemy: Dictionary in e.field.enemies:
		if is_same(enemy, excluded) or not FUSION.living(enemy):
			continue
		if point.distance_squared_to(enemy.body.position) <= radius * radius:
			list.append(enemy)
	list.sort_custom(func(a,b):return point.distance_squared_to(a.body.position)<point.distance_squared_to(b.body.position))
	return list

func cross(id: String, cast: Dictionary, action: String, amount: float, enemy: Dictionary) -> void:
	var e = host.get_ref()
	var key := str(enemy.body.get_instance_id())
	var family := CAT.family(id)
	var trace: Dictionary = e.bucket("trace")
	var mark: Dictionary = trace.get(key,{})
	var crystal: bool = e.kind == "crystal_221"
	if mark.is_empty() or float(mark.until) <= e.clock:
		if FUSION.living(enemy):
			trace[key] = {"family":family,"until":e.clock+2.0}
		return
	if mark.family == family:
		return
	if not crystal and action != "damage":
		return
	if crystal and (not can_store(id) or id == HEAL_POOL):
		return
	var neighbors := _near(enemy.body.position,120.0 if crystal else 96.0,enemy)
	if neighbors.is_empty():
		return
	var point: Vector2 = enemy.body.position
	trace.erase(key)
	if crystal:
		var copy_key: String = "fold:"+e.serial(cast)+":"+str(neighbors[0].body.get_instance_id())
		if not e.once(copy_key):
			return
		FUSION.show(e.field,"mixed_crystal_trace",point,neighbors[0].body.position,"crystal")
		replay(id,neighbors[0],amount if action == "damage" else 0.0,false)
	else:
		FUSION.show(e.field,"fusion_burst",point,point,"star",96.0)
		for other in neighbors.slice(0,3):
			e.derived_hit(id,other,amount*0.35)

func recall(id: String, enemy: Dictionary) -> void:
	var e = host.get_ref()
	if not FUSION.living(enemy) or _immune(enemy):
		return
	var key := str(enemy.body.get_instance_id())
	var marks: Dictionary = e.bucket("anchor")
	if e.size_of(id) == 3:
		if not marks.has(key):
			marks[key] = Vector2(enemy.body.position)
		return
	if not marks.has(key) or marks[key] == null:
		return
	var origin: Vector2 = enemy.body.position
	var goal: Vector2 = marks[key]
	if goal.distance_to(origin) < 32.0:
		return
	marks[key] = null
	goal = origin.move_toward(goal,120.0)
	var mgr = e.skills()
	if mgr != null:
		var clip: Callable = mgr.quality_context.get("clip_walk",Callable())
		goal = clip.call(origin,goal) if clip.is_valid() else mgr._flight_clip(origin,goal)
	if enemy.body is CharacterBody2D and enemy.body.is_inside_tree():
		enemy.body.move_and_collide(goal-origin)
	else:
		enemy.body.position = goal
	if not origin.is_equal_approx(enemy.body.position):
		FUSION.show(e.field,"mixed_tide_trace",origin,enemy.body.position,"tide")
	e.credit(id, origin.distance_to(enemy.body.position),"回潮拖回距离")

func _immune(enemy: Dictionary) -> bool:
	return enemy.get("elite",false) or enemy.get("boss",false) or enemy.get("anchored",false) or enemy.get("displacement_immune",false) or enemy.get("rewinding",false)

func relocate(id: String, point: Vector2) -> void:
	var e = host.get_ref()
	var mgr = e.skills()
	if mgr == null:
		return
	var selected := {}
	var shortest := INF
	for zone: Dictionary in mgr.active:
		if zone.get("res_empty",0.0)<0.4 or zone.get("res_moved",false):
			continue
		var left := float(zone.get("left",float(zone.get("duration",0))-float(zone.get("age",0))))
		if left > 0 and left < shortest:
			shortest = left
			selected = zone
	if selected.is_empty():
		return
	var old: Vector2 = selected.pos
	selected.pos = point
	selected.res_moved = true
	# The painter retains the state dictionary, including its unchanged expiry and hit history.
	FUSION.show(e.field,"mixed_tide_trace",old,point,"tide")
	e.credit(String(selected.runtime.skill_id),1,"迁移场地")

func _inside(zone: Dictionary, point: Vector2) -> bool:
	var offset: Vector2 = point - Vector2(zone.pos)
	return offset.length_squared() <= float(zone.get("radius",32)) ** 2

func note_control(id: String, enemy: Dictionary) -> void:
	var e = host.get_ref()
	var key := str(enemy.body.get_instance_id())
	e.bucket("frozen")[key] = {"id":id,"field":"freeze_left" if float(enemy.get("freeze_left",0))>0 else "slow_left"}

func preserve(state: Dictionary, id: String) -> bool:
	var e = host.get_ref()
	if e.kind != "crystal_311" or e.size_of(id) != 3 or int(e.memory.get("fix",0)) <= 0 or state.get("res_fixed",false):
		return false
	e.memory.fix -= 1
	state.res_fixed = true
	e.credit(id,1,"定形续效")
	return true

func link(id: String, cast: Dictionary, action: String, amount: float, enemy: Dictionary) -> void:
	var e = host.get_ref()
	var links: Dictionary = e.bucket("linked")
	var family := CAT.family(id)
	var target: int = enemy.body.get_instance_id()
	for side in links.keys():
		if links[side].id != target and not FUSION.living(_by_id(links[side].id)):
			links.erase(side)
	if e.size_of(id) == 2 and not links.has(family):
		for value in links.values():
			if value.id == target:
				return
		if FUSION.living(enemy):
			links[family] = {"id":target,"since":e.clock}
	elif e.size_of(id) == 1 and links.size() == 2:
		var ends: Array = links.keys()
		if links[ends[0]].id != target and links[ends[1]].id != target and FUSION.living(enemy):
			var replace = ends[0] if links[ends[0]].since<=links[ends[1]].since else ends[1]
			links[replace] = {"id":target,"since":e.clock}
	if links.size() != 2 or action != "damage":
		return
	var first: Dictionary = links.values()[0]
	var second: Dictionary = links.values()[1]
	if first.id != target and second.id != target:
		return
	var other := _by_id(first.id if second.id == target else second.id)
	if FUSION.living(other) and e.once("link:"+e.serial(cast)+":"+str(target)):
		FUSION.show(e.field,"mixed_aether_trace",enemy.body.position,other.body.position,"aether")
		e.derived_hit(id,other,amount*0.25)

func _by_id(key: int) -> Dictionary:
	for entry: Dictionary in host.get_ref().field.enemies:
		if is_instance_valid(entry.get("body")) and entry.body.get_instance_id()==key:
			return entry
	return {}

func collect_state(enemy: Dictionary) -> void:
	var e = host.get_ref()
	if not is_instance_valid(enemy.get("body")):
		return
	var key: int = enemy.body.get_instance_id()
	if not e.bucket("marked").erase(str(key)):
		return
	var mgr = e.skills()
	var mark: Dictionary = mgr.brittle_marks.get(key,{}) if mgr != null else {}
	var left := maxf(float(enemy.get("slow_left",0)),float(enemy.get("family_tide_left",0)))
	var data := {"until":e.clock+left,"slow":minf(float(enemy.get("slow_factor",1)),0.7 if float(enemy.get("family_tide_left",0))>0 else 1.0)}
	if float(mark.get("left",0)) > left and mark.has("brittle"):
		data = {"until":e.clock+float(mark.left),"vuln":float(mark.vulnerability),"remaining":float(mark.brittle.remaining)}
	if data.until>e.clock:
		e.memory.inherit_pending = data

func inherit_state(id: String, enemy: Dictionary) -> void:
	var e = host.get_ref()
	if e.size_of(id) == 2:
		e.bucket("marked")[str(enemy.body.get_instance_id())] = true
		return
	if not FUSION.living(enemy) or not e.memory.has("inherit_pending"):
		return
	var data: Dictionary = e.memory.inherit_pending
	var left: float = data.until - e.clock
	if left <= 0:
		e.memory.erase("inherit_pending")
		return
	if data.has("vuln"):
		if not _vulnerable(enemy,left,data.vuln,data.remaining):
			return
	else:
		if enemy.get("slow_immune",false):
			return
		_slow(enemy,left,data.slow)
		FUSION.VFX.tide(enemy.body)
	e.memory.erase("inherit_pending")
	FUSION.show(e.field,"mixed_aether_inherit",enemy.body.position,enemy.body.position,"aether")
	e.credit(id,1,"继承状态")

func _vulnerable(enemy: Dictionary,left: float,ratio: float,budget: float) -> bool:
	var mgr = host.get_ref().skills()
	if mgr == null or budget <= 0:
		return false
	var rt = mgr.runtime_for("sk_brittle_mark")
	if rt == null:
		rt = SkillRuntime.new()
		rt.setup("sk_brittle_mark")
	var key: int = enemy.body.get_instance_id()
	var old: Dictionary = mgr.brittle_marks.get(key,{})
	if float(old.get("left",0))>=left and float(old.get("vulnerability",0))>=ratio:
		return false
	if not old.is_empty():
		mgr._discard_brittle_mark(key)
	var mark := {"kind":"brittle_mark","runtime":rt,"target":enemy,"pos":enemy.body.position,"left":left,
		"vulnerability":ratio,"split_side":0,"finished":false,"brittle":{"remaining":budget,"cast":{"remaining":0}}}
	mgr.brittle_marks[key] = mark
	mgr._emit_state_fx(mark,"mark_start",enemy.body.position,enemy.body.position)
	return true

func _slow(enemy: Dictionary, seconds: float, speed: float) -> void:
	enemy.slow_factor = minf(float(enemy.get("slow_factor",1)) if float(enemy.get("slow_left",0))>0 else 1.0,speed)
	enemy.slow_left = maxf(seconds,float(enemy.get("slow_left",0)))

func replay(id: String, target: Dictionary, original: float, from_guard: bool) -> void:
	var e = host.get_ref()
	if not is_instance_valid(target.get("body")):
		return
	var at: Vector2 = target.body.position
	var tune: Dictionary = CAT.TUNING.get(id,{})
	var radius := float(tune.get("radius_units",0.7))*64.0
	var targets := [target]
	if from_guard and (id in [FROST,"sk_blast_flask","sk_condensing_tube","sk_brittle_mark","sk_tuning_fork","sk_copper_stamp"]):
		targets = _near(at,radius)
	var visual := {"runtime":null,"pos":at,"radius":radius,"left":float(tune.get("duration",1)),"duration":float(tune.get("duration",1)),
		"finished":false,"split_side":0,"area_scale":1.0,"age":0.0,"direction":Vector2.RIGHT}
	if id in MOVABLE or id == HEAL_POOL:
		visual.id = id
		visual.interval = 0.5
		visual.next = visual.interval
		visual.duration = float(tune.get("duration",2))
		visual.left = visual.duration
		visual.amount = float(tune.get("heal",tune.get("base_damage",0))) * 0.5
		visual.bound = 0 if from_guard else int(target.body.get_instance_id())
		if id == "sk_mist_flask":
			visual.slowed = {}
			_copy_mist(visual)
		copies.append(visual)
		_copy_fx(id,"zone_start",at,visual)
		return
	_copy_fx(id,"impact",at,visual)
	var count := 0
	for enemy: Dictionary in targets:
		if not FUSION.living(enemy):
			continue
		if id == FROST:
			if _immune(enemy) or count>=2:
				continue
			var held := float(enemy.get("freeze_left",0))
			enemy.freeze_left = maxf(held,0.55)
			if enemy.freeze_left > held:
				_copy_fx(id, "freeze_start", enemy.body.position,
						{"freeze_target":enemy, "radius":24.0, "duration":enemy.freeze_left})
			count += 1
		elif id == "sk_brittle_mark":
			_vulnerable(enemy,1.25,0.2,13.0)
		else:
			var raw := original if original>0 else float(tune.get("base_damage",0))
			e.derived_hit(id,enemy,raw*0.5,from_guard or original <= 0.0)
			if id == "sk_spirit_gel":
				_slow(enemy,1.0,0.7)
			elif id in ["sk_geode_jaws","sk_crystal_spring"] and not _immune(enemy):
				enemy.freeze_left = maxf(float(enemy.get("freeze_left",0)),0.5 if id=="sk_geode_jaws" else 0.3)

# Copies have half the original control time and can never deal mist damage.
func _copy_mist(copy: Dictionary) -> void:
	for enemy in _near(copy.pos,copy.radius):
		var key: int = enemy.body.get_instance_id()
		if copy.slowed.has(key) or (copy.bound and copy.bound != key) or enemy.get("slow_immune",false):
			continue
		copy.slowed[key] = true
		_slow(enemy,1.0,1.0-float(CAT.TUNING.sk_mist_flask.slow))

func _copy_fx(id: String, action: String, at: Vector2, s: Dictionary) -> void:
	var e = host.get_ref()
	if e.field.has_method("play_skill_fx"):
		if action == "impact" and id in COPY_LANDINGS:
			e.field.play_skill_fx({"skill_id":"quality_contact_fx","event":"copy_impact","from":at,"target":at,
				"state":{"host":id, "attribute":CAT.FAMILY_NAMES[CAT.family(id)]}})
			return
		e.field.play_skill_fx({"skill_id":id,"event":action,"from":at,"target":at,"radius":s.radius,
			"color":CAT.COLORS[CAT.family(id)],"state":s})

func _cast_shape(mgr, cast: Dictionary, contact: Vector2) -> Dictionary:
	if mgr == null:
		return {}
	for state: Dictionary in mgr.active:
		if not is_same(state.get("family_cast"),cast):
			continue
		match String(state.get("kind","")):
			"zone","oil_patch","renewal_pool":
				if _inside(state,contact):
					return state
			"simple_family":
				if state.id in ["sk_carbon_paper","sk_furnace_lens","sk_rift_wedge","sk_condensing_tube",
						"sk_crystal_spring","sk_tuning_fork","sk_wash_bottle"]:
					return state
			"mercury_ring","blast_flask":
				return state
			"expanded":
				if state.has("outline") and not state.outline.is_empty():
					return state
	return {}

func _shot_inside(mgr, state: Dictionary, point: Vector2, center: Vector2, radius: float) -> bool:
	match String(state.get("kind","")):
		"zone","oil_patch","renewal_pool":
			return _inside(state,point)
		"simple_family":
			return mgr.SIMPLE_FAMILY._touches(mgr,state,point,float(state.age),mgr.quality_context)
		"expanded":
			return Geometry2D.is_point_in_polygon(point,state.outline)
		"mercury_ring":
			var distance: float = Vector2(state.pos).distance_to(point)
			return distance >= float(state.get("previous_radius",0)) and distance <= float(state.current_radius)
		"blast_flask":
			return Vector2(state.get("landing",center)).distance_to(point) <= float(state.radius)
	return point.distance_to(center)<=radius

func clear_shots(id: String, cast: Dictionary, enemy: Dictionary) -> void:
	var e = host.get_ref()
	if not e.field.get("web_shots") is Array:
		return
	var shots: Array = e.field.web_shots
	var key: String = "cleared:"+id+":"+e.serial(cast)
	var used := int(e.memory.get(key,0))
	var point: Vector2 = enemy.body.position if FUSION.living(enemy) else e.field.player.position
	var radius := 32.0
	var mgr = e.skills()
	var rt = mgr.runtime_for(id) if mgr else null
	if rt != null and rt.radius_px()>0 and FUSION.living(enemy):
		radius = rt.radius_px()*mgr.stat_factor(rt,"area_up",cast)
	var origin: Vector2 = e.field.player.position
	var state := _cast_shape(mgr,cast,point)
	var ray := id in ["sk_furnace_lens","sk_magnesium_ribbon"]
	for i in range(shots.size()-1,-1,-1):
		if used>=3:
			break
		var shot: Dictionary = shots[i]
		# Enemy missiles are kept in global space; combat shapes use the actors layer.
		var at: Vector2 = e.field.actors.to_local(shot.position)
		var hit := _shot_inside(mgr,state,at,point,radius)
		if state.is_empty() and ray and not origin.is_equal_approx(point):
			hit = Geometry2D.get_closest_point_to_segment(at,origin,point).distance_to(at)<=16.0
		if float(shot.get("resonance_speed",1.0))<1 and hit:
			shots.remove_at(i)
			FUSION.show(e.field,"mixed_tide_break",at,at,"tide",18)
			used += 1
			e.credit(id,1,"冲散飞弹")
	e.memory[key] = used

func advance(dt: float, fighting: bool) -> void:
	var e = host.get_ref()
	if not is_instance_valid(e.field):
		return
	for i in range(copies.size()-1,-1,-1):
		var copy: Dictionary = copies[i]
		copy.age += dt
		if copy.id == "sk_mist_flask" and copy.age <= copy.duration:
			_copy_mist(copy)
		while copy.next <= minf(copy.age,copy.duration)+0.0001:
			copy.next += copy.interval
			if copy.id == "sk_mist_flask":
				continue
			_copy_fx(copy.id,"zone_tick",copy.pos,copy)
			if copy.id == HEAL_POOL:
				if copy.pos.distance_to(e.field.player.position)<=copy.radius:
					e.field.heal_player(copy.amount)
			else:
				for target in _near(copy.pos,copy.radius):
					if not copy.bound or copy.bound == target.body.get_instance_id():
						e.derived_hit(copy.id,target,copy.amount,true)
		if copy.age>=copy.duration:
			copy.finished = true
			copies.remove_at(i)
	var mgr = e.skills()
	if mgr == null or e.kind.is_empty():
		return
	if e.kind in ["tide_41","tide_221"] and fighting:
		_cooldowns(e,mgr,dt)
	if e.kind in ["tide_311","crystal_311"]:
		_zones(e,mgr,dt)
	if e.kind == "crystal_311" and int(e.memory.get("fix",0))>0:
		for key in e.bucket("frozen").keys():
			var entry := _by_id(int(key))
			if not FUSION.living(entry):
				continue
			var status: Dictionary = e.bucket("frozen")[key]
			var left := float(entry.get(status.field,0))
			if left > 0 and left <= dt + 0.001 and preserve(status,status.id):
				entry[status.field] = left + 0.4

func _cooldowns(e,mgr,dt: float) -> void:
	for rt: SkillRuntime in mgr.runtimes:
		var id := String(rt.skill_id)
		if not rt.ready() or e.size_of(id)==0:
			continue
		if e.kind == "tide_41":
			e.pending_cooldown[id] = minf(rt.cooldown()*0.25,float(e.pending_cooldown.get(id,0))+dt*(e.cooldown_factor(id)-1.0))
		elif e.size_of(id)==2:
			var partner = null
			for other in e.window.groups[CAT.family(id)]:
				if other != id:
					partner = mgr.runtime_for(other)
			if partner == null or partner.ready():
				for other in e.window.members:
					if e.size_of(other)==1:
						partner = mgr.runtime_for(other)
			if partner != null and not partner.ready() and mgr.rune_rank(partner.skill_id,"stride")==0:
				var key := "loan:"+str(partner.skill_id)
				var amount := minf(partner.cooldown_left,minf(dt*0.5,2.0-float(e.memory.get(key,0))))
				partner.tick(maxf(0,amount))
				e.memory[key] = float(e.memory.get(key,0))+maxf(0,amount)

func _zones(e,mgr,dt: float) -> void:
	for s: Dictionary in mgr.active:
		var rt = s.get("runtime")
		if rt == null or e.size_of(rt.skill_id)!=3 or s.get("finished",false):
			continue
		if s.get("kind") not in ["zone","oil_patch","renewal_pool"]:
			continue
		if e.kind=="tide_311" and String(rt.skill_id) in MOVABLE and not s.has("follow_offset"):
			var occupied := false
			for enemy in e.field.enemies:
				if FUSION.living(enemy) and _inside(s,enemy.body.position):
					occupied = true
					break
			s.res_empty = 0.0 if occupied else float(s.get("res_empty",0))+dt
		elif e.kind=="crystal_311":
			var left := float(s.get("left",float(s.get("duration",0))-float(s.get("age",0))))
			if left <= dt+0.001 and preserve(s,rt.skill_id):
				var extra := 0.5
				s.duration += extra
				if s.has("left"):
					s.left += extra

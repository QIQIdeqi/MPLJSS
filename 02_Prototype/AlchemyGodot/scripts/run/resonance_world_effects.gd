extends RefCounted

const FUSION := preload("res://scripts/run/quality_fusion.gd")
const CAT := preload("res://scripts/skills/quality_skill_catalog.gd")
const PATTERNS := preload("res://scripts/run/resonance_patterns.gd")
const BLENDS := preload("res://scripts/run/resonance_blends.gd")
const UNIT := 64.0
var host: WeakRef
var field
const RULES := preload("res://scripts/run/quality_reactions.gd")
var mode := ""
var recipe := {}
var memo := {}
var age := 0.0
var domain := {}
var recent := {}
var patterns
var blends := BLENDS.new()
var attribution := ""
var battle:
	get: return field.quality_battle

func skills():
	return host.get_ref().skills()

func forget_targets() -> void:
	recent.clear()
	blends.reset()

func start(info: Dictionary, restored := -1.0) -> void:
	recipe = info
	mode = RULES.effect_for(info)
	attribution = recipe.members[0]
	for id in recipe.members:
		var family := CAT.family(id)
		if (mode == "joint" and recipe.groups[family].size() == 1) or (mode != "joint" and family == recipe.family):
			attribution = id
			break
	memo.version = 1
	age = maxf(0.0,restored)
	patterns = PATTERNS.new()
	patterns.setup(self)
	if mode == "boost":
		fx("boost",field.player.position,field.player.position,78.0,0.8)
	elif mode != "blend":
		patterns.tick(-0.01 if restored < 0.0 else age,age)

func stop() -> void:
	mode = ""
	if not domain.is_empty():
		domain.finished = true
	domain = {}
	patterns = null
	memo = {}
	age = 0.0
	recipe = {}

func snapshot() -> Dictionary:
	var data := memo.duplicate(true)
	data.pending = blends.pending.duplicate(true)
	# Coordinates and instance IDs are never meaningful in the next room.
	for key in ["joint","relay"]:
		data.erase(key)
	return data

func note(id: String, at: Vector2) -> void:
	if not id.is_empty() and at.is_finite():
		recent[id] = {"at":at, "time":host.get_ref().clock}

func recent_points() -> Array[Vector2]:
	var points: Array[Vector2] = []
	var keys := recent.keys()
	keys.sort_custom(func(a,b):return recent[a].time > recent[b].time)
	for id in keys:
		if id in recipe.get("members",[]) and host.get_ref().clock - recent[id].time <= 1.5:
			points.append(recent[id].at)
	return points

func point(id: String) -> Vector2:
	if recent.has(id) and host.get_ref().clock - recent[id].time <= 1.5:
		return recent[id].at
	var origin: Vector2 = field.player.position
	var candidates := enemies()
	if candidates.is_empty():
		return origin
	if id == "sk_thunder_salt":
		for e in candidates:
			if e.get("boss",false) or e.get("elite",false):
				return e.body.position
	if id == "sk_dual_chamber_needle":
		var far: Vector2 = candidates[0].body.position
		for e in candidates:
			if origin.distance_squared_to(e.body.position) > origin.distance_squared_to(far):
				far = e.body.position
		return far
	return nearest(origin,candidates).body.position

func clear(a: Vector2,b: Vector2) -> bool:
	var mgr = skills()
	return mgr == null or mgr.combo_rules.clear_path(mgr.quality_context,a,b)

func _reach() -> float:
	var reach := 6.0 * UNIT
	var mgr = skills()
	if mgr != null:
		for rt: SkillRuntime in mgr.runtimes:
			reach = maxf(reach,rt.range_px())
	return reach

func _eligible(e: Dictionary, origin: Vector2, reach: float) -> bool:
	if not FUSION.living(e) or e.get("invulnerable",false):
		return false
	var pos: Vector2 = e.body.position
	if not e.get("boss",false) and pos.distance_squared_to(origin) > reach * reach:
		return false
	return clear(origin,pos)

func has_target() -> bool:
	if not is_instance_valid(field) or not is_instance_valid(field.get("player")):
		return false
	var reach := _reach()
	for e: Dictionary in field.enemies:
		if _eligible(e,field.player.position,reach):
			return true
	return false

func enemies() -> Array:
	var result := []
	var seen := {}
	var reach := _reach()
	for e: Dictionary in field.enemies:
		if _eligible(e,field.player.position,reach) and not seen.has(e.body):
			seen[e.body] = true
			result.append(e)
	return result

func nearest(at: Vector2, targets: Array) -> Dictionary:
	var closest := {}
	var distance := INF
	for e: Dictionary in targets:
		var d := at.distance_squared_to(e.body.position)
		if d < distance:
			distance = d
			closest = e
	return closest

func hit(enemy: Dictionary, mult: float, label: String) -> float:
	return pay_hit(enemy,mult,label,attribution,recipe.budget)

func pay_hit(enemy: Dictionary, mult: float, label: String, id: String, budget: float) -> float:
	if not FUSION.living(enemy) or enemy.get("invulnerable",false):
		return 0.0
	var scale := 0.65 if enemy.get("boss",false) else (0.85 if enemy.get("elite",false) else 1.0)
	var actual := float(field.damage_enemy(enemy, budget * mult * scale))
	host.get_ref().credit(id,actual,label+"伤害")
	return actual

func heal(amount: float, cap_ratio: float, allow_shield := true) -> float:
	var dose := minf(amount,field.max_health()*cap_ratio)
	if dose <= 0.0:
		return 0.0
	var actual := float(field.heal_player(dose))
	host.get_ref().credit(attribution,actual,"共鸣有效治疗")
	if allow_shield:
		host.get_ref().add_shield(attribution,dose-actual)
	return actual

func fx(action: String, start_at: Vector2, end: Vector2, radius: float, duration: float,
		points: Array=[], form := "", accent := "", stage := 0) -> Dictionary:
	if not field.has_method("play_skill_fx"):
		return {}
	FUSION.SOUND.play(field,recipe,action,stage)
	var state := {"family":recipe.family, "shape":recipe.shape, "strong":recipe.strong,
		"accent":accent, "extra":recipe.extra, "radius":radius, "duration":duration,
		"points":points, "form":form, "source_body":field.player, "stage":stage}
	if action == "domain_open":
		state.age = age
		state.finished = false
		state.accents = []
		for family in recipe.groups:
			if recipe.groups[family].size() == 1:
				state.accents.append(family)
		domain = state
	if action.begins_with("joint_"):
		var c: Dictionary = memo.get("joint",{})
		state.angle = c.get("angle", PI/3)
		state.square = c.get("square",false)
		state.path = c.get("path",PackedVector2Array())
	field.play_skill_fx({"skill_id":"resonance_mixed_fx","event":"reaction_"+action,
		"from":start_at,"target":end,"state":state})
	return state

func queue_blend(id: String) -> void:
	if mode == "blend" and not memo.has("spent:"+id):
		memo["ready:"+id] = true

func on_block(blocked: float) -> void:
	if blocked > 0.0:
		blends.blocked(blocked)

func advance(dt: float) -> void:
	var before := age
	age = minf(8.0,age+dt)
	if not domain.is_empty():
		domain.age = age
	match mode:
		"blend":
			for i in 5:
				var id: String = recipe.members[i]
				if memo.has("spent:"+id) or (not memo.has("ready:"+id) and age+0.000001 < 1.6+i*1.5):
					continue
				memo["spent:"+id] = true
				if not has_target():
					continue
				attribution = id
				blends.release(self,id,i)
				# For a long frame, consume only the time after this slot's deadline.
				if age > 1.6+i*1.5:
					for entry in blends.pending:
						if entry.id == id:
							entry.left -= minf(dt,age-(1.6+i*1.5))
			blends.advance(self,0.0)
		"boost":
			if age >= 7.999999 and not host.get_ref().memory.get("benefit",false):
				_guarantee()
		_:
			patterns.tick(before,age)

func _guarantee() -> void:
	var e = host.get_ref()
	var weight := 4.0/3.0 if recipe.strong else 1.0
	if recipe.family == "aether":
		e.add_shield(attribution,field.max_health()*0.04*weight)
		return
	if recipe.family == "tide":
		e._bank(0.0,0.10*weight)
		if e.memory.get("benefit",false):
			return
	var target := nearest(field.player.position,enemies())
	if not target.is_empty():
		fx("boost",field.player.position,target.body.position,50.0,0.45)
		hit(target,0.30*weight,"配方补偿")

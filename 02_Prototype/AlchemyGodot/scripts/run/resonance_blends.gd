extends RefCounted
# One trigger per slot. Delayed effects keep only values, never old-room bodies.
const TRAITS := preload("res://scripts/family_hit_traits.gd")
const RULES := preload("res://scripts/run/quality_reactions.gd")
const U := 64.0
var pending := []
var positions := {}
var serial := 0

func reset() -> void:
	pending = []
	positions.clear()
	serial = 0

func restore(saved: Array) -> void:
	reset()
	pending = saved.duplicate(true)
	for item in pending:
		serial = maxi(serial,int(item.serial))

func blocked(amount: float) -> void:
	for item in pending:
		if item.left <= 0.0 or not item.has("shield"):
			continue
		var paid := minf(amount,item.shield)
		item.shield -= paid
		amount -= paid
		if item.shield <= 0.00001:
			item.left = 0.0
		if amount <= 0.0:
			break

func _later(h, at: Vector2, code: String, wait: float, ratio: float, part: float, slow: bool, shield := 0.0) -> void:
	serial += 1
	positions[serial] = at
	var item := {"serial":serial,"left":wait,"id":h.attribution,"code":code,"ratio":ratio,
		"budget":h.recipe.budget,"label":RULES.blend_title(code.get_slice("_",0),code.get_slice("_",1)),
		"part":part, "slow":slow}
	if shield > 0.0:
		item.shield = shield
	pending.append(item)

func advance(h,dt: float) -> void:
	if pending.is_empty():
		return
	for i in range(pending.size()-1,-1,-1):
		var item: Dictionary = pending[i]
		item.left -= dt
		if item.left > 0.00001:
			continue
		var enemies: Array = h.enemies()
		var at: Vector2 = positions.get(item.serial,h.field.player.position)
		positions.erase(item.serial)
		pending.remove_at(i)
		if enemies.is_empty():
			continue
		var enemy: Dictionary = h.nearest(at,enemies)
		var focus: Vector2 = enemy.body.position
		if h.field.has_method("play_skill_fx"):
			h.field.play_skill_fx({"skill_id":"resonance_mixed_fx","event":"reaction_arrival",
				"from":h.field.player.position,"target":focus,
				"state":{"family":item.code.get_slice("_",0),"accent":item.code.get_slice("_",1),
					"duration":0.30,"source_body":h.field.player,"strong":false}})
		var area := 0.0
		var line := false
		if item.code == "tide_star":
			area = 1.75
		elif item.code == "tide_crystal":
			line = true
		# Shell retaliation is single-target even when several bodies overlap.
		var victims: Array = _targets(h,enemies,focus,area,line) if line or area > 0.0 else [enemy]
		if enemy not in victims:
			victims.append(enemy)
		for v in victims:
			var multiplier := float(item.ratio) * float(item.part)
			if item.slow and (_immune(v) or enemies.size()==1):
				multiplier *= 1.2
			h.pay_hit(v,multiplier,item.label,item.id,item.budget)

func _immune(e: Dictionary) -> bool:
	return e.get("boss",false) or e.get("elite",false) or e.get("anchored",false) or e.get("slow_immune",false) or e.get("control_immune",false)

func _slow(e: Dictionary, fraction: float) -> void:
	if _immune(e):
		return
	var left := float(e.get("slow_left",0.0))
	e.slow_factor = minf(1.0-fraction,float(e.get("slow_factor",1.0)) if left>0.0 else 1.0)
	TRAITS.apply_duration(e,"slow",1.0)

func _pull(h,e: Dictionary,focus: Vector2) -> void:
	if _immune(e):
		return
	var body: Node2D = e.body
	var dest := body.position.move_toward(focus,0.6*U)
	var mgr = h.skills()
	if mgr != null:
		var clip: Callable = mgr.quality_context.get("clip_walk",Callable())
		if clip.is_valid():
			dest = clip.call(body.position,dest)
	if not h.clear(body.position,dest):
		return
	if body is CharacterBody2D and body.is_inside_tree():
		body.move_and_collide(dest-body.position)
	else:
		body.position = dest

func _targets(h, enemies: Array, at: Vector2, radius: float, line: bool) -> Array:
	var out := []
	var start: Vector2 = h.field.player.position
	var axis := start.direction_to(at)
	for e in enemies:
		var p: Vector2 = e.body.position
		if line:
			if Geometry2D.get_closest_point_to_segment(p,at-axis*1.5*U,at+axis*1.5*U).distance_to(p)>0.5*U:
				continue
		elif p.distance_to(at) > radius*U:
			continue
		if h.clear(at,p):
			out.append(e)
	return out

func release(h,id: String,slot: int) -> void:
	var all: Array = h.enemies()
	if all.is_empty():
		return
	var source: Vector2 = h.field.player.position
	var main := str(h.recipe.family)
	var accent := str(h.recipe.accent)
	var center: Vector2 = h.point(id)
	if main == "crystal" and accent == "star":
		center = source
	var primary: Dictionary = h.nearest(center,all)
	var at: Vector2 = primary.body.position
	var label := RULES.blend_title(main,accent)
	var radius := 1.75 if main in ["star","tide"] else 1.25
	var points := []
	if main == "aether" and accent == "tide":
		for target in _targets(h,all,at,1.5,false).slice(0,3):
			points.append(target.body.position)
	h.fx("blend",source,at,U*radius,0.8,points,RULES.form(id),accent,slot)
	_react(h,main+"_"+accent,primary,all,label,1.0)
	if not str(h.recipe.extra).is_empty():
		var extra := str(h.recipe.extra)
		var targets: Array = h.enemies()
		if not targets.is_empty():
			_react(h,main+"_"+extra,h.nearest(at,targets),targets,RULES.blend_title(main,extra),1.0/3.0)

func _react(h,code: String,target: Dictionary,all: Array,label: String,part: float) -> void:
	var at: Vector2 = target.body.position
	var start: Vector2 = h.field.player.position
	var axis := start.direction_to(at)
	if axis.is_zero_approx():
		axis = Vector2.RIGHT
	var unit: float = h.field.max_health()*0.01*part
	var primary := part == 1.0
	var total := 0.0
	var layer := 0.0
	match code:
		"star_tide","crystal_star":
			var fire := code == "star_tide"
			if not fire:
				at = h.nearest(start,all).body.position
			for other in _targets(h,all,at,1.75 if fire else 1.25,false):
				h.hit(other,0.23*part,label)
		"star_crystal":
			for other in all:
				var delta: Vector2 = other.body.position-at
				if other == target or (delta.length() <= U*3 and delta.normalized().dot(axis)>=cos(deg_to_rad(35)) and h.clear(at,other.body.position)):
					h.hit(other,0.25*part,label)
		"star_aether","tide_aether","crystal_tide":
			var mirror := code == "crystal_tide"
			var tide := code == "tide_aether"
			var first := at + axis * U*0.8 if mirror else at
			var end := first - axis*U*3.0 if mirror else start
			for other in all:
				var pt: Vector2 = other.body.position
				if other != target and (pt.distance_to(Geometry2D.get_closest_point_to_segment(pt,first,end)) > U*(0.5 if tide else 0.4) or not h.clear(at,pt)):
					continue
				var ratio := 0.24 if mirror else (0.18 if tide else 0.21)
				if tide:
					if primary:
						_slow(other,0.30)
					if _immune(other) or all.size()==1:
						ratio *= 1.2
				total += h.hit(other,ratio*part,label)
			if tide:
				h.host.get_ref().add_shield(h.attribution,unit)
			elif not mirror:
				h.heal(total*0.06,0.01*part)
		"tide_star","tide_crystal":
			var fire := code == "tide_star"
			if primary:
				var candidates := _targets(h,all,at,1.75,not fire)
				var moved := 0
				for other in candidates:
					if fire:
						if moved < 4 and not _immune(other) and other != target:
							_pull(h,other,at)
							moved += 1
					else:
						_slow(other,0.35)
			_later(h,at,code,0.25 if fire else 0.30,0.20 if fire else 0.19,part,true)
		"crystal_aether","aether_crystal":
			var shell := code == "crystal_aether"
			if not shell:
				total = h.hit(target,0.13*part,label)
				h.heal(total*0.08,0.015*part)
			var e = h.host.get_ref()
			var before := float(e.shield)
			e.add_shield(h.attribution,unit)
			layer = float(e.shield)-before
			_later(h,at,code,0.8,0.20 if shell else 0.07,part,false,layer)
		"aether_star":
			total = h.hit(target,0.18*part,label)
			var dose := minf(total*0.12,unit*1.5)
			if dose>0:
				var restored: float = h.heal(dose,0.015*part,false)
				if restored < dose:
					h.hit(target,0.06*part*(1.0-restored/dose),label)
		"aether_tide":
			var victims := _targets(h,all,at,1.5,false)
			victims.erase(target)
			victims.push_front(target)
			for other in victims.slice(0,3):
				total += h.hit(other,(0.21 if victims.size()==1 else 0.16)*part,label)
			if primary:
				for other in all:
					var p: Vector2 = other.body.position
					if p.distance_to(Geometry2D.get_closest_point_to_segment(p,at,start)) <= U*0.5:
						_slow(other,0.25)
			h.heal(total*0.08,0.015*part)

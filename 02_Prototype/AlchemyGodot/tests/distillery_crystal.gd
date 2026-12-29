extends "res://tests/distillery_combat.gd"
## Fixed bearings, moving hit fronts and area placement at several simulation rates.
var manager := MANAGER.new()
var targets: Array[Dictionary] = []

func _begin(n: int, points: Array, blocked := false) -> Dictionary:
	manager.clear()
	current = n
	starts.clear()
	hits = 0
	for e in targets: e.body.free()
	targets.clear()
	for point: Vector2 in points:
		var body := Node2D.new()
		root.add_child(body)
		body.position = point
		targets.append({"body":body,"hp":5000.0,"_hit_counter":0})
	var id := TABLE.from_number(n)
	manager.set_quality_skills([id])
	var context := {"facing":Vector2.RIGHT}
	if blocked: context.ground_effect_reaches = _blocked
	manager.cast_equipped(1.0/60.0,Vector2.ZERO,targets,_damage,context)
	if starts.is_empty(): return {}
	manager.runtime_for(id).cooldown_left = 40
	return starts[0]

func _blocked(_start: Vector2, end: Vector2) -> bool:
	return end.x<120

func _step(frames: int, fps: int, hero := Vector2.ZERO, blocked := false) -> void:
	var context := {"facing":Vector2.RIGHT}
	if blocked: context.ground_effect_reaches = _blocked
	for i in frames:
		manager.cast_equipped(1.0/fps,hero,targets,_damage,context)

func _run() -> void:
	seed(291215)
	manager.setup(&"",self)
	for fps in [30,60,120]:
		var state := _begin(102,[Vector2(91,0),Vector2(171,57),Vector2(171,-57)])
		_step(fps/4,fps)
		_check(state.points.size()==6 and hits==3,"three wedges, one hit per enemy")
		state = _begin(132,[Vector2(110,0),Vector2(185,65),Vector2(185,-65)])
		_step(fps/5,fps)
		_check(state.points.size()==6 and hits==3,"three rays, one hit per enemy")
		_begin(105,[Vector2(60,0),Vector2(200,0),Vector2(215,28)])
		targets[1].elite = true
		targets[2].boss = true
		_step(fps/2,fps)
		_check(hits==3 and targets[0].get("root_left",0.0)>.41,"plough sweeps the whole lane")
		_check(not targets[1].has("root_left") and not targets[2].has("root_left"),"control immunity")
		state = _begin(106,[Vector2(90,0),Vector2(99,4),Vector2(171,-62),Vector2(240,34),Vector2(327,84)])
		_step(fps/12,fps)
		_check(hits==2 and state.sites.size()==3,"only the first cluster, neighbours do not waste a site")
		_step(fps/8,fps)
		_check(hits==3 and targets[2]._hit_counter==1,"second root grows across the gap")
		targets[3].body.position = Vector2(374,70)
		targets[1].body.position = Vector2(242,34)
		_step(fps/3,fps)
		_check(hits==3 and state.sites[-1]==Vector2(240,34),"no homing, no duplicate hits")
		state = _begin(106,[Vector2(90,0),Vector2(171,-62),Vector2(240,34)])
		_step(1,3)
		_check(hits==3 and state.phase==3,"all roots paid on a slow frame")
		state = _begin(106,[Vector2(90,0),Vector2(171,-62)],true)
		_step(fps/2,fps,Vector2.ZERO,true)
		_check(hits==1 and state.sites.size()==1,"no root across a wall")
		state = _begin(109,[Vector2(80,0),Vector2(-60,0),Vector2(245,0)])
		_step(fps/7,fps)
		_check(hits==0,"wait for footfall")
		_step(fps/5,fps,Vector2(23,0))
		_check(hits==2 and state.foot==Vector2(23,0),"rear and forward, no double payment")
		_check(state.points.is_empty() and targets[2]._hit_counter==0,"no spike row or forward damage")
		_check(_begin(109,[Vector2(198,0)]).is_empty(),"distant targets cannot spend a close shock")
		state = _begin(139,[Vector2(142,0)])
		_step(fps/4,fps)
		var charge: float = state.charge
		_step(fps/4,fps)
		_check(state.dim and charge>0 and charge<state.charge and hits==0,"growing seal before firing")
		_step(ceili(fps*.30),fps)
		_check(state.charge==1.0 and not state.dim and hits==1,"stationary full charge")
		state = _begin(139,[Vector2(92,0),Vector2(0,140)])
		_step(fps/8,fps,Vector2(0,50))
		_check(state.path_dir==Vector2.DOWN and state.origin==Vector2.ZERO and targets[1]._hit_counter==1,"step fires from seal along travel")
		_step(fps/8,fps,Vector2.RIGHT*90)
		_check(state.path_dir==Vector2.DOWN and targets[0]._hit_counter==0,"step aim stays locked")
		state = _begin(110,[Vector2(81,0),Vector2(168,55)])
		_step(fps/4,fps)
		_check(hits==1,"first spike is narrow")
		_step(fps/2,fps)
		_check(hits==3 and targets[1]._hit_counter==1,"wave expands over a fresh target")
		for n in [101,102,105,110,131,132,134,138,140]:
			state = _begin(n,[Vector2(93,0),Vector2(163,0)],true)
			_step(fps,fps,Vector2.ZERO,true)
			_check(hits>0 and targets[1]._hit_counter==0,"ground barrier")
		for n in [101,105,110,111,113,121,125,126,130,131,132,135,137,138,140]:
			state = _begin(n,[Vector2(0,66),Vector2(100,0),Vector2(188,0),Vector2(211,4)])
			_check(state.axis==Vector2.RIGHT,"aim down the packed lane")
			targets[1].body.position = Vector2(0,116)
			_step(fps/4,fps)
			_check(state.axis==Vector2.RIGHT,"no tracking after cast")
	_begin(138,[Vector2(91,0)])
	_step(1,4)
	_step(1,3)
	_check(hits==2,"both flashes across frame hitches")
	_check(_begin(102,[Vector2(256,0)]).is_empty(),"short wedge must not spend the cooldown")
	_check(_begin(132,[Vector2(356,0)]).is_empty(),"short fan must not spend the cooldown")
	_check(_begin(133,[Vector2(270,0)]).is_empty(),"halo cannot reach distant target")
	var spots := {}
	for i in 32:
		var state := _begin(133,[Vector2(105,0),Vector2(-74,0)])
		var spot: Vector2 = state.goal
		spots[spot.round()] = true
		_check(spot.length()>=34.0 and spot.length()<100.0,"caster-centred placement")
		_step(3,60)
		_check(hits>0,"rim covers an enemy when possible")
		targets[0].body.position = Vector2(100,97)
		_step(3,60,Vector2(0,90))
		_check(state.goal==spot,"no drift")
	_check(spots.size()>24,"varied placements")
	manager.clear()
	for e in targets: e.body.free()
	print("DISTILLERY_CRYSTAL checks=",total," failures=",problems)
	quit(0 if problems.is_empty() else 1)

extends "res://tests/distillery_combat.gd"
## Drive the real manager with no recasts, VFX-only particles or external attacks.
var manager := MANAGER.new()
var foes: Array[Dictionary] = []
var tails: Array = []
var fps := 60

func play_skill_fx(info: Dictionary) -> void:
	super.play_skill_fx(info)
	if info.event=="distill_hit" and info.state.has("ether_tail"):
		tails.append(info.state)

func _cast(n: int, positions: Array) -> Dictionary:
	manager.clear()
	for e in foes: e.body.free()
	foes.clear()
	tails.clear()
	for point: Vector2 in positions:
		var body := Node2D.new()
		root.add_child(body)
		body.position = point
		foes.append({"body":body,"hp":1000.0,"_hit_counter":0})
	return _begin_motion_case(manager,foes,n)

func _ticks(seconds: float, hero := Vector2.ZERO, blocked := false) -> void:
	var context := {"facing":Vector2.RIGHT}
	if blocked: context.ground_effect_reaches = _blocked
	for i in roundi(fps*seconds):
		manager.cast_equipped(1.0/fps,hero,foes,_damage,context)

func _blocked(_a: Vector2, b: Vector2) -> bool:
	return b.x<130

func _run() -> void:
	seed(170120)
	manager.setup(&"",self)
	for rate in [30,60,120]:
		fps = rate
		var s := _cast(161,[Vector2(136,0),Vector2(227,0)])
		foes[0].body.position.y += 51
		_ticks(.2)
		_check(s.pos.y>5,"base orb bends toward its target")
		foes[0].hp = 0
		_ticks(.7)
		_check(s.finished and hits==0,"base orb does not retarget")
		s = _cast(162,[Vector2(150,0),Vector2(165,0)])
		_ticks(.5)
		_check(hits==1 and tails.size()==1 and tails[0].radius>30.0,"empty crescent sheds its rim on contact")
		s = _cast(163,[Vector2(88,0)])
		_ticks(.14)
		_check(hits==0 and s.apart>0,"separate crescents do not deal damage")
		_ticks(.25)
		_check(hits==1 and tails.size()==1 and s.apart==0,"a single full moon at closure")
		s = _cast(164,[Vector2(95,0)])
		_ticks(.28)
		_check(hits==0 and s.press>0.0,"the droplet's nose arrives before its body")
		_ticks(.3)
		_check(hits==1 and tails.size()==1,"droplet lands once")
		_cast(165,[Vector2(85,0),Vector2(118,65)])
		_ticks(.65)
		_check(hits==1,"near blast stays narrow")
		var near: float = tails[0].radius
		_cast(165,[Vector2(270,0),Vector2(302,55)])
		_ticks(1.0)
		_check(hits==2 and tails[0].radius>near+18,"growing orb reaches more enemies")
		_cast(166,[Vector2(100,0),Vector2(65,102),Vector2(65,-102),Vector2(188,0)])
		_ticks(.7)
		_check(hits==3 and foes[0]._hit_counter==1 and foes[3]._hit_counter==0,"reverse fan hits both sides once")
		_cast(167,[Vector2(110,0),Vector2(110,56),Vector2(110,-56)])
		_ticks(.56)
		_check(hits>0 and foes[0]._hit_counter==0,"eclipse first grazes its neighbours")
		_ticks(.4)
		_check(hits==3 and foes[0]._hit_counter==1,"eclipse settles once")
		s = _cast(168,[Vector2(76,0),Vector2(190,0)])
		_ticks(.48,Vector2(220,0))
		_check(s.pos==Vector2.ZERO and hits==1,"first rain pulse stays behind")
		foes[1].body.position.x = 68
		_ticks(1.0,Vector2(220,0))
		_check(foes[0]._hit_counter==4 and foes[1]._hit_counter==3 and s.finished,"late entrants take remaining pulses")
		_cast(169,[Vector2(88,0),Vector2(161,0),Vector2(179,24),Vector2(152,-20)])
		foes[2].boss = true
		foes[3].elite = true
		_ticks(.49)
		_check(hits==1 and foes[1].body.position.x==161,"blast happens before pull")
		_ticks(.33)
		_check(hits==1 and foes[1].body.position.x==108,"pull reaches outside the damage radius once")
		_check(foes[2].body.position.x==179 and foes[3].body.position.x==152,"control immunity")
		_cast(169,[Vector2(88,0),Vector2(161,0)])
		_ticks(.86,Vector2.ZERO,true)
		_check(foes[1].body.position.x==161,"no pull through walls")
		_cast(170,[Vector2(88,0),Vector2(172,0)])
		_ticks(.9)
		_check(hits==1 and foes[1]._hit_counter==0,"survivors do not trigger the next flight")
		_cast(170,[Vector2(88,0),Vector2(172,0),Vector2(251,0),Vector2(325,0)])
		for e in foes: e.hp = 3
		_ticks(1.5)
		_check(hits==3 and foes[3]._hit_counter==0 and tails.size()==2,"at most two additional kills")
	manager.clear()
	for e in foes: e.body.free()
	print("DISTILLERY_ORB checks=",total," failures=",problems)
	quit(0 if problems.is_empty() else 1)

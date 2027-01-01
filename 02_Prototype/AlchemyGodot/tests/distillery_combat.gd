extends SceneTree

const TABLE := preload("res://scripts/skills/quality_skill_catalog.gd")
const MANAGER := preload("res://scripts/skills/skill_manager.gd")
var problems: Array = []
var total := 0
var life := 0.0
var hits := 0
var shown := 0
var current := 0
var starts: Array = []

func _init() -> void:
	call_deferred("_run")

func play_skill_fx(info: Dictionary) -> void:
	if info.event == "distill":
		shown += 1
		_check(info.state.number == current,"wrong visuals")
		starts.append(info.state)

func _check(ok: bool, reason: String) -> void:
	total += 1
	if not ok: problems.append("%d %s %s" % [current,TABLE.title(TABLE.from_number(current)),reason])

func _damage(e: Dictionary, amount: float, _time: float, _slow: float, _color: Color) -> float:
	e.hp -= amount
	e._hit_counter += 1
	hits += 1
	return amount

func _heal(amount: float) -> float:
	life += amount
	return amount

func _roster() -> Array:
	return TABLE.ids()

func _run() -> void:
	seed(141)
	var enemies := []
	for x in [54,92,138,202,278]:
		for y in [0,-42,42,-76,76]:
			var body := Node2D.new()
			root.add_child(body)
			body.position = Vector2(x,y)
			enemies.append({"body":body,"hp":10000.0,"_hit_counter":0})
	_check(TABLE.ids().size()==200 and TABLE.base_ids().size()==20,"catalog")
	var names := {}
	var manager := MANAGER.new()
	manager.setup(&"",self)
	for id in _roster():
		current += 1
		_check(TABLE.number(id)==current and not names.has(TABLE.title(id)),"order/name")
		names[TABLE.title(id)] = true
		manager.clear()
		manager.set_quality_skills([id])
		life = 0.0
		hits = 0
		shown = 0
		starts.clear()
		var absorbed := 0.0
		var top_speed := 0.0
		var slow := false
		var rt: SkillRuntime = manager.runtime_for(id)
		var intercept := current in [28,29,58,88,98,108,128]
		for e in enemies:
			e.slow_left = 0.0
			if intercept: e.body.position.x += 188.0
		for frame in 245:
			var at := Vector2(minf(frame*1.8,72.0),0)
			var context := {"heal":_heal,"missing_health":50.0,"moving":frame<40 or (current==195 and frame>70),
				"facing":Vector2.RIGHT if frame<18 else Vector2.DOWN}
			if frame==22 or frame==42:
				manager.notify_bolt(enemies[0])
				manager.notify_injury()
			if frame%14==9:
				for e in enemies: e._hit_counter += 1
			if intercept and frame>=6:
				enemies[0].body.position.x = maxf(24.0,242.0-(frame-6)*7.5)
			manager.cast_equipped(1.0/30.0,at,enemies,_damage,context)
			if frame==0:
				_check(rt.cooldown_left>0,"cast")
				rt.cooldown_left = 50
			if current>=141 and current<=150 and frame in [8,14,20]:
				absorbed += manager.absorb_mica(10,at,Vector2.RIGHT)
			top_speed = maxf(top_speed,manager.walk_bonus)
			for e in enemies:
				if e.slow_left>0: slow = true
			if manager.active.is_empty(): break
		_check(shown==1,"visual count")
		_check(manager.active.is_empty() and starts.all(func(a): return a.finished),"active leak")
		if current in range(91,101):
			_check(slow and hits==0,"fog")
		elif current in range(141,151): _check(absorbed>0,"shield")
		elif current in range(181,191): _check(life>0,"heal")
		elif current>=191: _check(top_speed>0,"movement")
		else: _check(hits>0,"no hit")
		for i in enemies.size(): enemies[i].body.position = Vector2([54,92,138,202,278][i/5],[0,-42,42,-76,76][i%5])
	_check_paths(manager,enemies)
	_check_setups(manager,enemies[0])
	_check_star(manager,enemies.slice(0,4))
	current = TABLE.ids().size()
	manager.clear()
	for e in enemies: e.body.free()
	print("DISTILLERY ",current," skills, ",total," checks, ",problems)
	quit(0 if problems.is_empty() else 1)

# One cast, no recasts or dummy AI. Moving the target and caster after launch
# exposes accidental homing and damage applied by decorative particles.
func _begin_motion_case(manager, group: Array, number: int, bounds := Rect2()) -> Dictionary:
	manager.clear()
	current = number
	starts.clear()
	hits = 0
	var id := TABLE.from_number(number)
	manager.set_quality_skills([id])
	manager.cast_equipped(1.0/60,Vector2.ZERO,group,_damage,{"facing":Vector2.RIGHT,"bounds":bounds})
	manager.runtime_for(id).cooldown_left = 40
	return starts[0]


func _advance_motion_case(manager,group: Array,count: int,origin:=Vector2.ZERO) -> void:
	for frame in count:
		manager.cast_equipped(1.0/60,origin,group,_damage,{"facing":Vector2.RIGHT})


func _check_paths(manager, foes: Array) -> void:
	var group := foes.slice(0,3)
	for foe in group: foe.root_left = 0.0
	var a: Dictionary = group[0]
	var b: Dictionary = group[1]
	var c: Dictionary = group[2]
	a.body.position = Vector2(96,0)
	b.body.position = Vector2(225,0)
	c.body.position = Vector2(353,0)
	var s := _begin_motion_case(manager,group,5)
	for i in 3:
		_advance_motion_case(manager,group,9 if i==0 else 8)
		_check(s.height>40.0 and hits==i,"jump apex")
		_advance_motion_case(manager,group,11)
		_check(hits==i+1,"one hit per landing")
	_check(s.finished,"third bounce ends")

	a.body.position = Vector2(160,0)
	s = _begin_motion_case(manager,group,6)
	b.body.position = Vector2(80,0)
	a.body.position = Vector2(182,30)
	_advance_motion_case(manager,group,16)
	_check(s.form=="fuse" and s.points[1]==a.body.position and hits==0,"wire hits early")
	_check(s.pos.distance_to(s.points[0])>0 and s.pos.distance_to(s.points[1])>0,"spark position")
	_advance_motion_case(manager,group,15)
	_check(hits==1 and s.finished,"only the endpoint explodes")

	var one := [a]
	a.body.position = Vector2(90,0)
	s = _begin_motion_case(manager,one,17)
	_advance_motion_case(manager,one,42)
	_check(hits==0 and not s.finished and s.radius>30.0,"contracting ring")
	_advance_motion_case(manager,one,32)
	_check(hits==1 and s.finished,"inner edge hits once")
	s = _begin_motion_case(manager,one,19)
	_advance_motion_case(manager,one,15)
	_check(hits==0 and s.form=="rain","rain must fall before landing")
	_advance_motion_case(manager,one,40)
	_check(hits==1 and s.finished,"single rain receipt")
	s = _begin_motion_case(manager,one,20)
	_advance_motion_case(manager,one,23)
	_check(hits==1 and s.form=="spill","puddle after palm burst")
	_advance_motion_case(manager,one,34)
	_check(hits==1 and s.finished,"puddle cannot double hit")

	b.body.position = Vector2(174,0)
	c.body.position = Vector2(160,70)
	s = _begin_motion_case(manager,group,35)
	_advance_motion_case(manager,group,42)
	_check(hits==2,"four arms share a hit and leave gaps")
	b.body.position = Vector2(110,15)
	c.body.position = Vector2(110,-15)
	b.elite = true
	c.boss = true
	s = _begin_motion_case(manager,group,37)
	_advance_motion_case(manager,group,20)
	_check(hits==3 and a.get("root_left",0.0)>=.69,"root on normal enemy")
	_check(b.get("root_left",0.0)==0 and c.get("root_left",0.0)==0,"elite and boss immunity")
	for n in [44,63,65,105,125,135,137,140,155,156,165]:
		var near: Array
		for dist in [85,245]:
			a.body.position = Vector2(dist,0)
			s = _begin_motion_case(manager,one,n)
			a.body.position = Vector2(-60,dist)
			_advance_motion_case(manager,one,8,Vector2(0,dist) if n!=44 else Vector2.ZERO)
			var geometry := [s.pos,s.dir,s.points.duplicate()]
			if dist==85: near = geometry
			else: _check(near==geometry,"trajectory varies with enemy distance")


func _check_setups(manager, dummy: Dictionary) -> void:
	var group := [dummy]
	for number in [28,29,58,88,98,108,128]:
		dummy.body.position = Vector2(247,0)
		dummy.slow_left = 0.0
		var state := _begin_motion_case(manager,group,number)
		var spot: Vector2 = state.goal
		_check(spot.x > 0 and spot.length()<=96 and spot.y==0,"must guard the approach near the hero")
		_advance_motion_case(manager,group,32,Vector2(-40,0))
		_check(not state.has("wake") and state.goal==spot and hits==0 and dummy.slow_left==0.0,"static enemy must not arm a distant trap")
		dummy.body.position = spot
		_advance_motion_case(manager,group,10)
		_check(state.has("wake") and (dummy.slow_left>0 if number==98 else hits>0),"entrant activates the prepared effect")

		# Verify that a new entrant, not a reference to the original enemy, can set it off.
		state = _begin_motion_case(manager,[],number)
		_advance_motion_case(manager,[],32)
		_check(not state.has("wake") and hits==0,"empty approach must remain quiet")
		dummy.body.position = state.goal
		_advance_motion_case(manager,group,11)
		_check(state.has("wake"),"new arrival was not detected")
		state = _begin_motion_case(manager,[],number)
		_advance_motion_case(manager,[],214)
		_check(state.finished and hits==0,"empty trap leaked or dealt damage")

		# A body already there cannot trigger by waiting out the arm timer.
		dummy.body.position = Vector2.ZERO
		state = _begin_motion_case(manager,group,number,Rect2(-10,-10,20,20))
		_check(state.goal.is_zero_approx(),"did not respect blocked placement")
		_advance_motion_case(manager,group,28)
		_check(hits==0 and not state.has("wake"),"pre-existing overlap armed itself")
		dummy.body.position = Vector2(280,0)
		_advance_motion_case(manager,group,3)
		dummy.body.position = state.goal
		_advance_motion_case(manager,group,10)
		_check(state.has("wake"),"exit and re-entry should activate")

	dummy.body.position = Vector2(86,0)
	var seam := _begin_motion_case(manager,group,28)
	_check(seam.goal.x<60.0 and seam.goal.x>0.0,"the seam must not open on or behind a close enemy")
	dummy.body.position = seam.goal
	_advance_motion_case(manager,group,8)
	_check(hits==0 and seam.dim,"telegraph skipped")
	_advance_motion_case(manager,group,14)
	_check(hits==1 and not seam.dim,"a crossing should only burn once")


func _check_star(manager, group: Array) -> void:
	for i in group.size():
		group[i].body.position = Vector2(90+i*105,0)
		group[i]._hit_counter = 0
	var chain := _begin_motion_case(manager,group,15)
	_advance_motion_case(manager,group,15)
	_check(hits==1 and chain.form=="cracker" and chain.height>0,"missing spark in transit")
	_advance_motion_case(manager,group,40)
	_check(hits==3 and group[3]._hit_counter==0 and chain.finished,"at most three linked blasts")
	chain = _begin_motion_case(manager,group,15)
	group[0].body.position = Vector2(90,160)
	_advance_motion_case(manager,group,40)
	_check(chain.finished and hits==0,"empty blast launched another spark")

	group[0].body.position = Vector2(95,0)
	var solo := [group[0]]
	var sand := _begin_motion_case(manager,solo,16)
	_advance_motion_case(manager,solo,10)
	_check(sand.goal.x>150 and sand.height>50 and hits==0,"bottle should arc over the enemy")
	_advance_motion_case(manager,solo,10)
	_check(hits==0 and sand.pos.x>130,"outbound damage")
	_advance_motion_case(manager,solo,12,Vector2(-100,20))
	_check(sand.form=="grit" and hits==1,"return missing or repeated")
	_advance_motion_case(manager,solo,32,Vector2(-100,20))
	_check(sand.finished and sand.pos.is_zero_approx() and hits==1,"return should end at the release point")

	var spot := _begin_motion_case(manager,solo,47)
	_advance_motion_case(manager,solo,6,Vector2(-10,0))
	_check(hits==0 and spot.pos==Vector2(-10,0) and spot.height>=80,"orb should rise before firing")
	_advance_motion_case(manager,solo,4,Vector2(-20,0))
	_check(hits==1 and spot.points[0]==spot.pos and spot.points[1]==group[0].body.position,"first ray origin")
	group[0].body.position = Vector2(900,0)
	_advance_motion_case(manager,group,44)
	_check(hits==3 and spot.finished and spot.goal.x<400,"must resample reachable enemies")
	spot = _begin_motion_case(manager,[group[1]],47)
	manager.cast_equipped(.70,Vector2.ZERO,[group[1]],_damage)
	_check(spot.phase==3 and hits==3,"a slow frame swallowed a beam")

extends "res://tests/distillery_combat.gd"
## Validate the sweep across a full frame and the timing of embedded tips.
var manager := MANAGER.new()
var targets: Array[Dictionary] = []

func _begin(n: int, points: Array, weak_index := -1) -> void:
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
		var hp := 2500.0 if targets.size()==weak_index else 5000.0
		targets.append({"body":body,"hp":hp,"max_hp":5000.0,"_hit_counter":0})
	var id := TABLE.from_number(n)
	manager.set_quality_skills([id])
	manager.cast_equipped(1.0/60.0,Vector2.ZERO,targets,_damage,{"facing":Vector2.RIGHT})
	_check(not starts.is_empty(),"launch")
	manager.runtime_for(id).cooldown_left = 40

func _step(frames: int, fps: int) -> void:
	for frame in frames:
		manager.cast_equipped(1.0/fps,Vector2.ZERO,targets,_damage,{"facing":Vector2.RIGHT})

func _run() -> void:
	seed(17151)
	manager.setup(&"",self)
	for fps in [30,60,120]:
		_begin(151,[Vector2(90,0),Vector2(160,0)])
		_step(fps,fps)
		_check(hits==1 and targets[0]._hit_counter==1,"first contact only")
		_begin(153,[Vector2(50,0)])
		_step(fps,fps)
		_check(hits==5,"individual needle hits at close range")
		for tag in ["normal","elite","expedition_elite","boss","control_immune","anchored"]:
			_begin(156,[Vector2(144,0)])
			targets[0][tag] = true
			_step(fps,fps)
			var rooted := float(targets[0].get("root_left",0.0))>.5
			_check(hits==1 and rooted==(tag=="normal"),"pin "+tag)
		_begin(156,[Vector2(140,0)])
		targets[0].body.position.y = 100
		_step(fps,fps)
		_check(hits==0,"no steering after release")
		_begin(157,[Vector2(68,0),Vector2(140,-37),Vector2(210,37),Vector2(210,80)])
		_step(fps,fps)
		_check(hits==3 and targets[3]._hit_counter==0,"cross-thread width and no repeat")
		_begin(158,[Vector2(85,0)])
		_step(roundi(fps*.20),fps)
		_check(hits==1,"tip goes in first")
		_step(fps,fps)
		_check(hits==2,"one pull")
		_begin(159,[Vector2(56,0),Vector2(-60,0),Vector2(0,60),Vector2(0,-60),Vector2(95,0)])
		_step(fps,fps)
		_check(hits==4 and targets[4]._hit_counter==0,"each radial tip stops independently")
		_begin(159,[Vector2(202,0),Vector2(-207,0)])
		_step(fps,fps)
		_check(hits==1,"distant fallback")
		_begin(160,[Vector2(56,0),Vector2(0,90)],1)
		_step(roundi(fps*.15),fps)
		_check(hits==1 and targets[1]._hit_counter==1,"priority and delay")
		targets[1].body.position.x = -47
		_step(fps,fps)
		_check(hits==2 and targets[1]._hit_counter==2,"cross follows the embedded needle")
		_begin(160,[Vector2(56,0),Vector2(0,90)],1)
		_step(roundi(fps*.15),fps)
		targets[1].hp = 0
		_step(fps,fps)
		_check(hits==1,"dead victim cancels follow-up")
		_begin(160,[Vector2(72,0)])
		_step(fps,fps)
		_check(hits==1,"one tip against healthy enemies")
	manager.clear()
	for e in targets: e.body.free()
	print("DISTILLERY_NEEDLE checks=",total," failures=",problems)
	quit(0 if problems.is_empty() else 1)

extends "res://tests/distillery_combat.gd"

# Temporal assertions complement the 200-host smoke pass, without the arena's AI or dummies.
var manager := MANAGER.new()
var foes := []
var cases := 0
var impacts: Array[Dictionary] = []

func play_skill_fx(info: Dictionary) -> void:
	super.play_skill_fx(info)
	if info.event=="distill_hit" and info.radius>=30.0:
		impacts.append(info.state)

func _ticks(count: int, pos := Vector2.ZERO, walking := false) -> void:
	for i in count:
		manager.cast_equipped(1.0/60,pos,foes,_damage,{"moving":walking,"facing":Vector2.RIGHT})

func _start(number: int) -> void:
	current = number
	cases += 1
	manager.clear()
	manager.set_quality_skills([TABLE.from_number(number)])
	for e in foes:
		e.hp = 10000.0
		e._hit_counter = 0
		e.body.position = Vector2(90,0)
	impacts.clear()
	starts.clear()
	shown = 0
	hits = 0
	_ticks(1)
	_check(shown==1,"one launch")

func _run() -> void:
	manager.setup(&"",self)
	var pool := MANAGER.PROJECTILE_POOL.new()
	pool.warm(0,1)
	manager.projectile_pool = pool
	var body := Node2D.new()
	root.add_child(body)
	foes.append({"body":body})
	_start(7)
	_ticks(55)
	_check(pool.shot_serial==1 and pool.shot_returns==1,"flight returned after last hit")
	pool.advance(6)
	_check(hits==3,"three hits on a survivor")
	# Keep the same flight after a kill. Only the unspent hits may transfer.
	var next := Node2D.new()
	root.add_child(next)
	foes.append({"body":next})
	_start(7)
	foes[0].hp = 1
	next.position = Vector2(155,0)
	_ticks(57)
	_check(pool.shot_capacity==1 and pool.shot_returns==2,"reuse without stale contacts")
	_check(foes[0]._hit_counter==1 and foes[1]._hit_counter==2,"drill transfers remaining hits only")
	_start(10)
	_check(hits==2,"close pair triggers an immediate nova")
	foes.pop_back()
	next.free()
	_start(10)
	_check(hits==0,"single enemy keeps projectile flight")
	_ticks(25)
	_check(hits==1,"one direct hit")
	_start(9)
	_ticks(25)
	_check(hits==1,"the mark must not detonate from its own impact")
	foes[0]._hit_counter += 1
	_ticks(2)
	_check(hits==2,"a new hit detonates the mark")
	_ticks(76)
	_check(hits==2,"no duplicate timeout detonation")
	_check_fuse_and_seals()
	_check_wall_ticks()
	_start(30)
	_ticks(21)
	_check(hits==1,"first flash only")
	_ticks(44)
	_check(hits==2,"second flash only once")
	_start(47)
	_ticks(60)
	_check(hits==3,"three independently aimed beams with one available target")
	for id in [109,139]:
		_start(id)
		_ticks(9)
		_check(hits==0,"wait for a step")
		_ticks(5,Vector2(48,0),true)
		_check(hits>0,"fire early on movement")
		_start(id)
		_ticks(55)
		_check(hits>0,"automatic release at rest")
	_start(143)
	for i in 2:
		_check(is_equal_approx(manager.absorb_mica(99,Vector2.ZERO),8.4),"one 60% plate per hit")
	_check(manager.absorb_mica(99,Vector2.ZERO)==0,"no third layer")
	_start(149)
	_check(manager.absorb_mica(99,Vector2.ZERO)>0,"primary shield")
	_check(manager.absorb_mica(99,Vector2.ZERO)==0,"reform interval")
	_ticks(22)
	_check(manager.absorb_mica(99,Vector2.ZERO)>0,"reformed shield")
	for id in [195,198]:
		_start(id)
		_ticks(1000)
		_check(shown==1 and manager.active.size()==1 and manager.walk_bonus==0,"idle movement charges do not accumulate")
		_ticks(12,Vector2(12,0),true)
		_check(manager.walk_bonus>0,"starts on movement")
		manager.runtimes[0].cooldown_left = 50.0
		_ticks(190)
		_check(manager.active.is_empty()==(id==198),"only stored wind pauses mid-run")
		_ticks(180,Vector2(50,0),true)
		_check(manager.active.is_empty(),"stored wind depletes while walking")
	manager.clear()
	_check(pool.shot_serial==pool.shot_returns,"all projectiles released exactly once")
	pool.close()
	body.free()
	print("QUALITY_SKILLS_LEVEL_ONE cases=%d checks=%d failures=%d" % [cases,total,problems.size()])
	for message in problems: printerr(message)
	quit(0 if problems.is_empty() else 1)

func _check_fuse_and_seals() -> void:
	_start(18)
	var bottle: Dictionary = starts[0]
	_ticks(9)
	_check(bottle.form=="bottle" and bottle.height>57 and hits==0,"visible arc without contact")
	manager.notify_bolt(foes[0])
	_ticks(15)
	_check(bottle.form=="fuse_ring" and bottle.pos==bottle.goal and hits==0,"landing must start a fresh fuse")
	foes[0].body.position.x += 160
	manager.notify_bolt(foes[0])
	foes[0].body.position.x -= 160
	_ticks(5)
	_check(hits==0 and bottle.form=="fuse_ring","outside hit must not light fuse")
	manager.notify_bolt(foes[0])
	_ticks(1)
	_check(hits==1 and bottle.form=="fuse_blast" and bottle.wake<.4,"attack ignites immediately")
	_ticks(4)
	_check(bottle.form=="fuse_blast" and bottle.progress>.3 and bottle.progress<.6,"no default field over the fading fuse")
	_ticks(66)
	_check(hits==1 and impacts.size()==1 and bottle.finished,"no extra blast at timeout")
	_start(18)
	_ticks(63)
	_check(hits==0,"wait for the whole fuse when unassisted")
	_ticks(20)
	_check(hits==1 and impacts.size()==1,"timeout detonation")
	_start(39)
	var seal: Dictionary = starts[0]
	_ticks(25)
	_check(hits==1 and seal.form=="mark" and is_equal_approx(seal.radius,seal.extent*1.4),"visible enlarged seal, no idle reactivation")
	_ticks(1,Vector2(28,0),true)
	_check(hits==2 and seal.finished and is_equal_approx(impacts[-1].radius,seal.radius),"walking deeper into a close seal")
	_start(39)
	seal = starts[0]
	_ticks(20,Vector2(-72,0),true)
	_ticks(64,Vector2(-10,0),true)
	_check(hits==1 and not seal.finished,"outside an active seal")
	foes[0].body.position.x += 90
	_ticks(1,Vector2(6,0),true)
	_check(hits==2 and seal.finished,"caster and target in enlarged rim")
	_start(40)
	_ticks(35)
	_check(hits==2 and starts[0].height>130.0,"two light stamps before the wind-up")
	foes[0].body.position.x+=86.0
	_ticks(14)
	_check(hits==3 and impacts.size()==3 and impacts[2].slam and not impacts[1].slam and impacts[2].radius>impacts[1].radius*1.23,"heavy third hit covers a wider area")
	_start(40)
	manager.cast_equipped(.83,Vector2.ZERO,foes,_damage)
	_check(hits==3 and impacts.size()==3 and impacts[2].slam,"a slow frame must not swallow a stamp")

func _check_wall_ticks() -> void:
	for n in [21,22,23,25,26,27]:
		_start(n)
		var wall: Dictionary = starts[0]
		var foot := Vector2(90,0) if n==26 else Vector2.ZERO
		_ticks(26,foot,true)
		_check(hits==1,"overlapping flames should only hit once in a pulse")
		_ticks(87,foot)
		_check(hits>=2 and hits<=4,"flames should burn again with a per-foe cooldown")
		if n==26: _check(wall.pos==foot,"trail and player must agree")
		_ticks(40,foot)
		_check(wall.finished,"expired wall must retire")
	_start(24)
	_ticks(2)
	_check(hits==1,"crossbar covers the old central blind spot")
	_start(29)
	var half: Dictionary = starts[0]
	_ticks(14)
	foes[0].body.position = half.goal + Vector2(0,-62)
	_ticks(1)
	_check(half.get("reverse",false),"first contact must switch sides")
	var other := Node2D.new()
	root.add_child(other)
	other.position = half.goal + Vector2(0,62)
	foes.append({"body":other,"hp":1.0,"_hit_counter":0})
	_ticks(1)
	_check(foes[1].hp<=0,"other side hit")
	_ticks(16)
	_check(not half.reverse,"an immediate kill must not swallow the next switch")
	foes.pop_back()
	other.free()

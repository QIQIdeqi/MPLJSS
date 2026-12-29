extends "res://tests/distillery_combat.gd"
## Compare the projectile's own pose, impact receipt and hit ledger. No stage,
## saved character, random target movement or visual motion simulation.
const RUNES := preload("res://scripts/skills/quality_runes.gd")
const PAINT := preload("res://scripts/fx/distillery_paint.gd")
var manager := MANAGER.new()
var foes := []
var shot := {}
var cracks := []
var dt := 1.0/60.0
var context := {}

func play_skill_fx(info: Dictionary) -> void:
	super.play_skill_fx(info)
	if info.event=="distill_hit" and info.state.get("stone_crack",false):
		cracks.append(info.state)

func _tick(seconds := 0.0) -> void:
	manager.cast_equipped(dt if seconds<=0 else seconds,Vector2.ZERO,foes,_damage,context)

func _cast(number: int, x := 200.0, runes := []) -> void:
	current = number
	manager.clear()
	manager.quality_runes = null
	var id := TABLE.from_number(number)
	manager.set_quality_skills([id])
	if not runes.is_empty():
		var kit := RUNES.new()
		kit.set_hosts([id])
		for i in runes.size():
			_check(kit.relocate(kit._create_item(runes[i],1),id,i),"无法试装 "+runes[i])
		manager.quality_runes = kit
	hits = 0
	starts.clear()
	cracks.clear()
	for i in foes.size():
		foes[i].body.position = Vector2(x if i==0 else 900.0+i*40.0,0)
		foes[i].hp = 10000.0
		foes[i]._hit_counter = 0
	context = {"facing":Vector2.RIGHT,"moving":number==118}
	_tick()
	manager.runtime_for(id).cooldown_left = 30.0
	shot = starts[0]

func _until(seconds: float) -> void:
	for i in 300:
		if shot.finished or shot.age+.00001>=seconds: return
		_tick()
	_check(false,"弹道超时")

func _check_foot(hd: bool) -> void:
	# The full billboard is wider than its visible rim. Compare the centre
	# against a projected radius above the terrain, with a pitched camera.
	var p := PAINT.new()
	p.world = hd
	p.host = Node3D.new() if hd else Node2D.new()
	p.ground_height = func(at: Vector2): return 88.0+at.x*.13
	p.right = Vector3.RIGHT
	p.down = Vector3(0.0,-.6,.8) if hd else Vector3.DOWN
	p.state = shot
	p.position = shot.pos
	p.number = current
	p.direction = shot.dir
	p.radius = shot.radius
	p.age = shot.age
	p.height = shot.height
	p.alpha = 1.0
	p.compose("stone",shot.points)
	var sprite = p.sprites[p.cursor-1]
	var foot: Vector3 = p.at(p.position,-4.0)
	var height: float = (sprite.position*100.0-foot).dot(-p.down) if hd else PAINT.flat(foot).y-sprite.position.y
	_check(is_equal_approx(height,p.radius+p.height),"岩浪接地点偏离地表")
	p.host.free()

func _run() -> void:
	seed(111)
	manager.setup(&"",self)
	for i in 4:
		var body := Node2D.new()
		root.add_child(body)
		foes.append({"body":body})
	for fps in [30,60,120]:
		dt = 1.0/fps
		_cast(111)
		foes[1].body.position = Vector2(310,0)
		_until(.13)
		_check(shot.roll>1.5 and shot.height==0 and hits==0,"圆石起滚")
		_until(1.4)
		_check(shot.finished and hits==2 and is_equal_approx(shot.distance,shot.reach),"直路每敌一次")
		_cast(113)
		foes[1].body.position = Vector2(150,0)
		_until(.12)
		_check(shot.height>14.0 and shot.phase==0 and hits==0,"方岩腾空段")
		_until(.28)
		_check(shot.phase==1 and hits==0,"方岩落点间隙误伤")
		_until(.55)
		_check(shot.phase==2 and hits==1 and foes[0]._hit_counter==1,"方岩翻面落砸")
		_cast(115,205)
		foes[1].body.position = Vector2(296,82)
		foes[2].body.position = Vector2(296,-82)
		foes[3].body.position = Vector2(320,48)
		context.moving = true
		context.facing = Vector2.DOWN
		_until(.27)
		_check(not shot.has("fork") and shot.pos.y==0 and hits==0,"分岔岩提前裂开或跟随跑向")
		_until(.5)
		_check(shot.branches.size()==3 and is_equal_approx(shot.fork.x,shot.reach*.4),"分岔岩分离位置")
		_check(hits==1 and foes[0]._hit_counter==1,"石芯与碎岩重复碾压")
		_until(.9)
		_check(shot.finished and hits==3 and foes[3]._hit_counter==0,"分岔岩三路的空隙误伤")
		_check(is_equal_approx(10000.0-foes[0].hp,shot.runtime.damage()),"石芯伤害")
		for i in [1,2]:
			_check(is_equal_approx(10000.0-foes[i].hp,shot.runtime.damage()*.8),"碎岩伤害")
		_cast(116)
		_until(.115)
		_check(shot.radius>shot.extent and shot.height>6.0,"岩浪浪峰")
		_check_foot(true)
		_check_foot(false)
		_until(.25)
		_check(shot.height>=0 and shot.radius<shot.extent,"岩浪回落")
		_check_foot(true)
		_check_foot(false)
		_until(.9)
		_check(hits==1,"岩浪重复碾压")
		_cast(119)
		_until(.35)
		_check(hits==1 and shot.height==0 and shot.sink>.55 and shot.pos.x>shot.launch.x,"坠震未先贴地减速")
		_check(is_equal_approx(shot.wake*shot.speed+shot.radius+9.0,200.0),"坠震接触时刻随帧率漂移")
		var contact_roll: float = shot.roll
		_until(.49)
		_check(hits==1 and shot.height>28.0 and shot.height<33.0 and shot.roll>contact_roll,"坠震短抛与自转")
		_until(.56)
		_check(hits==1 and shot.height<24.0 and shot.height>0.0,"坠震下落途中提前结算")
		_until(.65)
		_check(hits==2 and shot.finished and cracks.size()==1 and shot.pos.x>210 and shot.pos.x<225,"坠震落砸位置")
		_check(is_equal_approx(10000.0-foes[0].hp,shot.runtime.damage()*1.32),"坠震两次伤害分摊")
		_cast(120)
		foes[1].body.position = Vector2(165,65)
		foes[2].body.position = Vector2(298,0)
		_until(.25)
		_check(hits==0 and cracks.is_empty(),"裂心岩提前炸开")
		_until(.41)
		_check(shot.finished and cracks.size()==1 and hits==3,"裂心岩首触即裂")
		_check(is_equal_approx(shot.pos.x+shot.radius+9.0,200.0),"帧率改变首触位置")
		_check(foes[0]._hit_counter==2 and foes[1]._hit_counter==1 and foes[2]._hit_counter==0,"裂开伤害范围")
		_check(is_equal_approx(10000.0-foes[1].hp,shot.runtime.damage()*1.25),"碎岩伤害")
		shot.roll = -1.0
		_check(cracks.size()==1 and cracks[0].roll>0.0,"回收原弹后丢失裂开姿态")
	dt = 1.0/60.0
	_cast(112)
	foes[1].body.position = Vector2(200,52)
	_until(.37)
	_check(hits==2,"岩棘轮未扫过两侧")
	_cast(114)
	foes[1].body.position = Vector2(200,40)
	foes[2].body.position = Vector2(200,-40)
	_tick(.42)
	_check(shot.points.size()==3 and hits==3,"碎砾带长帧穿过敌人")
	_cast(115,378)
	foes[1].body.position = Vector2(296,82)
	foes[2].body.position = Vector2(296,-82)
	context.clip_segment = func(_a: Vector2,b: Vector2): return Vector2(b.x,maxf(-34,b.y))
	_tick(.82)
	_check(hits==2 and foes[2]._hit_counter==0 and shot.finished,"分岔岩长帧丢失石芯或单侧撞墙牵连另一路")
	_cast(115,402,["cast_range","shot_speed"])
	_until(.81)
	_check(hits==1 and shot.reach>402 and shot.speed>490,"分岔岩远端石芯与符文")
	_cast(117)
	var width: float = shot.radius
	_until(.46)
	_check(shot.radius<width*.72 and shot.distance>220,"蚀轮逐渐剥落并加速")
	_cast(118)
	_until(.24)
	_check(shot.dim and hits==0,"停步崩岩提前出手")
	context.moving = false
	_until(.66)
	_check(not shot.dim and hits==1,"停步崩岩没有出手")
	_cast(119)
	foes[0].body.position.y = 38.0
	_until(.5)
	_check(hits==1 and shot.height>0 and shot.height<22,"擦碰应弹得更低")
	foes[0].body.position = Vector2(200,180)
	_until(.7)
	_check(hits==1 and shot.finished and shot.pos.y==0,"坠震落砸追踪已离开的怪物")
	_cast(119,200,["shot_speed","cast_range"])
	context.clip_segment = func(_a: Vector2,b: Vector2): return Vector2(minf(209,b.x),b.y)
	_tick(.8)
	_check(shot.finished and hits==2 and shot.pos.x==209 and shot.speed>500 and shot.reach>384,"坠震长帧越墙或符文失效")
	_cast(120)
	foes[0].body.position.y = 170
	_until(.85)
	_check(hits==0 and shot.finished and shot.pos.y==0 and cracks.is_empty(),"落空追踪或自行炸开")
	_cast(120)
	context.clip_segment = func(_a: Vector2,b: Vector2): return Vector2(minf(84,b.x),b.y)
	foes[0].body.position = Vector2(91,0)
	_until(.9)
	_check(shot.finished and shot.pos.x==84 and hits==0 and cracks.is_empty(),"撞墙误炸")
	_cast(120)
	foes[1].body.position = Vector2(182,39)
	_tick(.45)
	_check(foes[0]._hit_counter==2 and foes[1]._hit_counter==1,"擦边目标抢走正面首撞")
	_cast(120,402,["cast_range","shot_speed"])
	_until(.65)
	_check(shot.finished and cracks.size()==1 and shot.reach>402 and shot.speed>525,"射程与弹速符文")
	manager.clear()
	for enemy in foes: enemy.body.free()
	print("DISTILLERY_STONE checks=",total," failures=",problems)
	quit(0 if problems.is_empty() else 1)

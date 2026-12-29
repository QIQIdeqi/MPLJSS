extends SceneTree
## Fast regression for the acid and fog variants. No save or stage required.
const TABLE := preload("res://scripts/skills/quality_skill_catalog.gd")
const MANAGER := preload("res://scripts/skills/skill_manager.gd")
const RUNES := preload("res://scripts/skills/quality_runes.gd")
const STEP := 1.0/60.0

var manager := MANAGER.new()
var enemies: Array[Dictionary] = []
var cast := {}
var hits := 0
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func play_skill_fx(info: Dictionary) -> void:
	if info.event == "distill": cast = info.state

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok: failures.append(reason)

func _damage(e: Dictionary, amount: float, _time: float, _slow: float, _color: Color) -> float:
	e.hp -= amount
	e._hit_counter += 1
	hits += 1
	return amount

func _tick(frames := 1, hero := Vector2.ZERO) -> void:
	for i in frames: manager.cast_equipped(STEP,hero,enemies,_damage,{"facing":Vector2.RIGHT})

func _start(number: int, count: int, expand := false) -> void:
	manager.clear()
	manager.quality_runes = null
	cast = {}
	hits = 0
	for e in enemies: e.body.free()
	enemies.clear()
	for i in count:
		var body := Node2D.new()
		root.add_child(body)
		body.position = Vector2.from_angle(i*TAU/count)*120.0
		enemies.append({"body":body,"hp":10000.0,"_hit_counter":0,"slow_left":0.0})
	var id := TABLE.from_number(number)
	manager.set_quality_skills([id])
	if expand:
		var kit := RUNES.new()
		kit.set_hosts([id])
		_check(kit.relocate(kit._create_item("area_up",1),id,0),"雾桥未能装上扩域")
		manager.quality_runes = kit
	_tick()
	manager.runtime_for(id).cooldown_left = 30.0

# The original smoke cases keep the last slow as proof of contact. Timed
# cases also simulate the enemy clock so a stale slow cannot pass a check.
func _advance(frames: int, hero := Vector2.ZERO) -> void:
	for i in frames:
		for e in enemies:
			e.slow_left = maxf(0.0,e.slow_left-STEP)
			if e.slow_left==0.0: e.slow_factor = 1.0
		_tick(1,hero)

func _until_age(seconds: float) -> void:
	for i in 300:
		if cast.finished or cast.age+.00001>=seconds: return
		_advance(1)
	_check(false,"%d 落地后计时未推进"%cast.number)

func _slowed(e: Dictionary) -> bool:
	return e.slow_left>0 and is_equal_approx(e.get("slow_factor",1.0),.4)

func _ring() -> void:
	_start(84,2)
	var center: Vector2 = cast.goal
	enemies[0].body.position = center
	enemies[1].body.position = center+Vector2.RIGHT*cast.extent*1.45
	_until_age(STEP)
	var initial: float = cast.radius
	_check(cast.get("inner",0)>0 and hits==0,"蚀环刚落地就伤到圆心或外圈")
	_until_age(cast.duration*.45)
	_check(cast.radius>initial and enemies[1]._hit_counter>0,"蚀环扩张未扫中外圈")
	_check(cast.pos==center and enemies[0]._hit_counter==0,"蚀环扩张时圆心移动或受伤")
	_until_age(cast.duration*.96)
	_check(cast.radius<initial and cast.get("inner",-1)==0 and enemies[0]._hit_counter>0,"蚀环收拢未扫到原圆心")

func _splash() -> void:
	_start(90,3)
	var radius: float = cast.extent
	var contact: Vector2 = cast.goal+Vector2.RIGHT*radius*.75
	var witness := enemies[1]
	enemies[0].body.position = contact
	witness.body.position = cast.goal+Vector2.RIGHT*radius*1.75
	enemies[2].body.position = cast.goal+Vector2.RIGHT*radius*.5
	manager.notify_bolt(enemies[0])
	_until_age(.55)
	_check(enemies[0]._hit_counter>=2 and not cast.has("splash_at"),"溅酸被落地前的命中或自身腐蚀触发")
	manager.notify_bolt(witness)
	enemies[0].hp -= 1
	_advance(1)
	_check(not cast.has("splash_at"),"池外命中或单独扣血触发溅酸")
	manager.notify_bolt(enemies[0])
	enemies[0].hp = 0
	enemies[0].body.position = Vector2(900,0)
	_check(cast.get("splash_at")==contact and cast.get("splash_age",-1)==0,"溅酸未锁定致死攻击的命中点")
	_advance(13)
	_check(witness._hit_counter==0,"溅酸未等满 0.22 秒")
	_advance(1)
	_check(witness._hit_counter==1 and cast.get("splash_at")==contact,"目标死亡后溅酸未在原处按时命中池外敌人")
	manager.notify_bolt(enemies[2])
	_advance(27)
	_check(witness._hit_counter==1 and cast.get("splash_at")==contact and cast.radius<radius,"溅酸重复触发或主池没有缩小")

func _splash_exit() -> void:
	_start(90,3)
	var center: Vector2 = cast.goal
	var radius: float = cast.extent
	var walker := enemies[0]
	var witness := enemies[1]
	walker.body.position = center
	witness.body.position = center+Vector2.RIGHT*radius*2.1
	enemies[2].body.position = center-Vector2.RIGHT*radius*1.8
	_until_age(.1)
	_check(not cast.has("splash_at"),"池内静止时误溅出")
	walker.body.position = center+Vector2.RIGHT*radius*1.25
	_tick()
	var edge: Vector2 = cast.get("splash_at",Vector2.INF)
	_check(edge.distance_to(center+Vector2.RIGHT*radius)<1.0,"走出酸池时未在池缘溅起")
	_advance(13)
	_check(witness._hit_counter==0,"出池后酸液未落地就伤敌")
	_advance(1)
	_check(witness._hit_counter==1 and enemies[2]._hit_counter==0 and cast.radius<radius,"出池溅酸未命中附近敌人或误伤另一侧")
	walker.body.position = center
	_tick()
	manager.notify_bolt(walker)
	walker.body.position = center-Vector2.RIGHT*radius*1.4
	_advance(21)
	_check(cast.get("splash_at")==edge and witness._hit_counter==1 and enemies[2]._hit_counter==0,"走出后再次攻击重复触发")
	_start(90,1)
	_until_age(.25)
	enemies[0].hp = 0
	enemies[0].body.position = Vector2(900,0)
	_tick()
	_check(not cast.has("splash_at"),"死亡回收误触发离池")

func _bridge() -> void:
	_start(97,1)
	var radius: float = cast.extent
	enemies[0].body.position = Vector2(2.25,.46)*radius
	_until_age(.15)
	var width: float = cast.width
	_check(cast.points.size()==2 and cast.points[0]==Vector2.ZERO and cast.points[1].x>=2.5*radius-.01
		and width>=radius and _slowed(enemies[0]),"雾桥近投未从脚下向前铺足 2.5 倍半径的宽雾带")
	var hero := Vector2(150,25)
	var edge := Vector2(2.25*radius,width*.5+12)
	enemies[0].body.position = hero+edge
	_advance(18,hero)
	_check(cast.points.size()==2 and cast.points[0]==hero and cast.points[1].x-hero.x>=2.5*radius-.01,
		"越过落点后雾桥未从新脚点向前延伸")
	_check(enemies[0].slow_left==0,"雾桥减速越过雾带边界")
	_start(97,1,true)
	enemies[0].body.position = edge
	_until_age(.15)
	_check(cast.width>width and _slowed(enemies[0]) and hits==0,"扩域未加宽雾桥的实际减速范围")

func _mist_trigger() -> void:
	_start(98,1)
	enemies[0].body.position = cast.goal
	_until_age(.85)
	_check(cast.dim and not cast.has("wake") and enemies[0].slow_left==0,"暮霭把原地驻留当成踏入")
	enemies[0].body.position = Vector2(600,0)
	_advance(1)
	enemies[0].body.position = cast.goal
	_advance(1)
	_check(_slowed(enemies[0]) and cast.left>=cast.duration-STEP,"暮霭再次踏入未触发或等待扣掉了起雾时间")
	var wake: float = cast.get("wake",-1)
	enemies[0].body.position = Vector2(600,0)
	_advance(18)
	enemies[0].body.position = cast.goal
	_advance(1)
	_check(cast.get("wake")==wake and cast.radius>cast.extent,"暮霭再次踏入时重置或起雾后未扩散")

func _wisps() -> void:
	_start(99,5)
	for i in 4: enemies[i].body.position = cast.goal
	var neighbor := enemies[4]
	neighbor.body.position = Vector2(900,0)
	_until_age(.15)
	_check(cast.points.is_empty() and neighbor.slow_left==0,"余雾离场前已产生小雾")
	var radius: float = cast.extent
	for i in 3: enemies[i].body.position = cast.goal+Vector2.RIGHT.rotated(i*PI*.5)*radius*2.5
	_advance(1)
	enemies[3].body.position = cast.goal+Vector2.UP*radius*2.5
	enemies[0].body.position += Vector2.RIGHT*radius
	neighbor.body.position = enemies[0].body.position+Vector2.UP*radius*.35
	_advance(10)
	_check(cast.points.size()==3 and enemies[0].body.position in cast.points and enemies[3].body.position not in cast.points,
		"余雾未跟随离开的敌人或超过三团")
	_check(_slowed(neighbor) and hits==0,"余雾小雾未给池外邻居施加 60% 减速")
	_advance(64)
	_check(not cast.finished and cast.points.is_empty(),"余雾小雾未按时消散")

func _tides() -> void:
	_start(100,1)
	_until_age(cast.duration*.25)
	_check(not cast.dim and _slowed(enemies[0]),"潮息第一段未起雾")
	_until_age(cast.duration*.53)
	_check(cast.dim and enemies[0].slow_left==0,"潮息间歇仍在刷新减速")
	_until_age(cast.duration*.72)
	_check(not cast.dim and _slowed(enemies[0]) and hits==0,"潮息第二段未恢复减速")

func _run() -> void:
	seed(38971)
	manager.setup(&"",self)
	var patterns := {}
	for iteration in 16:
		_start(83,8)
		var unique := {}
		for spot in cast.spots: unique[spot] = true
		_check(unique.size()==3,"青斑没有选出三个不同的目标")
		for spot in unique: _check(enemies.any(func(e): return e.body.position==spot),"出现非目标落点")
		var original: Array = cast.spots.duplicate()
		patterns[original[0]] = true
		for e in enemies: e.body.position += Vector2(700,0)
		_tick(21)
		_check(cast.points==original and hits==0,"青斑追踪了投掷后移动的目标")
	_check(patterns.size()>1,"青斑总选相同目标")
	_start(83,1)
	_tick(20)
	_check(cast.points.size()==3 and hits==1,"青斑同点重叠重复伤害")
	_start(87,1)
	_tick(18)
	_check(cast.has("drops") and cast.points.is_empty() and hits==0,"滴漏在落地前伤敌")
	_tick(10)
	_check(cast.points.size()==1 and hits==1,"滴漏首次落地未腐蚀目标")
	var first: Vector2 = cast.points[0]
	enemies[0].body.position += Vector2(112,0)
	_tick(21)
	_check(first in cast.points and cast.points[-1].distance_to(first)>60,"滴漏旧酸池随敌人移动")
	enemies[0].hp = 0
	_tick(65)
	_check(cast.finished,"目标死亡后继续滴漏")
	for n in [88,98]:
		_start(n,1)
		var spot: Vector2 = cast.goal
		enemies[0].body.position = Vector2(500,0)
		_tick(33)
		_check(cast.dim and not cast.has("wake") and hits==0,"未入池提前触发")
		enemies[0].body.position = spot
		_tick()
		_check(cast.has("wake") and not cast.dim,"入池未在同帧触发")
		if n==88:
			_tick(64)
			_check(cast.finished and hits>=6,"酸沸持续时间或频率错误")
		else:
			_check(hits==0 and enemies[0].slow_left>0,"暮霭应仅减速")
	for n in range(91,101):
		_start(n,1)
		if n==96: enemies[0].body.position = Vector2.ZERO
		if n==98:
			_tick(37)
			_check(enemies[0].slow_left==0.0,"暮霭未进入就减速")
			enemies[0].body.position = cast.goal
		_tick(135)
		_check(hits==0 and _slowed(enemies[0]),"%d 迷雾应只减速 60%%"%n)
	_ring()
	_splash()
	_splash_exit()
	_bridge()
	_mist_trigger()
	_wisps()
	_tides()
	manager.clear()
	for e in enemies: e.body.free()
	print("DISTILLERY_POOLS checks=",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)

extends SceneTree
## Real stage input, hit counts and single-cast trajectories.
const MARK := preload("res://scripts/skills/fire_target.gd")
var host := ""
const TABLE := preload("res://scripts/skills/quality_skill_catalog.gd")
const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
var stage
var q
var checks := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FIRE_ROUTE_FAIL ",label)

func _setup(number: int, runes: Array, offsets: Array) -> void:
	host = TABLE.from_number(number)
	var bindings := []
	for i in runes.size():
		bindings.append({"host":host,"rune":runes[i],"slot":i,"level":1})
	_check(stage.configure_quality_test([host],bindings),"装备 "+host+str(runes))
	q = stage.quality_battle.runes
	stage._build_panel.hide()
	stage.trace.clear()
	stage.rune_fx.clear()
	for i in offsets.size():
		var e: Dictionary = stage.enemies[i]
		e.body.position = stage.player.position + offsets[i]
		e.hp = 200.0
		e.max_hp = e.hp
		e.elite = false
		e.boss = false
		e.anchored = false


func _tick(count: int, fps := 60) -> void:
	for i in count:
		stage.advance_combat_skills(1.0/fps,false)
		stage.test_skills().runtime_for(host).cooldown_left = 40

func _click(at: Vector2) -> void:
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		root.push_input(event,true)

func _tracking() -> void:
	var line := [Vector2(109,0),Vector2(254,0),Vector2(-262,0)]
	_setup(1,[],line)
	_tick(2)
	stage.enemies[0].body.position.y += 86
	_tick(58)
	_check(stage.enemies[0].hp==200 and stage.enemies[1].hp<200,"没有追踪时保持直线")
	_setup(1,["tracking"],line)
	await process_frame
	var lock: Dictionary = stage.enemies[1]
	var at := MARK.center(stage,lock)
	_click(at)
	_check(is_same(q.fire_lock,lock) and is_instance_valid(stage._fire_target),"点选指定目标并显示标记")
	_tick(12)
	lock.body.position.y += 88
	_tick(60)
	_check(lock.hp<200 and stage.enemies[0].hp==200 and stage.build_hits==1,"越过挡路敌人，跟随指定目标")
	_click(at+Vector2(0,-116))
	_check(q.fire_lock.is_empty(),"空白取消")
	_setup(1,["tracking"],line)
	_tick(2)
	stage.enemies[0].body.position.y += 54
	_tick(60)
	_check(stage.enemies[0].hp<200 and stage.enemies[1].hp==200,"无标记时追踪最近目标")
	_setup(1,["tracking"],line)
	q.fire_lock = stage.enemies[1]
	_tick(2)
	stage.enemies[1].hp = 0.
	stage.enemies[0].body.position.y += 140.
	_tick(56)
	_check(stage.build_hits==0,"目标提前死亡后不改追旁边的敌人")

func _guided_paths() -> void:
	var row := [Vector2(72,0),Vector2(145,0),Vector2(234,0)]
	for number in [1,161]:
		var keys := ["tracking","pierce"] if number==1 else ["pierce"]
		_setup(number,keys,row)
		_tick(2)
		_check(stage.test_skills().active.any(func(s):return is_same(s.target,stage.enemies[2])),"追踪穿透选最远 "+host)
		_tick(70)
		_check(stage.enemies.all(func(e):return e.hp<200) and stage.build_hits==3 and q.flights.is_empty(),
				"沿途两敌与锁定目标各命中一次，终点不再补弹 "+host+str(stage.build_hits))
	_setup(1,["pierce","tracking"],row)
	q.fire_lock = stage.enemies[1]
	_tick(72)
	_check(stage.enemies[0].hp<200 and stage.enemies[1].hp<200 and stage.enemies[2].hp==200 and stage.build_hits==2,
			"点名覆盖默认最远目标，穿透只扫到指定目标")
	_setup(1,["tracking","pierce","rapid"],row)
	_tick(100)
	_check(stage.build_hits==6 and q.flights.is_empty(),"追踪穿透补弹复用路线且独立命中 "+str(stage.build_hits))
	_setup(151,["rapid"],[Vector2(112,0),Vector2(212,0),Vector2(50,120)])
	for frame in 40:
		_tick(1)
		if not q.flights.is_empty(): break
	_check(not q.flights.is_empty(),"魂针连射已发出")
	stage.enemies[0].body.position.y+=90
	_tick(48)
	_check(stage.enemies[1].hp<200 and stage.build_hits==2,"连射出手后不跟人拐弯")

func _orb_routes() -> void:
	var arc := [Vector2(210,0),Vector2(0,-96),Vector2(96,0)]
	for keys in [["orbit","rapid"],["orbit","reversal"],["orbit","pierce"],["orbit","burst"],["orbit","cast_range"]]:
		_setup(161,keys,arc)
		stage.player.facing = stage.player.Facing.RIGHT
		if "burst" in keys: stage.enemies[2].body.position = stage.player.position+Vector2(16,-128)
		if "cast_range" in keys: stage.enemies[1].body.position = stage.player.position+Vector2(0,-126)
		_tick(90)
		var counts: Array = [0,0,0]
		for e in stage.trace:
			if e[0]=="damage": counts[e[1]]+=1
		var expected := [0,2,0] if keys[1] in ["rapid","reversal"] else [0,1,1]
		if keys[1]=="cast_range": expected = [0,1,0]
		_check(counts==expected and q.flights.is_empty(),str(keys)+" 只打弧上和合法衍生目标 "+str(counts))
	_setup(161,["orbit","rapid","volley"],[Vector2(0,-96),Vector2(35,-172),Vector2(-35,-172)])
	stage.player.facing = stage.player.Facing.RIGHT
	_tick(96)
	_check(stage.rune_fx.filter(func(f):return f.event=="path_flight" and f.state.rune=="volley").size()==4
			and stage.enemies.all(func(e):return e.hp<200),"两轮都从绕行接触处齐射，不重新索敌")

func _wheel() -> void:
	var line := [Vector2(124,0),Vector2(-130,0),Vector2(246,0)]
	_setup(2,[],line)
	_tick(110)
	_check(stage.enemies[0].hp<200 and stage.enemies[2].hp<200 and stage.enemies[1].hp==200,"原日轮直行")
	_setup(2,["collision"],line)
	_tick(54,30)
	_check(stage.enemies[0].hp<200 and stage.enemies[1].hp<200 and stage.build_hits>=3 and stage.build_hits<7,"分离再撞同一个敌人也扣血 "+str(stage.build_hits))
	_setup(2,["collision","reversal"],line)
	_tick(126,30)
	_check(stage.build_hits>=6 and stage.enemies[2].hp==200 and q.flights.is_empty(),"折返沿反射路径归来，多次碰撞 "+str(stage.build_hits))
	for fps in [30,60,120]:
		_setup(2,["collision"],[Vector2(76,0),Vector2(-76,0),Vector2(260,0)])
		_tick(fps*2,fps)
		_check(stage.build_hits>=5 and stage.build_hits<=12 and stage.enemies[2].hp==200,"碰撞按分离计次 "+str([fps,stage.build_hits]))
	_setup(2,["collision"],[Vector2(122,0),Vector2(-260,0),Vector2(270,0)])
	_tick(2)
	stage.enemies[0].body.position.y+=18
	_tick(18)
	var reflected := false
	for s in stage.test_skills().active:
		if s.has("rebound_at") and s.axis.y<-.2: reflected = true
	_check(reflected,"擦碰沿法线斜向反射")

func _hops() -> void:
	var offsets := [Vector2(96,0),Vector2(225,0),Vector2(353,0)]
	_setup(5,[],offsets)
	_tick(73)
	_check(stage.build_hits==3,"无符文时只有三跳")
	_setup(5,["reversal"],offsets)
	_tick(60)
	_check(stage.build_hits==3,"去程落地三次")
	stage.enemies[2].body.position = stage.player.position
	_tick(64)
	_check(stage.build_hits==6 and q.flights.is_empty(),"回程再跳三次，不重复派生直线攻击")

func _fuse() -> void:
	var lane := [Vector2(42,0),Vector2(138,0),Vector2(280,0)]
	_setup(6,["pierce","reversal"],lane)
	var hp: float = stage.hp
	_tick(5)
	_check(stage.build_hits==0,"只连线时无伤害")
	_tick(8)
	_check(stage.enemies[0].hp<200 and stage.enemies[1].hp==200 and stage.enemies[2].hp==200,"火星依次穿过")
	_tick(17)
	_check(stage.build_hits==3 and stage.enemies[2].hp<200 and stage.trace.filter(func(row): return str(row[1])=="distill_hit" and row[3]>30).size()==1,"仅终点爆炸")
	var old_hp: float = stage.enemies[0].hp
	stage.player.position += Vector2(0,-95)
	stage.enemies[1].body.position = stage.player.position
	var previous: float = stage.enemies[1].hp
	_tick(35)
	_check(stage.enemies[0].hp==old_hp and stage.enemies[1].hp<previous and stage.build_hits==4 and stage.hp==hp,"返回玩家新位置爆炸，玩家无伤")
	_setup(6,["pierce"],[Vector2(124,0),Vector2(124,27),Vector2(273,0)])
	_tick(20,30)
	_check(stage.enemies[0].hp<200 and stage.enemies[1].hp==200 and stage.enemies[2].hp<200,"穿透沿途无爆炸溅射")

func _run() -> void:
	var logger := LOG.new()
	OS.add_logger(logger)
	var scene: Node = load("res://scenes/skill_test_stage.tscn").instantiate()
	var combat: bool = scene.get("combat")
	scene.set_script(load("res://tests/rune_matrix_stage_fixture.gd"))
	stage = scene
	stage.combat = combat
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.test_dummy_count = 3
	await _tracking()
	_guided_paths()
	_orb_routes()
	_wheel()
	_hops()
	_fuse()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("FIRE_ROUTES checks=%d failures=%d engine_errors=%d" % [checks,failed,logger.errors])
	quit(1 if failed+logger.errors>0 else 0)

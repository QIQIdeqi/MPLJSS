extends SceneTree
## Deterministic projectile probes and full native casts in the training scene.
const STAGE := "res://scenes/skill_test_stage.tscn"
const RUNTIME_ERRORS := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const NEEDLE := "sk_soul_needle"
const U := 64.0
var stage
var q
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var logger := RUNTIME_ERRORS.new()
	OS.add_logger(logger)
	var scene: Node = load(STAGE).instantiate()
	var combat: bool = scene.get("combat")
	scene.set_script(load("res://tests/rune_matrix_stage_fixture.gd"))
	stage = scene
	stage.combat = combat
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	_routes()
	_links()
	_endings()
	_new_links()
	_shot_routes()
	_rapid_fans()
	_native_bursts()
	_contact_order()
	_orbit_routes()
	_split_shots()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			await _capture(arg.trim_prefix("--capture-dir="))
		elif arg.begins_with("--shots-dir="):
			await _capture_shots(arg.trim_prefix("--shots-dir="))
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("RUNE_PATHS checks=%d failures=%d engine_errors=%d" % [checks, failures, logger.errors])
	quit(1 if failures + logger.errors > 0 else 0)

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("PATH_FAIL ", detail)

func _equip(runes: Array, offsets: Array, tier := 1, host := NEEDLE) -> int:
	var bindings := []
	for i in runes.size():
		bindings.append({"host":host,"rune":runes[i],"slot":i,"level":tier})
	stage.test_dummy_count = {2:3,4:5}.get(offsets.size(),offsets.size())
	_check(stage.configure_quality_test([] if host=="magic_bolt" else [host],bindings),"装备 " + str(runes))
	q = stage.quality_battle.runes
	for i in stage.enemies.size():
		var e: Dictionary = stage.enemies[i]
		e.body.position = stage.player.position + (offsets[i] if i < offsets.size() else Vector2(-280,125))
		e.hp = 100.0
		e.max_hp = 100.0
		e.anchored = false
		e.elite = false
		e.boss = false
	stage.rune_fx.clear()
	var serial: int = q.cast_started(host)
	q.wave(serial).base = 10.0
	return serial

func _step(frames: int) -> void:
	for i in frames:
		q.tick(1.0 / 60.0,stage.player.position,stage.enemies)

func _hit(serial: int) -> void:
	q.paths.on_hit(q,NEEDLE,serial,stage.enemies[0],10.0,10.0)

func _loss(index: int) -> float:
	return 100.0 - float(stage.enemies[index].hp)

func _routes() -> void:
	var serial := _equip(["bounce"],[Vector2(80,0),Vector2(80,96),Vector2(170,96),Vector2(260,96)])
	_hit(serial)
	_check(is_zero_approx(_loss(1)) and q.flights.size()==1,"弹射从命中点出发，未到达时不扣血")
	_step(32)
	_check(is_equal_approx(_loss(1),5.5) and is_equal_approx(_loss(2),5.5) and is_zero_approx(_loss(3)),"一级两跳，逐次就近找敌")
	_check(q.flights.is_empty(),"弹射终止")
	serial = _equip(["pierce"],[Vector2(60,0),Vector2(115,0),Vector2(160,0),Vector2(212,0),Vector2(265,0)])
	_hit(serial)
	_step(30)
	_check(is_equal_approx(_loss(1),7) and is_equal_approx(_loss(2),7) and is_equal_approx(_loss(3),7) and is_zero_approx(_loss(4)),"一级穿透按路径只打三名后排")
	serial = _equip(["volley"],[Vector2(90,0),Vector2(150,70),Vector2(150,-70)])
	_hit(serial)
	_step(25)
	_check(is_zero_approx(_loss(0)) and is_equal_approx(_loss(1),5.5) and is_equal_approx(_loss(2),5.5),"侧路各一次，原目标不重复")
	serial = _equip(["reversal"],[Vector2(168,0),Vector2(90,41),Vector2(95,-62)],3)
	_hit(serial)
	_check(q.flights.size()==1 and q.flights[0].goal.is_equal_approx(stage.enemies[1].body.position),"三级回程向未伤敌修正真实路径")
	_step(28)
	_check(is_equal_approx(_loss(1),9.0) and is_zero_approx(_loss(2)),"三级折返只伤及实际经过的位置")
	serial = _equip(["bounce"],[Vector2(80,0),Vector2(80,260)])
	_hit(serial)
	_check(q.flights.is_empty(),"超过四格不弹射")
	serial = _equip(["rapid"],[Vector2(90,0),Vector2(100,53)],3)
	_hit(serial)
	stage.enemies[0].hp = 0
	_step(45)
	_check(is_equal_approx(_loss(1),10.5),"三级连射在原目标死亡后改锁最近活敌")

func _links() -> void:
	var serial := _equip(["burst","reversal"],[Vector2(150,0),Vector2(150,55)])
	_hit(serial)
	_check(is_zero_approx(_loss(1)),"回程引爆保留首爆")
	_step(24)
	_check(is_equal_approx(_loss(0),6.0) and is_equal_approx(_loss(1),10.0*.45*1.4),"折返按原首爆140%引爆且不再连爆")
	serial = _equip(["rapid","volley"],[Vector2(210,0)],2)
	var start: Vector2 = stage.player.position
	_hit(serial)
	_step(6)
	_check(q.flights.all(func(f): return f.kind!="rapid"),"补射间隔")
	for i in 2:
		stage.player.position += Vector2(0,36)
		_step(2 if i==0 else 7)
		var at: Vector2 = stage.player.position
		var launched: Array = q.flights.filter(func(f): return f.start==at and f.kind in ["volley","rapid"])
		_check(launched.size()==5 and launched.all(func(f): return f.p.origin==at),"角色移动后连射和四枚侧弹一起从新位置出发")
		_check(q.casts[serial]._path.origin==start,"首发坐标不被下一发修改")
	stage.player.position = start
	serial = _equip(["pierce","burst"],[Vector2(64,0),Vector2(112,0),Vector2(155,0),Vector2(108,32)])
	_hit(serial)
	_step(38)
	var routes: Dictionary = q.wave(serial).routes
	_check(routes.centers.size()==3 and routes.blast_hits.get(stage.enemies[3].body.get_instance_id(),0)==2,"贯穿三爆点，同敌只吃两次爆裂")

func _endings() -> void:
	var serial := 0
	for facing in 4:
		for level in [1,2,3]:
			serial = _equip(["orbit"],[Vector2(40,15)],level)
			stage.player.facing = facing
			var st := {"serial":serial,"kind":"projectile","target":stage.enemies[0],"damage":10.0,"range":320.0,"pos":q.hero}
			q.paths.arm(q,st)
			var back: Vector2 = [Vector2.UP,Vector2.DOWN,Vector2.RIGHT,Vector2.LEFT][facing]
			var start := back * (2.1 if level==3 else 1.5) * U
			_check(Vector2(st.pos).is_equal_approx(q.hero+start),"四向均从背后入轨")
			stage.player.facing = (facing+1)%4
			_step(13)
			_check(q.paths.waiting(q,st) and Vector2(st.pos).is_equal_approx(
					q.hero+start.rotated((PI if level==1 else TAU)*13.0/27.0)),"转身不改变已发射弧线")
			_step(13)
			_check(q.paths.waiting(q,st),"弧线未结束")
			_step(1)
			_check(not q.paths.waiting(q,st) and st.orbit_contact.is_empty() and not st.has("orbit_from"),
					"单装环绕转完即止，近敌不补射")
	stage.player.facing = stage.player.Facing.RIGHT
	serial = _equip(["bounce","rapid"],[Vector2(80,0),Vector2(80,96)])
	_hit(serial)
	q.paths.clear(q)
	_step(50)
	_check(q.flights.is_empty() and is_zero_approx(_loss(0)) and is_zero_approx(_loss(1)),"清场取消飞行及延时补射")

func _new_links() -> void:
	var serial := _equip(["quick","rapid"],[Vector2(90,0)])
	_hit(serial)
	_step(4)
	_check(q.flights.is_empty(),"速炼补弹须等80毫秒")
	_step(1)
	_check(q.flights.size()==1 and is_equal_approx(q.flights[0].damage,2.5),"末发前插入25%补弹")
	_step(7)
	_check(is_equal_approx(_loss(0),2.5),"速炼额外弹提前命中")
	_step(10)
	_check(is_equal_approx(_loss(0),7.0),"25%额外弹加45%正常补射")
	serial = _equip(["cast_range","volley"],[Vector2(92,0),Vector2(160,58),Vector2(160,-58),Vector2(160,134),Vector2(160,-134)],2)
	_hit(serial)
	_step(30)
	_check(is_equal_approx(_loss(1),5.5) and is_equal_approx(_loss(2),5.5)
			and is_equal_approx(_loss(3),8.0) and is_equal_approx(_loss(4),8.0),"施放距离仅强化最外层齐射")
	serial = _equip(["shot_speed","orbit"],[Vector2(164,0),Vector2(0,-140),Vector2(0,-152)])
	var st := {"serial":serial,"kind":"projectile","target":stage.enemies[0],"damage":10.0,"range":320.0,"pos":q.hero}
	q.paths.arm(q,st)
	for i in 17:
		_step(1)
		_check(q.paths.waiting(q,st),"加速环绕仍有完整半圈")
	_step(1)
	_check(not q.paths.waiting(q,st) and st.orbit_contact.is_empty() and q.flights.is_empty(),
			"加速环绕 0.30 秒结束，落空不补射")
	serial = _equip(["shot_speed","orbit"],[Vector2(164,0),Vector2(0,-126),Vector2(0,-152)])
	st = {"serial":serial,"kind":"projectile","target":stage.enemies[0],"damage":10.0,"range":320.0,"pos":q.hero}
	q.paths.arm(q,st)
	_step(11)
	_check(not q.paths.waiting(q,st) and is_same(st.orbit_contact,stage.enemies[1]) and is_zero_approx(_loss(1)),
			"加速判定增加0.25格，只交回主弹结算")
	serial = _equip(["burst","crit_chance","pierce"],[Vector2(64,0),Vector2(64,60),Vector2(165,0),Vector2(165,52)])
	q.wave(serial).opening_crit = true
	_hit(serial)
	_step(24)
	_check(is_equal_approx(_loss(1),4.5*1.35) and is_equal_approx(_loss(3),7*.45*.5),"暴击只放大首爆，不扩大范围")
	serial = _equip(["burst","crit_chance","reversal"],[Vector2(155,0),Vector2(155,52)])
	q.wave(serial).opening_crit = true
	_hit(serial)
	_step(24)
	_check(is_equal_approx(_loss(1),4.5*1.35*1.4),"折返引爆保留去程原暴击")

func _rapid_fans() -> void:
	var tested := 0
	var serial := 0
	for host in RUNES.WHITELIST.rapid:
		if not RUNES.supports(host,"volley"):
			continue
		tested += 1
		for level in [1,2,3]:
			var wing := Vector2.RIGHT.rotated(deg_to_rad([0,25,40,55][level]))*150.0
			var keys := ["rapid","volley"] if level!=2 else ["volley","rapid"]
			serial = _equip(keys,[Vector2(90,0),wing,Vector2(wing.x,-wing.y)],level,host)
			q.paths.on_hit(q,host,serial,stage.enemies[0],10.0,10.0)
			_step(58)
			var repeat_power: float = 10.0 * level * [0,.45,.40,.35][level]
			var fan_power := (10.0+repeat_power)*.55
			var side_count: int = stage.rune_fx.filter(func(f):return f.event=="path_flight" and f.state.rune=="volley").size()
			_check(side_count==2*level*(level+1) and is_equal_approx(_loss(0),repeat_power)
					and is_equal_approx(_loss(1),fan_power) and is_equal_approx(_loss(2),fan_power),
					"连射每一轮都带齐射，左右逐轮命中 "+str([host,level,side_count,_loss(0),_loss(1),_loss(2)]))
	_check(tested==50,"四十九个可连续齐射的技能及空编魔法弹")
	for number in [111,125,157]:
		var host := RUNES.CHART.from_number(number)
		serial = _equip(["rapid"],[Vector2(72,0),Vector2(156,0),Vector2(242,0)],1,host)
		q.paths.on_hit(q,host,serial,stage.enemies[0],10.0,10.0)
		_step(58)
		_check(is_equal_approx(_loss(0),4.5) and is_equal_approx(_loss(1),4.5)
				and is_equal_approx(_loss(2),4.5),"原生贯穿的补射也会扫过三个目标 "+host)
	serial = _equip(["rapid","volley"],[Vector2(100,0),Vector2(100,100)])
	_hit(serial)
	stage.enemies[0].hp = 0
	_step(8)
	var turned: Array = q.flights.filter(func(f):return f.kind=="volley" and f.p.has("repeat_side"))
	_check(turned.size()==2 and turned.all(func(f):
		return is_equal_approx(absf(f.p.dir.angle_to(Vector2.ONE.normalized())),deg_to_rad(25.0))
	),"连射转火，两翼跟随新目标转向")
	serial = _equip(["quick","rapid","volley"],[Vector2(180,0)],3)
	_hit(serial)
	_step(20)
	_check(stage.rune_fx.filter(func(f):return f.event=="path_flight").size()==34,"速炼额外轮次及全部两翼可见")

func _shot_routes() -> void:
	var serial := _equip(["rapid"],[Vector2(200,0),Vector2(21,-48),Vector2(201,48)])
	_hit(serial)
	stage.enemies[0].hp = 0
	_step(9)
	_check(q.flights.size()==1 and q.flights[0].target==stage.enemies[2] and is_zero_approx(_loss(2)),
			"一级未发补弹就近转火，不能飞到原目标2.5格外，也不提前扣血")
	_step(20)
	_check(is_equal_approx(_loss(2),4.5) and is_zero_approx(_loss(1)),"转火不复制施放")
	serial = _equip(["rapid"],[Vector2(200,0),Vector2(10,0)],2)
	_hit(serial)
	stage.enemies[0].hp = 0
	_step(33)
	_check(is_zero_approx(_loss(1)),"二级连射不越过转火半径")
	serial = _equip(["rapid"],[Vector2(200,0),Vector2(200,48)],2)
	_hit(serial)
	_step(9)
	stage.enemies[0].hp = 0
	_step(25)
	_check(is_equal_approx(_loss(1),4.0),"已发补弹不改道，仅尚未发出的补弹转火")
	serial = _equip(["volley","cast_range"],[Vector2(130,0),Vector2(48,28)],2)
	_hit(serial)
	_step(8)
	_check(is_equal_approx(_loss(1),8.0),"近身两路交叠只取强化侧击")
	var due: float = q.direct_amount(NEEDLE,serial,stage.enemies[1],10.0)
	_check(is_equal_approx(due,2.0),"侧路已到，稍后的原招只补足差额")
	serial = _equip(["volley"],[Vector2(130,0),Vector2(120,56)])
	q.wave(serial).extras[stage.enemies[1].body.get_instance_id()] = 16.0
	_hit(serial)
	_step(15)
	due = q.direct_amount(NEEDLE,serial,stage.enemies[1],10.0)
	_check(is_equal_approx(_loss(1),2.0) and is_equal_approx(due,8.0),"预算不足时侧路只抵扣实付额")

func _native_bursts() -> void:
	var row := [Vector2(80,0),Vector2(112,0),Vector2(150,0)]
	_cast_burst("sk_blast_flask",row,1,3)
	_cast_burst("sk_blast_flask",row,1,3,"split")
	_cast_burst("sk_fireball",row,1,1)
	_cast_burst("sk_fireball",row,3,1,"bounce")
	_cast_burst("sk_wave",row,1,3)
	_cast_burst("sk_furnace_lens",row,4,3)
	_cast_burst("sk_rolling_stone",row,1,3)

func _cast_burst(host: String, offsets: Array, expected: int, contacts: int, extra := "") -> void:
	var bindings := [{"host":host,"rune":"burst","slot":0,"level":1}]
	if not extra.is_empty():
		bindings.append({"host":host,"rune":extra,"slot":1,"level":1})
	var label := host+" "+extra
	if not stage.configure_rune_trial(host,bindings,false,"group",false,false):
		_check(false,"试装爆裂 "+label)
		return
	stage.set_test_dummy_count(offsets.size())
	stage.rune_fx.clear()
	for i in offsets.size():
		stage.enemies[i].body.position = stage.player.position + offsets[i]
	q = stage.quality_battle.runes
	var serial: int = q.cast_sequence + 1
	for frame in 90:
		stage.advance_combat_skills(1.0/60.0,false)
	# Inspect paid burst centers rather than visuals, which may merge on the same frame.
	var routes: Dictionary = q.wave(serial).get("routes",{})
	var blasts: int = routes.get("centers",[]).size()
	var targets: int = routes.get("direct",{}).size()
	_check(targets==contacts,"%s 直接命中 %d 名，预期 %d" % [label,targets,contacts])
	_check(blasts==expected,"%s 实际爆心 %d 个，预期 %d" % [label,blasts,expected])
	if extra=="split":
		_check(q.cast_sequence==serial+1 and q.is_copy(serial+1),"分裂确实发出副体且共享爆点")

func _trial(host: String, runes: Array, frames: int, force_crit := false) -> void:
	var bindings := []
	for key in runes:
		bindings.append({"host":host,"rune":key,"level":1,"slot":bindings.size()})
	var bolt := host=="magic_bolt"
	_check(stage.configure_rune_trial(host,bindings,false,"group",bolt,false,force_crit),"试装 "+host+str(runes))
	q = stage.quality_battle.runes
	stage.trace.clear()
	stage.crit_chance = 0.0
	stage.until_attack = 0.0
	for i in stage.enemies.size():
		var e: Dictionary = stage.enemies[i]
		e.max_hp = 10000.0
		e.hp = e.max_hp
		if bolt:
			e.body.position = stage.player.position+Vector2(120+56*i,0)
		elif host=="sk_furnace_lens" and i in [0,2]:
			e.hp = 1.0
	for i in frames:
		stage.advance_combat_skills(1.0/30.0,bolt)
		stage.advance_basic_projectiles(1.0/30.0)

func _contact_order() -> void:
	_trial(NEEDLE,["pierce","rapid"],60)
	var normal: Array = stage.trace.filter(func(t):return t[0]=="damage")
	_check(normal.size()>=3 and normal.any(func(t): return t[1]==1),"贯穿与补射保留直接命中")
	_trial(NEEDLE,["pierce","burst","crit_chance"],60,true)
	_check(q.wave(1).routes.centers.size()>=2 and stage.trial_breakdown().contains("!"),"贯穿后仍有暴击和后续爆裂")
	_trial("sk_furnace_lens",["area_up","kill_chain"],40)
	_check(stage.build_dummy_kills>=1,"扩域与追击保留击杀结算")

func _orbit_routes() -> void:
	var serial := _equip(["orbit","volley","pierce"],[Vector2(56,0),Vector2(96,0),Vector2(0,96),
			Vector2(160,30),Vector2(160,-30)])
	stage.player.facing = stage.player.Facing.LEFT
	var st := {"serial":serial,"kind":"projectile","target":stage.enemies[0],"damage":10.0,"range":320.0,"pos":q.hero}
	q.paths.arm(q,st)
	_check(not q.paths.waiting(q,st) and is_same(st.orbit_contact,stage.enemies[1]),"绕行首个接触交给宿主")
	q.paths.on_hit(q,NEEDLE,serial,st.orbit_contact,10.0,10.0)
	var fans: Array = q.flights.filter(func(f):return f.kind=="volley")
	_check(fans.size()==2 and fans.all(func(f):
		return f.start==st.pos and f.goal.distance_to(q.hero)<=320.01
	) and q.flights.size()==3,"接触点齐射两翼，穿透保留一颗环绕弹")
	_step(20)
	_check(is_equal_approx(_loss(2),7.0),"穿透沿环绕本身命中第二名敌人")
	_check(is_equal_approx(_loss(3),5.5) and is_equal_approx(_loss(4),5.5),"绕行时齐射已经命中两侧敌人")
	_step(8)
	_check(q.flights.is_empty() and is_zero_approx(_loss(0)),"环绕结束无额外补射")
	stage.player.facing = stage.player.Facing.RIGHT
	serial = _equip(["orbit","burst"],[Vector2(160,0),Vector2(0,-96),Vector2(0,96)],2)
	st = {"serial":serial,"kind":"projectile","target":stage.enemies[0],"damage":10.0,"range":320.0,"pos":q.hero}
	q.paths.arm(q,st)
	q.tick(.46,stage.player.position,stage.enemies)
	_check(not q.paths.waiting(q,st) and is_same(st.orbit_contact,stage.enemies[1]) and is_zero_approx(_loss(2)),
			"环绕加爆裂遇长帧也只把首敌交给主弹")
	serial = _equip(["orbit"],[Vector2(160,0),Vector2(0,96),Vector2(0,-96)],2)
	st = {"serial":serial,"kind":"projectile","target":stage.enemies[0],"damage":10.0,"range":320.0,"pos":q.hero}
	q.paths.arm(q,st)
	q.tick(.46,stage.player.position,stage.enemies)
	_check(not q.paths.waiting(q,st) and is_same(st.orbit_contact,stage.enemies[2]) and is_zero_approx(_loss(2))
			and q.flights.is_empty(),"单装长帧只交回首敌，不能先擦伤再结算")
	for level in [1,2,3]:
		serial = _equip(["pierce"],[Vector2(60,0),Vector2(110,0),Vector2(155,0),Vector2(205,0),Vector2(255,0)],level)
		_hit(serial)
		_step(30)
		_check(is_equal_approx(_loss(3),7.0) and is_equal_approx(_loss(4),0.0 if level==1 else 7.0),
				"各级穿透的伤害与数量 "+str(level))

func _split_shots() -> void:
	for keys in [["split","burst","crit_chance"],["crit_chance","burst","split"]]:
		_trial("magic_bolt",keys,14,true)
		_check(is_equal_approx(stage.build_damage,7.845),"主弹暴击引爆，副弹另按自身威力引爆")
	_trial("magic_bolt",["split","bounce"],14,true)
	_check(stage.build_hits==6 and is_equal_approx(stage.build_damage,10.005),"主副弹各弹射两次")

func _capture(folder: String) -> void:
	if DisplayServer.get_name()=="headless" or not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		_check(false,"截图需要图形后端及可写的绝对目录")
		return
	stage._build_panel.hide()
	stage.crit_chance = 0.0
	for host: String in [NEEDLE,"sk_fireball","sk_bubble","sk_quartz_reed","sk_soul_orb","magic_bolt"]:
		var bindings := [{"host":host,"rune":"orbit","level":2,"slot":0},{"host":host,"rune":"burst","level":2,"slot":1}]
		_check(stage.configure_rune_trial(host,bindings,false,"group",false,false),"截图组合 "+host)
		stage.rune_fx.clear()
		stage.until_attack = 0.0
		# One dummy on the arc, one in splash range and a distant untouched row.
		stage.player.facing = stage.player.Facing.RIGHT
		var offsets := [Vector2(60,75),Vector2(100,113),Vector2(205,-52),Vector2(233,48),Vector2(155,-125)]
		for i in stage.enemies.size():
			stage.enemies[i].body.position = stage.player.position + offsets[i]
			stage.enemies[i].hp = 2000.0
			stage.enemies[i].max_hp = 2000.0
		var first := -1
		var blast := -1
		for frame in 126:
			stage._physics_process(1.0/60.0)
			await RenderingServer.frame_post_draw
			if first < 0 and stage.rune_fx.any(func(f):return f.event=="path_orbit"):
				first = frame
			if blast < 0 and stage.rune_fx.any(func(f):return f.event=="path_burst"):
				blast = frame
			var label := ""
			if first >= 0 and frame-first in [3,7,11,14]:
				label = "orbit-%02d" % (frame-first)
			if blast >= 0 and frame-blast in [1,5,10,18]:
				label = "blast-%02d" % (frame-blast)
			if not label.is_empty():
				var output := folder.path_join(host+"-"+label+".png")
				_check(root.get_texture().get_image().save_png(output)==OK,output)
			if blast>=0 and frame-blast>=18:
				break
		_check(first>=0 and blast>=0 and stage.enemies[0].hp<2000.0 and stage.enemies[2].hp==2000.0,
				"捕获环绕和爆裂，远处敌人未被补射 "+host)
	var host := "sk_fireball"
	var keys := [{"host":host,"rune":"pierce","level":1,"slot":0},{"host":host,"rune":"tracking","level":1,"slot":1}]
	_check(stage.configure_rune_trial(host,keys,false,"group",false,false),"实机追踪穿透")
	var row := [Vector2(88,0),Vector2(165,0),Vector2(247,0),Vector2(117,96),Vector2(158,-106)]
	for i in row.size():
		stage.enemies[i].body.position = stage.player.position + row[i]
		stage.enemies[i].hp = 2000.0
		stage.enemies[i].max_hp = 2000.0
	for frame in 42:
		stage._physics_process(1.0/60.0)
		stage.test_skills().runtime_for(host).cooldown_left = 40.0
		await RenderingServer.frame_post_draw
		if frame in [3,8,12,16,20,25,31,39]:
			var output := folder.path_join("tracking-%02d.png"%frame)
			_check(root.get_texture().get_image().save_png(output)==OK,output)
	for i in row.size():
		_check((stage.enemies[i].hp<2000.0)==(i<3),"实机只命中沿线目标 "+str(i))

# Optional real casts on the graphics backend. Anchor the samples to the
# observed launch so delayed hosts are compared at the same travelling phase.
func _capture_shots(folder: String) -> void:
	if DisplayServer.get_name()=="headless" or not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		_check(false,"补射截图需要图形后端及可写的绝对目录")
		return
	stage._build_panel.hide()
	stage.crit_chance = 0.0
	for mode in ["rapid","volley"]:
		for host in [NEEDLE,"sk_soul_orb","sk_fireball","sk_rolling_stone","sk_bubble","sk_quartz_reed","sk_iceland_prism","sk_furnace_lens","magic_bolt"]:
			if not RUNES.supports(host,mode):
				continue
			var bindings := [{"host":host,"rune":mode,"level":3,"slot":0}]
			if not stage.configure_rune_trial(host,bindings,false,"group",false,false):
				_check(false,"装配截图组合 "+host+" "+mode)
				continue
			stage.rune_fx.clear()
			stage.until_attack = 0.0
			var offsets := [Vector2(182,0),Vector2(222,74),Vector2(208,-146),Vector2(142,196),Vector2(141,-201)]
			if host=="magic_bolt":
				for i in offsets.size():
					offsets[i] *= .72 # Keep the center within the unmodified 148px attack range.
			elif host=="sk_bubble" and mode=="rapid":
				# This bubble hovers at 68% of the distance. The stationary
				# dummy must touch it to trigger the first rapid follow-up.
				offsets[0] = Vector2(116,0)
			for i in stage.enemies.size():
				stage.enemies[i].body.position = stage.player.position+offsets[i]
				stage.enemies[i].hp = 2000.0
				stage.enemies[i].max_hp = 2000.0
			var first := -1
			for frame in 130:
				stage._physics_process(1.0/60.0)
				await RenderingServer.frame_post_draw
				if first<0:
					for event in stage.rune_fx:
						if event.event=="path_flight" and event.state.rune==mode:
							first = frame
							break
				if first<0:
					continue
				if frame-first in [3,7,11,15] or (frame-first==21 and mode=="rapid"):
					var output := folder.path_join("%s-%s-%02d.png"%[mode,host,frame-first])
					_check(root.get_texture().get_image().save_png(output)==OK,output)
				if frame-first>=(21 if mode=="rapid" else 15):
					break
			_check(first>=0,"实机捕获 "+mode+" "+host)

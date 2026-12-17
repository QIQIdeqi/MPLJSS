extends SceneTree
## Deterministic projectile probes. Manually feed one successful hit, then step the
## real wave, environment collision, outcomes and rune FX in the training scene.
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
	_area()
	_new_links()
	_shot_routes()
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
	_check(stage.configure_quality_test([host],bindings),"装备 " + str(runes))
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
	serial = _equip(["rapid","reserve_damage"],[Vector2(90,0)])
	q.wave(serial).rapid_reserve = 3.0
	_hit(serial)
	_step(6)
	_check(is_zero_approx(_loss(0)),"补射间隔")
	_step(18)
	_check(is_equal_approx(_loss(0),7.5) and is_zero_approx(q.wave(serial).rapid_reserve),"末发消费留剂一次")
	serial = _equip(["rapid","reserve_damage"],[Vector2(90,0)])
	q.wave(serial).rapid_reserve = 3.0
	_hit(serial)
	stage.enemies[0].hp = 0
	_step(16)
	var uid: String = q.casts[serial].reserve_damage.uid
	_check(q.counts.has("retry"+uid) and q.stored_damage.get(uid,0)==3.0,"提前断射退还存伤")
	serial = _equip(["pierce","burst"],[Vector2(64,0),Vector2(112,0),Vector2(155,0),Vector2(108,32)])
	_hit(serial)
	_step(38)
	var routes: Dictionary = q.wave(serial).routes
	_check(routes.centers.size()==3 and routes.blast_hits.get(stage.enemies[3].body.get_instance_id(),0)==2,"贯穿三爆点，同敌只吃两次爆裂")

func _endings() -> void:
	var serial := _equip(["orbit"],[Vector2(160,0),Vector2(0,-1.5*U)])
	var st := {"serial":serial,"kind":"projectile","target":stage.enemies[0],"damage":10.0,"range":320.0,"pos":q.hero}
	q.paths.arm(q,st)
	for i in 26:
		_step(1)
		_check(q.paths.waiting(q,st),"半圈未结束")
	_step(2)
	_check(not q.paths.waiting(q,st) and is_equal_approx(_loss(1),3.0),"绕行0.45秒，每敌只擦一次")
	serial = _equip(["bounce","rapid"],[Vector2(80,0),Vector2(80,96)])
	_hit(serial)
	q.paths.clear(q)
	_step(50)
	_check(q.flights.is_empty() and is_zero_approx(_loss(0)) and is_zero_approx(_loss(1)),"清场取消飞行及延时补射")

func _area() -> void:
	var serial := _equip(["imbue"],[Vector2(150,0)])
	_hit(serial)
	_check(is_equal_approx(_loss(0),1.5),"无药区有基础原液")
	serial = _equip(["imbue"],[Vector2(150,0)])
	var skills = stage.alchemy_system.skills
	var mist := SkillRuntime.new()
	mist.setup("sk_mist_flask")
	var acid := SkillRuntime.new()
	acid.setup("sk_corrosive_flask")
	var pool_a := {"kind":"zone","pos":q.hero + Vector2.RIGHT * 116.0,"radius":20.0,"runtime":acid}
	var pool_b := {"kind":"zone","pos":q.hero + Vector2.RIGHT * 40.0,"radius":16.0,"runtime":mist}
	skills.active.append(pool_a)
	skills.active.append(pool_b)
	_hit(serial)
	_step(3)
	_check(is_equal_approx(_loss(0),2.5),"按路径先遇迷雾，雾针无邻敌时回击")
	skills.active.erase(pool_b)
	skills.active.erase(pool_a)

func _new_links() -> void:
	var serial := _equip(["quick","rapid","focus"],[Vector2(90,0)])
	q.paths.on_hit(q,NEEDLE,serial,stage.enemies[0],13.5,13.5)
	_step(4)
	_check(q.flights.is_empty(),"速炼补弹须等80毫秒")
	_step(1)
	_check(q.flights.size()==1 and is_equal_approx(q.flights[0].damage,2.5),"末发前插入25%补弹")
	_step(7)
	_check(is_equal_approx(_loss(0),2.5),"加射弹不使用聚束")
	_step(10)
	_check(is_equal_approx(_loss(0),9.0),"只有正常末发享受聚束补强")
	serial = _equip(["quick","rapid","reserve_damage"],[Vector2(90,0)])
	q.wave(serial).rapid_reserve = 3.0
	_hit(serial)
	_step(12)
	_check(is_equal_approx(_loss(0),2.5) and q.wave(serial).rapid_reserve==3.0,"加射弹不使用留剂")
	_step(10)
	_check(is_equal_approx(_loss(0),10.0) and q.wave(serial).rapid_reserve==0.0,"末发仍只消费一次留剂")
	serial = _equip(["rapid","focus","reserve_damage"],[Vector2(90,0)])
	q.wave(serial).rapid_reserve = 3.0
	q.paths.on_hit(q,NEEDLE,serial,stage.enemies[0],13.5,13.5)
	_step(20)
	_check(is_equal_approx(_loss(0),9.5) and q.wave(serial).rapid_reserve==0.0,"聚束和留剂可同时补到末发")
	serial = _equip(["cast_range","volley"],[Vector2(92,0),Vector2(160,58),Vector2(160,-58),Vector2(160,134),Vector2(160,-134)],2)
	_hit(serial)
	_step(30)
	_check(is_equal_approx(_loss(1),5.5) and is_equal_approx(_loss(2),5.5)
			and is_equal_approx(_loss(3),8.0) and is_equal_approx(_loss(4),8.0),"施放距离仅强化最外层齐射")
	serial = _equip(["shot_speed","orbit"],[Vector2(164,0),Vector2(0,-126),Vector2(0,-152)])
	var st := {"serial":serial,"kind":"projectile","target":stage.enemies[0],"damage":10.0,"range":320.0,"pos":q.hero}
	q.paths.arm(q,st)
	for i in 17:
		_step(1)
		_check(q.paths.waiting(q,st),"加速环绕仍有完整半圈")
	_step(1)
	_check(not q.paths.waiting(q,st) and is_equal_approx(_loss(1),3.0) and is_zero_approx(_loss(2)),
			"加速后0.30秒放出，擦伤增加0.25格")
	serial = _equip(["concentrate","imbue"],[Vector2(120,0)])
	_hit(serial)
	_check(is_equal_approx(_loss(0),3.0),"浓炼与原液分别附伤15%")
	serial = _equip(["concentrate","imbue"],[Vector2(120,0)])
	var mist := SkillRuntime.new()
	mist.setup("sk_mist_flask")
	var pool := {"kind":"zone","pos":q.hero,"radius":22.0,"runtime":mist}
	stage.alchemy_system.skills.active.append(pool)
	_hit(serial)
	_step(4)
	_check(is_equal_approx(_loss(0),4.0),"浓炼附伤与穿区药性并存")
	stage.alchemy_system.skills.active.erase(pool)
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

func _shot_routes() -> void:
	var serial := _equip(["rapid"],[Vector2(200,0),Vector2(21,0),Vector2(201,48)])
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
	var jet := "sk_carbon_paper"
	serial = _equip(["volley","area_up"],[Vector2(82,39),Vector2(5,170),Vector2(51,-165),Vector2(-6,164),Vector2(103,142)],3,jet)
	var st := {"serial":serial,"target":stage.enemies[0],"damage":10.0,"range":288.0,"origin":q.hero,
		"angle":deg_to_rad(115.2),"impact_at":.05,"direction":Vector2.RIGHT}
	q.paths.arm(q,st)
	q.paths.on_hit(q,jet,serial,stage.enemies[0],10.0,10.0)
	var lanes := {}
	for flight in q.flights:
		var angle := rad_to_deg(Vector2(flight.p.dir).angle())
		if absf(angle)>57.6 and absf(angle)<90.01:
			lanes[roundi(angle)] = true
	_check(lanes.size()==6,"喷火管偏轴首击不偏移扇面，六翼均在主扇面外且不越过后方")
	_step(22)
	_check(is_equal_approx(_loss(1),5.5) and is_equal_approx(_loss(2),5.5)
			and is_zero_approx(_loss(3)) and is_zero_approx(_loss(4)),"两翼实际扫到侧敌，不重复主区或误伤背后")

func _capture(folder: String) -> void:
	if DisplayServer.get_name()=="headless" or not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		_check(false,"截图需要图形后端及可写的绝对目录")
		return
	stage._panel.hide()
	stage._build_panel.hide()
	stage.crit_chance = 0.0
	for host: String in [NEEDLE,"sk_cinder_moths","sk_condensing_tube","sk_quartz_reed","magic_bolt"]:
		var bindings := [{"host":host,"rune":"orbit","level":2,"slot":0},{"host":host,"rune":"burst","level":2,"slot":1}]
		_check(stage.configure_rune_trial(host,bindings,false,"group",false,false),"截图组合 "+host)
		stage.rune_fx.clear()
		stage.until_attack = 0.0
		var offsets := [Vector2(146,0),Vector2(200,42),Vector2(198,-52),Vector2(151,76),Vector2(159,-80)]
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
			if first >= 0 and frame-first in [5,16,24,29]:
				label = "orbit-%02d" % (frame-first)
			if blast >= 0 and frame-blast in [1,5,10,18]:
				label = "blast-%02d" % (frame-blast)
			if not label.is_empty():
				var output := folder.path_join(host+"-"+label+".png")
				_check(root.get_texture().get_image().save_png(output)==OK,output)
			if blast>=0 and frame-blast>=18:
				break
		_check(first>=0 and blast>=0,"捕获环绕和爆裂 "+host)

# Optional real casts on the graphics backend. Anchor the samples to the
# observed launch so delayed hosts are compared at the same travelling phase.
func _capture_shots(folder: String) -> void:
	if DisplayServer.get_name()=="headless" or not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		_check(false,"补射截图需要图形后端及可写的绝对目录")
		return
	stage._panel.hide()
	stage._build_panel.hide()
	stage.crit_chance = 0.0
	for mode in ["rapid","volley","focus"]:
		for host in [NEEDLE,"sk_spirit_gel","sk_thunder_salt","sk_cinder_moths","sk_condensing_tube","sk_mithril_drop",
				"sk_dual_chamber_needle","sk_magnesium_ribbon","sk_carbon_paper","sk_furnace_lens","magic_bolt"]:
			if not RUNES.supports(host,mode) or (mode=="focus" and host in ["magic_bolt","sk_carbon_paper"]):
				continue
			var bindings := [{"host":host,"rune":mode,"level":3,"slot":0}]
			if (mode=="focus" and RUNES.supports(host,"area_up")) or host=="sk_carbon_paper":
				bindings.append({"host":host,"rune":"area_up","level":3,"slot":1})
			if not stage.configure_rune_trial(host,bindings,false,"group",false,false):
				_check(false,"装配截图组合 "+host+" "+mode)
				continue
			stage.rune_fx.clear()
			stage.until_attack = 0.0
			var offsets := [Vector2(182,0),Vector2(222,74),Vector2(208,-146),Vector2(142,196),Vector2(141,-201)]
			if host=="magic_bolt":
				for i in offsets.size():
					offsets[i] *= .72 # Keep the center within the unmodified 148px attack range.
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
						if (event.event=="path_flight" and event.state.rune==mode) or (event.event=="focus" and mode=="focus"):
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

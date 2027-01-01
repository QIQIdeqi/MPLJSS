extends SceneTree

const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const HIT := preload("res://scripts/family_hit_traits.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
var stage
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CONTROL_ORDER_FAIL ", label)

func _equip(host: String, keys: Array, mode := "group", tier := 1, bare := false) -> void:
	var bindings := []
	for rune in keys:
		bindings.append({"host":host, "rune":rune, "level":tier, "slot":bindings.size()})
	_check(stage.configure_rune_trial(host, bindings, bare, mode, false, false), "装配 " + host)
	stage.rune_fx.clear()

func _step(frames: int) -> void:
	for i in frames:
		stage.advance_combat_skills(1.0 / 60.0, false)

func _status_order() -> void:
	for sample in [["sk_blast_flask", "星火", "family_burn_left"], ["sk_condensing_tube", "潮汐", "family_tide_left"], ["sk_ground_spike", "晶核", "fracture_left"], ["sk_mist_flask","潮汐","slow_left"]]:
		var host: String = sample[0]
		for tier in [1,2,3]:
			for keys in [["pull","spread"],["spread","pull"]]:
				var native_slow := host == "sk_mist_flask"
				if native_slow: keys.append("control_time")
				_equip(host,keys,"group",tier,true)
				var positions: Array = stage.enemies.map(func(e): return e.body.position)
				_equip(host,keys,"group",tier)
				_check(positions == stage.enemies.map(func(e): return e.body.position), "自动示范与裸招靶位一致")
				var q = stage.quality_battle.runes
				var serial: int = q.cast_started(host)
				var primary: Dictionary = stage.enemies[0]
				var origin: Vector2 = primary.body.position
				stage.enemies[1].body.position = origin + Vector2(170,0)
				q.support.pull(q,host,serial,origin)
				var cast := {"attribute":sample[1],"skill_id":host,"serial":serial}
				if native_slow:
					var m = stage.test_skills()
					m.quality_slow(m.runtime_for(host),cast,primary,.4,3.0)
				else:
					HIT.resolve(stage,primary,cast,10.0,true)
				q.tick(.016,stage.player.position,stage.enemies)
				var duration: float = 3*(1+q.stat_bonus("control_time",tier)) if native_slow else 3.0
				var affected: Array = stage.enemies.filter(func(e): return e.get(sample[2],0.0)>0.0)
				_check(is_equal_approx(primary[sample[2]],duration), "主目标状态时长 "+host)
				_check(affected.size()==tier+2,"按等级扩散 "+host)
				for target in affected:
					if target==primary: continue
					_check(is_equal_approx(target[sample[2]], duration*q.param("spread","ratio",tier)),"被扩散目标按实际时长折算")
				_check(stage.rune_fx[0].event=="rune_pull" and stage.rune_fx.any(func(f): return f.event=="spread"),"先聚拢再扩散，不依赖插槽顺序")
				_check(stage.build_hits==0,"传递状态不重复直接伤害")

func _control_duration(id: int, bare: bool) -> float:
	var host := CATALOG.from_number(id)
	_equip(host,["control_time"],"group",3,bare)
	stage.hp = stage.max_health() * .5
	stage.player.facing = stage.player.Facing.RIGHT
	var origin: Vector2 = stage.player.position
	var manager = stage.test_skills()
	var status := "slow_left" if (id >= 91 and id <= 100) or id == 184 else "root_left"
	for i in stage.enemies.size():
		var e: Dictionary = stage.enemies[i]
		e.anchored = false
		e.body.position = origin + Vector2(40.0 + 40.0*i, 0)
		e.hp = 1000.0
		e.max_hp = 1000.0
		e[status] = 0.0
	for frame in 120:
		_step(1)
		if frame == 0:
			manager.runtime_for(host).cooldown_left = 10.0
		if id == 98 and not manager.active.is_empty():
			# The dormant mist wakes on entry, not on a body present before it arms.
			if frame == 30: stage.enemies[0].body.position = origin + Vector2(560,0)
			if frame == 42: stage.enemies[0].body.position = manager.active[0].goal
		for e in stage.enemies:
			if e[status] > 0.0: return float(e[status])
	return 0.0

func _native_control() -> void:
	for id in [37,91,92,93,94,95,96,97,98,99,100,105,156,184,190]:
		var bare := _control_duration(id,true)
		var boosted := _control_duration(id,false)
		var expected: float = bare * (1.0 + stage.quality_battle.runes.stat_bonus("control_time",3))
		_check(bare > 0.0 and is_equal_approx(boosted,expected),
			"%s 原生控制时长 %f → %f，应为 %f" % [CATALOG.title(CATALOG.from_number(id)),bare,boosted,expected])

func _full_heal_chain() -> void:
	_equip("sk_soul_needle",["kill_chain"],"weak")
	stage.hp = stage.max_health()
	_step(1)
	# Keep the second natural cooldown outside this isolated chain.
	stage.test_skills().runtime_for("sk_soul_needle").cooldown_left = 5.0
	_step(135)
	_check(stage.build_dummy_kills==4,"满血时追击不被治疗状态打断 "+str(stage.build_dummy_kills))
	_equip("sk_renewal_flask",["heal_up"])
	stage.hp = stage.max_health()
	_step(60)
	_check(stage.build_casts.is_empty(),"满血时不会主动施放回春瓶")
	stage.hp -= 10.0
	_step(60)
	_check(stage.hp>stage.max_health()-10.0,"受伤立即恢复")

func _run() -> void:
	var log_errors := LOG.new()
	OS.add_logger(log_errors)
	var scene: Node = load("res://scenes/skill_test_stage.tscn").instantiate()
	var combat: bool = scene.get("combat")
	scene.set_script(load("res://tests/rune_matrix_stage_fixture.gd"))
	stage = scene
	stage.combat = combat
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	_status_order()
	_full_heal_chain()
	_native_control()
	stage.free()
	await process_frame
	OS.remove_logger(log_errors)
	print("RUNE_CONTROL_ORDER checks=%d failures=%d engine_errors=%d" % [checks, failures, log_errors.errors])
	quit(1 if failures + log_errors.errors > 0 else 0)

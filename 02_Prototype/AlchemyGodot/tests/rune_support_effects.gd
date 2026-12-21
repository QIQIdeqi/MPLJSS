extends SceneTree

const STAGE := "res://scenes/skill_test_stage.tscn"
const MIST := "sk_mist_flask"
const RENEW := "sk_renewal_flask"
const WIND := "sk_wind_flask"
const BOOTS := "sk_wind_boots"
const RUNTIME_ERRORS := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
var stage
var q
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SUPPORT_FAIL ", label)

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
	_control()
	_spread_edges()
	_defence()
	_retort_links()
	_movement()
	_areas()
	_follow_links()
	_pull_steps()
	_pull_landings()
	_pull_and_trap()
	_split_trap()
	_trap_stats()
	_native_casts()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("RUNE_SUPPORT checks=%d failures=%d engine_errors=%d" % [checks, failures, logger.errors])
	quit(1 if failures + logger.errors > 0 else 0)

func _equip(host: String, runes: Array) -> int:
	var bindings := []
	for i in runes.size():
		bindings.append({"host":host, "rune":runes[i], "slot":i, "level":1})
	_check(stage.configure_quality_test([host], bindings), "装配 " + host)
	q = stage.quality_battle.runes
	for i in stage.enemies.size():
		var e: Dictionary = stage.enemies[i]
		e.body.position = stage.player.position + Vector2(36.0 + 29.0 * i, 0)
		e.hp = 100.0
		e.max_hp = 100.0
		e.slow_left = 0.0
		e.slow_factor = 1.0
		e.root_left = 0.0
		e.boss = false
		e.elite = false
	stage.rune_fx.clear()
	return q.cast_started(host)

func _tick(seconds := 0.016) -> void:
	q.tick(seconds, stage.player.position, stage.enemies)

func _control() -> void:
	var cast := _equip(MIST, ["spread", "shatter", "control_time"])
	var primary: Dictionary = stage.enemies[0]
	var side: Dictionary = stage.enemies[1]
	var third: Dictionary = stage.enemies[2]
	q.support.status(q, MIST, cast, primary, "slow", 2.0, 0.6)
	q.support.status(q, MIST, cast, third, "slow", 2.0, 0.6)
	_tick()
	_check(is_equal_approx(side.slow_left, 1.2) and is_equal_approx(side.slow_factor, 0.4), "扩散跳过原生目标，复制持续时间")
	_check(is_equal_approx(third.slow_left, 0.0) and q.support._marks.size() == 3, "裂痕与扩散共用每波三枚上限")
	_check(is_equal_approx(side.hp, 100.0) and is_equal_approx(primary.hp, 100.0), "迷雾不自产伤害")
	q.support.on_hit(q, "magic_bolt", q.cast_started("magic_bolt"), side, 20.0)
	_check(is_equal_approx(primary.hp, 95.0) and q.support._marks.size() == 2, "跨招碎裂不触发次级裂痕")
	var wind := _equip(WIND, ["pin", "push_distance"])
	var target: Dictionary = stage.enemies[0]
	q.on_displace(WIND, target, 20.0, wind, 64.0)
	q.on_displace(WIND, target, 20.0, wind, 128.0)
	_check(is_equal_approx(target.root_left, 1.0), "撞墙延长钉地，同波仅触发一次")
	var immune: Dictionary = stage.enemies[1]
	immune.elite = true
	q.on_displace(WIND, immune, 64.0, wind)
	var next: int = q.cast_started("magic_bolt")
	_check(is_zero_approx(immune.root_left) and is_equal_approx(q.before_hit("magic_bolt", immune, 20.0, next), 23.0), "免控者保留一次破绽")
	q.support.on_hit(q, "magic_bolt", next, immune, 23.0)
	_check(is_equal_approx(q.before_hit("magic_bolt", immune, 20.0, next), 20.0), "实伤消耗破绽")

func _spread_edges() -> void:
	# Check each cut-off with a second free slot. An out-of-range target must not
	# get the last charge simply because there is no closer target.
	for spec in [
			[["spread", "area_up"], false, 160.0],
			[["spread", "pull"], false, 128.0],
			[["spread", "pull"], true, 256.0],
			[["spread", "pull", "area_up"], true, 256.0]]:
		var serial := _equip(MIST, spec[0])
		var at: Vector2 = q.hero
		for e in stage.enemies:
			e.anchored = false
			e.body.position = at + Vector2(480, 0)
		var main: Dictionary = stage.enemies[0]
		var inside: Dictionary = stage.enemies[1]
		var outside: Dictionary = stage.enemies[2]
		main.body.position = at + Vector2(90, 0) if spec[1] else at
		inside.body.position = at + Vector2(spec[2] - 1.0, 0)
		outside.body.position = at + Vector2(spec[2] + 1.0, 0)
		if spec[1]:
			q.support.pull(q, MIST, serial, at)
			_check(q.wave(serial).get("pulled", 0) == 1 and main.body.position.is_equal_approx(at), "实拉一名才扩大扩散搜索")
		q.support.status(q, MIST, serial, main, "slow", 2.0, 0.6)
		_tick()
		_check(is_equal_approx(inside.slow_left, 1.2) and is_zero_approx(outside.slow_left) and is_zero_approx(main.slow_left),
			"扩散仅传播未中招目标，半径 %s，扩域和牵引取较大者" % spec[2])
		_check(stage.rune_fx.filter(func(e): return e.event == "spread").size() == 1, "扩散外圈不追加第二次传播")

func _defence() -> void:
	var serial := _equip(RENEW, ["store", "film", "retort"])
	stage.hp = stage.max_health() - 2.0
	q.on_heal(RENEW, 4.0, serial)
	q.on_heal(RENEW, 8.0, serial)
	_check(not q.support.can_store(q, RENEW) and q.healing.size() == 1, "部分溢疗合并成一份")
	var remainder: float = q.absorb_damage(10.0)
	_check(is_zero_approx(remainder) and is_equal_approx(q.shield.get("amount", 0.0), 2.5) and q.healing.is_empty(), "膜先挡六，十点溢疗转六点五护盾")
	_check(is_equal_approx(stage.enemies[0].hp, 88.0), "两层吸收只反击一次")
	q.on_heal(RENEW, 4.0, serial)
	_check(q.healing.is_empty(), "同一池耗完后不重新开份")
	serial = _equip(RENEW, ["film", "retort"])
	_check(is_zero_approx(q.absorb_damage(3.0)) and is_equal_approx(stage.enemies[0].hp, 82.0), "完全挡下的反击增加五成")
	serial = _equip(RENEW, ["split"])
	stage.hp = stage.max_health()
	q.on_heal(RENEW, 10.0, serial)
	_tick(0.6)
	stage.hp -= 10.0
	_tick()
	_tick(0.7)
	_check(is_equal_approx(stage.max_health() - stage.hp, 6.5), "分裂待缺血才用，一级不重复补")

func _retort_links() -> void:
	_equip(RENEW, ["retort", "heal_up", "store"])
	stage.hp = stage.max_health() - 10.0
	var first: Dictionary = stage.enemies[0]
	first.hp = 8.0
	q.support.retort(q, RENEW, 1.0, first)
	_check(is_equal_approx(stage.max_health() - stage.hp, 8.0), "增效按主目标实际扣除8点的四分之一回血")
	_tick(0.49)
	q.support.retort(q, RENEW, 3.0, stage.enemies[0])
	_check(is_equal_approx(stage.max_health() - stage.hp, 8.0), "反击间隔未到半秒不重入")
	_tick(0.01)
	q.support.retort(q, RENEW, 3.0, stage.enemies[0])
	_check(is_equal_approx(stage.max_health() - stage.hp, 2.0), "半秒可再次反击，高伤封顶只回六点")
	_tick(0.81)
	q.support.retort(q, RENEW, 1.0, stage.enemies[0])
	_check(is_equal_approx(stage.hp, stage.max_health()) and q.healing.is_empty(), "反击回血即使溢出也不封存")
	_check(stage.rune_fx.filter(func(e): return e.event == "retort").size() == 3, "三次反击不额外触发副反击")
	_equip(RENEW, ["retort", "stride", "extract"])
	var rt = stage.test_skills().runtime_for(RENEW)
	rt.cooldown_total = 10.0
	rt.cooldown_left = 8.0
	q.support.retort(q, RENEW, 1.0, stage.enemies[0])
	_check(is_equal_approx(rt.cooldown_left, 7.76), "反击实伤只计两格步炼")
	q.on_xp_pickup()
	_check(is_equal_approx(rt.cooldown_left, 6.96), "反击步炼和萃能共用返还记录")
	q._refund(RENEW, 0.50)
	_tick(0.81)
	q.support.retort(q, RENEW, 3.0, stage.enemies[0])
	_check(is_equal_approx(rt.cooldown_left, 3.0), "返还已达50%时反击不再额外推进")

func _movement() -> void:
	var serial := _equip(BOOTS, ["decoy", "slowfield", "retort"])
	var start: Vector2 = stage.player.position + Vector2(160, 0)
	q.on_mobility(BOOTS, start, serial)
	_check(is_equal_approx(q.projectile_speed_scale(start), 0.65) and is_equal_approx(q.projectile_speed_scale(stage.player.position), 0.65), "诱影缓流双区不相乘")
	_check(is_equal_approx(stage.enemies[0].hp, 88.0), "机动掠身触发一次反击")
	_tick(2.01)
	_check(is_equal_approx(q.projectile_speed_scale(start), 1.0), "残影减速按时结束")

func _areas() -> void:
	var serial := _equip(MIST, ["follow", "area_up", "pull"])
	var rt = stage.alchemy_system.skills.runtime_for(MIST)
	var zone := {"runtime":rt, "kind":"zone", "pos":q.hero, "radius":120.0, "left":3.0, "duration":3.0}
	q.support.prepare_area(q, zone, {"serial":serial})
	q.support.move_area(q, zone, q.hero + Vector2(88, 0))
	_check(is_equal_approx(zone.radius, 120.0) and zone.traces.size() == 2, "随行不缩半径，每0.6格留痕")
	_tick(0.81)
	q.support.move_area(q, zone, zone.pos)
	_check(zone.traces.is_empty(), "药痕到期消散")
	var enemy: Dictionary = stage.enemies[1]
	var origin: Vector2 = enemy.body.position
	q.support.pull(q, MIST, serial, q.hero + Vector2(190, 0))
	var after: Vector2 = enemy.body.position
	q.support.pull(q, MIST, serial, q.hero)
	_check(after.distance_to(q.hero) < origin.distance_to(q.hero) and after == enemy.body.position, "随行向脚下药区牵引，同波仅拉一次")

func _follow_links() -> void:
	_equip(MIST, ["split", "follow"])
	var m = stage.test_skills()
	var hero: Vector2 = stage.player.position
	var context: Dictionary = stage.skill_action_context()
	m.runtime_for(MIST).cooldown_left = 0.0
	for frame in 40:
		m.cast_equipped(0.02, hero, stage.enemies, Callable(), context)
	var pools: Array = m.active.filter(func(s): return s.kind == "zone")
	_check(pools.size() == 2, "分裂随行生成主、副两片迷雾")
	if pools.size() == 2:
		_check(is_equal_approx(pools[0].pos.distance_to(pools[1].pos), pools[0].radius * 1.2)
			and (pools[0].pos == hero or pools[1].pos == hero), "副药区错开1.2倍半径，主药区仍在脚下")
		_check(is_same(pools[0].shared_hits, pools[1].shared_hits), "分裂随行共享已接触目标，重叠部分不重复减速")
	_equip(MIST, ["follow", "trap", "area_up"])
	m = stage.test_skills()
	context = stage.skill_action_context()
	for e in stage.enemies:
		e.body.position = hero + Vector2(600, 0)
	var victim: Dictionary = stage.enemies[0]
	victim.body.position = hero + Vector2(195, 0)
	m._cast_extension(m.runtime_for(MIST), hero, stage.enemies, context)
	if q.traps.is_empty():
		_check(false, "随行伏击可以部署迷雾")
		return
	var point: Vector2 = q.traps[0].pos
	victim.body.position = point + hero.direction_to(point) * 100.0
	m.cast_equipped(0.02, hero, stage.enemies, Callable(), context)
	pools = m.active.filter(func(s): return s.kind == "zone")
	_check(pools.size() == 1 and pools[0].pos == victim.body.position and victim.slow_left > 0.0,
		"随行伏击先在触发位置施加真实减速")
	if pools.is_empty():
		return
	for frame in 26:
		m.cast_equipped(0.02, hero, stage.enemies, Callable(), context)
	_check(pools[0].pos == hero and pools[0].traces.is_empty() and is_zero_approx(pools[0].family_cast.get("follow_distance", 0.0)),
		"首跳之后回到玩家，回身不产生跨图药痕或误算跟随距离")

func _pull_steps() -> void:
	var host := "sk_crystal_growth"
	var previous_count: int = stage.test_dummy_count
	stage.test_dummy_count = 5
	var serial := _equip(host, ["pull", "damage_up", "split"])
	stage.test_dummy_count = previous_count
	var center: Vector2 = q.hero
	var offsets := [32, 36, 40, 248, 260]
	for i in offsets.size():
		stage.enemies[i].anchored = false
		stage.enemies[i].body.position = center + Vector2(offsets[i], 0)
	var first: Dictionary = stage.enemies[0]
	q.support.pull(q, host, serial, center)
	_check(q.wave(serial).pulled == 3 and is_equal_approx(q.before_hit(host, first, 10.0, serial), 13.0),
		"牵引首段带动三名敌人并给予一次强击加成")
	var copy: int = q.start_serial(host)
	q.record_repeat(host, serial, copy, false)
	q.support.pull(q, host, copy, center + Vector2(64, 0))
	_check(first.body.position == center and q.wave(serial).pulled == 3, "分裂副本不重复牵引同一段")
	q.support.pull(q, host, serial, center + Vector2(64, 0), 1)
	_check(first.body.position == center + Vector2(64, 0) and is_equal_approx(q.before_hit(host, first, 10.0, serial), 10.0),
		"新落点可接着牵引，已消费的强击不重发")
	_check(q.wave(serial).pulled == 4 and stage.enemies[3].body.position == center + Vector2(104, 0)
		and stage.enemies[4].body.position == center + Vector2(260, 0), "牵引各段共享一级四人额度，后段可补入新目标")
	q.support.pull(q, host, serial, center + Vector2(160, 0), 2)
	_check(first.body.position == center + Vector2(112, 0) and stage.enemies[3].body.position == center + Vector2(104, 0),
		"来回牵引按实际累计路程封顶，每敌最多2.25格")
	serial = q.cast_started(host)
	first.elite = true
	q.support.pull(q, host, serial, first.body.position)
	_check(is_equal_approx(q.before_hit(host, first, 10.0, serial), 11.5), "免控目标改为破绽")
	q.support.on_hit(q, host, serial, first, 11.5)
	q.support.pull(q, host, serial, first.body.position, 1)
	_check(is_equal_approx(q.before_hit(host, first, 10.0, serial), 10.0), "同波后段不重复发放已消耗的免控破绽")

func _pull_landings() -> void:
	var host := "sk_crystal_growth"
	var previous_count: int = stage.test_dummy_count
	for delta in [1.0/60.0, 0.5]:
		var binding := {"host":host,"rune":"pull","slot":0,"level":1}
		_check(stage.configure_rune_trial(host, [binding], false, "group", false, false), "晶簇试装牵引")
		stage.set_test_dummy_count(1)
		var target: Dictionary = stage.enemies[0]
		target.anchored = false
		target.body.position = stage.player.position + Vector2(80, 0)
		q = stage.quality_battle.runes
		var serial: int = q.cast_sequence + 1
		for frame in roundi(1.0 / delta):
			stage.advance_combat_skills(delta, false)
		var wave: Dictionary = q.wave(serial)
		_check(wave.get("pull_steps", {}).size() == 6 and wave.get("pulled", 0) == 1, "晶簇六次落地，共用一个被拉目标")
		# From x=80, travel 22 back to the first pillar, then 46 + 46 + 30 forward.
		_check(target.body.position.is_equal_approx(stage.player.position + Vector2(180,0))
			and is_equal_approx(target.hp, 72.0), "牵引先于各段命中，跨帧顺序一致，拉满后不继续拖行")
	stage.test_dummy_count = previous_count

func _pull_and_trap() -> void:
	var host := "sk_condensing_tube"
	var serial := _equip(host, ["pull", "burst", "damage_up"])
	var center: Vector2 = stage.player.position
	for e in stage.enemies:
		e.anchored = false
		e.body.position = center + Vector2(12, 0)
	var outer: Dictionary = stage.enemies[-1]
	var beyond: Dictionary = stage.enemies[-2]
	outer.body.position = center + Vector2(223, 0)
	beyond.body.position = center + Vector2(225, 0)
	q.support.pull(q, host, serial, center)
	_check(outer.body.position.distance_to(center) <= 80.0 and is_equal_approx(beyond.body.position.distance_to(center), 225.0),
		"优先拉动爆裂圈外敌人，一级牵引覆盖3.5格，超界不拉")
	_check(q.wave(serial).pulled_ids.has(outer.body.get_instance_id()) and not q.wave(serial).pulled_ids.has(beyond.body.get_instance_id()),
		"只为实际被牵引者提供强击联动")
	q.instances[q._uid(host, "pull")].level = 3
	serial = q.cast_started(host)
	outer.body.position = center + Vector2(288, 0)
	beyond.body.position = center + Vector2(289, 0)
	q.support.pull(q, host, serial, center)
	_check(outer.body.position.distance_to(center) <= 80.0 and is_equal_approx(beyond.body.position.distance_to(center), 289.0),
		"三级牵引最外沿也能进入一级首爆范围，圈外1像素不拉")
	_equip("sk_copper_stamp", ["trap", "pull"])
	var m = stage.test_skills()
	var context: Dictionary = stage.skill_action_context()
	var rt = m.runtime_for("sk_copper_stamp")
	m._cast_extension(rt, center, stage.enemies, context)
	if q.traps.is_empty():
		_check(false, "熔火印章可以布置伏击")
		return
	var seal: Vector2 = q.traps[0].pos
	var victim: Dictionary = stage.enemies[0]
	for e in stage.enemies:
		e.body.position = seal + Vector2(300, 0)
	victim.body.position = seal + Vector2(100, 0)
	var neighbor: Dictionary = stage.enemies[1]
	neighbor.anchored = false
	neighbor.body.position = seal + Vector2(100, 140)
	var expected: Vector2 = victim.body.position
	_tick()
	_check(q.traps.is_empty() and is_equal_approx(neighbor.body.position.distance_to(expected), 0.0),
		"伏击在扩展感应带触发时，以真实落点而非空阵中心牵引")
	_check(m.active.any(func(s): return s.get("id", "") == "sk_copper_stamp" and s.center == expected),
		"熔火印章和牵引落点对齐")

func _split_trap() -> void:
	var stamp := "sk_copper_stamp"
	_equip(stamp, ["trap", "split"])
	var m = stage.test_skills()
	var context: Dictionary = stage.skill_action_context()
	var hero: Vector2 = stage.player.position
	m._cast_extension(m.runtime_for(stamp), hero, stage.enemies, context)
	m.cast_equipped(0.06, hero, stage.enemies, Callable(), context)
	_check(q.traps.size() == 2 and q.traps[0].group == q.traps[1].group and not q.can_place_trap(stamp)
		and q.can_place_trap(stamp, true),
		"伏击分裂主、副阵同组占两处，剩一处放不下下一组")
	if q.traps.size() != 2:
		return
	var first: Vector2 = q.traps[0].pos
	var other: Vector2 = q.traps[1].pos
	_check(first.distance_to(other) >= 51.19, "分裂副阵使用独立随机落点")
	for e in stage.enemies:
		e.body.position = hero + Vector2(600, 0)
	stage.enemies[0].body.position = first
	_tick(0.13)
	_check(q.traps.size() == 1 and is_equal_approx(q.traps[0].armed, q.clock + 0.12),
		"主阵触发后为副阵保留0.12秒间隔")
	stage.enemies[0].body.position = other
	_tick(0.13)
	_check(q.traps.is_empty() and stage.rune_fx.filter(func(e): return e.event == "trap_fire").size() == 2,
		"同组两阵各消耗一次，完整触发原招")
	_equip(stamp, ["trap", "kill_chain"])
	m = stage.test_skills()
	var rt = m.runtime_for(stamp)
	context = stage.skill_action_context()
	m._cast_extension(rt, hero, stage.enemies, context)
	var repeat := {"runtime":rt, "family_cast":m._family_cast, "kill_chain":true}
	for i in 3:
		m.QUALITY_CASTS.repeat_cast(m, repeat, hero, stage.enemies, context)
	_check(q.traps.size() == 3 and not q.can_place_trap(stamp, true), "追击补阵填满剩余名额后不再超额布阵")

func _trap_stats() -> void:
	_equip(MIST, ["trap", "shot_speed", "cast_range"])
	var m = stage.test_skills()
	var hero: Vector2 = stage.player.position
	for e in stage.enemies:
		e.body.position = hero + Vector2(280, 0)
	var context: Dictionary = stage.skill_action_context()
	context.gate_walk_clear = func(a, b): return a.distance_to(b) > 256.01 and stage._gate_walk_clear(a, b)
	m._cast_extension(m.runtime_for(MIST), hero, stage.enemies, context)
	if q.traps.is_empty():
		_check(false, "施放距离加持后能在原4格之外布阵")
		return
	var trap: Dictionary = q.traps[0]
	var distance: float = hero.distance_to(trap.pos)
	_check(distance > 256.01 and distance <= 320.01 and q.spent.has(q._uid(MIST, "cast_range")),
		"一级施放距离把实际布阵上限扩大到5格")
	_check(is_equal_approx(trap.radius, 128.0) and is_equal_approx(trap.marker.radius, trap.radius),
		"一级弹速加持后，伏击感应和特效参数同为2格")
	_check(is_equal_approx(q.trap_radius(1, 2), 137.6) and is_equal_approx(q.trap_radius(1, 3), 147.2),
		"二、三级弹速分别增加0.40和0.55格感应")
	for e in stage.enemies:
		e.body.position = trap.pos + Vector2(129, 0)
	_tick()
	_check(q.traps.size() == 1 and not q.spent.has(q._uid(MIST, "shot_speed")), "扩展圈外1像素不触发")
	stage.enemies[0].body.position = trap.pos + Vector2(127, 0)
	_tick()
	_check(q.traps.is_empty() and q.spent.has(q._uid(MIST, "shot_speed")),
		"外圈触发伏击时记录弹速贡献，原招仍瞄准目标")
	m.cast_equipped(0.02, hero, stage.enemies, Callable(), stage.skill_action_context())
	_check(m.active.any(func(s): return s.kind == "zone" and is_equal_approx(s.radius, 96.0))
		and stage.enemies[0].slow_left > 0.0, "伏击感应扩大不扩大迷雾本体")

func _native_casts() -> void:
	var armor := "sk_mica_armor"
	_equip(armor, ["split", "retort", "film"])
	var manager = stage.test_skills()
	var hero: Vector2 = stage.player.position
	manager._cast_extension(manager.runtime_for(armor), hero, stage.enemies, stage.skill_action_context())
	_check(manager.mica_layers() == 3, "原生晶体甲起手三片")
	stage.hurt(4.0, Vector2.ZERO, stage.enemies[0].body)
	_check(manager.mica_layers() == 3 and is_equal_approx(stage.hp, stage.max_health()), "真实受击先扣膜，不提前消耗甲片")
	var full: float = manager.absorb_mica(100.0, hero)
	manager.absorb_mica(100.0, hero)
	manager.absorb_mica(100.0, hero)
	_check(manager.mica_layers() == 1 and full > 0.0, "耗尽时才获得分裂甲片")
	_check(is_equal_approx(manager.absorb_mica(100.0, hero), full * 0.35) and manager.mica_layers() == 0, "补片只吸收原片35%")
	_equip(BOOTS, ["split"])
	var speed: float = stage.skill_mobility.choose_dodge(hero, Vector2.RIGHT, true, 100.0)
	_check(speed > 1.0 and is_zero_approx(stage.skill_mobility.choose_dodge(hero, Vector2.RIGHT, false, 100.0)), "未取得闪避输入时不得代为释放")
	var copy: float = stage.skill_mobility.choose_dodge(hero, Vector2.RIGHT, true, 100.0)
	_check(is_equal_approx(copy - 1.0, (speed - 1.0) * 0.35), "下一次合法闪避兑现预约的35%额外位移")
	_check(is_equal_approx(stage.skill_mobility.choose_dodge(hero, Vector2.RIGHT, true, 100.0), 1.0), "预约用完后不绕过技能冷却")
	_equip(RENEW, ["store", "follow", "zone_time"])
	manager = stage.test_skills()
	stage.hp = stage.max_health()
	var rt = manager.runtime_for(RENEW)
	var context: Dictionary = stage.skill_action_context()
	context.missing_health = 0.0
	manager._cast_extension(rt, hero, stage.enemies, context)
	var pools: Array = manager.active.filter(func(s): return s.kind == "renewal_pool")
	_check(pools.size() == 1 and not rt.ready(), "满血空槽允许回春药池自然起手")
	if not pools.is_empty():
		var interval := float(rt.value("tick_interval"))
		manager.cast_equipped(interval + 0.01, hero, stage.enemies, Callable(), context)
		_check(not manager.has_store_slot(RENEW) and q.healing.size() == 1, "原生回春药池按首个有效治疗跳封存")
		manager._cast_extension(rt, hero, stage.enemies, context)
		_check(manager.active.filter(func(s): return s.kind == "renewal_pool").size() == 1, "满血满槽不继续开新池")
	var brittle := "sk_brittle_mark"
	var serial := _equip(brittle, ["concentrate", "spread", "shatter"])
	manager = stage.test_skills()
	rt = manager.runtime_for(brittle)
	manager._family_cast = {"serial":serial, "power_factor":q.power_factor(brittle)}
	var branch := {"family_cast":manager._family_cast, "split_side":0}
	manager._apply_brittle_mark(rt, stage.enemies[0], branch)
	_tick()
	var marks: Array = manager.brittle_marks.values()
	_check(marks.size() == 3 and is_same(marks[0].brittle, marks[1].brittle), "传播易伤共享原生预算")
	_check(is_equal_approx(branch.brittle.remaining, 26.0 * float(rt.value("power")) * 1.35), "浓炼只提高脆化额度")

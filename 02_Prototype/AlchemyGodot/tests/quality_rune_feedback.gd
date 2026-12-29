extends SceneTree

const CASTS := preload("res://scripts/skills/distillery_casts.gd")
const STAGE := "res://scenes/skill_test_stage.tscn"
const RUNTIME_ERRORS := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const FLASK := "sk_blast_flask"
const STEP := 1.0 / 60.0

var stage
var runes
var checks := 0
var failures := 0
var host := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var logger := RUNTIME_ERRORS.new()
	OS.add_logger(logger)
	var scene: Node = load(STAGE).instantiate()
	var is_combat: bool = scene.get("combat")
	scene.set_script(load("res://tests/rune_matrix_stage_fixture.gd"))
	stage = scene
	stage.combat = is_combat
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	_link_cases()
	_trap_cases()
	_player_effects()
	_target_effects()
	_no_overlay()
	_summon_reward()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("QUALITY_RUNE_FEEDBACK checks=%d failures=%d engine_errors=%d" % [checks, failures, logger.errors])
	quit(1 if failures + logger.errors > 0 else 0)

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("RUNE_FEEDBACK_FAIL ", label)

func _equip(id: String, rune: String, slot: int) -> void:
	host = id
	var loadout := [] if id == "magic_bolt" else [id]
	var binding := {"host":id, "rune":rune, "slot":slot, "level":1}
	_check(stage.configure_quality_test(loadout, [binding]), "五槽绑定 " + id + "/" + rune)
	runes = stage.quality_battle.runes
	for i in stage.enemies.size():
		var e: Dictionary = stage.enemies[i]
		e.body.position = stage.player.position + Vector2(55 + 30 * i, 8)
		e.hp = 100.0
		e.max_hp = 100.0
	stage.rune_fx.clear()

func _events(kind: String) -> Array:
	return stage.rune_fx.filter(func(info): return info.event == kind)

func _state(kind: String) -> Dictionary:
	var events := _events(kind)
	return {} if events.is_empty() else events.back().state

func _tick(seconds := STEP) -> void:
	runes.tick(seconds, stage.player.position, stage.enemies)

func _hit(e: Dictionary, points: float, serial: int) -> void:
	var before := float(e.hp)
	var effective := float(runes.before_hit(host, e, points, serial))
	var actual: float = stage.damage_enemy(e, effective)
	runes.after_hit(host, e, before, effective, actual, serial)

func _link_cases() -> void:
	_equip(FLASK, "link", 0)
	var a: Dictionary = stage.enemies[0]
	var b: Dictionary = stage.enemies[1]
	for i in range(1, stage.enemies.size()):
		stage.enemies[i].body.position += Vector2(700, 0)
	runes.cast_started(host)
	_check(_events("link").is_empty(), "只有一个合法目标时不画连线")
	b.body.position = a.body.position + Vector2(61, 4)
	var serial := int(runes.cast_started(host))
	runes.cast_started(host)
	var beam := _state("link")
	_check(_events("link").size() == 1 and beam.get("source_body") == a.body and beam.get("target_body") == b.body,
		"连续施放共享一条跟随两端的连线")
	_hit(b, 20.0, serial)
	_tick()
	var pulses := _events("link_hit")
	_check(is_equal_approx(a.hp, 94.0) and pulses.size() == 1, "攻击第二端时第一端实扣六点且只发一个传伤脉冲")
	if not pulses.is_empty():
		_check(pulses[0].from == b.body.position and pulses[0].target == a.body.position, "由受击端向承伤端传递")
	_hit(a, 10.0, serial)
	_hit(b, 10.0, serial)
	_tick()
	_check(_events("link_hit").size() == 3 and is_equal_approx(a.hp, 84.0) and is_equal_approx(b.hp, 70.0),
		"同段双端命中只从中点向两侧亮线，不重复扣血")
	_hit(b, 10.0, serial)
	_check(runes.relocate(runes.slots[host][0], "", -1) and beam.get("finished", false), "解绑即时撤掉连线")
	_tick()
	_check(is_equal_approx(a.hp, 84.0) and _events("link_hit").size() == 3 and runes.marks.is_empty(),
		"中击后解绑取消未结算的传伤，旧连线没有额外闪光或活动标记")
	_equip(FLASK, "link", 0)
	runes.cast_started(host)
	beam = _state("link")
	stage.damage_enemy(stage.enemies[0], 1000)
	_tick()
	_check(beam.get("finished", false), "端点实际死亡后连线结束")
	_equip(FLASK, "link", 0)
	runes.cast_started(host)
	beam = _state("link")
	_tick(3.99)
	_check(not beam.get("finished", false), "连心四秒内不提前消失")
	_tick(0.02)
	_check(beam.get("finished", false), "完整维持四秒后连线退场")
	_equip("sk_soul_needle", "link", 0)
	for frame in 90:
		stage._physics_process(STEP)
	_check(int(stage.build_casts.get(host, 0)) > 0 and _events("link").size() == 1 and not _events("link_hit").is_empty(),
		"五槽自动战斗施放魂针，实弹命中并触发连心")

func _trap_cases() -> void:
	_equip("sk_fire_hammer", "trap", 1)
	var fired := []
	var release := func(e): fired.append(e)
	var far: Vector2 = stage.player.position + Vector2(600, 0)
	runes.place_trap(host, far, release, runes.cast_started(host))
	var first := _state("trap")
	runes.place_trap(host, far + Vector2(160, 0), release, runes.cast_started(host))
	var second := _state("trap")
	_check(runes.can_place_trap(host), "一阶伏击已有两处仍能布置一处")
	runes.place_trap(host, far + Vector2(0, 200), release, runes.cast_started(host))
	_check(_events("trap").size() == 3 and not first.get("finished", false) and not second.get("finished", false) and not runes.can_place_trap(host),
		"一阶伏击同时保留三处，满额暂停布置")
	stage.enemies[0].body.position = far + Vector2(273, 0)
	_tick()
	_check(fired.is_empty(), "一级伏击在1.75格外不触发")
	stage.enemies[0].body.position = far + Vector2(271, 0)
	_tick()
	_tick()
	_check(second.get("finished", false) and fired == [stage.enemies[0]] and _events("trap_fire").size() == 1 and runes.can_place_trap(host),
		"触发一次原招、一次踏破并收起伏印")
	_check(_events("trap_fire").back().target == stage.enemies[0].body.position, "感应圈边缘触发时，原招对准目标")
	runes.place_trap(host, far + Vector2(500, 0), release)
	var expiring := _state("trap")
	_tick(11.99)
	_check(not expiring.get("finished", false), "伏印十二秒内不提前消失")
	_tick(0.02)
	_check(first.get("finished", false) and expiring.get("finished", false) and _events("trap_fire").size() == 1, "到期只撤除、不假装踩中")
	var previous: Vector2 = Vector2.INF
	for run in 2:
		_equip("sk_fire_hammer", "trap", 1)
		var m = stage.test_skills()
		var rt = m.runtime_for(host)
		var context: Dictionary = stage.skill_action_context()
		var origin: Vector2 = stage.player.position
		var blocked := context.duplicate()
		blocked.gate_walk_clear = func(_a, _b): return false
		var before: float = rt.cooldown_left
		CASTS.try_cast(m, rt, origin, stage.enemies, blocked)
		_check(runes.traps.is_empty() and is_equal_approx(before, rt.cooldown_left), "周围无合法地面时不扣冷却")
		var draft_rng: int = runes.random.state
		CASTS.try_cast(m, rt, origin, stage.enemies, context)
		if runes.traps.is_empty():
			_check(false, "周围有合法地面时布阵")
			return
		var first_at: Vector2 = runes.traps[0].pos
		var reach := origin.distance_to(first_at)
		_check(reach >= 38.39 and reach <= 256.01 and stage._gate_walk_clear(origin, first_at), "落点在玩家附近四格内可走地面")
		_check(stage.enemies.any(func(e): return first_at.distance_to(e.body.position) <= 112.0), "优先布置在可感应怪物的位置")
		CASTS.try_cast(m, rt, origin, stage.enemies, context)
		_check(runes.traps.size() == 2 and first_at.distance_to(runes.traps[1].pos) >= 51.19, "连续布阵随机分散落点")
		_check(runes.random.state == draft_rng, "伏击独立随机，不影响符文三选一")
		if run == 1:
			_check(first_at == previous, "同一测试起点和种子可以复现落点")
		previous = first_at
	_equip("sk_fire_hammer", "trap", 1)
	var solo: Dictionary = stage.enemies[0]
	solo.boss = true
	var skills = stage.test_skills()
	CASTS.try_cast(skills, skills.runtime_for(host), stage.player.position, [solo], stage.skill_action_context())
	_check(runes.traps.size() == 1 and runes.traps[0].pos == solo.body.position, "孤立首领直接在其脚下布置伏击")
	for tier in [2,3]:
		_equip("sk_fire_hammer", "trap", 1)
		runes.instances[runes._uid(host, "trap")].level = tier
		for i in tier + 2:
			_check(runes.can_place_trap(host), "伏击未满额时允许继续布置")
			runes.place_trap(host, far + Vector2(0, 80 * i), release, runes.cast_started(host))
		_check(not runes.can_place_trap(host), "二、三级伏击分别最多保留四、五处")

func _player_effects() -> void:
	_equip(FLASK, "film", 0)
	runes.cast_started(host)
	runes.cast_started(host)
	var membrane := _state("film")
	var lost := float(runes.absorb_damage(10.0))
	runes.absorb_damage(2)
	_check(_events("film").size() == 1 and _events("film_hit").size() == 1 and is_equal_approx(lost, 4.0)
		and membrane.get("finished", false), "共享薄膜只发一份，实挡六点时闪亮并破裂")
	_equip(FLASK, "slowfield", 0)
	runes.cast_started(host)
	var flow := _state("slowfield")
	_check(flow.get("source_body") == stage.player and is_equal_approx(float(flow.get("radius", 0)), 128.0)
		and is_equal_approx(runes.projectile_speed_scale(stage.player.position), 0.65), "缓流随身、范围与实际减速一致")
	_tick(2.01)
	_check(flow.get("finished", false) and is_equal_approx(runes.projectile_speed_scale(stage.player.position), 1.0), "减速与表现同时结束")
	_equip(FLASK, "film", 0)
	runes.cast_started(host)
	_tick(0.5)
	var previous := _state("film")
	var saved: Dictionary = runes.snapshot()
	runes.restore(saved)
	_tick(0.0)
	_tick(0.0)
	_check(previous.get("finished", false) and _events("film").size() == 2 and is_equal_approx(_state("film").get("duration", 0.0), 2.0),
		"从检查点恢复时清理旧薄膜，按余下时间重建一份")
	_equip("sk_renewal_flask", "store", 1)
	stage.hp = stage.max_health()
	var serial := int(runes.cast_started(host))
	runes.on_heal(host, 5.0, serial)
	runes.on_heal(host, 5.0, serial)
	stage.hp -= 12
	var before: float = stage.hp
	runes.on_player_hurt(12)
	runes.on_player_hurt(1)
	_check(_events("store").size() == 1 and _events("store_heal").size() == 1 and is_equal_approx(stage.hp - before, 6.5),
		"同一次多段回春合并入库，真正恢复六点五只出库一次")

func _target_effects() -> void:
	_equip("sk_mica_armor_v6", "pin", 1)
	var e: Dictionary = stage.enemies[0]
	e.elite = true
	runes.on_displace(host, e, 40.0)
	e.elite = false
	runes.on_displace(host, e, 0.0)
	runes.on_displace(host, e, 40.0)
	runes.on_displace(host, e, 40.0)
	_check(_events("pin").size() == 1 and e.root_left > 0.0, "只在真正定住普通敌人时出现钉痕")
	_equip("sk_feather_draught", "decoy", 1)
	_tick()
	var origin: Vector2 = stage.player.position + Vector2(22, 5)
	for enemy in stage.enemies:
		enemy.elite = true
	runes.on_mobility(host, origin)
	stage.enemies[0].elite = false
	var shadow := _state("decoy")
	_check(runes.enemy_goal(stage.enemies[0], stage.player.position) == stage.player.position, "诱影能拦弹但不改变精英仇恨")
	runes.on_mobility(host, origin)
	_check(_events("decoy").size() == 2 and shadow.get("finished", false) and runes.enemy_goal(stage.enemies[0], stage.player.position) == origin,
		"第二次机动替换旧影，普通目标追逐新影")
	_equip(FLASK, "reserve_damage", 1)
	e = stage.enemies[0]
	_hit(e, 20.0, runes.cast_started(host))
	_hit(e, 20.0, runes.cast_started(host))
	_check(is_equal_approx(e.hp, 55.0) and _events("reserve_hit").size() == 1, "留剂首击储量、次击多扣五点才提示")
	_equip(FLASK, "overflow", 0)
	e = stage.enemies[0]
	e.hp = 5.0
	var neighbor: Dictionary = stage.enemies[1]
	_hit(e, 15.0, runes.cast_started(host))
	_tick()
	var overflow := _events("overflow")
	_check(is_equal_approx(neighbor.hp, 93.5) and overflow.size() == 1, "过量击杀向邻敌支付六点五才飞出余伤")
	if not overflow.is_empty():
		_check(overflow[0].from == e.body.position and overflow[0].target == neighbor.body.position, "余伤飞溅方向")

func _no_overlay() -> void:
	_equip(FLASK, "gild", 1)
	var drops: int = stage.pickups.size()
	_hit(stage.enemies[0], 200.0, runes.cast_started(host))
	_check(stage.pickups.size() == drops + 2 and stage.rune_fx.is_empty(), "点金以真实金币与经验掉落表现")
	_equip("magic_bolt", "split", 0)
	stage.enemies[0].body.position = stage.player.position + Vector2(24, 0)
	stage.until_attack = 0.0
	stage.advance_combat_skills(STEP, true)
	_check(stage.basic_projectiles.size() == 2 and stage.rune_fx.is_empty(), "分裂直接产生两枚真实弹体")

func _summon_reward() -> void:
	host = FLASK
	var bindings := [{"host":FLASK, "rune":"gild", "level":1, "slot":0},
			{"host":FLASK, "rune":"kill_chain", "level":1, "slot":1}]
	_check(stage.configure_quality_test([FLASK], bindings, 1, false, false), "爆裂药瓶同时装备点金与追击")
	runes = stage.quality_battle.runes
	var summon: Dictionary = stage.enemies[0]
	var other: Dictionary = stage.enemies[1]
	summon.summoned = true
	summon.hp = 1.0
	other.hp = 1.0
	var serial: int = runes.cast_started(host)
	_hit(summon, 10.0, serial)
	_check(stage.pickups.is_empty() and runes.chases.size() == 1, "击败召唤物可追击，但不掉点金奖励")
	_hit(other, 10.0, serial)
	_check(stage.pickups.size() == 2 and runes.chases.size() == 1, "同次施放仍可从普通敌人获得点金奖励，追击只触发一次")

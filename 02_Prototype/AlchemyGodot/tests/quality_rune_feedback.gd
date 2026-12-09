extends SceneTree

const STAGE := "res://scenes/skill_test_stage.tscn"
const RUNTIME_ERRORS := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const SALT := "sk_thunder_salt"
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
	_equip(SALT, "link", 0)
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
	_check(is_equal_approx(a.hp, 96.0) and pulses.size() == 1, "攻击第二端时第一端实扣四点且只发一个传伤脉冲")
	if not pulses.is_empty():
		_check(pulses[0].from == b.body.position and pulses[0].target == a.body.position, "由受击端向承伤端传递")
	_hit(a, 10.0, serial)
	_hit(b, 10.0, serial)
	_tick()
	_check(_events("link_hit").size() == 1 and is_equal_approx(a.hp, 86.0) and is_equal_approx(b.hp, 70.0),
		"同段双端命中不会二次传伤或闪烁")
	_hit(b, 10.0, serial)
	_check(runes.relocate(runes.slots[host][0], "", -1) and beam.get("finished", false), "解绑即时撤掉连线")
	_tick()
	_check(is_equal_approx(a.hp, 84.0) and _events("link_hit").size() == 1 and runes.take_contributions().is_empty(),
		"中击后解绑时已入队的两点传伤照常结算，旧连线不闪烁也不支援反应")
	_equip(SALT, "link", 0)
	runes.cast_started(host)
	beam = _state("link")
	stage.damage_enemy(stage.enemies[0], 1000)
	_tick()
	_check(beam.get("finished", false), "端点实际死亡后连线结束")
	_equip(SALT, "link", 0)
	runes.cast_started(host)
	beam = _state("link")
	_tick(3.01)
	_check(beam.get("finished", false), "完整维持三秒后连线退场")
	_equip("sk_soul_needle", "link", 0)
	for frame in 90:
		stage._physics_process(STEP)
	_check(int(stage.build_casts.get(host, 0)) > 0 and _events("link").size() == 1 and not _events("link_hit").is_empty(),
		"五槽自动战斗施放魂针，实弹命中并触发连心")

func _trap_cases() -> void:
	_equip("sk_copper_stamp", "trap", 1)
	var fired := []
	var release := func(e): fired.append(e)
	var far: Vector2 = stage.player.position + Vector2(600, 0)
	runes.place_trap(host, far, release)
	var first := _state("trap")
	runes.place_trap(host, far + Vector2(60, 0), release)
	var second := _state("trap")
	_check(_events("trap").size() == 2 and first.get("finished", false) and not second.get("finished", false),
		"一阶伏击覆盖旧伏印并保留新伏印")
	stage.enemies[0].body.position = far + Vector2(60, 0)
	_tick()
	_tick()
	_check(second.get("finished", false) and fired == [stage.enemies[0]] and _events("trap_fire").size() == 1,
		"触发一次原招、一次踏破并收起伏印")
	runes.place_trap(host, far + Vector2(500, 0), release)
	var expiring := _state("trap")
	_tick(18.01)
	_check(expiring.get("finished", false) and _events("trap_fire").size() == 1, "到期只撤除、不假装踩中")

func _player_effects() -> void:
	_equip(SALT, "film", 0)
	runes.cast_started(host)
	runes.cast_started(host)
	var membrane := _state("film")
	var lost := float(runes.absorb_damage(10.0))
	runes.absorb_damage(2)
	_check(_events("film").size() == 1 and _events("film_hit").size() == 1 and is_equal_approx(lost, 6.0)
		and membrane.get("finished", false), "共享薄膜只发一份，实挡四点时闪亮并破裂")
	_equip(SALT, "slowfield", 0)
	runes.cast_started(host)
	var flow := _state("slowfield")
	_check(flow.get("source_body") == stage.player and is_equal_approx(float(flow.get("radius", 0)), 128.0)
		and is_equal_approx(runes.projectile_speed_scale(stage.player.position), 0.75), "缓流随身、范围与实际减速一致")
	_tick(2.01)
	_check(flow.get("finished", false) and is_equal_approx(runes.projectile_speed_scale(stage.player.position), 1.0), "减速与表现同时结束")
	_equip(SALT, "film", 0)
	runes.cast_started(host)
	_tick(0.5)
	var previous := _state("film")
	var saved: Dictionary = runes.snapshot()
	runes.restore(saved)
	_tick(0.0)
	_tick(0.0)
	_check(previous.get("finished", false) and _events("film").size() == 2 and is_equal_approx(_state("film").get("duration", 0.0), 1.5),
		"从检查点恢复时清理旧薄膜，按余下时间重建一份")
	_equip("sk_dew_tonic", "store", 1)
	stage.hp = stage.max_health()
	var serial := int(runes.cast_started(host))
	runes.on_heal(host, 10.0, serial)
	runes.on_heal(host, 10.0, serial)
	stage.hp -= 12
	var before: float = stage.hp
	runes.on_player_hurt(12)
	runes.on_player_hurt(1)
	_check(_events("store").size() == 1 and _events("store_heal").size() == 1 and is_equal_approx(stage.hp - before, 6),
		"满血两次只入库一次，真正恢复六点只出库一次")

func _target_effects() -> void:
	_equip("sk_wind_flask", "pin", 1)
	var e: Dictionary = stage.enemies[0]
	e.elite = true
	runes.on_displace(host, e, 40.0)
	e.elite = false
	runes.on_displace(host, e, 0.0)
	runes.on_displace(host, e, 40.0)
	runes.on_displace(host, e, 40.0)
	_check(_events("pin").size() == 1 and e.root_left > 0.0, "只在真正定住普通敌人时出现钉痕")
	_equip("sk_wind_boots", "decoy", 1)
	_tick()
	var origin: Vector2 = stage.player.position + Vector2(22, 5)
	for enemy in stage.enemies:
		enemy.elite = true
	runes.on_mobility(host, origin)
	stage.enemies[0].elite = false
	runes.on_mobility(host, origin)
	_check(_events("decoy").size() == 1 and runes.enemy_goal(stage.enemies[0], stage.player.position) == origin,
		"仅有合法追逐目标时在原处留下诱影")
	_equip(SALT, "reserve_damage", 1)
	e = stage.enemies[0]
	_hit(e, 20.0, runes.cast_started(host))
	_hit(e, 20.0, runes.cast_started(host))
	_check(is_equal_approx(e.hp, 57.0) and _events("reserve_hit").size() == 1, "留剂首击储量、次击多扣三点才提示")
	_equip(SALT, "overflow", 0)
	e = stage.enemies[0]
	e.hp = 5.0
	var neighbor: Dictionary = stage.enemies[1]
	_hit(e, 15.0, runes.cast_started(host))
	var overflow := _events("overflow")
	_check(is_equal_approx(neighbor.hp, 95.0) and overflow.size() == 1, "过量击杀向邻敌支付五点才飞出余伤")
	if not overflow.is_empty():
		_check(overflow[0].from == e.body.position and overflow[0].target == neighbor.body.position, "余伤飞溅方向")

func _no_overlay() -> void:
	_equip(SALT, "gild", 1)
	var drops: int = stage.pickups.size()
	_hit(stage.enemies[0], 200.0, runes.cast_started(host))
	_check(stage.pickups.size() == drops + 2 and stage.rune_fx.is_empty(), "点金以真实金币与经验掉落表现")
	_equip("magic_bolt", "split", 0)
	stage.enemies[0].body.position = stage.player.position + Vector2(24, 0)
	stage.until_attack = 0.0
	stage.advance_combat_skills(STEP, true)
	_check(stage.basic_projectiles.size() == 2 and stage.rune_fx.is_empty(), "分裂直接产生两枚真实弹体")

extends SceneTree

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
	_player_effects()
	_target_effects()
	_no_overlay()
	_summon_chain()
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

func _player_effects() -> void:
	_equip(FLASK, "link", 0)
	var boss: Dictionary = stage.enemies[0]
	boss.boss = true
	for i in range(1, stage.enemies.size()):
		stage.enemies[i].body.position += Vector2(700, 0)
	var wave: int = runes.cast_started(host)
	_hit(boss, 10.0, wave)
	_hit(boss, 10.0, wave)
	_tick(.5)
	var guard := _state("link_guard")
	var save: Dictionary = runes.snapshot()
	runes.restore(save)
	_tick()
	_check(guard.get("finished", false) and _events("link_guard").size() == 2
		and is_equal_approx(_state("link_guard").get("duration", 0.0), 1.5 - STEP),
		"连心的首领短盾不重复叠加，读档后延续剩余时间")
	_check(is_equal_approx(runes.absorb_damage(5.0), 3.0) and _events("link_guard_hit").size() == 1
		and _state("link_guard").get("finished", false), "连心短盾实挡两点后破裂")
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

func _no_overlay() -> void:
	_equip("magic_bolt", "split", 0)
	stage.enemies[0].body.position = stage.player.position + Vector2(24, 0)
	stage.until_attack = 0.0
	stage.advance_combat_skills(STEP, true)
	_check(stage.basic_projectiles.size() == 2 and stage.rune_fx.is_empty(), "分裂直接产生两枚真实弹体")

func _summon_chain() -> void:
	host = FLASK
	var bindings := [{"host":FLASK, "rune":"kill_chain", "level":1, "slot":0}]
	_check(stage.configure_quality_test([FLASK], bindings, 1, false, false), "爆裂药瓶装备追击")
	runes = stage.quality_battle.runes
	var summon: Dictionary = stage.enemies[0]
	var other: Dictionary = stage.enemies[1]
	summon.summoned = true
	summon.hp = 1.0
	other.hp = 1.0
	var serial: int = runes.cast_started(host)
	_hit(summon, 10.0, serial)
	_check(stage.pickups.is_empty() and runes.chases.size() == 1, "击败召唤物可追击，不额外掉落")
	_hit(other, 10.0, serial)
	_check(stage.pickups.is_empty() and runes.chases.size() == 1, "同次施放又击败普通敌人不重复追击")

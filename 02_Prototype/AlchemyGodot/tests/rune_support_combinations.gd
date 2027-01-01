extends "res://tests/rune_support_effects.gd"

const TRAITS := preload("res://scripts/family_hit_traits.gd")
const FIRE := "sk_fireball"

func _run_checks() -> void:
	stage.set_test_dummy_count(6)
	_status_links()
	_defence_links()
	_solo_conversions()

func _status_links() -> void:
	for pair in [["sk_firewall", "星火"], ["sk_condensing_tube", "潮汐"], ["sk_ground_spike", "晶核"]]:
		var host: String = pair[0]
		var serial := _equip(host, ["spread", "shatter"])
		var cast := {"attribute":pair[1], "serial":serial, "skill_id":host}
		var primary: Dictionary = stage.enemies[0]
		for i in 3:
			TRAITS.resolve(stage, stage.enemies[i], cast, 10.0, true)
		q.support.on_hit(q, host, serial, primary, 10.0)
		_tick()
		var marks: Dictionary = q.support._marks
		_check(marks.size() == 3 and marks.has(primary.body.get_instance_id()) and
			marks.has(stage.enemies[3].body.get_instance_id()) and marks.has(stage.enemies[4].body.get_instance_id()),
			host + " 首击不自碎，三枚裂痕优先覆盖扩散目标")
		q.before_hit(host, primary, 20.0, serial)
		q.after_hit(host, primary, 100.0, 20.0, 20.0, serial)
		q.before_hit(host, primary, 20.0, serial)
		q.after_hit(host, primary, 80.0, 20.0, 20.0, serial)
		_check(marks.size() == 2 and stage.rune_fx.filter(func(item): return item.event == "shatter").size() == 2,
			host + " 元素异常不额外加碎片，同招后续伤害仅能消费一次")
	var serial := _equip(MIST, ["control_time", "shatter", "spread"])
	var primary: Dictionary = stage.enemies[0]
	var m = stage.test_skills()
	m.quality_slow(m.runtime_for(MIST), {"serial":serial,"skill_id":MIST}, primary, .4, 1.0)
	_tick()
	_check(is_equal_approx(primary.slow_left, 1.35), "原生减速受延控加成")
	q.support.on_hit(q,"magic_bolt",q.cast_started("magic_bolt"),primary,20.0)
	_check(stage.rune_fx.filter(func(item): return item.event == "shatter").size() == 3, "延控后提前击破多一枚碎片")

func _defence_links() -> void:
	var host := "sk_renewal_flask_v3"
	var serial := _equip(host, ["split", "store", "heal_up"])
	stage.hp = stage.max_health()
	q.on_heal(host, 4.0, serial)
	q.on_heal(host, 6.0, serial)
	_check(is_equal_approx(q.support._split[host].amount, 3.5) and is_equal_approx(q.healing.values()[0].amount, 6.5),
		"多段治疗分别累积分裂与封存，仍各一份")
	stage.hp -= 10.0
	_tick(0.51)
	q.on_heal(host, 1.0, serial)
	_tick(0.51)
	_check(is_equal_approx(stage.max_health() - stage.hp, 5.5), "用完后同一波的晚到治疗不重复补充分裂")
	_equip(FIRE, ["link"])
	var cast := _solo_cast()
	q.after_hit(FIRE, stage.enemies[0], 100.0, 1.0, 1.0, cast)
	var save: Dictionary = q.snapshot()
	_check(is_equal_approx(q.absorb_damage(3.0), 1.0) and q.link_guard.is_empty(), "单首领命中提供连心短盾")
	q.restore(save)
	q._on_detach(q._uid(FIRE, "link"))
	_check(is_equal_approx(q.absorb_damage(3.0), 3.0), "卸下连心不残留短盾")
	q.restore(save)
	_tick(2.1)
	_check(is_equal_approx(q.absorb_damage(3.0), 3.0), "连心短盾按时结束")
	save.combat.shield = save.combat.link_guard
	save.combat.shield.rune = "link"
	save.combat.erase("link_guard")
	q.restore(save)
	_check(is_equal_approx(q.absorb_damage(3.0), 1.0), "旧存档只继承连心来源的短盾")
	save.combat.shield.rune = "film"
	save.combat.refunds = {FIRE:0.2, "gather_" + FIRE:0.05}
	save.combat.counts = {"latest1":4, "retry1":2, "xp":5}
	save.combat.cooldowns = {"link":5.0, "gather":4.0, "film":3.0}
	q.restore(save)
	_check(is_equal_approx(q.absorb_damage(3.0), 3.0), "旧存档已移除来源的护盾不继续生效")
	var restored: Dictionary = q.snapshot().combat
	_check(restored.refunds == {FIRE:0.2} and restored.counts == {"xp":5} and restored.cooldowns == {"link":5.0},
		"旧存档只清理退役符文的返还、追击计次和冷却")

func _solo_cast() -> int:
	q.reset_practice_effects()
	for i in stage.enemies.size():
		stage.enemies[i].boss = i == 0
		stage.enemies[i].hp = 100.0 if i == 0 else 0.0
	stage.trace.clear()
	return q.cast_started(FIRE)

func _solo_conversions() -> void:
	for spec in [[["pierce"], 0.0, 3.0], [["pierce", "bounce", "volley"], 0.0, 9.0],
			[["pierce", "bounce", "volley"], 34.0, 2.0]]:
		_equip(FIRE, spec[0])
		var serial := _solo_cast()
		var target: Dictionary = stage.enemies[0]
		var wave: Dictionary = q.wave(serial)
		wave.base = 20.0
		wave.extras[target.body.get_instance_id()] = spec[1]
		var observed := []
		var record := func(_host, rune, _serial): observed.append(rune)
		q.observe_equipment = true
		q.effect_observed.connect(record)
		q._boss_bonus(FIRE, serial, target, 20.0)
		q._boss_bonus(FIRE, serial, target, 20.0)
		q.effect_observed.disconnect(record)
		q.observe_equipment = false
		_check(is_equal_approx(100.0 - target.hp, spec[2]) and stage.trace.filter(func(t): return t[0] == "damage").size() == 1,
			"单首领多符文合算一次，额外伤害不超过180% " + str(spec))
		_check(observed.size() == spec[0].size() and spec[0].all(func(rune): return observed.has(rune)),
			"每枚实际参与的符文只触发一次 " + str(spec))
		_check(stage.rune_fx.filter(func(item): return item.event == "path_impact").size() == (1 if observed.size() > 1 else 0),
			"单符文保持旧反馈，多符文仅一次命中闪光")
	_equip(FIRE, ["pierce", "kill_chain"])
	var first := _solo_cast()
	var boss: Dictionary = stage.enemies[0]
	for i in 3:
		var serial: int = first if i == 0 else q.cast_started(FIRE)
		q.wave(serial).base = 20.0
		var before := float(boss.hp)
		q._boss_bonus(FIRE, serial, boss, 20.0)
		q._boss_bonus(FIRE, serial, boss, 20.0)
		_check(is_equal_approx(before - boss.hp, 15.0 if i == 2 else 3.0), "追击每三次才与常驻穿透合算")
	_check(q.chases.is_empty(), "折算不再连锁追击")

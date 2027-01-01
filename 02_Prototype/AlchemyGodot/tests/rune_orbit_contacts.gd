extends "res://tests/rune_support_effects.gd"

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const STEP := 1.0 / 60.0

func _run_checks() -> void:
	seed(1949)
	for id in [1,9,71,78,79,113,119,120,124,127,129,151,152,156,158,160,161,162,163,164,165,166,167,169,170]:
		_contact(id)
	_contact(78, true)
	_contact(165, true)

func _contact(id: int, piercing := false) -> void:
	var host := CATALOG.from_number(id)
	var label := CATALOG.title(host)
	var bindings := [{"host":host, "rune":"orbit", "level":1, "slot":0}]
	if piercing:
		label += " + 穿透"
		bindings.append({"host":host, "rune":"pierce", "level":1, "slot":1})
	_check(stage.configure_rune_trial(host,bindings,false,"group",false,false), label + " 环绕可用")
	stage.rune_fx.clear()
	stage.trace.clear()
	stage.player.facing = stage.player.Facing.RIGHT
	var hero: Vector2 = stage.player.position
	for i in stage.enemies.size():
		var e: Dictionary = stage.enemies[i]
		e.hp = 1000.0
		e.max_hp = e.hp
		e.body.position = hero + Vector2(195.0 if i == 0 else 950.0 + 30.0*i, 0.0)
	for frame in 5: stage.advance_combat_skills(STEP, false)
	var rt: SkillRuntime = stage.test_skills().runtime_for(host)
	rt.cooldown_left = 12.0
	var primary: Dictionary = stage.enemies[1]
	var side: Dictionary = stage.enemies[2]
	var contact := hero + Vector2(0,-96)
	primary.body.position = contact
	primary.anchored = false
	primary.root_left = 0.0
	if id == 160: primary.hp = 350.0
	if id == 170: primary.hp = 1.0
	var before := float(primary.hp)
	var splash := id in [9,78,79,113,119,120,124,127,165,166,167,169]
	side.body.position = contact + Vector2(0,-25) if splash else hero + Vector2(96,0)
	if id in [9,79]: side.body.position = contact + Vector2(0,-19)
	if id == 166: side.body.position = contact + Vector2(-21,-50)
	if id == 167: side.body.position = contact + Vector2(0,-56)
	if id == 169:
		side.body.position = contact + Vector2(0,-52)
		side.anchored = false
	if piercing: side.body.position = contact + Vector2(42.0, 10.0)
	var initial := contact.distance_to(side.body.position)
	for i in 62: stage.advance_combat_skills(STEP, false)
	var hits: Array = stage.trace.filter(func(e): return e[0] == "damage" and e[1] == 1)
	var neighbour: Array = stage.trace.filter(func(e): return e[0] == "damage" and e[1] == 2)
	_check(hits.size() == 1 and stage.enemies[0].hp == 1000.0, label + " 首触一次且不返回原锁定目标")
	_check(neighbour.size() == (1 if splash else 0), label + " 周围伤害仅来自落点原生效果")
	if piercing:
		_check(is_equal_approx(1000.0 - side.hp, rt.damage() * (.7 if id == 78 else 1.0)),
			label + " 延迟爆开与穿透同目标只结算先发生者")
	_check(stage.test_skills().active.is_empty() and not stage.rune_fx.any(func(item): return item.event == "path_release"),
		label + " 收尾无二次发射")
	match id:
		1,71,151,161:
			_check(is_equal_approx(before - primary.hp, rt.damage()), label + " 基础弹不额外增伤")
		152,158,160,164:
			var factor: float = {152:1.38,158:1.18,160:1.72,164:1.18}[id]
			_check(is_equal_approx(before - primary.hp, rt.damage() * factor), label + " 合并结算且保留原生倍率")
		156:
			_check(primary.root_left > 0.0, "缝影首触定身")
		162,163,164,165,169:
			_check(stage.trace.any(func(e): return e[0] == host and e[1] == "distill_hit" and e[3] >= 26.0), label + " 命中特效")
	if id == 169:
		_check(contact.distance_to(side.body.position) < initial, "暮星爆炸后向首次碰撞点牵引")

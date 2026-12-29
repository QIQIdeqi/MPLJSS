extends SceneTree
## Level-one guards in the production test room, without basic attacks.
const TABLE := preload("res://scripts/skills/quality_skill_catalog.gd")
const PAINT := preload("res://scripts/fx/distillery_paint.gd")
const GUARD := preload("res://scripts/fx/distillery_guard.gd")
const RUNTIME_ERRORS := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
var stage
var manager
var hero: Vector2
var host: String
var checks := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("GUARD_FAIL ", host, " ", reason)


func _equip(number: int, runes := []) -> void:
	host = TABLE.from_number(number)
	var bindings := []
	for i in runes.size():
		bindings.append({"host":host, "rune":runes[i], "slot":i, "level":1})
	_check(stage.configure_quality_test([host], bindings), "装配")
	manager = stage.test_skills()
	hero = stage.player.position
	stage.player.direction = Vector2.RIGHT
	stage.player.walked_this_frame = false
	stage.trace.clear()
	stage.rune_fx.clear()
	for i in stage.enemies.size():
		var enemy: Dictionary = stage.enemies[i]
		enemy.body.position = hero + Vector2(36 + 20 * i if i < 2 else 180, 0)
		enemy.hp = 300.0
		enemy.max_hp = 300.0
		enemy.anchored = false
		enemy.boss = false
		enemy.elite = false
	stage.advance_combat_skills(.016, false)


func _block(amount := 100.0, toward := Vector2.RIGHT) -> float:
	return manager.absorb_mica(amount, hero, toward)


func _atlas_ready(paint) -> bool:
	for i in paint.cursor:
		var card: Sprite3D = paint.sprites[i]
		var ink := card.material_override as ShaderMaterial
		if not ink or ink.shader != PAINT.HD_ATLAS.INK or ink.get_shader_parameter("sheet") != card.texture:
			return false
		if ink.get_shader_parameter("cells") != Vector2i(card.hframes, card.vframes):
			return false
	return true


func _art(s: Dictionary) -> void:
	for world in [false, true]:
		var node = PAINT.World.new() if world else PAINT.Flat.new()
		var paint := PAINT.new()
		paint.host = node
		paint.world = world
		paint.state = s
		paint.position = s.pos
		paint.number = s.number
		paint.direction = s.dir
		paint.age = s.age
		paint.radius = s.extent
		paint.right = Vector3.RIGHT
		paint.down = Vector3.DOWN
		paint.alpha = 1.0
		var count := 1 if s.number == 143 and s.layers == 1 else 2
		_check(GUARD.compose(paint) and paint.cursor >= count, "悬浮晶片或回凝碎片")
		if world:
			_check(_atlas_ready(paint), "护幕与晶片的图集格数和材质")
			paint.ground_height = func(point: Vector2): return point.x * .12
		paint.cursor = 0
		paint.phase = .22
		GUARD.shatter(paint)
		_check(paint.cursor >= 6 and paint.cursor <= 30, "破裂碎片与星芒数量")
		if world:
			_check(_atlas_ready(paint), "护幕复用为碎片时切回对应图集")
			_check(paint.sprites[0].transform.basis.x.y > 0.0, "破裂光圈顺应坡面")
		node.free()


func _layers_and_shards() -> void:
	var plates := [16.0, 24.0, 8.4, 11.0, 16.0, 24.0, 12.0, 14.0, 14.0, 14.0]
	var shards := [4, 5, 2, 3, 4, 4, 4, 4, 3, 3]
	for n in range(141, 151):
		_equip(n)
		var rt: SkillRuntime = manager.runtime_for(host)
		var s: Dictionary = manager.active[0]
		_check(manager.mica_layers() == (2 if n == 143 else 1) and stage.build_hits == 0, "初始不伤敌")
		_art(s)
		rt.cooldown_left = 0.0
		stage.advance_combat_skills(.016, false)
		_check(manager.active.size() == 1 and rt.ready() and rt.config.cast_index == 1, "旧甲在时不叠放、不扣冷却")
		_check(_block(0.0) == 0.0 and stage.build_hits == 0, "零伤害不破甲")
		_check(is_equal_approx(_block(), plates[n - 141]), "第一片挡伤")
		_check(stage.build_hits == 2 and is_equal_approx(stage.build_damage, 2.0 * shards[n - 141]), "近桩受伤、远桩不受伤")
		_check(stage.enemies[2].hp == 300.0 and not stage.enemies[0].has("fracture_left"), "碎片不触发碎甲")
		_check(stage.trace.any(func(e): return e.size() == 4 and e[1] == "distill_hit" and e[3] == s.extent), "破裂范围同步")
		_check(stage.trace.any(func(e): return e.size() == 4 and e[1] == "distill_hit" and e[3] < 30), "独立命中")
		if n in [143, 149, 150]:
			_art(s)
		else:
			_check(_block() == 0.0 and manager.mica_layers() == 0, "单片不重结算")
			stage.advance_combat_skills(.016, false)
			_check(rt.config.cast_index == 2 and not rt.ready(), "冷却已好，破裂后可重放")


func _variants() -> void:
	_equip(141)
	manager.set_quality_skills([])
	manager.set_quality_skills([host])
	stage.advance_combat_skills(.01, false)
	_check(manager.mica_layers() == 1 and manager.runtime_for(host).ready(), "换出再装回时不叠甲")
	_equip(141)
	stage.advance_combat_skills(6.0, false)
	_check(stage.build_hits == 0 and manager.active.is_empty(), "自然到期无伤害")
	_equip(141)
	manager.quality_context.ground_effect_reaches = func(_a, b): return b.x > hero.x + 40
	_block()
	_check(stage.build_hits == 1 and stage.enemies[0].hp == 300.0, "碎片不穿墙")
	_equip(143)
	_block()
	_check(manager.mica_layers() == 1 and is_equal_approx(_block(), 8.4) and stage.build_hits == 4, "双层晶壳分两击")
	_equip(144)
	_check(stage.hurt(18, Vector2.ZERO) and is_equal_approx(stage.hurt_cooldown, 1.0), "晶纱延长受击无敌")
	_check(not stage.hurt(18) and stage.hp == stage.max_health() - 7.0, "受击保护期间不重复受伤")
	_equip(145)
	_check(_block(5.0) == 5.0 and stage.build_hits == 0 and manager.mica_layers() == 1, "未耗尽时只产生裂纹")
	_art(manager.active[0])
	_check(is_equal_approx(_block(), 11.0) and stage.build_hits == 2, "耗尽只碎一次")
	_equip(146)
	stage.player.direction = Vector2.LEFT
	stage.advance_combat_skills(.02, false)
	_check(is_equal_approx(_block(50, Vector2.LEFT), 10.5), "停步保留朝向，背面弱")
	_equip(146)
	stage.player.walked_this_frame = true
	stage.player.direction = Vector2.LEFT
	stage.advance_combat_skills(.02, false)
	_check(is_equal_approx(_block(50, Vector2.LEFT), 24.0), "移动后转向")
	_equip(147)
	stage.advance_combat_skills(.75, false)
	_check(stage.build_hits == 1 and stage.enemies[0].hp == 298.0, "震击只选最近敌人")
	_art(manager.active[0])
	stage.advance_combat_skills(1.45, false)
	_check(stage.build_hits == 1, "震击间隔")
	stage.advance_combat_skills(.1, false)
	_check(stage.build_hits == 2, "第二次震击")
	stage.enemies[1].elite = true
	_block()
	_check(stage.enemies[0].body.position.x > hero.x + 90 and stage.enemies[1].body.position.x == hero.x + 56, "只击退普通敌人")
	_equip(147, ["area_up", "push_distance", "pin"])
	stage.enemies[0].body.position = hero + Vector2(110, 0)
	stage.enemies[1].body.position = hero + Vector2(121, 0)
	stage.advance_combat_skills(.75, false)
	_check(stage.build_hits == 1 and stage.enemies[0].hp == 298.0, "扩域后震击只波及新范围内的敌人")
	_block()
	_check(stage.build_hits == 2 and stage.enemies[0].body.position.x > hero.x + 210 and stage.enemies[0].root_left > 0.0, "震晶甲扩域、推拉距离与钉地")
	_equip(148)
	stage.hp = stage.max_health() * .45
	_check(is_equal_approx(_block(), 21.0), "临界按受击时生命加厚")
	_equip(149)
	var before := float(stage.hp)
	stage.hurt(24.0)
	stage.advance_combat_skills(.30, false)
	_check(_block() == 0.0 and manager.mica_layers() == 0 and stage.hp == before - 10.0, "回凝空当")
	stage.advance_combat_skills(.04, false)
	_art(manager.active[0])
	_check(stage.hp == before - 6.0 and is_equal_approx(_block(), 6.0) and _block() == 0.0, "回血一次并补薄甲")
	_equip(149)
	_block()
	manager.clear_active()
	stage.hp -= 20.0
	stage.advance_combat_skills(.4, false)
	_check(stage.hp == stage.max_health() - 20.0 and manager.mica_layers() == 0, "清场取消回凝与回血")
	_equip(150)
	_block()
	stage.advance_combat_skills(1.0, false)
	_check(is_equal_approx(_block(20.0), 7.0) and _block() == 0.0, "余辉减轻下一击35%")
	_equip(150)
	_block()
	_check(is_equal_approx(_block(100.0), 14.0), "余辉减伤封顶")
	_equip(150)
	_block()
	stage.advance_combat_skills(1.31, false)
	_check(_block() == 0.0 and stage.build_hits == 2, "余辉过期不爆炸")
	_equip(143, ["split", "retort", "film"])
	stage.hurt(30.0, Vector2.ZERO, stage.enemies[0].body)
	_check(manager.mica_layers() == 1, "先扣护膜再扣一片甲")
	_block()
	_check(manager.mica_layers() == 1 and is_equal_approx(_block(), 8.4 * .35) and _block() == 0.0, "分裂只在耗尽后补一次")
	_check(stage.rune_fx.filter(func(e): return e.event == "retort").size() == 1, "护膜和甲片共用反击间隔")
	_equip(141, ["retort"])
	_block()
	_check(stage.rune_fx.filter(func(e): return e.event == "retort").size() == 1, "甲片可独立反击")


func _run() -> void:
	var logger := RUNTIME_ERRORS.new()
	OS.add_logger(logger)
	var scene: Node = load("res://scenes/skill_test_stage.tscn").instantiate()
	var combat: bool = scene.get("combat")
	scene.set_script(load("res://tests/rune_matrix_stage_fixture.gd"))
	stage = scene
	stage.combat = combat
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.player.hurt_sound.stream = null
	stage.test_dummy_count = 3
	_layers_and_shards()
	_variants()
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("DISTILLERY_GUARD checks=%d failures=%d engine_errors=%d" % [checks, failed, logger.errors])
	quit(1 if failed + logger.errors > 0 else 0)

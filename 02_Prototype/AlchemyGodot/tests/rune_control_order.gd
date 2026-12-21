extends SceneTree

const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const BUBBLE := "sk_flow_baffle"
const SCALES := "sk_vital_scales"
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

func _bubbles() -> void:
	for tier: int in [1, 2, 3]:
		for keys in [["spread"], ["pull", "spread"], ["spread", "pull"]]:
			_equip(BUBBLE, keys, "auto", tier, true)
			var positions: Array = stage.enemies.map(func(e): return e.body.position)
			_equip(BUBBLE, keys, "auto", tier)
			_check(positions == stage.enemies.map(func(e): return e.body.position), "自动示范与裸招靶位一致")
			_step(2)
			var bubbles: Array = stage.rune_fx.filter(func(f): return f.event == "spread_bubble")
			var held: Array = stage.enemies.filter(func(e): return e.get("freeze_left", 0.0) > 0.0)
			_check(bubbles.size() == tier + 1 and held.size() == tier + 2, "扩散目标分别受控并有水泡")
			var duration: float = 0.7 * (0.45 + 0.15 * tier)
			for bubble in bubbles:
				var target = bubble.state.target_body
				_check(held.any(func(e): return e.body == target and is_equal_approx(e.freeze_left, duration))
					and is_equal_approx(bubble.state.duration, duration), "小泡时长与实际控制同步")
			if "pull" in keys:
				_check(stage.rune_fx[0].event == "rune_pull", "先聚拢再扩散，不依赖插槽顺序")
			_step(50)
			_check(stage.build_hits == 1 and is_equal_approx(stage.build_damage, 16.0), "扩散只传控制，不额外伤害")

	_equip(BUBBLE, ["spread", "pull", "control_time"])
	for i in stage.enemies.size():
		stage.enemies[i].body.position = stage.player.position + Vector2(64 + 160 * i, 0)
	var side: Dictionary = stage.enemies[1]
	_step(1)
	_check(is_equal_approx(side.body.position.distance_to(stage.enemies[0].body.position), 16.0),
		"起手直接聚拢原先距离 160 像素的旁靶")
	_step(1)
	_check(is_equal_approx(side.get("freeze_left", 0.0), 0.945 * 0.6), "被拉到水泡旁的敌人继承延控")
	_equip(BUBBLE, ["spread", "pull"], "boss")
	_step(55)
	_check(stage.build_hits == 1 and is_zero_approx(stage.enemies[0].get("freeze_left", 0.0))
		and not stage.rune_fx.any(func(f): return f.event == "spread_bubble"), "首领仍免控")

func _scales() -> void:
	_equip(SCALES, ["kill_chain", "heal_up"])
	stage.hp = stage.max_health()
	_step(60)
	_check(stage.build_hits == 0, "满血时不会主动施放天平")
	stage.hp -= 10.0
	stage.enemies[0].hp = 1.0
	_step(90)
	_check(is_equal_approx(stage.hp, stage.max_health()) and stage.build_hits == 2
		and is_equal_approx(stage.build_damage, 16.6), "首击回满后照常追击下一名敌人")
	_equip(SCALES, ["kill_chain", "heal_up"], "weak")
	stage.hp = stage.max_health() - 10.0
	_step(45)
	_check(is_equal_approx(stage.hp, stage.max_health()), "主击击杀并回满")
	stage.hp -= 20.0
	_step(150)
	_check(stage.build_dummy_kills == 4 and is_equal_approx(stage.hp, stage.max_health() - 20.0),
		"追击延续至上限，中途扣血也不会从追击重复回血")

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
	_bubbles()
	_scales()
	stage.free()
	await process_frame
	OS.remove_logger(log_errors)
	print("RUNE_CONTROL_ORDER checks=%d failures=%d engine_errors=%d" % [checks, failures, log_errors.errors])
	quit(1 if failures + log_errors.errors > 0 else 0)

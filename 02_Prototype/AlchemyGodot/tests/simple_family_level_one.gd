extends SceneTree

const DATA := preload("res://data/skills/skill_data.gd")
const WHIP := preload("res://scripts/skills/simple_family_combat.gd")
const BASES := [
	&"sk_carbon_paper", &"sk_furnace_lens", &"sk_condensing_tube", &"sk_wash_bottle",
	&"sk_flow_baffle", &"sk_crystal_spring", &"sk_rift_wedge", &"sk_tuning_fork",
]
const RECIPES := [
	&"combo_louver_lamp", &"combo_rain_rack", &"combo_sluice_gate", &"combo_tilting_slab", &"combo_soul_record",
]
const OFFSETS := [Vector2(47, 0), Vector2(73, 0), Vector2(73, 18), Vector2(110, -20), Vector2(-108, 12)]
const STEP := 1.0 / 60.0
var stage
var failures := 0
var checks := 0
var capture_dir := ""

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("SIMPLE_FAMILY_FAIL ", message)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--migration-test"):
		printerr("Use --migration-test with an isolated profile.")
		quit(1)
		return
	for arg in args:
		if arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	if not capture_dir.is_empty() and DisplayServer.get_name() == "headless":
		quit(1)
		return
	var scene: Node = load("res://scenes/skill_test_stage.tscn").instantiate()
	var combat: bool = scene.get("combat")
	scene.set_script(load("res://tests/rune_matrix_stage_fixture.gd"))
	scene.set("combat", combat)
	stage = scene
	stage.start_in_legacy_demo = true
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.set_test_dummy_count(5)
	await process_frame
	var window_size := Vector2i(1280, 720)
	if not capture_dir.is_empty():
		root.size = window_size
	for id: StringName in BASES + RECIPES:
		await _exercise(id)
	_moving_examples()
	_star_fire_examples()
	_water_examples()
	stage.queue_free()
	await process_frame
	await process_frame
	print("SIMPLE_FAMILY_LEVEL_ONE bases=%d recipes=%d checks=%d failures=%d" % [BASES.size(), RECIPES.size(), checks, failures])
	quit(1 if failures else 0)

func _exercise(id: StringName) -> void:
	stage.clear_test_skills()
	stage.player.position = stage.TEST_SPAWN
	stage.set_test_dummy_count(5)
	for i in OFFSETS.size():
		var target: Dictionary = stage.enemies[i]
		target.body.position = stage.TEST_SPAWN + OFFSETS[i]
		target.hp = 1000.0
		target.max_hp = 1000.0
	stage.enemies[3].elite = true
	var recipe := DATA.combo_by_id(id)
	var panel = stage._panel
	var controls: Dictionary = panel._skill_toggles if recipe.is_empty() else panel._combo_buttons
	var button: Button = controls.get(id)
	_check(button != null, "%s appears in selector" % id)
	if button == null:
		return
	button.pressed.emit()
	var manager: SkillManager = stage.test_skills()
	for runtime in manager.runtimes:
		_check(runtime.level == 1, "%s starts at level one" % runtime.skill_id)
	# Reserve both base casts so only the independent rain rack can cause damage.
	if id == &"combo_rain_rack":
		for runtime in manager.runtimes:
			runtime.cooldown_left = 5.0
	stage.trace.clear()
	var capture_frame := 15 if id in [&"sk_condensing_tube", &"sk_carbon_paper", &"sk_furnace_lens"] else 10
	for frame in 65:
		stage._physics_process(STEP)
		if not capture_dir.is_empty() and frame == capture_frame:
			await process_frame
			await _capture(id)
	var victims: Array = []
	var shown := false
	for event: Array in stage.trace:
		if event[0] == "damage":
			victims.append(event[1])
		elif StringName(event[0]) == id:
			shown = true
		elif not recipe.is_empty():
			_check(not recipe.parents.has(String(event[0])), "%s should cast alone in this case" % id)
	_check(shown and not victims.is_empty(), "%s casts automatically and deals damage" % id)
	for victim in victims:
		_check(victims.count(victim) == 1, "%s strikes each target once" % id)
	if id == &"combo_soul_record":
		_check(victims.size() == 3 and victims.has(0) and victims.has(1) and victims.has(2), "record strikes the nearest three")
	if id == &"sk_rift_wedge":
		_check(victims.size() == 3 and victims.has(0) and victims.has(1) and victims.has(2),
				"shard star covers the off-axis enemy and stops outside one tile")
	if id == &"sk_furnace_lens":
		_check(victims.has(0) and victims.has(1) and not victims.has(4), "%s has a forward line" % id)
	if not recipe.is_empty():
		_check(float(manager.chain_cooldowns.get(id, 0.0)) > 0.0, "%s uses its own cooldown" % id)
		if id == &"combo_rain_rack":
			for runtime in manager.runtimes:
				_check(manager.fusion_for(runtime).is_empty(), "rain rack keeps both base skills")

func _moving_examples() -> void:
	for id: StringName in [&"combo_tilting_slab"]:
		stage.clear_test_skills()
		if BASES.has(id):
			stage.toggle_test_skill(id)
		else:
			stage.equip_test_combo(id)
		stage.prepare_test_condition(id)
		var first: Dictionary = stage.enemies[0]
		var boss: Dictionary = stage.enemies[1]
		boss.boss = true
		var start: Vector2 = first.body.position
		var boss_start: Vector2 = boss.body.position
		var context: Dictionary = stage.skill_action_context()
		context.combo_damage = func(_id: StringName, entry: Dictionary, amount: float) -> bool:
			entry.hp -= amount
			return true
		for frame in 65:
			stage.test_skills().cast_equipped(STEP, stage.player.position, stage.enemies, _record_damage, context)
		_check(start.distance_to(first.body.position) >= 5.0, "%s displaces a normal dummy" % id)
		_check(boss_start.is_equal_approx(boss.body.position) and boss.hp < boss.max_hp, "%s hits a boss in place" % id)
		boss.boss = false

func _star_fire_examples() -> void:
	stage.crit_chance = 0.0
	stage.test_dummy_count = 5
	_check(stage.configure_quality_test(["sk_carbon_paper"], []), "equip flame jet")
	var manager: SkillManager = stage.test_skills()
	# A lone nearest target to the right competes with four straddling the -PI seam.
	var offsets := [Vector2(30,5),Vector2(-88,26),Vector2(-151,-38),Vector2(-227,33),Vector2(-172,-90)]
	for i in offsets.size():
		stage.enemies[i].body.position = stage.player.position + offsets[i]
		stage.enemies[i].hp = 100.0
	manager.cast_equipped(0.145,stage.player.position,stage.enemies,_record_damage,stage.skill_action_context())
	_check(stage.enemies[0].hp == 100 and stage.enemies[1].hp == 90 and stage.enemies[2].hp == 100,
			"jet chooses the larger group and hits its front before its back")
	manager.cast_equipped(0.42,stage.player.position,stage.enemies,_record_damage,stage.skill_action_context())
	_check(stage.enemies[0].hp == 100 and stage.enemies.slice(1).all(func(e):return e.hp == 90),
			"jet reaches all depths once with the same damage split even on a long frame")

	stage.test_dummy_count = 3
	_check(stage.configure_quality_test(["sk_furnace_lens"], []), "equip molten ray")
	stage.enemies[2].body.position = stage.player.position + Vector2(165,68)
	for i in 2:
		stage.enemies[i].body.position = stage.player.position + Vector2(130+i*90,0)
		stage.enemies[i].hp = 100.0
	manager.cast_equipped(0.15,stage.player.position,stage.enemies,_record_damage,stage.skill_action_context())
	_check(stage.enemies.all(func(e):return e.hp == 100), "rotating seal cannot hit during windup")
	stage.player.position.y += 24
	for enemy in stage.enemies:
		enemy.body.position.y += 24
	manager.cast_equipped(0.1,stage.player.position,stage.enemies,_record_damage,stage.skill_action_context())
	_check(stage.enemies[0].hp == 81 and stage.enemies[1].hp == 81 and stage.enemies[2].hp == 100,
			"seal and beam follow the moving hand until emission without hitting an off-axis enemy")

func _water_examples() -> void:
	stage.test_dummy_count = 3
	for mode: String in ["normal", "boss", "elite", "anchored", "lost", "extended"]:
		var bindings := [{"host":"sk_flow_baffle", "rune":"control_time", "slot":0, "level":1}] if mode == "extended" else []
		_check(stage.configure_quality_test(["sk_flow_baffle"], bindings), "equip bubble " + mode)
		var manager: SkillManager = stage.test_skills()
		var origin: Vector2 = stage.player.position
		# Skip a closer enemy behind an obstacle. No sideways slap or area hit.
		var context := {"clip_segment":func(a: Vector2, b: Vector2) -> Vector2: return a if b.x < a.x else b}
		var offsets := [Vector2(-35,0),Vector2(165,0),Vector2(174,9)]
		for i in 3:
			var target: Dictionary = stage.enemies[i]
			target.hp = 100.0
			target.freeze_left = 0.0
			target.anchored = false
			target.boss = false
			target.elite = false
			target.body.position = origin + offsets[i]
		var enemy: Dictionary = stage.enemies[1]
		var immune := mode in ["boss","elite","anchored"]
		if immune:
			enemy[mode] = true
		manager.cast_equipped(0.1, origin, stage.enemies, _record_damage, context)
		var hold := 0.945 if mode == "extended" else 0.70
		_check(is_equal_approx(enemy.freeze_left, 0.0 if immune else hold) and enemy.hp == 100.0, mode + " bubble hold before impact")
		if mode == "lost":
			enemy.hp = 0.0
		if immune:
			enemy.body.position += Vector2(10, -30)
		# Control duration is independent of the original 0.70 s pop.
		manager.cast_equipped(0.59, origin, stage.enemies, _record_damage, context)
		_check(enemy.hp == (0.0 if mode == "lost" else 100.0), mode + " no early pop")
		manager.cast_equipped(0.02, origin, stage.enemies, _record_damage, context)
		manager.cast_equipped(0.10, origin, stage.enemies, _record_damage, context)
		_check(enemy.hp == (0.0 if mode == "lost" else 84.0) and stage.enemies[0].hp == 100 and stage.enemies[2].hp == 100,
				mode + " bubble strikes only its original captive, once")

	_check(stage.configure_quality_test(["sk_wash_bottle"], []), "equip water whip")
	var whip: SkillManager = stage.test_skills()
	var points := [Vector2(82,0), Vector2(115,80), Vector2(119,-73)]
	for i in 3:
		stage.enemies[i].body.position = stage.player.position + points[i]
		stage.enemies[i].hp = 100.0
	whip.cast_equipped(WHIP.WASH_HIT - 0.01, stage.player.position, stage.enemies, _record_damage, {})
	_check(stage.enemies.all(func(e):return e.hp == 100), "drawing back does not hit")
	stage.enemies[0].body.position += Vector2(12.0, 0.0)
	whip.cast_equipped(0.02, stage.player.position, stage.enemies, _record_damage, {})
	_check(stage.enemies[0].hp == 79 and stage.enemies[1].hp == 100, "whip direct hit and start of sweep")
	var strokes := whip.active.filter(func(effect): return effect.get("id", &"") == WHIP.WASH)
	_check(strokes.size() == 1 and strokes[0].direct == stage.enemies[0].body.position, "whip tip meets the moving victim")
	_check(is_zero_approx(WHIP.wash_phase(0.20, 1.0)), "hold the straight lash briefly before the follow-through")
	whip.cast_equipped(WHIP.WASH_SWING, stage.player.position, stage.enemies, _record_damage, {})
	_check(stage.enemies[0].hp == 79 and stage.enemies[1].hp == 91 and stage.enemies[2].hp == 100, "lash hits swept side once")
	# Two targets on the same ray. The near segment must lead on both legs.
	stage.test_dummy_count = 5
	for side: int in [-1,1]:
		var reverse := [{"host":"sk_wash_bottle","rune":"reversal","slot":0,"level":1}]
		_check(stage.configure_quality_test(["sk_wash_bottle"], reverse), "equip returning water whip")
		whip = stage.test_skills()
		var at: Vector2 = stage.player.position
		var diagonal := Vector2(side*cos(PI/6),0.5)
		var offsets := [Vector2(side*42,0), diagonal*72.0, diagonal*169.0, Vector2(side*108,-55), Vector2(-side*90,0)]
		for i in offsets.size():
			stage.enemies[i].body.position = at + offsets[i]
			stage.enemies[i].hp = 100.0
		var half_swing := WHIP.WASH_SWING * 0.5
		whip.cast_equipped(WHIP.WASH_HIT + half_swing,at,stage.enemies,_record_damage,{})
		_check(stage.enemies[1].hp == 94 and stage.enemies[2].hp == 100, "root leads the downward sweep on either side")
		whip.cast_equipped(half_swing,at,stage.enemies,_record_damage,{})
		_check(stage.enemies[1].hp == 94 and stage.enemies[2].hp == 94, "late tip catches up without a second strike")
		whip.cast_equipped(WHIP.WASH_RETURN - WHIP.WASH_HIT - half_swing,at,stage.enemies,_record_damage,{})
		_check(stage.enemies[1].hp < 94 and stage.enemies[2].hp == 94, "return starts at the hand")
		whip.cast_equipped(half_swing + 0.01,at,stage.enemies,_record_damage,{})
		_check(is_equal_approx(stage.enemies[2].hp,90.4), "tip lands once on return")
		_check(stage.enemies[3].hp == 100 and stage.enemies[4].hp == 100, "upstream and behind stay out of reach")
		stage.enemies[3].body.position = at + Vector2(side*72,0)
		whip.cast_equipped(0.09,at,stage.enemies,_record_damage,{})
		_check(stage.enemies[3].hp == 100, "spent water cannot hit on the fading return")

func _record_damage(entry: Dictionary, amount: float, _slow: float, _factor: float, _color: Color) -> float:
	entry.hp -= amount
	return amount

func _capture(id: StringName) -> void:
	await RenderingServer.frame_post_draw
	var world = stage.hd_view.world_view
	var image: Image = world.get_viewport().get_texture().get_image()
	var center := Vector2i(world.screen_at(stage.TEST_SPAWN + Vector2(70, 0)))
	var crop := Rect2i(center - Vector2i(190, 105), Vector2i(380, 210)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	_check(crop.has_area() and image.get_region(crop).save_png(capture_dir.path_join(String(id) + ".png")) == OK, "capture " + String(id))

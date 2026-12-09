extends SceneTree

const DATA := preload("res://data/skills/skill_data.gd")
const BASES := [
	&"sk_carbon_paper", &"sk_furnace_lens", &"sk_condensing_tube", &"sk_wash_bottle",
	&"sk_flow_baffle", &"sk_crystal_spring", &"sk_rift_wedge", &"sk_effigy_wax", &"sk_tuning_fork",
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
	var capture_frame := 15 if id == &"sk_condensing_tube" else 10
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
	if id == &"sk_effigy_wax":
		_check(victims == [3], "wax strikes the elite in preference to a closer normal")
	if id == &"combo_soul_record":
		_check(victims.size() == 3 and victims.has(0) and victims.has(1) and victims.has(2), "record strikes the nearest three")
	if id == &"sk_furnace_lens" or id == &"sk_rift_wedge":
		_check(victims.has(0) and victims.has(1) and not victims.has(4), "%s has a forward line" % id)
	if not recipe.is_empty():
		_check(float(manager.chain_cooldowns.get(id, 0.0)) > 0.0, "%s uses its own cooldown" % id)
		if id == &"combo_rain_rack":
			for runtime in manager.runtimes:
				_check(manager.fusion_for(runtime).is_empty(), "rain rack keeps both base skills")

func _moving_examples() -> void:
	for id: StringName in [&"sk_flow_baffle", &"combo_tilting_slab"]:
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

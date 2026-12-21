extends SceneTree

const HD_BATTLE := preload("res://scripts/hd_battle_view.gd")
const SKILLS := preload("res://data/skills/skill_data.gd")
const RUNES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const FIELD_ENEMY := preload("res://scripts/field_enemy.gd")
const LEGACY := preload("res://tests/legacy_combo_checkpoint.gd")
const STEP := 1.0 / 60.0
const OUTPUT := "res://.godot/independent_combo_review"

var battle
var world
var skills: SkillManager
var origin: Vector2
var checks := 0
var failures := 0
var capture := false
var matrix_rune := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--migration-test"):
		push_error("Use --migration-test to isolate progress.")
		quit(1)
		return
	capture = args.has("--capture") and DisplayServer.get_name() != "headless"
	if capture:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var scene := load("res://scenes/skill_test_stage.tscn") as PackedScene
	if scene == null:
		quit(1)
		return
	battle = scene.instantiate()
	if battle.get_script() == null:
		battle.free()
		quit(1)
		return
	battle.start_in_legacy_demo = true
	root.add_child(battle)
	battle.set_physics_process(false)
	battle.player.set_physics_process(false)
	if not is_instance_valid(battle.hd_view):
		battle.hd_view = HD_BATTLE.new()
		battle.add_child(battle.hd_view)
		battle.hd_view.attach(battle)
	world = battle.hd_view.world_view
	skills = battle.test_skills()
	origin = battle.player.position
	await physics_frame
	var runes := ["initial", "split"] if capture else ["initial"] + RUNES.ids()
	for rune: String in runes:
		matrix_rune = rune
		var split := rune == "split"
		await _furnace(split)
		await _coat(split)
		await _mirror(split)
		await _rewind(split)
		await _wall(split)
		await _cleanser(split)
		await _gate(split)
		await _counter(split)
		await _dew(split)
		_bolt_targets(rune)
	matrix_rune = ""
	_rune_contacts()
	_quality_combo_adaptations()
	_rune_terrain()
	_clear_during_counter()
	battle.clear_combat_effects()
	_expect(world.combo_effects._fx._live.is_empty() and world.combo_effects._fx._clips.is_empty(),
		"Battle effect cleanup removes persistent state and short clips")
	battle.queue_free()
	await process_frame
	await _actual_kill()
	for rune in RUNES.ids():
		await _carry_rune_to_boss(rune)
	await _terminal_boss_volley(true)
	await _terminal_boss_volley(false)
	# The final 170 ms hurt sound and the mixer run in real time, even when
	# fixed simulation steps advance much faster than the audio device.
	var drain_until := Time.get_ticks_msec() + 320
	while Time.get_ticks_msec() < drain_until:
		await process_frame
	print("INDEPENDENT_COMBO_SCENE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))


func _equip(id: StringName, split: bool) -> void:
	battle.player.position = origin
	battle.player.direction = Vector2.RIGHT
	battle.player.dodge = 0.0
	battle.player.forced_motion = false
	if battle.player.hurt_time > 0.0:
		battle.player.art.modulate = battle.player._hurt_base_modulate
		battle.player.hurt_time = 0.0
		battle.player.hurt_expression_time = 0.0
		battle.player.update_pose(battle.player.pose, 0.0)
	_set_motion(origin, origin)
	battle.hp = battle.MAX_HP - 30.0
	battle.hurt_cooldown = 0.0
	battle.set_test_dummy_count(3)
	battle.set_test_split(split)
	if matrix_rune != "":
		battle.set_test_rune(matrix_rune)
	if capture:
		battle._panel._tabs.current_tab = 1
		battle._panel._equip_combo(id)
	else:
		battle.equip_test_combo(id)
	_hold_parents()
	_expect(skills.unlocked_chains().size() == 1 and skills.combo_rules.ready(id),
		"The two equipped parents unlock %s while both are cooling down" % id)


func _rune_contacts() -> void:
	_equip(&"combo_thunder_coat", false)
	battle.set_test_rune("bounce")
	var targets: Array = battle.enemies
	for index in targets.size():
		targets[index].body.position = origin + Vector2(70 + index * 48, 0)
		targets[index].body._flash_left = 0.0
	var guard = battle.independent_guard
	var ctx: Dictionary = battle.skill_action_context()
	guard.counter(origin, targets[0].body, targets, 24, ctx)
	_expect(targets[0].body._flash_left > 0 and targets[1].body._flash_left == 0 and
		guard._arc.get("pos") == targets[0].body.position, "Coat launches its bounce from the first impact")
	guard._advance_arc(0.05, targets, ctx)
	var live := _visual_states(&"combo_thunder_coat", world.combo_effects._fx._live.values())
	_expect(targets[1].body._flash_left == 0 and live.any(func(fx: Dictionary) -> bool:
		return fx.phase == "arc_projectile" and fx.target.x > targets[0].body.position.x and fx.target.x < targets[1].body.position.x),
		"The electric projectile is visibly in flight before its second hit")
	guard._advance_arc(0.2, targets, ctx)
	_expect(targets[0].body._flash_left > 0 and targets[1].body._flash_left > 0 and targets[2].body._flash_left == 0,
		"Coat bounces to exactly one other training dummy")
	guard.counter(origin, targets[0].body, [targets[0]], 24, ctx)
	_expect(guard._arc.is_empty(), "A lone enemy triggers no secondary projectile")
	guard.counter(origin, targets[0].body, targets, 24, ctx)
	targets[1].body._flash_left = 0
	var obstructed := ctx.duplicate()
	obstructed.clip_segment = func(from: Vector2, to: Vector2) -> Vector2: return from.lerp(to, 0.5)
	guard._advance_arc(0.2, targets, obstructed)
	_expect(guard._arc.is_empty() and targets[1].body._flash_left == 0, "A wall interrupts the coat's flying arc")
	guard.counter(origin, targets[0].body, targets, 24, ctx)
	guard._advance_arc(0.2, [targets[0], targets[2]], ctx)
	_expect(guard._arc.is_empty() and targets[2].body._flash_left == 0, "A vanished bounce target cancels its projectile")
	var rear_position: Vector2 = targets[1].body.position
	targets[1].body.position = targets[0].body.position + Vector2(2, 0)
	guard.counter(origin, targets[0].body, targets, 24, ctx)
	guard._advance_arc(0.12, targets, ctx)
	_expect(not guard._arc.is_empty() and targets[1].body._flash_left == 0, "Even a two-pixel arc has visible flight time")
	guard._advance_arc(0.03, targets, ctx)
	_expect(guard._arc.is_empty() and targets[1].body._flash_left > 0, "The close arc strikes after 0.14 seconds")
	targets[1].body.position = rear_position

	battle.set_test_rune("pierce")
	for entry: Dictionary in targets:
		entry.body._flash_left = 0.0
	battle.launch_basic_projectile(targets[0])
	var bolt: Dictionary = battle.basic_projectiles[0]
	for frame in 15:
		battle.advance_basic_projectiles(STEP)
	_expect(not bolt.finished and bolt.pos.x > targets[1].body.position.x and targets[1].body._flash_left > 0,
		"Piercing bolt stays visible and moves beyond the rear impact")
	for frame in 25:
		battle.advance_basic_projectiles(STEP)
	_expect(targets[0].body._flash_left > 0 and targets[1].body._flash_left > 0 and targets[2].body._flash_left == 0,
		"Basic bolt continues into one aligned training dummy")
	_expect(bolt.finished and is_equal_approx(bolt.pos.x, targets[0].body.position.x + 144),
		"Piercing bolt finishes at the end of its onward range")
	var original_bounds: Rect2 = battle.player.movement_bounds
	battle.player.movement_bounds = Rect2(origin - Vector2(40, 40), Vector2(140, 80))
	for entry: Dictionary in targets:
		entry.body._flash_left = 0.0
	battle.launch_basic_projectile(targets[0])
	bolt = battle.basic_projectiles[0]
	for frame in 30:
		battle.advance_basic_projectiles(STEP)
	_expect(bolt.finished and is_equal_approx(bolt.pos.x, origin.x + 100) and targets[1].body._flash_left == 0,
		"A map boundary stops the onward bolt before a back-line target")
	battle.player.movement_bounds = original_bounds
	battle.set_test_rune("initial")
	for entry: Dictionary in targets:
		entry.body._flash_left = 0.0
	battle.independent_guard._return = {"pos":origin,"direction":Vector2.RIGHT,"left":448.0,"damage":24.0}
	battle.independent_guard._advance_return(0.5, targets, battle.skill_action_context())
	_expect(targets[0].body._flash_left > 0 and targets[1].body._flash_left > 0 and targets[2].body._flash_left == 0,
		"The returning wave can traverse two different targets in a single frame")
	var wave := _visual_states(&"combo_tide_mirror", world.combo_effects._fx._live.values())
	_expect(wave.any(func(fx: Dictionary) -> bool: return fx.phase == "return" and fx.target.x > targets[2].body.position.x),
		"The reflected wave continues visibly beyond both hits")
	guard._advance_return(0.5, targets, ctx)
	_expect(guard._return.is_empty(), "The reflected wave expires at maximum range")
	guard._return = {"pos":origin,"direction":Vector2.RIGHT,"left":448.0,"damage":24.0}
	for entry: Dictionary in targets:
		entry.body._flash_left = 0.0
	guard._advance_return(0.5, targets, obstructed)
	_expect(guard._return.is_empty() and targets[0].body._flash_left == 0, "A wall stops a penetrating reflected wave")


func _bolt_targets(rune: String) -> void:
	battle.clear_combat_effects()
	battle.set_test_dummy_count(3)
	battle.set_test_rune(rune)
	for i in 3:
		battle.enemies[i].body.position = battle.player.position + Vector2(35.0 + i * 42.0, 0)
	battle.launch_basic_projectile(battle.enemies[0])
	for frame in 30:
		battle.advance_basic_projectiles(STEP)
	_expect(battle.enemies[0].body._flash_left > 0.0 and
		(battle.enemies[1].body._flash_left > 0.0) == (rune == "pierce") and
		battle.enemies[2].body._flash_left <= 0.0, "Basic attack target count matches " + rune)


func _quality_combo_adaptations() -> void:
	const CATALOG := preload("res://scripts/alchemy/workshop_catalog.gd")
	for grade_index in CATALOG.GRADES.size():
		var grade: String = CATALOG.GRADES[grade_index]
		_equip(&"combo_thunder_coat", false)
		battle.set_test_rune(CATALOG.item_key("bounce", false, 0, "", false, grade))
		battle.set_test_dummy_count(5)
		var targets: Array = battle.enemies
		for index in targets.size():
			targets[index].body.position = origin + Vector2(70 + index * 48, 0)
		var guard = battle.independent_guard
		var context: Dictionary = battle.skill_action_context()
		guard.counter(origin, targets[0].body, targets, 24, context)
		for hop in grade_index + 1:
			guard._advance_arc(.2, targets, context)
		var reacted := targets.filter(func(target: Dictionary) -> bool: return target.body._flash_left > 0.0)
		_expect(reacted.size() == grade_index + 2 and guard._arc.is_empty(), "Coat honors the %s bounce cap" % grade)

		_equip(&"combo_crystal_gate", false)
		battle.set_test_rune(CATALOG.item_key("split", false, 0, "", false, grade))
		for index in 30:
			var at := origin + Vector2.RIGHT * float(index + 1) * 3.1
			_set_motion(at - Vector2.RIGHT * 3.1, at)
			_advance(1)
		var gate: Dictionary = battle.skill_mobility.independent._gate
		_expect(not gate.is_empty() and not gate.returning and not gate.has("exits"), "Split grades leave the normal single gate intact")

		_equip(&"combo_crystal_wall", false)
		battle.set_test_rune(CATALOG.item_key("split", false, 0, "", false, grade))
		battle.prepare_test_condition(&"combo_crystal_wall")
		_hold_parents()
		_advance(20)
		var walls := _visual_states(&"combo_crystal_wall", world.combo_effects._fx._live.values())
		_expect(walls.size() == grade_index + 2, "Crystal Wall offers the %s branch count" % grade)

func _rune_terrain() -> void:
	_equip(&"combo_crystal_wall", true)
	battle.set_test_dummy_count(5)
	var positions := [Vector2(140,-12),Vector2(145,0),Vector2(145,12),Vector2(-140,-10),Vector2(-140,10)]
	for i in 5:
		battle.enemies[i].body.position = origin + positions[i]
	var field = battle.independent_field
	var ctx: Dictionary = battle.skill_action_context()
	field.tick(0.01, origin, battle.enemies, ctx)
	field.tick(0.25, origin, battle.enemies, ctx)
	var segments: Array = field._wall_segments()
	_expect(segments.size() == 2, "Two groups on opposite sides create two short walls")
	for segment: Dictionary in segments:
		var probe: Dictionary = battle.enemies[0].duplicate()
		probe.anchored = false
		var before: Vector2 = segment.center + segment.normal * 30
		var after: Vector2 = segment.center - segment.normal * 30
		_expect(field.stop_enemy_motion(probe, before, after) != after and float(segment.half_length) <= 0.6 * SKILLS.UNIT,
			"Each half-wall blocks its actual segment")
	_equip(&"combo_rewind_anchor", false)
	battle.set_test_rune("echo")
	var mover: Dictionary = battle.enemies[0]
	var struck: Dictionary = battle.enemies[1]
	mover.anchored = false
	mover.body.position = origin
	struck.body.position = origin + Vector2(50,0)
	field._rewind = {"id":999, "age":0.68, "sites":[{"entry":mover, "point":origin+Vector2(100,0)}]}
	field._tick_rewind(0.23, origin, battle.enemies, battle.skill_action_context())
	_expect(skills.echo.get("target", {}) == mover and skills.echo.get("source", &"") == &"combo_rewind_anchor",
		"Only a target that actually moved receives the anchor's echo mark")
	_equip(&"combo_furnace", false)
	battle.set_test_rune("echo")
	_hold_parents()
	_advance(70)
	_set_motion(origin + Vector2(71,0), origin + Vector2(78,0))
	_advance(16)
	_expect(skills.echo.get("source", &"") == &"combo_furnace", "Furnace's expanding wave marks one survivor")
	if not skills.echo.is_empty():
		var before := float(skills.chain_cooldowns.get(&"combo_furnace",0))
		skills.echo_hit(&"sk_soul_needle", skills.echo.target)
		_expect(is_equal_approx(before - float(skills.chain_cooldowns[&"combo_furnace"]), 1.0),
			"Another direct skill hit refunds the marked combo cooldown once")
	_equip(&"combo_opening_counter", false)
	battle.set_test_rune("echo")
	battle.enemies[0].body.position = origin + Vector2(50, 0)
	battle.prepare_test_condition(&"combo_opening_counter")
	_hold_parents()
	_advance(20)
	_expect(skills.echo.get("source", &"") == &"combo_opening_counter",
		"A successful counter stomp leaves one echo mark")


func _clear_during_counter() -> void:
	_equip(&"combo_thunder_coat", false)
	battle.set_test_rune("bounce")
	var landed: Array[Dictionary] = []
	var context: Dictionary = battle.skill_action_context()
	context.combo_damage = func(_id: StringName, entry: Dictionary, _amount: float) -> bool:
		landed.append(entry)
		battle.clear_combat_effects()
		return true
	battle.independent_guard.counter(origin, battle.enemies[0].body, battle.enemies, 24.0, context)
	_expect(landed.size() == 1, "Teardown during the counter cancels its pending bounce")


func _hold_parents() -> void:
	for runtime in skills.runtimes:
		runtime.cooldown_left = 100.0


func _set_motion(from: Vector2, at: Vector2) -> void:
	battle.player.position = at
	battle.player.ordinary_from = from
	battle.player.ordinary_to = at
	battle.player.ordinary_motion = not from.is_equal_approx(at)
	battle.player.walked_this_frame = battle.player.ordinary_motion
	battle.player.walk_from = from


func _advance(frames: int) -> void:
	for _frame in frames:
		battle._physics_process(STEP)
		_set_motion(battle.player.position, battle.player.position)


func _visual_states(id: StringName, from: Array) -> Array:
	return from.filter(func(state: Dictionary) -> bool: return state.skill_id == id)


func _furnace(split: bool) -> void:
	const ID := &"combo_furnace"
	_equip(ID, split)
	_advance(70)
	_expect(_visual_states(ID, world.combo_effects._fx._live.values()).size() == 1, "Nearby dummies raise one furnace")
	_set_motion(origin + Vector2(71.0, 0.0), origin + Vector2(78.0, 0.0))
	_advance(14)
	_expect(not skills.combo_rules.ready(ID), "Actual walking out of the furnace releases its independent attack")
	_expect(world.combo_effects._fx._clips.any(
		func(clip: Dictionary) -> bool: return clip.skill_id == ID and clip.event == "combo_hit"),
		"Directed fire hits a dummy and reaches the HD renderer")
	await _capture("furnace", split)


func _coat(split: bool) -> void:
	const ID := &"combo_thunder_coat"
	_equip(ID, split)
	_advance(1)
	battle.player.dodge = 0.15
	_expect(not battle.hurt(20.0) and skills.combo_rules.ready(ID), "An avoided hit preserves the coat")
	battle.player.dodge = 0.0
	_expect(battle.hurt(20.0, Vector2.ZERO, battle.enemies[0].body), "A real enemy hit resolves")
	_expect(is_equal_approx(battle.hp, battle.MAX_HP - 43.2) and not skills.combo_rules.ready(ID),
		"The coat mitigates 6.8 out of 20 once")
	_expect(_visual_states(ID, world.combo_effects._fx._clips).size() == 2,
		"Absorption and counter launch each emit one visual")
	await _capture("coat", split)


func _mirror(split: bool) -> void:
	const ID := &"combo_tide_mirror"
	_equip(ID, split)
	var source: Node2D = battle.enemies[0].body
	battle.fire_web(battle.actors.to_global(origin + Vector2(154.0, 0.0)), Vector2.LEFT, 1, 1.0, source)
	for _frame in 35:
		_advance(1)
		if not _visual_states(ID, world.combo_effects._fx._live.values()).is_empty():
			break
	var active := _visual_states(ID, world.combo_effects._fx._live.values())
	_expect(active.size() == 1 and active[0].phase == "mirror" and skills.combo_rules.ready(ID),
		"Tide Mirror shows the fixed interception plane before spending cooldown")
	await _capture("mirror_ready", split)
	for _frame in 24:
		_advance(1)
		if not skills.combo_rules.ready(ID):
			break
	_advance(2)
	active = _visual_states(ID, world.combo_effects._fx._live.values())
	_expect(active.size() == 1 and active[0].phase == "return"
		and is_equal_approx(float(active[0].width), 0.44 * SKILLS.UNIT), "Reflected wave uses the actual width")
	await _capture("mirror", split)
	_advance(13)
	_expect(battle.web_shots.is_empty() and is_equal_approx(battle.hp, battle.MAX_HP - 30.0),
		"Mirror intercepts the actual enemy bullet before hurt")
	_expect(not skills.combo_rules.ready(ID), "Intercept, not creating the mirror, spends cooldown")
	var clips := _visual_states(ID, world.combo_effects._fx._clips)
	_expect(clips.filter(func(clip: Dictionary) -> bool: return clip.event == "combo_hit").size() == 1,
		"Only the reflected projectile hits a dummy")


func _wall(split: bool) -> void:
	const ID := &"combo_crystal_wall"
	_equip(ID, split)
	_advance(20)
	_expect(not skills.combo_rules.ready(ID), "Three dummies can preview the independent wall")
	_expect(_visual_states(ID, world.combo_effects._fx._live.values()).size() == 1, "One blocking wall reaches the renderer")
	await _capture("crystal_wall", split)

func _rewind(split: bool) -> void:
	const ID := &"combo_rewind_anchor"
	_equip(ID, split)
	battle.prepare_test_condition(ID)
	var dummy_pos: Vector2 = battle.enemies[0].body.position
	_hold_parents()
	_expect(battle._test_pursuers.size() == 2, "Test condition brings two temporary pursuers")
	if battle._test_pursuers.is_empty():
		return
	var first: Dictionary = battle._test_pursuers[0]
	for _frame in 65:
		_advance(1)
		var states := _visual_states(ID, world.combo_effects._fx._live.values())
		if states.any(func(state: Dictionary) -> bool: return state.phase == "rewind"):
			break
	var active := _visual_states(ID, world.combo_effects._fx._live.values())
	_expect(not skills.combo_rules.ready(ID) and active.size() == 1, "Two approaching targets activate one shared rewind")
	var before: Vector2 = first.body.position
	await _capture("rewind", split)
	_advance(17)
	_expect(first.body.position.x > before.x + 25.0 and battle.enemies[0].body.position == dummy_pos,
		"The pursuer returns toward its old position and the wooden dummy stays put")
	_expect(is_equal_approx(first.hp, 100.0), "Rewind preserves pursuer health")


func _cleanser(split: bool) -> void:
	const ID := &"combo_cleanser"
	_equip(ID, split)
	await physics_frame
	Input.action_press(&"move_right")
	Input.action_press(&"dodge")
	await physics_frame
	battle.player._physics_process(STEP)
	Input.action_release(&"dodge")
	Input.action_release(&"move_right")
	for _frame in 11:
		battle.player._physics_process(STEP)
		_advance(1)
	var landing: Vector2 = battle.player.position
	var cooldown := float(skills.chain_cooldowns.get(ID, 0.0))
	var states := _visual_states(ID, world.combo_effects._fx._live.values())
	var pools := states.filter(func(state: Dictionary) -> bool: return state.phase == "pool")
	_expect(cooldown > 9.8 and battle.spore_patches.is_empty() and landing.distance_to(origin) > 60.0,
		"Native Space dodge in the training scene activates with ordinary enemies and no hazard")
	_expect(pools.size() == 1 and pools[0].target.is_equal_approx(landing)
		and is_equal_approx(pools[0].radius, 1.45 * SKILLS.UNIT),
		"Only one pool is rendered at the real landing even with Split Alchemy")
	_expect(is_equal_approx(battle.player.walk_speed_scale, 1.30),
		"The production mobility controller grants 30 percent walking speed")
	if capture:
		await create_timer(0.15).timeout
	await _capture("cleanser", split)
	_advance(65)
	_expect(is_equal_approx(battle.player.walk_speed_scale, 1.30), "Standing on the pool keeps the mobility bonus")
	_set_motion(landing, landing + Vector2.DOWN * 110.0)
	_advance(37)
	_expect(is_equal_approx(battle.player.walk_speed_scale, 1.0), "Exiting the pool ends the speed bonus after its grace period")
	battle.player.position = origin
	battle.reset_test_cooldowns()
	_hold_parents()
	var center := origin + Vector2(104.0, 0.0)
	battle.fire_web(battle.actors.to_global(center), Vector2.ZERO, 5)
	_advance(22)
	var movement = battle.skill_mobility.independent
	var hazard := int(battle.spore_patches[0].id)
	movement.begin_ordinary_dodge(center - Vector2(35.0, 0.0))
	movement.observe_dodge_motion(center - Vector2(35.0, 0.0), center + Vector2(38.0, 0.0), false)
	movement.finish_ordinary_dodge(center + Vector2(38.0, 0.0))
	_expect(not skills.combo_rules.ready(ID) and movement.hazard_safe(hazard, center),
		"Ordinary dodge carves an authoritative source-specific gap from the real spore zone")
	_set_motion(center, center)
	_advance(45)
	_expect(is_equal_approx(battle.hp, battle.MAX_HP - 30.0), "Standing in that gap prevents the actual hazard hit")
	await _capture("cleanser_spores", split)

func _gate(split: bool) -> void:
	const ID := &"combo_crystal_gate"
	_equip(ID, split)
	for index in 30:
		var at := origin + Vector2.RIGHT * float(index + 1) * 3.1
		_set_motion(at - Vector2.RIGHT * 3.1, at)
		_advance(1)
	var active := _visual_states(ID, world.combo_effects._fx._live.values())
	_expect(skills.combo_rules.ready(ID) and active.size() == 1, "All gates open with one validated destination")
	await _capture("gate", split)
	var movement = battle.skill_mobility.independent
	var gate: Dictionary = movement._gate
	if not gate.is_empty():
		var result: Variant = battle.player.resolve_gate_dodge.call(gate.entry)
		_expect(result is Vector2 and not skills.combo_rules.ready(ID), "The player dodge resolver accepts the validated gate")
		if matrix_rune == "reversal":
			var cooldown: float = skills.chain_cooldowns[ID]
			_expect(movement._gate.returning and movement._gate.entry == result, "Return gate opens at the player's destination")
			_expect(battle.player.resolve_gate_dodge.call(result) == gate.entry and skills.chain_cooldowns[ID] == cooldown,
				"Returning to the entrance does not charge the combo twice")
		_expect(movement._gate.is_empty(), "No further return trip is available")

func _counter(split: bool) -> void:
	const ID := &"combo_opening_counter"
	_equip(ID, split)
	battle.prepare_test_condition(ID)
	_hold_parents()
	_advance(1)
	var active := _visual_states(ID, world.combo_effects._fx._live.values())
	_expect(skills.combo_rules.ready(ID) and active.size() == 1
		and active[0].target == origin and is_equal_approx(float(active[0].radius), 1.35 * SKILLS.UNIT),
		"A close enemy windup offers one stomp circle centered on the player")
	if active.size() != 1:
		return
	var at := origin + Vector2(42.0, 0.0)
	battle.enemies[1].body.position = at + Vector2(52.0, 0.0)
	_set_motion(origin, at)
	_advance(1)
	active = _visual_states(ID, world.combo_effects._fx._live.values())
	_expect(active.size() == 1 and active[0].target == at, "The stomp preview follows the player")
	await _capture("counter_ready", split)
	_advance(16)
	_expect(not skills.combo_rules.ready(ID), "The timed stomp spends cooldown if it hits")
	var clips := _visual_states(ID, world.combo_effects._fx._clips)
	_expect(clips.filter(func(clip: Dictionary) -> bool: return clip.event == "combo_launch").size() == 1
		and clips.filter(func(clip: Dictionary) -> bool: return clip.event == "combo_hit").size() == 2,
		"The stomp plays once and hits both targets inside the circle")
	await _capture("counter", split)

func _dew(split: bool) -> void:
	const ID := &"combo_dew_pickup"
	_equip(ID, split)
	battle.prepare_test_condition(ID)
	_hold_parents()
	var active := _visual_states(ID, world.combo_effects._fx._live.values())
	_expect(not skills.combo_rules.ready(ID) and active.size() == 1, "The test death event creates one dew drop")
	if active.size() != 1:
		return
	await _capture("dew", split)
	_set_motion(origin, active[0].target)
	_advance(1)
	_expect(is_equal_approx(float(battle.hp), battle.MAX_HP - 20.0), "Actual pickup adds exactly 10 life under either ability")


func _actual_kill() -> void:
	const ID := &"combo_dew_pickup"
	var scene := load("res://scenes/battle.tscn") as PackedScene
	if scene == null:
		_expect(false, "The production battle scene loads for the kill check")
		return
	var field = scene.instantiate()
	field.field_seed = 22147
	field.incoming_run = LEGACY.create("independent_combo_kill")
	root.add_child(field)
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	await physics_frame
	if not field.enemies.is_empty():
		var manager: SkillManager = field.alchemy_system.skills
		for parent: String in SKILLS.combo_by_id(ID).parents:
			manager.add_skill(StringName(parent))
		field.hp = 50.0
		var victim: Dictionary = field.enemies[0]
		victim.body.position = field.player.position + Vector2(35.0, 0.0)
		field.damage_enemy(victim, 5000.0)
		_expect(not manager.combo_rules.ready(ID), "The production death path drops the dew collectible")
		var dew: Dictionary = field.independent_field._dew
		if not dew.is_empty():
			var from: Vector2 = field.player.position
			var pickup: Vector2 = dew.point
			var context: Dictionary = field.skill_action_context()
			context.move_from = from
			context.ordinary_motion = true
			field.independent_field.tick(STEP, pickup, field.enemies, context)
		_expect(is_equal_approx(field.hp, 60.0), "Crossing that drop heals ten points through production heal_player")
	else:
		_expect(false, "Production battle provides a killable target")
	_check_production_cleanser(field)
	field.queue_free()
	await process_frame


func _carry_rune_to_boss(rune: String) -> void:
	var field = load("res://scenes/battle.tscn").instantiate()
	field.field_seed = 22147
	field.incoming_run = LEGACY.create("independent_combo_" + rune)
	root.add_child(field)
	field.set_physics_process(false)
	var manager: SkillManager = field.alchemy_system.skills
	field.workshop_combat.equip(rune)
	field.workshop_combat.update_modifiers(manager)
	for parent: String in SKILLS.combo_by_id(&"combo_thunder_coat").parents:
		manager.add_skill(parent)
	manager.chain_cooldowns[&"combo_thunder_coat"] = 5.0
	field.launch_basic_projectile(field.enemies[0])
	var bolt: Dictionary = field.basic_projectiles[0]
	var handoff: Dictionary = field.capture_run()
	var next = field.prepare_stage(&"greyford_01_boss", handoff)
	if next == null:
		_expect(false, "Boss preparation succeeds for " + rune)
		field.queue_free()
		await process_frame
		return
	field.publish_stage(next)
	var next_manager: SkillManager = next.alchemy_system.skills
	_expect(bolt.finished and next.basic_projectiles.is_empty() and next_manager.echo.is_empty(),
		"Boss handoff clears transient effects for " + rune)
	_expect(next_manager.ability_id == StringName(rune) and next.workshop_combat.item_key == rune
		and next_manager.unlocked_chains().size() == 1
		and is_equal_approx(float(next_manager.chain_cooldowns.get(&"combo_thunder_coat",0)), 5.0),
		"Boss handoff retains equipped rune and independent cooldown for " + rune)
	next.queue_free()
	await process_frame


func _terminal_boss_volley(counter_kill: bool) -> void:
	var field = load("res://scenes/levels/trade_road_02_boss.tscn").instantiate()
	field.incoming_run = LEGACY.create("independent_boss_" + str(counter_kill))
	root.add_child(field)
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	await physics_frame
	var boss = field.boss
	var player_at: Vector2 = field.player.position
	boss.preparation = 0.0
	boss.body.position = player_at + Vector2(70, 0)
	boss.entry.hp = 1.0
	var manager: SkillManager = field.alchemy_system.skills
	if counter_kill:
		for parent: String in SKILLS.combo_by_id(&"combo_thunder_coat").parents:
			manager.add_skill(parent)
		manager.ability_id = &"bounce"
	else:
		field.hp = 1.0
	for i in 3:
		boss.shots.append({"fade":-1.0, "point":player_at-Vector2(2,0), "direction":Vector2.RIGHT, "life":1.0, "wave":i})
	boss.advance(STEP, field.player, field.hurt.bind(boss.body), field.burst)
	_expect(boss.shots.is_empty(), "Terminal contact retires the entire in-flight boss volley")
	_expect(boss.dying if counter_kill else field.ended, "Coat counter or player death completes during boss volley")
	field.queue_free()
	await process_frame


func _check_production_cleanser(field) -> void:
	const ID := &"combo_cleanser"
	var manager: SkillManager = field.alchemy_system.skills
	for parent: String in SKILLS.combo_by_id(ID).parents:
		manager.add_skill(StringName(parent))
	for runtime in manager.runtimes:
		runtime.cooldown_left = 100.0
	var previous_count: int = field.enemies.size()
	field.spawn_enemy(FIELD_ENEMY.Kind.SLIME)
	if field.enemies.size() <= previous_count:
		_expect(false, "Production battle provides a chasing slime for the speed comparison")
		return
	var foe: Dictionary = field.enemies[-1]
	var slime: FIELD_ENEMY = foe.body
	var landing: Vector2 = field.player.position
	var foe_at := landing + Vector2.RIGHT * 72.0
	var start := landing - Vector2.RIGHT * 80.0
	field.player.position = start - Vector2.RIGHT * 30.0
	slime.position = foe_at
	field._physics_process(STEP)
	var normal_speed := slime.velocity.length()
	slime.position = foe_at
	var movement = field.skill_mobility.independent
	movement.begin_ordinary_dodge(start)
	movement.observe_dodge_motion(start, landing, false)
	movement.finish_ordinary_dodge(landing)
	field._physics_process(STEP)
	var pool_speed := slime.velocity.length()
	_expect(normal_speed > 1.0 and absf(pool_speed - normal_speed * 0.62) < 0.15,
		"A production slime chases at 62 percent speed inside the pool (normal %.3f, pool %.3f)" % [normal_speed, pool_speed])
	foe.slow_left = 1.0
	foe.slow_factor = 0.45
	slime.position = foe_at
	field._physics_process(STEP)
	var stacked_speed := slime.velocity.length()
	_expect(normal_speed > 1.0 and absf(stacked_speed - normal_speed * 0.45) < 0.15,
		"The pool respects stronger active slows in production (normal %.3f, stacked %.3f)" % [normal_speed, stacked_speed])


func _capture(name: String, split: bool) -> void:
	if not capture:
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var path := "%s/%s_%s.png" % [OUTPUT, name, "split" if split else "base"]
	_expect(frame.save_png(path) == OK, "Captured " + path)


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("%s [%s]" % [label, matrix_rune])

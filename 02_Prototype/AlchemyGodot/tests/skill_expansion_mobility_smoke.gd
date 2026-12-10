extends SceneTree

const ABILITIES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const EXPANSION_FX := preload("res://scripts/skill_expansion_fx.gd")

var _battle
var _player
var _manager: SkillManager
var _checks := 0
var _failures := 0
var _fx: Array[Dictionary] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		printerr("Skill mobility smoke requires --migration-test for an isolated save.")
		quit(1)
		return
	var scene := load("res://scenes/battle.tscn") as PackedScene
	if scene == null:
		printerr("Skill mobility smoke could not load the battle scene.")
		quit(1)
		return
	_battle = scene.instantiate()
	if _battle == null or _battle.get_script() == null:
		printerr("Skill mobility smoke could not instantiate the battle script.")
		if _battle != null:
			_battle.free()
		quit(1)
		return
	_battle.enemy_config = null
	_battle.field_seed = 20261127
	root.add_child(_battle)
	# These assertions document the former dodge distances, cooldowns and global split.
	# Restore a pre-quality checkpoint through the production scene, including its ledger.
	var old: Dictionary = _battle.capture_run()
	old.erase("quality_battle")
	old.skills = []
	old.items = []
	_battle.free()
	_battle = scene.instantiate()
	_battle.enemy_config = null
	_battle.field_seed = 20261127
	_battle.incoming_run = old
	root.add_child(_battle)
	_check(_battle.startup_complete and _battle.quality_battle == null,"unversioned checkpoint restores independent legacy mobility")
	_battle.set_physics_process(false)
	_player = _battle.player
	_player.set_physics_process(false)
	_player.locked = false
	_player.collision_mask = 0
	_player.position = Vector2(600.0, 400.0)
	_manager = _battle.alchemy_system.skills
	_battle.skill_mobility.setup(_manager, _player, _capture_fx)
	for id in [&"sk_feather_draught", &"sk_wind_boots", &"sk_return_wind_powder", &"sk_dew_tonic"]:
		_check(_manager.add_skill(id), "equip %s through the normal manager" % id)
	if _failures == 0:
		await _test_dodges()
		await _test_movement()
		_test_healing()
	_battle.queue_free()
	await process_frame
	# The mixer releases the last hurt sound on its own thread after scene teardown.
	await create_timer(0.25, true, false, true).timeout
	print("SKILL_MOBILITY_SMOKE checks=%d failures=%d" % [_checks, _failures])
	quit(1 if _failures else 0)

func _capture_fx(info: Dictionary) -> void:
	_fx.append(info)
	_battle.play_skill_fx(info)

func _test_dodges() -> void:
	var boots := _manager.runtime_for(&"sk_wind_boots")
	var return_wind := _manager.runtime_for(&"sk_return_wind_powder")
	await _press_dodge("move_right")
	_check(_player.dodge > 0.0 and is_equal_approx(_player.velocity.x, 637.0), "boots boost the normal dodge speed by 30%")
	_check(boots.cooldown_left > 0.0 and return_wind.ready(), "first dodge spends boots and leaves return wind ready")
	await _finish_current_dodge()
	await _press_dodge("move_up")
	_check(_player.dodge > 0.0 and is_equal_approx(_player.velocity.y, -490.0), "second press reorients the actual dodge without applying boots")
	_check(is_equal_approx(_player.cooldown, 0.8) and return_wind.cooldown_left > 0.0, "second dodge spends return wind and restarts the normal cooldown")
	await _finish_current_dodge()
	await _press_dodge("move_left")
	_check(_player.dodge == 0.0, "bonus dodge cannot open a third dodge during native cooldown")
	return_wind.cooldown_left = 0.0
	_player.cooldown = 0.0
	await _press_dodge("move_right")
	await _finish_current_dodge()
	_battle.skill_mobility.tick(0.36, _player.position, [], _battle.skill_action_context())
	await _press_dodge("move_up")
	_check(_player.dodge == 0.0 and return_wind.ready(), "expired return window leaves the skill ready and grants no second dodge")

	_manager.ability_id = ABILITIES.ABILITY_SPLIT
	return_wind.cooldown_left = 0.0
	boots.cooldown_left = 0.0
	_player.cooldown = 0.0
	await _press_dodge("move_right")
	_check(is_equal_approx(_player.velocity.x, 637.0), "split leaves boots unchanged")
	await _finish_current_dodge()
	_battle.skill_mobility.tick(0.36, _player.position, [], _battle.skill_action_context())
	await _press_dodge("move_up")
	_check(_player.dodge == 0.0, "split leaves the return window unchanged")
	await _finish_current_dodge()

func _finish_current_dodge() -> void:
	await physics_frame
	_player._physics_process(0.19)

func _press_dodge(action: StringName) -> void:
	await physics_frame
	Input.action_press(action)
	Input.action_press(&"dodge")
	await physics_frame
	_player._physics_process(0.01)
	Input.action_release(&"dodge")
	Input.action_release(action)

func _test_movement() -> void:
	var mobility = _battle.skill_mobility
	var feather := _manager.runtime_for(&"sk_feather_draught")
	feather.cooldown_left = 0.0
	mobility.clear()
	_player.dodge = 0.0
	var old_bounds: Rect2 = _player.movement_bounds
	var old_clamp: bool = _player.clamp_to_battle_bounds
	_player.movement_bounds = Rect2(_player.position - Vector2(120.0, 120.0), Vector2(120.0, 240.0))
	_player.clamp_to_battle_bounds = true
	await _walk_one_tick(&"move_right")
	var stopped: Dictionary = _battle.skill_action_context()
	mobility.tick(1.05, _player.position, [], stopped)
	_check(not stopped.moving and feather.ready(), "holding into a clamped wall produces no movement charge")
	var phase_gate: Callable = _player.valid_dodge_destination
	_player.valid_dodge_destination = func(_from: Vector2, to: Vector2): return _player.movement_bounds.has_point(to)
	_player.position -= Vector2(4.0, 0.0)
	_player.cooldown = 0.0
	_manager.runtime_for(&"sk_wind_boots").cooldown_left = 0.0
	_fx.clear()
	await _press_dodge("move_right")
	await _finish_current_dodge()
	var dashes := _fx.filter(func(e): return e.skill_id == "sk_wind_boots" and e.event == "dash")
	if dashes.size() == 1:
		var dash: Dictionary = dashes[0]
		var rendered_tip: Vector2 = dash.from + EXPANSION_FX.Motion.dash_offset(dash, dash.state, 0.2)
		_check(dash.state.closed and rendered_tip.is_equal_approx(_player.position) and dash.from.x < rendered_tip.x and rendered_tip.x < dash.target.x,
			"the wind ribbon ends at the wall with the player, short of the requested dash")
	else:
		_check(false, "a ready wind boot emits exactly one live dash for the wall test")
	_player.valid_dodge_destination = phase_gate
	_player.movement_bounds = old_bounds
	_player.clamp_to_battle_bounds = old_clamp
	await _walk_one_tick(&"move_left")
	var moving: Dictionary = _battle.skill_action_context()
	_check(moving.moving, "live directional movement produces an actual movement sample")
	mobility.tick(1.01, _player.position, [], moving)
	_check(is_equal_approx(mobility.walk_speed_scale, 1.25) and not feather.ready(), "sustained actual motion starts feather boost")
	mobility.tick(1.21, _player.position, [], moving)
	_check(is_equal_approx(mobility.walk_speed_scale, 1.25), "ordinary feather duration covers the first 1.2 seconds")
	mobility.tick(1.21, _player.position, [], moving)
	_check(is_equal_approx(mobility.walk_speed_scale, 1.0), "ordinary feather boost expires")

func _walk_one_tick(action: StringName) -> void:
	await physics_frame
	Input.action_press(action)
	_player.set_physics_process(true)
	await physics_frame
	_player.set_physics_process(false)
	Input.action_release(action)

func _test_healing() -> void:
	var mobility = _battle.skill_mobility
	var dew := _manager.runtime_for(&"sk_dew_tonic")
	mobility.clear()
	dew.cooldown_left = 0.0
	_battle.hp = _battle.MAX_HP - 20.0
	var target := Node2D.new()
	_battle.actors.add_child(target)
	target.position = _player.position + Vector2(80.0, 0.0)
	var foes := [{"body":target, "hp":10.0}]
	var moving: Dictionary = _battle.skill_action_context()
	moving.moving = true
	mobility.tick(1.25, _player.position, [], moving)
	_check(dew.ready() and is_equal_approx(_battle.hp, _battle.MAX_HP - 20.0), "dew needs a living enemy in range")
	_fx.clear()
	mobility.tick(1.25, _player.position, foes, moving)
	_player.dodge = 0.0
	_check(_battle.hurt(10.0), "a real hit is accepted by field")
	mobility.tick(1.0, _player.position, foes, moving)
	_check(dew.ready() and is_equal_approx(_battle.hp, _battle.MAX_HP - 30.0), "receiving damage resets dew charge")
	var charges := _fx.filter(func(e): return e.event == "charge")
	var spills := _fx.filter(func(e): return e.event == "spill")
	_check(charges.size() == 1 and charges[0].state.finished and spills.size() == 1
		and is_equal_approx(float(charges[0].state.progress), float(spills[0].state.progress))
		and not _fx.any(func(e): return e.event == "heal"), "hurt closes the live charge and spills it from its actual fill level without a healing pulse")
	mobility.tick(1.25, _player.position, foes, moving)
	mobility.tick(0.76, _player.position, foes, moving)
	_check(is_equal_approx(_battle.hp, _battle.MAX_HP - 22.0) and not dew.ready(), "split leaves full ordinary healing")
	_check(_fx.filter(func(e): return e.event == "heal").size() == 1, "completing the next dew charge emits exactly one healing pulse")
	mobility.tick(0.12, _player.position, foes, moving)
	_check(is_equal_approx(_battle.hp, _battle.MAX_HP - 22.0), "second split pulse is not immediate")
	mobility.tick(0.13, _player.position, foes, moving)
	_check(is_equal_approx(_battle.hp, _battle.MAX_HP - 22.0), "no additional pulse")
	_battle.hp = _battle.MAX_HP - 1.0
	_check(is_equal_approx(_battle.heal_player(8.0), 1.0) and is_equal_approx(_battle.hp, _battle.MAX_HP), "healing reports actual restored HP and respects cap")
	_battle.hp = 0.0
	_check(is_equal_approx(_battle.heal_player(8.0), 0.0), "healing cannot resurrect the player")
	target.queue_free()

func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("SKILL_MOBILITY_FAIL " + label)

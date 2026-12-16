extends SceneTree

const FLOAT_TEXT := preload("res://scripts/fx/combat_float_text.gd")


var field
var skills: SkillManager
var target: Dictionary
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		printerr("Run with --migration-test and an isolated save directory.")
		quit(1)
		return
	field = load("res://scenes/battle.tscn").instantiate()
	field.field_seed = 22147
	root.add_child(field)
	field.set_physics_process(false)
	field.crit_chance = 0.0
	field.player.set_physics_process(false)
	await physics_frame
	await physics_frame
	if _check(field.startup_complete and not field.enemies.is_empty(), "production battle has a live enemy"):
		skills = field.alchemy_system.skills
		target = field.enemies[0]
		field.enemies.clear()
		skills.clear()
		var position := _clear_target_position()
		if _check(position.is_finite(), "map provides an unobstructed lane for the fixture"):
			target.body.position = position
			target.hp = 200.0
			_empty_and_cancel()
			_lift_and_land()
			await _wall_and_kill()
	field.free()
	await process_frame
	print("SIMPLE_FAMILY_COMBAT_EDGES checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _clear_target_position() -> Vector2:
	var origin: Vector2 = field.player.position
	for i in 12:
		var candidate := origin + Vector2.RIGHT.rotated(i * TAU / 12.0) * 100.0
		if candidate.is_equal_approx(field._clip_combo_segment(origin, candidate)):
			return candidate
	return Vector2.INF


func _empty_and_cancel() -> void:
	skills.add_skill(&"sk_condensing_tube")
	var runtime := skills.runtime_for(&"sk_condensing_tube")
	field.advance_combat_skills(.3, false)
	_check(runtime.ready() and skills.active.is_empty(), "empty field preserves cooldown and produces no cast")
	field.enemies.append(target)
	field.advance_combat_skills(.02, false)
	_check(not runtime.ready() and not skills.active.is_empty() and target.hp == 200.0,
			"condensing tube launches before damage")
	field.clear_combat_effects()
	field.advance_combat_skills(.5, false)
	_check(target.hp == 200.0 and skills.active.is_empty(), "cancelled water drop never resolves")


func _lift_and_land() -> void:
	skills.clear()
	skills.add_skill(&"sk_crystal_spring")
	var feet: Vector2 = target.body.position
	var rest: Vector2 = target.body.art.position
	field.advance_combat_skills(.10, false)
	field.advance_combat_skills(.12, false)
	_check(target.hp < 200.0 and is_equal_approx(target.get("freeze_left", 0.0), 0.6)
			and target.body.art.position.y < rest.y - 5.0 and target.body.position.is_equal_approx(feet),
			"crystal spring interrupts the real actor and lifts its sprite while feet stay grounded")
	# The catalogue promises a 0.6-second lift. The collision body never leaves the ground.
	field.until_attack = 10.0
	field._physics_process(.30)
	_check(is_equal_approx(target.get("freeze_left", 0.0), 0.30) and target.body.art.position.y < rest.y - 10.0
			and target.body.position.is_equal_approx(feet), "sprite is still airborne halfway through the lift")
	field._physics_process(.30)
	_check(is_zero_approx(target.get("freeze_left", 0.0)) and target.body.art.position.is_equal_approx(rest)
			and target.body.position.is_equal_approx(feet), "grounded actor recovers when the full interruption expires")
	field.enemies.clear()
	field.enemies.append(target)


func _wall_and_kill() -> void:
	skills.clear()
	skills.add_skill(&"sk_furnace_lens")
	var runtime := skills.runtime_for(&"sk_furnace_lens")
	var origin: Vector2 = field.player.position
	var aim: Vector2 = target.body.position
	field.add_block(origin.lerp(aim, .5), Vector2(24.0, 24.0))
	var wall: StaticBody2D = field.blocks.back()
	await physics_frame
	await physics_frame
	_check(not aim.is_equal_approx(field._clip_combo_segment(origin, aim)), "physical wall blocks the only target")
	target.hp = 1.0
	var previous_kills: int = field.kills
	field.advance_combat_skills(.50, false)
	_check(runtime.ready() and target.hp == 1.0 and field.kills == previous_kills,
			"lens cannot acquire or hit through a production wall")
	field.blocks.erase(wall)
	wall.free()
	await physics_frame
	await physics_frame
	field.advance_combat_skills(.50, false)
	_check(not runtime.ready() and field.kills == previous_kills + 1 and not field.enemies.has(target)
			and target.body.dying, "opening the line of sight permits a real kill and death reaction")
	_check(_has_damage_number("1"), "real hit feedback displays exactly the enemy's remaining health")


func _has_damage_number(message: String) -> bool:
	if is_instance_valid(field.hd_view) and is_instance_valid(field.hd_view.world_view):
		for number: Label3D in field.hd_view.world_view.damage_numbers:
			if is_instance_valid(number) and number.text == message \
					and number.get_meta(&"combat_text_tier", -1) == FLOAT_TEXT.Tier.NORMAL:
				return true
	else:
		for node in field.effects.get_children():
			if node is Label and node.text == message \
					and node.get_meta(&"combat_text_tier", -1) == FLOAT_TEXT.Tier.NORMAL:
				return true
	return false


func _check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
	return ok

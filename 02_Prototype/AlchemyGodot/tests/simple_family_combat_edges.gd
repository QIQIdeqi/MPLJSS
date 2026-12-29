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
			_aftershock()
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


func _aftershock() -> void:
	skills.clear()
	skills.add_skill(&"sk_ground_spike_v9")
	var feet: Vector2 = target.body.position
	field.advance_combat_skills(.10, false)
	var first: float = target.hp
	_check(first < 200.0 and target.body.position.is_equal_approx(feet), "the first ridge lands on the targeted tile")
	field.advance_combat_skills(.22, false)
	_check(is_equal_approx(target.hp, first), "no hit during the interval between ridges")
	field.advance_combat_skills(.18, false)
	var second: float = target.hp
	_check(second < first and first-second < 200-first, "the second ridge is weaker")
	field.advance_combat_skills(.15, false)
	_check(is_equal_approx(target.hp,second) and skills.active.is_empty(), "no third ridge")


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

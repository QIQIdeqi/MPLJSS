extends SceneTree

# Run with -- --migration-test. Exercises production logic; never loads or writes a real save.
const DISTILLERY := preload("res://scripts/fx/distillery_paint.gd")
const WORLD := preload("res://scripts/hd_battle_world.gd")
const ENEMY := preload("res://scripts/field_enemy.gd")
var checks: Array[Dictionary] = []
var failures := 0
var battle
var completed: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> bool:
	checks.append({"passed":ok, "check":message})
	if not ok:
		failures += 1
		printerr("HIT_FEEDBACK_FAIL: " + message)
	return ok

func _run() -> void:
	if not check(OS.get_cmdline_user_args().has("--migration-test"), "isolated save flag required"):
		_finish()
		return
	var scene := load("res://scenes/battle.tscn") as PackedScene
	if not check(scene != null, "production battle scene loads"):
		_finish()
		return
	battle = scene.instantiate()
	var world_script: Script = load("res://scripts/hd_battle_world.gd")
	if not check(battle.get_script() != null and world_script.can_instantiate(), "production field and HD scripts compiled"):
		battle.free()
		_finish()
		return
	battle.enemy_config = null
	battle.field_seed = 20261124
	root.add_child(battle)
	battle.set_physics_process(false)
	battle.crit_chance = 0.0
	battle.player.set_physics_process(false)
	battle.player.collision_mask = 0
	battle.player.position = Vector2(600, 400)
	if not check(battle.alchemy_system != null, "production battle systems ready"):
		_finish()
		return
	_test_basic()
	_test_pool(false)
	_test_pool(true)
	await _test_player()
	_finish()

func _test_basic() -> void:
	var foe := ENEMY.new()
	foe.setup(0, battle.player.movement_bounds, null)
	battle.actors.add_child(foe)
	foe.position = battle.player.position + Vector2(140, 0)
	var entry := {"body":foe, "hp":50.0, "boss":false, "elite":false}
	battle.enemies.append(entry)
	battle.launch_basic_projectile(entry)
	check(battle.basic_projectiles.size() == 1 and is_equal_approx(entry.hp, 50), "basic launch creates flight without immediate damage")
	if battle.basic_projectiles.is_empty(): return
	var state: Dictionary = battle.basic_projectiles[0]
	var origin: Vector2 = state.pos
	var after_hit: float = 50.0 - battle.basic_bolt_damage()
	battle.advance_basic_projectiles(.05)
	check(is_equal_approx(entry.hp, 50) and (state.pos as Vector2).distance_to(origin) > 0, "in-flight basic projectile has not damaged target")
	foe.position.y += 44
	battle.advance_basic_projectiles(.05)
	check((state.pos as Vector2).y > origin.y and is_equal_approx(entry.hp, 50), "basic flight follows moving target rather than old cast point")
	for step in 100:
		battle.advance_basic_projectiles(.01)
	check(is_equal_approx(entry.hp, after_hit) and battle.basic_projectiles.is_empty() and state.finished, "arrival applies exactly one basic hit and finishes shared visual state")
	battle.advance_basic_projectiles(1.0)
	check(is_equal_approx(entry.hp, after_hit), "finished projectile cannot apply a second hit")
	battle.launch_basic_projectile(entry)
	var canceled: Dictionary = battle.basic_projectiles[0]
	entry.hp = 0.0
	battle.advance_basic_projectiles(.01)
	check(canceled.finished and battle.basic_projectiles.is_empty() and is_equal_approx(entry.hp, 0), "target dying before arrival cancels basic hit")
	entry.hp = after_hit
	battle.launch_basic_projectile(entry)
	canceled = battle.basic_projectiles[0]
	battle.enemies.erase(entry)
	battle.advance_basic_projectiles(.01)
	check(canceled.finished and battle.basic_projectiles.is_empty() and is_equal_approx(entry.hp, after_hit), "target removed from battle cancels flight without damage")
	battle.enemies.append(entry)
	battle.launch_basic_projectile(entry)
	canceled = battle.basic_projectiles[0]
	battle.clear_combat_effects()
	check(canceled.finished and battle.basic_projectiles.is_empty(), "battle transition marks outstanding projectile finished")
	battle.ended = true
	battle.launch_basic_projectile(entry)
	battle.advance_basic_projectiles(1.0)
	check(is_equal_approx(entry.hp, after_hit) and battle.basic_projectiles.is_empty(), "ended battle cannot launch or resolve a new hit")
	battle.ended = false
	battle.enemies.erase(entry)
	foe.queue_free()
	completed.append("basic")

func _test_pool(hd: bool) -> void:
	var layer: Node = Node3D.new() if hd else Node2D.new()
	root.add_child(layer)
	var info := {"skill_id":"sk_blast_flask", "event":"distill",
		"state":{"number":11, "form":"bottle", "pos":Vector2(80,52), "height":11, "_pool_generation":1}}
	var start := DISTILLERY.start_world if hd else DISTILLERY.start_canvas
	start.call(layer, info)
	var node = layer.get_child(0)
	var art = node.paint
	check(node.visible and art.cursor > 0 and art.sprites[0].texture == DISTILLERY.VIAL and art.sprites[0].hframes == 1 and art.sprites[0].vframes == 1, "original warm flask shown without atlas clipping")
	var original: Vector3 = node.get_child(0).transform.origin if hd else Vector3(node.get_child(0).position.x,node.get_child(0).position.y,0)
	info.state.pos += Vector2.RIGHT * 36
	info.state.height += 15
	art.sample(0.05)
	var next: Vector3 = node.get_child(0).transform.origin if hd else Vector3(node.get_child(0).position.x,node.get_child(0).position.y,0)
	check(next.x > original.x and (next.y > original.y if hd else next.y < original.y), "flask advances and rises")
	info.state._pool_generation = 2
	art.sample(0.01)
	check(not node.visible and not node.is_processing(), "reassigned projectile state releases the old rendering slot")
	var impact_at := Vector2(200,130)
	start.call(layer, {"event":"distill_hit","skill_id":info.skill_id,"target":impact_at,"state":info.state,"radius":80.0})
	info.state.clear()
	art.sample(0.10)
	check(node.visible and layer.get_child_count() == 1 and art.position == impact_at and art.hit, "same slot displays the independent hit after state reuse")
	check(art.sprites[0].texture == DISTILLERY.BURSTS and art.sprites[0].hframes == DISTILLERY.FRAMES and art.sprites[0].vframes == DISTILLERY.BURST_ROWS, "bottle switches to detailed burst atlas without cropping")
	art.sample(0.4)
	check(not node.visible and not node.is_processing(), "expired hit releases its slot")
	info.state = {"number":91,"form":"bottle","height":70.0,"progress":0.5,"pos":impact_at}
	start.call(layer,info)
	var sprite = art.sprites[0]
	check(sprite.texture == DISTILLERY.TIDE_VIAL and sprite.frame == 0 and sprite.hframes == 1 and sprite.vframes == 1, "impact returns to a full tide bottle")
	if hd:
		check(sprite.material_override.get_shader_parameter("sheet") == DISTILLERY.TIDE_VIAL and is_equal_approx(sprite.position.y,0.565), "HD bottle material and arc are restored on reuse")
	info.state.finished = true
	art.sample(0.02)
	start.call(layer, {"event":"distill_hit", "skill_id":"sk_fireball", "target":impact_at, "state":{"number":1}, "radius":18.0})
	check(sprite.texture == DISTILLERY.SHEET and sprite.hframes == DISTILLERY.FRAMES and sprite.vframes == DISTILLERY.ROWS, "small hit restores regular PixelFX atlas")
	layer.free()
	completed.append("hd" if hd else "canvas")

func _test_player() -> void:
	var player = battle.player
	player.locked = false
	player.dead = false
	player.dodge = 0
	battle.hurt_cooldown = 0
	battle.hp = battle.MAX_HP
	var base: Color = player.art.modulate
	var original_scale: Vector2 = player.art.scale
	check(not battle.hurt(0) and is_equal_approx(battle.hp, battle.MAX_HP) and player.art.modulate == base and is_zero_approx(player.hurt_time), "zero damage does not flash, play hurt feedback, or consume invulnerability")
	check(battle.hurt(9), "first player hit succeeds")
	check(is_equal_approx(battle.hp, battle.MAX_HP - 9.0) and player.art.modulate != base and player.hurt_time > 0, "successful hit applies 9HP and immediate local flash")
	check(player.art.region_rect.position.y == 10 * player.FRAME_HEIGHT, "front-facing hit immediately selects the expression frame")
	var world := WORLD.new()
	root.add_child(world)
	world.add_child(world.attack_effects)
	var live: Dictionary[int, bool] = {}
	var card := world.update_card(player.art, player.position, live)
	check(card.region_rect == player.art.region_rect and card.modulate == player.art.modulate, "HD card shows the hurt expression and red flash together")
	world.free()
	var flash: Color = player.art.modulate
	check(not battle.hurt(9) and is_equal_approx(battle.hp, battle.MAX_HP - 9.0) and player.art.modulate == flash, "existing 0.55s invulnerability rejects duplicate hurt")
	var from: Vector2 = player.position
	Input.action_press(&"move_right")
	await physics_frame
	player._physics_process(.04)
	check(player.position.x > from.x and player.pose == player.Pose.WALK, "hurt feedback preserves movement and directional run pose")
	check(player.art.texture == player.RUN_SHEET and player.art.region_rect.position.y == 6 * player.RUN_HEIGHT and not player.art.flip_h, "hurt expression follows the dedicated right-run frames")
	player._physics_process(.08)
	check(is_zero_approx(player.hurt_time) and player.art.modulate == base and player.art.scale == original_scale, "flash ends after 0.1s and restores color without resizing")
	var stride_frame := floori(from.distance_to(player.position) * 12.0 / 80.0 + 0.0001) % 12
	check(player.art.region_rect.position == Vector2(stride_frame * player.FRAME_WIDTH, 9 * player.RUN_HEIGHT), "expression relaxes at the active stride distance")
	player._physics_process(.06)
	stride_frame = floori(from.distance_to(player.position) * 12.0 / 80.0 + 0.0001) % 12
	check(is_zero_approx(player.hurt_expression_time) and player.art.region_rect.position == Vector2(stride_frame * player.FRAME_WIDTH, 3 * player.RUN_HEIGHT), "expression ends on the active run frame")
	Input.action_release(&"move_right")
	player.facing = player.Facing.UP
	player.update_pose(player.Pose.IDLE, 0.0)
	player.show_hurt()
	check(player.art.region_rect.position.y == player.FRAME_HEIGHT and player.art.modulate != base, "back-facing player keeps the same direction and still flashes red")
	player.locked = true
	player._physics_process(.18)
	check(player.art.modulate == base and is_zero_approx(player.hurt_expression_time), "locked player clears both visual timers")
	player.locked = false
	player.show_hurt()
	player.show_death()
	check(player.art.modulate == base, "death resets short hurt flash")
	player.dead = false
	player.dodge = .1
	battle.hurt_cooldown = 0
	check(not battle.hurt(9) and is_equal_approx(battle.hp, battle.MAX_HP - 9.0), "existing dodge invulnerability still rejects hit")
	player.dodge = 0
	check(player.hurt_sound.stream != null and player.hurt_sound.stream.get_length() > 0, "player hurt feedback has playable dedicated audio stream")
	battle.hp = 5.0
	check(battle.hurt(9) and player.dead and player.hurt_sound.playing and player.art.modulate == base, "lethal damage plays hurt sound then preserves clean death pose")
	check(is_zero_approx(player.hurt_expression_time) and player.art.region_rect.position == Vector2(0, 9 * player.FRAME_HEIGHT), "death takes priority over the hurt expression")
	player._physics_process(.9)
	var last_pose: Rect2 = player.art.region_rect
	player._physics_process(.3)
	check(last_pose.position == Vector2(5 * player.FRAME_WIDTH, 9 * player.FRAME_HEIGHT) and player.art.region_rect == last_pose, "death reaches its last frame and holds")
	completed.append("player")

func _finish() -> void:
	Input.action_release(&"move_right")
	check(completed == ["basic", "canvas", "hd", "player"], "every regression section reached its final check")
	if is_instance_valid(battle):
		for sound in battle.find_children("*", "AudioStreamPlayer", true, false):
			sound.stop()
		battle.queue_free()
	await process_frame
	await process_frame
	# AudioStreamPlayer queues playback release to the mix thread after stop/free.
	await create_timer(.25).timeout
	print("HIT_FEEDBACK_%s: %d checks, %d failures" % ["PASS" if failures == 0 else "FAIL", checks.size(), failures])
	quit(0 if failures == 0 else 1)

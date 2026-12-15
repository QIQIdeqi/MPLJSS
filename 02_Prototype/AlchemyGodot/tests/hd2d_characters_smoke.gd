extends SceneTree
## Verify the complete cast, including switching at the menu before starting
## another run. Pass -- --migration-test; add --classic-art to force legacy.

const CAST := preload("res://scripts/hd2d/character_art.gd")
const HERO := preload("res://scenes/lilita.tscn")
const MOB := preload("res://scripts/field_enemy.gd")
const BOSS := preload("res://scripts/boss_arena.gd")
const DUMMY := preload("res://scripts/skill_test_dummy.gd")
var _failures := 0
var _checks := 0
var _frames := 0
var _actors := Node2D.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, context: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("CAST: " + context)


func _run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		push_error("Run after -- with --migration-test")
		quit(2)
		return
	root.add_child(_actors)
	var selected := CAST.enabled()
	_check_cast(selected)
	if not CAST.DIRECTION.forced():
		CAST.DIRECTION.configure(not selected)
		_check_cast(not selected)
		CAST.DIRECTION.configure(selected)
		_check(CAST.enabled() == selected, "restored initial presentation")
	_actors.free()
	# Give the audio mixer a turn to release the five stopped attack sounds.
	# --fixed-fps advances scene timers faster than the audio device.
	var end := Time.get_ticks_msec() + 320
	while Time.get_ticks_msec() < end:
		OS.delay_msec(4)
		await process_frame
	print("HD2D_CHARACTERS_%s checks=%d cells=%d failures=%d" % [
		"PASS" if not _failures else "FAIL", _checks, _frames, _failures])
	quit(1 if _failures else 0)


func _sheet(texture: Texture2D, cell: Vector2i, cols: int, rows: int, baseline: int) -> void:
	if texture == null:
		_check(false, "missing texture")
		return
	var path := texture.resource_path
	var source := texture.get_image()
	if source == null or source.is_compressed() or source.get_size() != Vector2i(cell.x * cols, cell.y * rows):
		_check(false, "lossless grid " + path)
		return
	_check(source.detect_alpha() == Image.ALPHA_BIT, "pure pixel alpha " + path)
	if rows == 22:
		_check_lilita_art(source)
	for y in rows:
		var count := cols
		if rows == 22 and y in [0, 1, 2, 3, 8, 10, 11, 12, 16, 17, 18]:
			count = 4
		elif cols == 5 and y == 0:
			count = 3
		for x in count:
			var frame := source.get_region(Rect2i(Vector2i(x * cell.x, y * cell.y), cell))
			var box := frame.get_used_rect()
			var foot: int = [104, 106, 104, 102][x] if baseline == -1 else baseline
			_check(box.has_area() and box.end.y == foot and box.position.y > 0 and box.position.x > 0 and box.end.x < cell.x,
				"%s %d,%d baseline %d actual %s" % [path, x, y, foot, box])
			_frames += 1


func _check_lilita_art(source: Image) -> void:
	# Hit and recovery must change the eyes without resetting the stride.
	# The importer extends RGB under fully transparent neighbors. Zero that
	# padding on this readback while keeping every opaque texel and alpha bit.
	source.premultiply_alpha()
	const EXPRESSIVE := [0, 2, 3, 4, 6, 7]
	for index in EXPRESSIVE.size():
		var row: int = EXPRESSIVE[index]
		var hit_row := 10 + index
		for col in (4 if row < 4 else 6):
			# On the original sheet expression pixels span rows 39 through 56.
			var body := Rect2i(col * 160, row * 112 + 57, 160, 55)
			var face := Rect2i(col * 160, row * 112 + 39, 160, 18)
			var clothing := source.get_region(body).get_data()
			var expressions := [source.get_region(face).get_data()]
			for target: int in [hit_row, hit_row + 6]:
				body.position.y = target * 112 + 57
				face.position.y = target * 112 + 39
				var eyes := source.get_region(face).get_data()
				_check(source.get_region(body).get_data() == clothing and not eyes in expressions,
					"Lilita expression %d,%d keeps the body still" % [col, target])
				expressions.append(eyes)
	# The contact foot shifts between the two half-strides. The boots
	# overlap the cell center on this sheet, especially in the rear view.
	for row: int in [4, 5]:
		var left := source.get_region(Rect2i(0, row * 112 + 105, 160, 1)).get_used_rect()
		var right := source.get_region(Rect2i(3 * 160, row * 112 + 105, 160, 1)).get_used_rect()
		_check(left.get_center().x < right.get_center().x, "Lilita alternates planted boots, row %d" % row)


func _check_cast(hd: bool) -> void:
	print("HD2D_CHARACTERS set=", "pixel" if hd else "classic")
	_check(CAST.enabled() == hd, "correct set")
	var player := HERO.instantiate()
	_actors.add_child(player)
	player.set_physics_process(false)
	_check(player.art.texture == preload("res://art/lilita_motion/sprite_gen_sheet.png"), "original hero atlas")
	_sheet(player.art.texture, Vector2i(160, 112), 6, 22, 106)
	for facing in 4:
		player.facing = facing
		player.update_pose(player.Pose.WALK, 0.12)
		player.hurt_expression_time = player.HURT_EXPRESSION_STEP * 2
		player._update_art()
		var row: int = player.HURT_ROWS.get(facing + 4, facing + 4)
		_check(player.art.region_rect.position.y == row * 112, "walking reaction " + str(facing))
		player.hurt_expression_time = 0.0
	player.show_death()
	_check(player.art.region_rect.position.y == 9 * 112, "death strip")
	player.free()
	for id: String in CAST.RESIDENTS:
		var image := CAST.npc(CAST.TOWN + id)
		var target := CAST.TOWN + ("hd2d/" if hd else "") + id
		_check(image != null and image.resource_path == target, id)
		if hd:
			_sheet(image, Vector2i(160, 112), 4, 1, -1 if "raziel" in id else 103)
	_check(CAST.npc("res://art/coin.png") == load("res://art/coin.png"), "custom NPC stays authored")
	_check(CAST.npc("") == null, "missing appearance is valid")
	var dummy := DUMMY.new()
	_actors.add_child(dummy)
	_check(dummy.art.texture.resource_path.ends_with("dummy.png") == hd, "dummy")
	if hd:
		_sheet(dummy.art.texture, Vector2i(48, 56), 1, 1, 54)
	dummy.free()
	for kind in CAST.MOBS.size():
		_mob(kind, hd)
	var custom := preload("res://art/coin.png")
	_check(CAST.movement(0, custom) == custom, "keep custom spawn artwork")
	for style in CAST.BOSSES.size():
		_boss(style, hd)


func _mob(kind: int, hd: bool) -> void:
	var id: String = CAST.MOBS[kind]
	var original := load("res://art/enemies/%s.png" % id) as Texture2D
	var enemy := MOB.new()
	enemy.setup(kind, Rect2(0, 0, 1280, 720), original)
	_actors.add_child(enemy)
	_check((enemy.art.texture == original) != hd, id + " movement")
	if hd:
		_check(enemy.art.texture.resource_path == CAST.ROOT + "mobs/" + id + ".png", id + " correct movement set")
		_check(enemy.REACTIONS[kind].resource_path == CAST.ROOT + "mobs/" + id + "_react.png", id + " matching reactions")
		_sheet(enemy.art.texture, Vector2i(96, 96), 4, 4, 82)
	for direction in 4:
		enemy.facing = direction
		enemy.show_hurt()
		_check(enemy.art.texture == enemy.REACTIONS[kind] and enemy.art.flip_h == (direction == 3), id + " hurt")
		if hd and direction == 0:
			_sheet(enemy.art.texture, Vector2i(96, 96), 6, 2, 82)
		enemy.advance_spawn_hold(0.25, 1.0)
		_check(enemy.art.texture == enemy.movement_atlas and enemy.art.frame_coords.y == direction, id + " restore")
	enemy.play_death().custom_step(0.38)
	_check(enemy.art.frame_coords.y == 1 and enemy.art.texture == enemy.REACTIONS[kind], id + " defeat")
	enemy.free()


func _boss(index: int, hd: bool) -> void:
	var name: String = CAST.BOSSES[index]
	var boss := BOSS.new()
	_actors.add_child(boss)
	boss.setup(_actors, true, BOSS.BOUNDS, index)
	_check((boss.art.texture == boss.VARIANT_ART[index]) != hd, name + " appearance")
	if hd:
		_check(boss.art.texture.resource_path == CAST.ROOT + "boss/" + name + ".png", name + " correct boss set")
		_check(boss.REACTION.resource_path == CAST.ROOT + "boss/" + name + "_react.png", name + " matching reactions")
		_sheet(boss.art.texture, Vector2i(128, 128), 4, 1, 115)
		boss.preparation = 0.0
		boss.locked = true
		boss._update_live_frame()
		_check(boss.art.frame == 2, name + " windup")
		boss.fire()
		_check(boss.art.frame == 3, name + " release")
	boss.show_hurt()
	boss._update_live_frame()
	_check(boss.art.texture == boss.REACTION and boss.art.frame_coords.y == 0, name + " hit")
	if hd:
		_sheet(boss.art.texture, Vector2i(128, 128), 5, 2, 115)
	boss.art_motion.custom_step(0.3)
	_check(boss.art.texture == boss.ART, name + " restored")
	boss.play_death().custom_step(0.65)
	_check(boss.art.frame_coords.y == 1 and boss.art.frame_coords.x == (4 if hd or index in [0, 4] else 1), name + " defeat")
	boss.body.free()
	boss.free()

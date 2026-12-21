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


func _check_run(player) -> void:
	var sheet: Image = player.RUN_SHEET.get_image()
	var size := Vector2i(160,128)
	_check(sheet.get_size() == Vector2i(1920,1280) and sheet.detect_alpha() == Image.ALPHA_BIT, "four pixel run cycles and six expression strips")
	# Clear transparent importer padding before comparing the poses.
	sheet.premultiply_alpha()
	for facing in 4:
		player.facing = facing
		player.update_pose(player.Pose.IDLE,0.0)
		for col in 12:
			player.update_pose(player.Pose.WALK,0.0 if col == 0 else 1.0/30.0)
			var rect := Rect2i(Vector2i(col,facing)*size,size)
			var frame := sheet.get_region(rect)
			var bounds := frame.get_used_rect()
			_check(player.art.texture == player.RUN_SHEET and player.art.region_rect == Rect2(rect), "run %d/%d" % [facing,col])
			_check(bounds.position.x > 0 and bounds.end.x < size.x and bounds.position.y > 0 and bounds.end.y <= 114,
				"run frame clear of cell edges")
			_check((bounds.end.y == 114) == (col % 6 >= 3), "airborne and planted half-steps %d/%d" % [facing,col])
			for reaction in 2:
				player.hurt_expression_time = player.HURT_EXPRESSION_STEP * (2 - reaction)
				player._update_art()
				var row: int = [[4,1,5,6],[7,1,8,9]][reaction][facing]
				rect.position.y = row * size.y
				_check(player.art.region_rect == Rect2(rect), "running reaction keeps direction and stride")
				var hurt := sheet.get_region(rect)
				var body := Rect2i(0,76,160,52)
				_check(hurt.get_region(body).get_data() == frame.get_region(body).get_data(), "same clothes and boots on hit")
				_check((hurt.get_data() == frame.get_data()) == (facing == player.Facing.UP), "only rear view hides the expression")
			player.hurt_expression_time = 0.0
		player.update_pose(player.Pose.DODGE,0.125)
		_check(player.art.texture == player.SHEET and player.art.region_rect == Rect2(320,(facing+4)*112,160,112), "original dodge preserved")


func _check_cast(hd: bool) -> void:
	print("HD2D_CHARACTERS set=", "pixel" if hd else "classic")
	_check(CAST.enabled() == hd, "correct set")
	var player := HERO.instantiate()
	_actors.add_child(player)
	player.set_physics_process(false)
	_check(player.art.texture == preload("res://art/lilita_motion/sprite_gen_sheet.png"), "original hero atlas")
	_sheet(player.art.texture, Vector2i(160, 112), 6, 22, 106)
	_check_run(player)
	player.show_death()
	_check(player.art.texture == player.SHEET and player.art.region_rect.position.y == 9 * 112, "death strip")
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


func _mob(kind: int, _hd: bool) -> void:
	var enemy := MOB.new()
	var species := MOB.FAUNA.species_for(kind)
	var id := MOB.FAUNA.display_name(species)
	enemy.setup(kind, Rect2(0, 0, 1280, 720), MOB.FAUNA.move_texture(species))
	_actors.add_child(enemy)
	_check(enemy.art.texture == MOB.FAUNA.SHEETS[species][&"idle"], id + " idle")
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		enemy.face_direction(direction)
		enemy.velocity = direction * 70.0
		enemy.update_art()
		_check(enemy.art.texture == enemy.movement_atlas and enemy.art.hframes == 4 and enemy.art.vframes == 3, id + " walk")
		var mirror := enemy.art.flip_h
		var anchor := enemy.art.offset
		if direction.x != 0.0:
			_check(mirror == (direction.x > 0.0), id + " faces the target")
		enemy.show_hurt()
		_check(enemy.art.texture == MOB.FAUNA.hurt_texture(species) and enemy.art.flip_h == mirror and enemy.art.offset == anchor, id + " hurt")
		enemy.advance_spawn_hold(MOB.HURT_SECONDS, 1.0)
		_check(enemy.art.texture == MOB.FAUNA.SHEETS[species][&"idle"] and enemy.art.offset == anchor, id + " restore")
	enemy.play_death().custom_step(0.38)
	_check(enemy.art.frame > 0 and enemy.art.texture == MOB.FAUNA.hurt_texture(species), id + " defeat")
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

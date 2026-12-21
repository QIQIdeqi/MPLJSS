extends SceneTree
## --headless --script res://tests/field_fauna_smoke.gd -- --migration-test
const ENEMY := preload("res://scripts/field_enemy.gd")
const ART := preload("res://scripts/field_fauna_art.gd")
const PLAYER := preload("res://scenes/lilita.tscn")
const HEIGHT_RATIOS := [0.70, 0.80, 0.75, 0.80, 1.50]
const BOUNDS := Rect2(-500, -500, 1000, 1000)
var checks := 0
var failures := 0
var hits := 0
var shots: Array[Vector2] = []
var shot_origin := Vector2.ZERO

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func hurt(damage: float, _direction: Vector2) -> void:
	hits += 1
	check(damage > 0.0, "positive contact damage")

func shot(at: Vector2, direction: Vector2, _kind: int, factor: float) -> void:
	shot_origin = at
	shots.append(direction)
	check(is_equal_approx(factor, 1.0), "shot carries difficulty")

func spawn(kind: int, elite := false) -> ENEMY:
	hits = 0
	shots.clear()
	var body := ENEMY.new()
	body.setup(kind, BOUNDS, null)
	root.add_child(body)
	if elite:
		body.set_farm_elite()
	return body

func start(body: ENEMY, target: Vector2, action: StringName) -> void:
	body.advance(0.01, target, hurt, shot)
	check(body.state == ENEMY.State.WINDUP and body.attack_action == action, "start " + action)
	body.advance(body.remaining - 0.001, target, hurt, shot)
	check(hits == 0 and shots.is_empty(), "no early damage " + action)
	body.show_hurt()
	check(body.art.texture == ART.SHEETS[body.species][action], "hit flash preserves committed pose " + action)

func visible_height(texture: Texture2D) -> int:
	# Match the HD character cutout. The radish has a faint pixel above the leaf.
	var image := texture.get_image()
	var top := image.get_height()
	var bottom := -1
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x,y).a >= 0.35:
				top = mini(y, top)
				bottom = y
				break
	return bottom - top + 1

func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	var player := PLAYER.instantiate()
	var player_height: float = player.STANDING_HEIGHT * player.get_node("Art").scale.y
	player.free()
	var sprite := Sprite2D.new()
	for species in ART.SHEETS.size():
		var idle: Texture2D = ART.SHEETS[species][&"idle"]
		var height := visible_height(idle)
		for action: StringName in ART.SHEETS[species]:
			ART.apply(sprite, species, action, 0, false)
			check(is_equal_approx(height * sprite.scale.y, player_height * HEIGHT_RATIOS[species])
				and is_equal_approx(sprite.scale.x, sprite.scale.y), "%s %s standing scale" % [ART.display_name(species), action])
			var sheet: Texture2D = ART.SHEETS[species][action]
			var grid: Vector2i = ART.GRIDS[action]
			var image := sheet.get_image()
			var cell := Vector2i(image.get_size()) / grid
			check(cell * grid == image.get_size(), "whole cells " + sheet.resource_path)
			for y in grid.y:
				for x in grid.x:
					check(image.get_region(Rect2i(Vector2i(x,y)*cell,cell)).get_used_rect().has_area(),
						"painted frame %s %d,%d" % [sheet.resource_path,x,y])
	sprite.free()
	for kind in ENEMY.Kind.size():
		var body := spawn(kind)
		body.advance(.016, Vector2(360,0), hurt, shot)
		check(body.art.texture == ART.move_texture(body.species) and body.art.flip_h, "chase right %d" % kind)
		body.show_hurt()
		check(body.art.texture == ART.hurt_texture(body.species) and body.art.frame == 0, "hurt %d" % kind)
		body.set_farm_elite()
		check(body.species == ART.Species.CALF and not body.is_ranged(), "elite override %d" % kind)
		body.free()
	var radish := spawn(4)
	radish.advance(0.01, Vector2(21, 0), hurt, shot, 0.0)
	check(hits == 0, "no remote contact")
	for i in 5:
		radish.advance(0.1, Vector2(15,0), hurt, shot)
	check(hits == 1 and radish.windup_snapshot().is_empty() and radish.art.texture == ART.move_texture(ART.Species.RADISH),
		"radish only deals body damage and never winds up")
	radish.advance(.5, Vector2(15,0), hurt, shot)
	check(hits == 2 and shots.is_empty(), "contact re-arms after cooldown")
	radish.free()
	for dir: Vector2 in [Vector2.LEFT, Vector2.UP, Vector2(1,1).normalized()]:
		for angle: float in [0.7, 1.15, PI]:
			var mantis := spawn(0)
			start(mantis,dir*40.0,&"slash")
			mantis.advance(.002,dir.rotated(angle) * 40.0,hurt,shot)
			check(mantis.art.frame == 8 and hits == int(angle < ENEMY.SWING_HALF_ANGLE), "aimed sector, frame 9")
			mantis.advance(.1,dir*40.0,hurt,shot)
			check(hits == int(angle < ENEMY.SWING_HALF_ANGLE), "slash cannot hit twice")
			mantis.free()
		for kind in [1, 3]:
			for side in [0, 16]:
				var stoat := spawn(kind)
				start(stoat,dir*56.0,&"lash")
				stoat.advance(.002,dir*56.0+dir.orthogonal()*side,hurt,shot)
				check(hits == int(side == 0) and stoat.art.frame == 8 and stoat.position.is_zero_approx(), "single straight lash, no dash")
				stoat.free()
	for kind in [2,5,6]:
		var bird := spawn(kind)
		start(bird, Vector2(110,0), &"throw")
		check(bird.art.frame == 8, "held stone frame 9")
		bird.advance(.002, Vector2(-110,0), hurt, shot)
		check(bird.art.frame == 9 and shots == [Vector2.RIGHT] and hits == 0, "one locked stone released at frame 10")
		bird.advance(.4, Vector2(-110,0), hurt, shot)
		check(shots.size() == 1, "one projectile per throw")
		bird.free()
	for target: Vector2 in [Vector2(-120, 60), Vector2(0, 130), Vector2(12, 0)]:
		var thrower := spawn(2)
		start(thrower, target, &"throw")
		var line := thrower._line_warning_path()
		thrower.advance(.002, -target, hurt, shot)
		check(shot_origin.is_equal_approx(line[0]) and shots[0].is_equal_approx(line[0].direction_to(line[1])),
			"stone and warning start on the same locked line")
		check(shot_origin.direction_to(target).is_equal_approx(shots[0]), "stone passes through original target")
		check(shot_origin.is_zero_approx() if target.length() < 15 else is_equal_approx(absf(shot_origin.x),57.0*thrower.art.scale.x),
			"wing release leaves room for point-blank contact")
		check(is_equal_approx(ART.STONE_RELEASE_HEIGHT, 50.0 * thrower.art.scale.y), "stone height matches the raised wing")
		thrower.free()
	var calf := spawn(0, true)
	start(calf, Vector2(30,0), &"gore")
	calf.advance(.002, Vector2(30,0), hurt, shot)
	check(calf.art.frame == 6 and hits == 1 and calf.position.is_zero_approx(), "close horn hit at frame 7")
	calf.free()
	calf = spawn(5,true)
	start(calf, Vector2(120,0), &"charge")
	calf.advance(.002,Vector2(120,0), hurt, shot)
	check(calf.art.frame == 6, "charge begins at frame 7")
	for i in 46:
		calf.advance(1.0/60.0, Vector2(120,0), hurt, shot)
	check(hits == 1 and absf(calf.position.x-180.0)<0.1 and shots.is_empty(), "one swept charge, no inherited ranged attack")
	calf.free()
	var interrupted := spawn(0)
	start(interrupted,Vector2(30,0),&"slash")
	interrupted.interrupt_windup(interrupted.attack_token,.3)
	interrupted.advance(.05,Vector2(30,0),hurt,shot)
	check(hits == 0 and interrupted.state == ENEMY.State.RECOVER and interrupted.attack_action == &"idle", "interrupted attack cancelled")
	interrupted.free()
	var wall := StaticBody2D.new()
	var box := CollisionShape2D.new()
	box.shape = RectangleShape2D.new()
	box.shape.size = Vector2(6,240)
	wall.add_child(box)
	wall.position = Vector2(115,0)
	root.add_child(wall)
	await physics_frame
	await physics_frame
	calf = spawn(0,true)
	start(calf,Vector2(80,0),&"charge")
	var preview := calf._dash_warning_path()[-1]
	calf.advance(.002,Vector2(150,0),hurt,shot)
	for i in 30:
		calf.advance(1.0/60.0, Vector2(150,0), hurt, shot)
	check(hits == 0 and calf.position.x < 110.0 and calf.position.distance_to(preview)<1.0, "charge stops at obstacle as previewed")
	calf.free()
	wall.free()
	print("FIELD FAUNA %d/%d" % [checks-failures,checks])
	quit(1 if failures else 0)

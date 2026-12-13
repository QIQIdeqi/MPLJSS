extends SceneTree
## -- --migration-test [--capture]; graphics evidence stays outside tracked sources.
const ENEMY := preload("res://scripts/field_enemy.gd")
const BOSS := preload("res://scripts/boss_arena.gd")
const INK := preload("res://scripts/fx/hazard_ground_ink.gd")
const WILDS := "res://scenes/expedition_rebuild/greyford_wilds.tscn"
var total := 0
var failures := 0
var capture := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,detail: String) -> void:
	total += 1
	if not ok:
		failures += 1
		printerr("WARNING_INK_FAIL ",detail)

func shot(label: String) -> void:
	if not capture:
		return
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://.godot/warning_"+label+".png") == OK,label)

func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	capture = "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	var bounds := Rect2(-150,300,300,80)
	check(INK.ray_end(Vector2(0,320),Vector2(500,300),bounds).is_equal_approx(Vector2(100,380)),"ray not bent to corner")
	var a := Vector2(3,12)
	var b := Vector2(52,83)
	var normal := a.direction_to(b).orthogonal()
	for radius:float in [ENEMY.DASH_CONTACT_RADIUS,BOSS.DASH_CONTACT_RADIUS]:
		var cover := INK.capsule(a,b,radius)
		check(Geometry2D.is_point_in_polygon(a.lerp(b,.5)+normal*(radius-.15),cover)
			and not Geometry2D.is_point_in_polygon(a.lerp(b,.5)+normal*(radius+.15),cover),
			"capsule side is exactly the swept contact width even at oblique heading")
		check(Geometry2D.is_point_in_polygon(a-a.direction_to(b)*(radius-.15),cover),"start cap follows the swept contact")
	check(ENEMY.PROJECTILE_CONTACT_RADIUS==15.0 and BOSS.SHOT_CONTACT_RADIUS == 15.0,
		"ordinary ranged and each separate Boss path use gameplay's 30px full contact width")
	check(is_equal_approx(ENEMY.SPIDER_SHOT_SPEED*ENEMY.SPIDER_SHOT_SECONDS,322.0)
		and is_equal_approx(ENEMY.WATER_SHOT_SPEED*ENEMY.WATER_SHOT_SECONDS,330.0),
		"straight path extent shares authored speed and lifetime")
	var field := (load(WILDS) as PackedScene).instantiate()
	field.field_seed = 26
	field._seed_prepared = true
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	await process_frame
	check(field.startup_complete,"Wilds startup")
	field.activate_stage()
	field.set_physics_process(false)
	if capture:
		check(is_instance_valid(field.hd_view),"HD capture attached")
	var at: Vector2 = field.player.position
	var offsets := [Vector2(-55,0),Vector2(130,95),Vector2(-180,-120),Vector2(-75,-40),
		Vector2(60,20),Vector2(165,-65),Vector2(-170,110)]
	for kinds in [[0,1,2],[3,4,5,6]]:
		var samples := []
		for k in kinds:
			var row = field.enemy_config.row_for_kind(k)
			var entry: Dictionary = field.add_enemy_at(row,at+offsets[k])
			var enemy: ENEMY = entry.body
			enemy.aim = enemy.position.direction_to(at)
			enemy.locked_target = field.player.global_position
			enemy.state = ENEMY.State.WINDUP
			enemy.remaining = enemy.windup_length()*0.24
			enemy.queue_redraw()
			samples.append(enemy)
			check(not enemy.windup_snapshot().is_empty(),"active "+str(k))
		await shot("field_"+str(kinds[0]))
		for enemy: ENEMY in samples:
			enemy.interrupt_windup(enemy.attack_token,0.5)
			check(enemy.windup_snapshot().is_empty(),"interrupted "+str(enemy.kind))
			enemy.visible = false
			enemy.art.modulate.a = 0.0
	field._enter_chamber({"id":"test_rift","key":field.active_key,"style":0,"position":at,"label":"首领"})
	var boss: BOSS = field.boss
	boss.preparation = 0.0
	boss.aim = Vector2.DOWN
	boss.elapsed = 0.84
	boss.locked = true
	boss.queue_redraw()
	check(is_equal_approx(float(boss.windup_snapshot().remaining),0.16),"dash countdown")
	await shot("dash")
	boss.phase = BOSS.Phase.AIM_FAN
	boss.elapsed = 1.04
	boss.add_zone(boss.body.position+Vector2(-158,184),63,1.2,2.0)
	boss.zones[0].remaining = 2.35
	boss.queue_redraw()
	check(is_equal_approx(float(boss.zones[0].warning),1.2),"zone warning duration")
	await shot("fan")
	if capture and is_instance_valid(field.hd_view):
		check(field.hd_view.world_view.ground_effect_overlay.position.is_equal_approx(
			field.hd_view.world_view.world_at(field.player.position)+Vector3.UP*0.035),"ground capture follows player across chamber")
	field.queue_free()
	await process_frame
	await process_frame
	print("WARNING_INK ",total-failures,"/",total)
	quit(int(failures != 0))

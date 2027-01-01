extends SceneTree
## -- --migration-test [--capture]; graphics evidence stays outside tracked sources.
const ENEMY := preload("res://scripts/field_enemy.gd")
const ARRIVAL := preload("res://scripts/world_events/enemy_arrival_fx.gd")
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

func check_arrival_redraw() -> void:
	var fx := ARRIVAL.new()
	root.add_child(fx)
	await process_frame
	await physics_frame
	for at in [0.15, 0.45, 0.80]:
		fx.set_progress(at)
	check(is_equal_approx(fx.progress, 0.8), "successive updates retain the latest arrival state")
	check(process_frame.is_connected(fx.queue_redraw), "redraw waits for presentation during physics")
	await process_frame
	await process_frame
	check(not process_frame.is_connected(fx.queue_redraw), "redraw request is not a permanent listener")
	await physics_frame
	fx.set_progress(1.2)
	check(fx.progress == 1.0, "last partial step clamps to the end")
	var old: WeakRef = weakref(fx)
	fx.queue_free()
	await process_frame
	await process_frame
	check(old.get_ref() == null, "retiring an arrival releases its pending request")

func check_arrival_visibility() -> void:
	var fx := ARRIVAL.new()
	fx.position = Vector2(-4000, -4000)
	root.add_child(fx)
	fx.set_progress(0.41)
	await process_frame
	await process_frame
	check(not fx._ring_ready and fx.get_child_count() == 0, "offscreen ink waits without allocating dust")
	fx.position = Vector2(-12, 50)
	fx.set_progress(0.5)
	await process_frame
	await process_frame
	check(fx._ring_ready and is_instance_valid(fx._dust_layer) and fx._dust_layer.visible,
		"view edge reveals a partially visible ring in its current phase")
	fx.set_progress(0.56)
	fx.set_progress(0.68)
	await process_frame
	check(is_equal_approx(fx.self_modulate.a, 1.0 - smoothstep(0.48, 0.94, 0.68)),
		"cached ring follows final physics progress")
	fx.set_progress(0.72)
	check(fx._dust_layer and not fx._dust_layer.visible and fx.self_modulate.a > 0.0,
		"dust disappears before ring")
	fx.set_progress(0.96)
	check(fx.self_modulate.a == 0.0, "cached ring fully fades")
	fx.set_progress(0.15)
	await process_frame
	await process_frame
	check(not fx._ring_ready and fx.self_modulate.a == 1.0, "replaying an entrance resets fade")
	fx.queue_free()
	await process_frame

func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	capture = "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	await check_arrival_redraw()
	await check_arrival_visibility()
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
			if k == 4:
				enemy.begin_windup(field.player.global_position)
				check(enemy.windup_snapshot().is_empty(), "contact-only radish has no warning")
				enemy.set_farm_elite()
			enemy.begin_windup(field.player.global_position)
			enemy.remaining = enemy.windup_length()*0.24
			enemy.update_art()
			enemy.queue_redraw()
			samples.append(enemy)
			check(not enemy.windup_snapshot().is_empty(),"active "+str(k))
		_check_snow(field, samples[0])
		await shot("field_"+str(kinds[0]))
		for enemy: ENEMY in samples:
			enemy.interrupt_windup(enemy.attack_token,0.5)
			check(enemy.windup_snapshot().is_empty(),"interrupted "+str(enemy.kind))
			enemy.visible = false
			enemy.art.modulate.a = 0.0
	field._enter_chamber({"id":"test_rift","key":field.active_key,"style":0,"position":at,"label":"首领"})
	var boss: BOSS = field.boss
	boss.preparation = 0.0
	for i in 55:
		boss.advance(1.0/60.0, field.player, field.hurt.bind(boss.body), field.burst)
	var warning := boss.windup_snapshot()
	check(boss.manor != null and boss.manor.action == "lord" and not warning.is_empty(), "Wilds opening summon telegraph")
	boss.advance(1.0/60.0, field.player, field.hurt.bind(boss.body), field.burst)
	var later := boss.windup_snapshot()
	check(not warning.is_empty() and not later.is_empty() and later.token == warning.token
		and is_equal_approx(float(warning.remaining)-float(later.remaining), 1.0/60.0), "summon countdown follows combat time")
	await shot("granary")
	if capture and is_instance_valid(field.hd_view):
		var world = field.hd_view.world_view
		var overlay: MeshInstance3D = world.ground_effect_overlay
		check(world.granary != null and overlay.position.is_equal_approx(world.world_at(field._rift_arena.get_center())+Vector3.UP*0.035),
			"ground warnings stay centered on the granary")
		check((overlay.mesh as QuadMesh).size.x >= field._rift_arena.size.x * world.UNITS_PER_PIXEL
			and (overlay.mesh as QuadMesh).size.y >= field._rift_arena.size.y * world.UNITS_PER_PIXEL,
			"warning surface covers both ends of the chamber")
	field.queue_free()
	await process_frame
	await _check_attack("capital_05_boss", true)
	await _check_attack("trade_road_02_boss", false)
	await preload("res://tests/support/release_fixture.gd").finish(self)
	print("WARNING_INK ",total-failures,"/",total)
	quit(int(failures != 0))

func _check_snow(field: Node, actor: CanvasItem) -> void:
	if not is_instance_valid(field.hd_view):
		return
	var world = field.hd_view.world_view
	var weather = world.weather
	var night: float = world.night_amount
	var dusk: float = world.dusk_amount
	var previous: float = weather.snow_cover
	world.night_amount = 1.0
	world.dusk_amount = 0.0
	weather.snow_cover = 1.0
	var snow := INK.WARNINGS._contrast(actor)
	check(snow.x == 1.0 and snow.y > 0.0 and snow.y < 1.0, "snow night at "+str(actor.get_path()))
	weather.snow_cover = 0.0
	check(INK.WARNINGS._contrast(actor) == Vector2(0, 1), "dark ground at "+str(actor.get_path()))
	world.night_amount = 0.0
	world.dusk_amount = 1.0
	var twilight := INK.WARNINGS._contrast(actor)
	check(twilight.y > 0.0 and twilight.y < 1.0, "dusk at "+str(actor.get_path()))
	world.dusk_amount = 0.0
	check(INK.WARNINGS._contrast(actor) == Vector2.ZERO, "daylight at "+str(actor.get_path()))
	weather.snow_cover = previous
	world.night_amount = night
	world.dusk_amount = dusk

func _check_attack(id: String, dash: bool) -> void:
	var field := (load("res://scenes/levels/%s.tscn" % id) as PackedScene).instantiate()
	field.save_path = ""
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	var boss: BOSS = field.boss
	boss.preparation = 0.0
	boss.aim = Vector2.DOWN
	boss.locked = true
	if dash:
		boss.phase = BOSS.Phase.AIM_DASH
		boss.elapsed = 0.84
		check(is_equal_approx(float(boss.windup_snapshot().remaining),0.16),"dash countdown")
	else:
		boss.phase = BOSS.Phase.AIM_FAN
		boss.elapsed = 1.04
		boss.add_zone(boss.body.position+Vector2(-158,184),63,1.2,2.0)
		boss.zones[0].remaining = 2.35
		check(is_equal_approx(float(boss.zones[0].warning),1.2),"zone warning duration")
	_check_snow(field, boss)
	boss.queue_redraw()
	await shot("dash" if dash else "fan")
	field.queue_free()
	await process_frame

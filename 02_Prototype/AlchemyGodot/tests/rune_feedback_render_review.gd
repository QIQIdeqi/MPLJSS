extends SceneTree

const STAGE := "res://scenes/skill_test_stage.tscn"
const LOG := preload("res://tests/rune_burst_render_review.gd").RenderLog
const STEP := 1.0 / 60.0
var stage
var world
var faults: Array[String] = []
var captures := ""
var flight_frames: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Use a graphical renderer and --migration-test")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			captures = arg.trim_prefix("--frames=")
	var logger := LOG.new()
	OS.add_logger(logger)
	stage = load(STAGE).instantiate()
	stage.field_seed = 22147
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	var hd: Node = stage.hd_view
	world = hd.world_view
	world.update_view(1.0)
	for in_hd in [true, false]:
		if not in_hd:
			stage.hd_view = null
		await _marks(in_hd)
		for row in [["sk_thunder_salt", "bounce"], ["sk_spirit_gel", "bounce"], ["sk_soul_needle", "pierce"], ["sk_spirit_gel", "pierce"]]:
			await _flight(row[0], row[1], in_hd)
		await _coat_arc(in_hd)
	stage.hd_view = hd
	if not captures.is_empty():
		_save_flights()
	stage.queue_free()
	await process_frame
	OS.remove_logger(logger)
	faults.append_array(logger.faults)
	for fault in faults:
		printerr("RUNE_FEEDBACK_FAIL ", fault)
	print("RUNE_FEEDBACK failures=", faults.size())
	quit(0 if faults.is_empty() else 1)

func _prepare(id: String, rune: String) -> void:
	stage.clear_test_skills()
	stage.set_test_dummy_count(3)
	stage.set_test_rune(rune)
	stage.toggle_test_skill(id)
	for i in 3:
		stage.enemies[i].body.position = stage.player.position + [Vector2(110, 0), Vector2(185, 0), Vector2(290, 110)][i]

func _step() -> void:
	stage._physics_process(STEP)
	await RenderingServer.frame_post_draw

func _badges(hd: bool) -> Array:
	var found := []
	if hd:
		for effect in world.attack_effects.get_children():
			if effect.get_meta("skill_id", "") == "sk_alchemy_echo" and is_instance_valid(effect.echo_badge) and not effect.is_queued_for_deletion():
				found.append(effect.echo_badge)
	else:
		for visual in stage.fallback_skill_visuals:
			if is_instance_valid(visual.node) and visual.state.has("source") and not visual.node.is_queued_for_deletion():
				found.append(visual.node)
	return found

func _marks(hd: bool) -> void:
	_prepare("sk_blast_flask", "echo")
	var manager: SkillManager = stage.test_skills()
	for frame in 100:
		await _step()
		if not _badges(hd).is_empty():
			break
	if _badges(hd).size() != 1:
		faults.append("Blast flask did not place one echo badge, HD=%s" % hd)
		return
	manager.runtime_for(&"sk_blast_flask").cooldown_left = 999.0
	for frame in 15:
		await _step()
	var badge: Sprite2D = _badges(hd)[0]
	if hd:
		_capture(badge, "echo_dummy")
	var at := badge.global_position
	manager.echo.target.body.position += Vector2(58.0, 0.0)
	await _step()
	if badge.global_position.distance_to(at) < 8.0:
		faults.append("Echo did not follow its moving dummy, HD=%s" % hd)
	stage.enemy_config = load("res://levels/first_level_enemies.tres")
	stage.spawn_enemy(0)
	var monster: Dictionary = stage.enemies.back()
	monster.body.position = stage.player.position + Vector2(60.0, -108.0)
	manager.echo_mark(&"sk_blast_flask", monster)
	await _step()
	if _badges(hd).size() != 1 or is_instance_valid(badge) and not badge.is_queued_for_deletion():
		faults.append("Transferring echo left the old badge, HD=%s" % hd)
	if hd and not _badges(hd).is_empty():
		_capture(_badges(hd)[0], "echo_skeleton")
	monster.hp = 0.0
	await _step()
	await _step()
	if not _badges(hd).is_empty():
		faults.append("Dead enemy kept echo badge, HD=%s" % hd)
	manager.echo_mark(&"sk_blast_flask", stage.enemies[0])
	manager.echo_hit(&"sk_thunder_salt", stage.enemies[0])
	await _step()
	if not _badges(hd).is_empty():
		faults.append("A consumed echo badge is still visible, HD=%s" % hd)
	manager.echo_mark(&"sk_blast_flask", stage.enemies[0])
	for tick in 181:
		stage._physics_process(STEP)
	await _step()
	if not _badges(hd).is_empty():
		faults.append("Expired echo badge is still visible, HD=%s" % hd)
	manager.echo_mark(&"sk_blast_flask", stage.enemies[0])
	stage.clear_test_skills()
	await _step()
	if not _badges(hd).is_empty():
		faults.append("Clearing effects kept echo badge, HD=%s" % hd)

func _capture(badge: Sprite2D, title: String) -> void:
	var img: Image = world.get_viewport().get_texture().get_image()
	var rect := Rect2i(Vector2i(badge.position.round()) - Vector2i(18, 18), Vector2i(36, 36))
	var violet := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if not Rect2i(Vector2i.ZERO, img.get_size()).has_point(Vector2i(x,y)):
				continue
			var color := img.get_pixel(x, y)
			if color.b > 0.70 and color.b - color.g > 0.19 and color.r - color.g > 0.10:
				violet += 1
	if violet < 28:
		faults.append("Projected badge missing from rendered pixels: %s (%s)" % [title, violet])
	if not captures.is_empty():
		var area := Rect2i(Vector2i(badge.position) - Vector2i(200, 64), Vector2i(400, 248))
		area = area.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		if area.has_area() and img.get_region(area).save_png(captures.path_join(title + ".png")) != OK:
			faults.append("Could not save " + title)

func _flight(id: String, rune: String, hd: bool) -> void:
	_prepare(id, rune)
	var manager: SkillManager = stage.test_skills()
	var trail: Array[Vector2] = []
	var second_hit := false
	var frames: Array[Image] = []
	var record := hd and not captures.is_empty() and ((id == "sk_spirit_gel" and rune == "bounce") or (id == "sk_soul_needle" and rune == "pierce"))
	var first: Vector2 = stage.enemies[0].body.position
	for i in 110:
		await _step()
		manager.runtime_for(id).cooldown_left = 999.0
		second_hit = second_hit or stage.enemies[1].body._flash_left > 0.0
		for state in manager.active:
			if state.get("rune_flight", "") != rune or state.finished:
				continue
			var at: Vector2 = state.pos
			if record and frames.size() < 3 and at.x - first.x >= [-16.0, 25.0, 58.0][frames.size()]:
				var picture: Image = world.get_viewport().get_texture().get_image()
				var focus: Vector2 = world.screen_at(first.lerp(stage.enemies[1].body.position, 0.5))
				var region := Rect2i(Vector2i(focus.round()) - Vector2i(100, 97), Vector2i(200, 128))
				frames.append(picture.get_region(region))
			if hd:
				for fx in world.attack_effects.get_children():
					if fx.get_meta("skill_id", "") == id and fx.get_meta("event", "") == "flight":
						var state_in_fx: Dictionary = fx._state if id == "sk_thunder_salt" else fx.state
						if is_same(state_in_fx, state) and Vector2(fx.position.x, fx.position.z).distance_to(at * 0.01) < 0.012:
							trail.append(at)
			elif id == "sk_thunder_salt":
				for fx in stage.effects.get_children():
					if fx.has_meta("skill_expansion_fx") and fx.style.kind == "spark" and fx.position.distance_to(at) < 1.2:
						trail.append(at)
			else:
				for visual in stage.fallback_skill_visuals:
					if is_same(visual.state, state) and visual.node is AnimatedSprite2D and is_instance_valid(visual.node):
						if (visual.node.position + Vector2(0, 24)).distance_to(at) < 1.2:
							trail.append(at)
	if not second_hit or trail.size() < 2 or trail.front().distance_to(trail.back()) < 18.0:
		faults.append("%s %s HD=%s samples=%s second_hit=%s" % [id,rune,hd,trail.size(),second_hit])
	print("RUNE_FLIGHT ",id," ",rune," hd=",hd," frames=",trail.size()," second_hit=",second_hit)
	if record:
		flight_frames[rune] = frames

func _save_flights() -> void:
	var sheet := Image.create_empty(608, 260, false, Image.FORMAT_RGB8)
	sheet.fill(Color("#242321"))
	for row in 2:
		var rune := "bounce" if row == 0 else "pierce"
		var frames: Array = flight_frames.get(rune, [])
		if frames.size() != 3:
			faults.append("Missing capture sequence for " + rune)
			return
		for i in 3:
			var frame: Image = frames[i]
			frame.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, frame.get_size()), Vector2i(i * 204, row * 132))
	sheet.resize(1216, 520, Image.INTERPOLATE_NEAREST)
	if sheet.save_png(captures.path_join("rune_flights.png")) != OK:
		faults.append("Could not save flight captures")

func _coat_arc(hd: bool) -> void:
	stage.clear_test_skills()
	stage.set_test_dummy_count(3)
	stage.set_test_rune("bounce")
	stage.equip_test_combo(&"combo_thunder_coat")
	stage.prepare_test_condition(&"combo_thunder_coat")
	var points: Array[Vector2] = []
	var landed := false
	for frame in 35:
		await _step()
		var effects: Variant = world.combo_effects if hd else stage.combo_fx_canvas
		if not is_instance_valid(effects):
			continue
		var scene: Variant = effects._fx
		for state in scene._live.values():
			if state.get("phase") == "arc_projectile" and scene.shapes.size() > 0:
				points.append(state.target)
		for clip in scene._clips:
			if clip.get("phase") == "arc_impact":
				landed = true
	if points.size() < 2 or points.front().distance_to(points.back()) < 15.0 or not landed:
		faults.append("Coat returning arc HD=%s frames=%d impact=%s" % [hd, points.size(), landed])
	print("RUNE_FLIGHT combo_thunder_coat hd=",hd," frames=",points.size()," impact=",landed)

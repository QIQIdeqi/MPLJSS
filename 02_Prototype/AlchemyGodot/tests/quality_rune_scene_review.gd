extends SceneTree

const STEP := 1.0 / 60.0
const FX := "quality_rune_fx"
const NEEDLE := "sk_soul_needle"
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
var failures := 0
var checks := 0
var shots := ""
var stage

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("RUNE_SCENE_FAIL ", label)
	return ok

func visual(event: String) -> Node:
	var parent: Node = stage.hd_view.world_view.attack_effects if is_instance_valid(stage.hd_view) else stage.effects
	for effect in parent.get_children():
		if effect.get_meta("skill_id","") != FX or effect.is_queued_for_deletion():
			continue
		if effect.art.event_name == event and not effect.art.state.get("finished",false):
			return effect
	return null

func step_until(event: String, limit := 180) -> Node:
	for frame in limit:
		stage.advance_combat_skills(STEP, false)
		var fx := visual(event)
		if fx:
			return fx
	return null

func inspect_fx(event: String, fx: Node) -> void:
	if not check(is_instance_valid(fx), event + " reached the current scene"):
		return
	fx.art.render(0.06)
	check(fx.art.sprites.any(func(s): return s.visible and s.texture != null and s.region_rect.has_area()), event + " drew PixelFX frames")

func capture(label: String) -> void:
	if shots.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(shots.path_join(label+".png")) == OK, label + " screenshot")

func configure(host: String, rune: String, slot: int) -> bool:
	return check(stage.configure_quality_test([host],[{"host":host,"rune":rune,"level":1,"slot":slot}]), host + " equips " + rune)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			shots = arg.trim_prefix("--capture-dir=")
	if not shots.is_empty() and DisplayServer.get_name() == "headless":
		quit(2)
		return
	change_scene_to_file("res://scenes/skill_test_stage.tscn")
	await scene_changed
	stage = current_scene
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage._build_panel.hide()
	stage.test_basic_attack = false
	if configure(NEEDLE,"link",0):
		var cord := step_until("link")
		inspect_fx("link",cord)
		var pulse := step_until("link_hit")
		inspect_fx("link_hit",pulse)
		if cord and pulse:
			check(stage.enemies.filter(func(e): return e.hp < e.max_hp).size() >= 2,"two practice targets lost health")
			var receiver: Node2D = pulse.art.state.target_body
			var old_at := receiver.position
			receiver.position += Vector2(20,8)
			cord.art.render(0.01)
			pulse.art.render(0.01)
			check(pulse.art.aim == receiver.position and receiver.position in [cord.art.aim,cord.art.source],
					"the strand and traveling pulse track the moving recipient together")
			receiver.position = old_at
			await capture("arena-link")
	for host in ["sk_fireball","sk_fireball_v1"]:
		var rune := "tracking" if host=="sk_fireball" else "collision"
		if configure(host,rune,1):
			for frame in 12:
				stage.advance_combat_skills(STEP, false)
				if native(host) != null:
					break
			var cast := native(host)
			if check(cast != null, host + " native renderer"):
				check(cast.paint.state.has("track_left" if rune=="tracking" else "path_left"),host+" native path")
				await capture("arena-" + rune)
	for host: String in RUNES.WHITELIST.trap:
		if host != RUNES.CHART.base_id(host):
			continue
		if configure(host, "trap", 1):
			await check_trapped_skill(host)
	for aura in ["film","slowfield"]:
		if configure(NEEDLE,aura,0):
			var effect := step_until(aura)
			inspect_fx(aura,effect)
			if effect:
				if aura == "slowfield":
					await check_slowfield(effect)
					continue
				var before: Vector2 = stage.player.position
				stage.player.position = before + Vector2(35,-10)
				check(effect.art.state.source_body.position == stage.player.position, aura + " follows its bearer")
				await capture("arena-" + aura)
	stage.configure_quality_test([], [])
	check(visual("link") == null and visual("trap") == null,"clearing the loadout clears active rune art")
	await _field()
	print("RUNE_SCENE checks=%d failures=%d display=%s" % [checks,failures,DisplayServer.get_name()])
	quit(1 if failures else 0)

func check_slowfield(effect: Node) -> void:
	var runes = stage.quality_battle.runes
	var art = effect.art
	var radius := float(runes.SLOWFIELD_RADIUS)
	var first_pos: Vector2 = stage.player.position
	var record := not shots.is_empty() and "--slowfield-sequence" in OS.get_cmdline_user_args()
	effect.set_process(false)
	var ring: Node = art.sprites[0]
	var canvas := ring is Sprite2D
	var width: float = ring.transform.x.length() if canvas else ring.transform.basis.x.length()
	width *= ring.region_rect.size.x * (1.0 if canvas else ring.pixel_size * 100.0)
	check(ring.texture == art.RUNE_ART.FLOW_RING and is_equal_approx(width, radius * 2.0),
			"slow field uses the complete PixelFX ring at gameplay diameter")
	var all_active := true
	var matches_gameplay := true
	for frame in 133:
		if frame == 12:
			Input.action_press("move_right")
		if frame == 57:
			Input.action_release("move_right")
		stage.player._physics_process(STEP)
		stage.advance_combat_skills(STEP, false)
		var active: bool = not runes.slowed.is_empty()
		if is_instance_valid(effect) and not effect.is_queued_for_deletion():
			effect._process(STEP)
		matches_gameplay = matches_gameplay and (is_instance_valid(effect) and not effect.is_queued_for_deletion()) == active
		if frame < 118:
			all_active = all_active and active and visual("slowfield") == effect and art.source.is_equal_approx(stage.player.position)
		if frame == 60:
			var pos: Vector2 = stage.player.position
			check(pos.distance_to(first_pos) > 20 and art.source.is_equal_approx(pos), "ring follows actual walking")
			var rim := pos + Vector2.RIGHT * radius
			check(is_equal_approx(runes.projectile_speed_scale(rim), 0.65)
					and is_equal_approx(runes.projectile_speed_scale(rim + Vector2.RIGHT), 1.0),
					"enemy projectiles slow at the rim and resume beyond it")
			var enemy: Dictionary = stage.enemies[0]
			var original: Vector2 = enemy.body.position
			enemy.body.position = rim - Vector2.RIGHT
			var inside: float = runes.enemy_speed_scale(enemy)
			enemy.body.position = rim + Vector2.RIGHT
			check(is_equal_approx(inside, 0.65) and is_equal_approx(runes.enemy_speed_scale(enemy), 1.0),
					"enemies cross the same visible boundary as projectiles")
			enemy.body.position = original
			await capture("arena-slowfield")
		if record and frame % 2 == 0:
			await capture("slowfield-%03d" % frame)
	check(all_active, "the ring stays visible throughout the active interval")
	check(matches_gameplay, "rendering ends on the same simulation step as the slow field")
	check(runes.slowed.is_empty() and visual("slowfield") == null
			and is_equal_approx(runes.projectile_speed_scale(stage.player.position), 1.0),
			"the rim and the slowdown expire together")

func native(host: String, event := "distill") -> Node:
	var layer: Node = stage.hd_view.world_view.attack_effects if is_instance_valid(stage.hd_view) else stage.effects
	for fx in layer.get_children():
		if fx.get_meta("skill_id","") == host and fx.get_meta("event","") == event and fx.visible and not fx.is_queued_for_deletion():
			return fx
	return null

func check_trapped_skill(host: String) -> void:
	stage._clear_test_pursuit()
	var planted_at: Vector2 = stage.player.position
	for index in stage.enemies.size():
		stage.enemies[index].body.position = planted_at + Vector2(145 + index * 26, -28 + index * 26)
	var victim: Dictionary = stage.enemies[0]
	victim.anchored = false
	var caster := planted_at
	for index in range(1, stage.enemies.size()):
		stage.enemies[index].body.position = planted_at + Vector2(650.0 + index * 28.0, 0.0)
	var mine := step_until("trap")
	inspect_fx("trap", mine)
	if not is_instance_valid(mine):
		return
	planted_at = mine.art.source
	var distance := planted_at.distance_to(caster)
	check(distance >= 0.6 * 64.0 - 0.01 and distance <= 4.0 * 64.0 + 0.01 and stage._gate_walk_clear(caster, planted_at),
		host + " randomly arms on reachable ground around the player")
	check(is_equal_approx(mine.art.state.get("radius", 0.0), 112.0), host + " arms the full level-one detection radius")
	victim.body.position = planted_at + Vector2(116, 0)
	stage.player.position = planted_at + Vector2(-84,32)
	for frame in 18:
		stage.advance_combat_skills(STEP, false)
	check(visual("trap") != null and native(host) == null and stage.build_hits == 0, host + " stays armed without casting or hitting")
	await capture("arena-trap-" + host)
	victim.body.position = planted_at + Vector2(18,4)
	inspect_fx("trap trigger", step_until("trap_fire"))
	check(visual("trap") == null, host + " triggered trap no longer armed")
	var cast := native(host)
	if check(cast != null, host + " trigger starts a native renderer"):
		check(cast.paint.state.origin.is_equal_approx(planted_at), host + " originates from its seal")
		var painted := false
		for frame in 20:
			stage.advance_combat_skills(STEP, false)
			cast.paint.sample(STEP)
			var sprite := native(host, "distill_hit") if host == "sk_blast_flask" else cast
			if sprite != null and sprite.visible and sprite.paint.cursor > 0:
				painted = true
				break
		check(painted, host + " native art visible")
		await capture("arena-triggered-" + host)

func _field() -> void:
	var profile := ProfileStore.new()
	var file := ConfigFile.new()
	var path := "user://rune-visual-%d.cfg" % Time.get_ticks_usec()
	profile.setup(file,path)
	file.set_value("quality_skills","stock",{NEEDLE:1})
	file.set_value("tutorial","brew_introduced",true)
	if not check(profile.set_quality_loadout([NEEDLE]),"prepare a real skill in the village"):
		return
	var village = load("res://scenes/levels/village_greyford.tscn").instantiate()
	village.save_path = path
	change_scene_to_node(village)
	await scene_changed
	village.on_entry_confirmed(&"greyford_01",[])
	stage = current_scene
	if not check(stage != village and stage.quality_battle != null,"village enters Greyford outskirts"):
		return
	if not check(stage.quality_battle.active == [NEEDLE],"the field loaded the prepared skill"):
		return
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	var runes = stage.quality_battle.runes
	var uid := str(runes.next_item)
	runes.next_item += 1
	runes.instances[uid] = {"rune":"link","level":1}
	check(runes.relocate(uid,NEEDLE,0),"bind link through the field's inventory")
	var row = stage.enemy_config.row_for_kind(stage.FIELD_ENEMY.Kind.SLIME)
	var at: Vector2 = stage.player.position
	stage.add_enemy_at(row,at+Vector2(64,-29),5.0)
	stage.add_enemy_at(row,at+Vector2(-75,35),5.0)
	inspect_fx("field link",step_until("link"))
	inspect_fx("field transfer",step_until("link_hit"))
	await capture("field-link")

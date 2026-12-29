extends SceneTree

# Capture the renderer that actually received the battle event. Its visual time
# advances in fixed steps so GPU readback time cannot change the captured pose.
const PURE := "resonance_ultimate_fx"
const MIXED := "resonance_mixed_fx"
const FUSION := preload("res://scripts/run/quality_fusion.gd")
const FLOAT_TEXT := preload("res://scripts/fx/combat_float_text.gd")
const BASE_FPS := 24
const FAMILIES := ["star", "tide", "crystal", "aether"]
const OFFSETS := [Vector2(-194, -60), Vector2(176, -74), Vector2(-104, 90), Vector2(141, 54), Vector2(43, -116)]
const KEYFRAMES_24 := {8:"windup", 14:"impact", 20:"crest", 30:"release"}

var stage
var output_dir := ""
var sequence := false
var fps := BASE_FPS
var keyframes := {}
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(value: bool, message: String) -> bool:
	checks += 1
	if not value:
		failures += 1
		printerr("ULTIMATE_FX_FAIL ", message)
	return value

func run() -> void:
	var options := OS.get_cmdline_user_args()
	var pure_only := options.has("--pure-only")
	fps = 60 if options.has("--fps60") else BASE_FPS
	sequence = options.has("--sequence") or fps == 60
	for frame: int in KEYFRAMES_24:
		keyframes[roundi(float(frame * fps) / BASE_FPS)] = KEYFRAMES_24[frame]
	for option in options:
		if option.begins_with("--capture-dir="):
			output_dir = option.trim_prefix("--capture-dir=").replace("\\", "/")
	if not output_dir.is_empty():
		if not check(DisplayServer.get_name() != "headless", "screenshots require a graphics display") or not check(DirAccess.make_dir_recursive_absolute(output_dir) == OK, "capture directory is writable"):
			quit(1)
			return
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	current_scene.get_node("Actions/SkillTest").pressed.emit()
	await scene_changed
	stage = current_scene
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.get_node("Interface").hide()
	# scene_changed fires before Camera2D has had its first physics update.
	# Headless runs otherwise complete their entire timeline in the menu's canvas transform.
	await physics_frame
	await process_frame
	for family: String in FAMILIES:
		await pure_case(family)
		if not pure_only:
			await mixed_cases(family)
	await check_preset_change()
	await held_charge()
	if not pure_only:
		var stock: Array = stage.BUILD_PRESETS.star_5.duplicate()
		await formal_entry(stock)
	print("ULTIMATE_FX_REVIEW checks=%d failures=%d display=%s" % [checks, failures, DisplayServer.get_name()])
	quit(0 if failures == 0 else 1)

func effect_layer() -> Node:
	return stage.hd_view.world_view.attack_effects if is_instance_valid(stage.hd_view) else stage.effects

func effects_for(id: String, event: String = "") -> Array[Node]:
	var found: Array[Node] = []
	for item in effect_layer().get_children():
		if item.is_queued_for_deletion() or item.get_meta("skill_id", "") != id:
			continue
		if event.is_empty() or item.art.event_name == event:
			found.append(item)
	return found

func tick_art(id: String, delta: float) -> void:
	for item in effects_for(id):
		item.set_process(false)
		item._process(delta)

func textured(effect: Node) -> bool:
	for sprite in effect.art.sprites:
		if sprite.visible and sprite.texture != null and sprite.region_rect.has_area() and sprite.modulate.a > 0.01:
			return true
	return false

func check_animation(effect: Node, label: String, winding: bool) -> ColorRect:
	var layer := effect.get_node_or_null("FieldAnimation") as CanvasLayer
	var screen := effect.get_node_or_null("FieldAnimation/Frame") as ColorRect
	if not check(layer != null and screen != null and screen.is_visible_in_tree(), label + " visible field animation"):
		return null
	# The battle subviewport can use a logical size override at non-native resolutions.
	var bounds := effect.get_viewport().get_visible_rect()
	var area := screen.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, screen.size)
	check(bounds.has_area() and area.grow(0.5).encloses(bounds), label + " covers the battle viewport")
	check(screen.mouse_filter == Control.MOUSE_FILTER_IGNORE, label + " does not intercept clicks")
	var shader := screen.material as ShaderMaterial
	if not check(shader != null and shader.shader != null, label + " material is bound"):
		return null
	var beat: Variant = shader.get_shader_parameter("beat")
	var pivot: Variant = shader.get_shader_parameter("pivot")
	var aspect: Variant = shader.get_shader_parameter("aspect")
	check(beat is float and ((-1.0 <= beat and beat < 0.0) if winding else (0.0 <= beat and beat <= 1.0)), label + " signed animation phase")
	check(pivot is Vector2 and Rect2(0, 0, 1, 1).has_point(pivot), label + " normalized origin on screen")
	check(aspect is float and is_equal_approx(aspect, bounds.size.aspect()), label + " matches the viewport proportions")
	return screen

func prepare(key: String) -> bool:
	stage.set_test_dummy_count(5)
	if not check(stage.configure_quality_test(stage.BUILD_PRESETS[key], []), "configure " + key):
		return false
	for index in OFFSETS.size():
		var target: Dictionary = stage.enemies[index]
		target.body.position = stage.player.position + OFFSETS[index]
		target.hp = 2000.0
		target.max_hp = 2000.0
	if is_instance_valid(stage.hd_view):
		stage.hd_view.world_view.update_view(0)
	else:
		stage.camera.make_current()
		stage.update_camera(0)
		stage.camera.force_update_scroll()
	return true

func pure_case(family: String) -> void:
	if not prepare(family + "_5"):
		return
	var battle = stage.quality_battle
	var visible: Array = FUSION.visible_enemies(stage)
	if not check(visible.size() == stage.enemies.size(), "%s five actors must project inside %s; hero=%s camera=%s enemy=%s" % [family, stage.get_viewport_rect(), FUSION.GUIDE.project(stage, stage.player.position), stage.camera.position, FUSION.GUIDE.project(stage, stage.enemies[0].body.position)]):
		return
	var event := "ultimate_" + family
	var before: float = stage.enemies[0].hp
	battle.advance(19.50, true)
	check(effects_for(PURE).is_empty(), family + " does not erupt early")
	var peak_visible := false
	var windup_visible := false
	var max_release_nodes := 0
	var max_sprites := 0
	var fx_layer := effect_layer()
	var arrivals := {}
	var on_added := func(item: Node) -> void:
		if item.get_meta("skill_id", "") == PURE:
			var name_tag: String = item.get_meta("event", "")
			arrivals[name_tag] = int(arrivals.get(name_tag, 0)) + 1
	fx_layer.child_entered_tree.connect(on_added)
	var step := 1.0 / fps
	var hit_frame := roundi(fps * 0.5)
	var buildup: ColorRect
	var blast: ColorRect
	for frame in range(1, roundi(2.25 * fps) + 1):
		var labels: Array = stage.hd_view.world_view.damage_numbers if is_instance_valid(stage.hd_view) else stage._combat_popups
		var count_before := labels.size()
		battle.advance(step, true)
		tick_art(PURE, step)
		var pulse := effects_for(PURE, event)
		max_release_nodes = maxi(max_release_nodes, pulse.size())
		if frame < hit_frame:
			var warning := effects_for(PURE, event + "_windup")
			if warning.size() == 1 and textured(warning[0]):
				windup_visible = true
			if keyframes.get(frame) == "windup":
				check(is_equal_approx(float(stage.enemies[0].hp), before), family + " buildup does not hit")
				if check(warning.size() == 1, family + " one windup at the cue"):
					buildup = check_animation(warning[0], family + " windup", true)
		elif pulse.size() == 1 and textured(pulse[0]):
			var art = pulse[0].art
			max_sprites = maxi(max_sprites, art.sprites.size())
			if not peak_visible:
				check(frame == hit_frame, family + " visible impact on the first damage frame")
				blast = check_animation(pulse[0], family + " release", false)
				# Recycled labels are already in the tree. Count receipts from this frame only.
				var numbers := labels.slice(count_before).filter(func(item): return item.get_meta(&"combat_text_tier", FLOAT_TEXT.Tier.STATUS) != FLOAT_TEXT.Tier.STATUS)
				check(numbers.size() == OFFSETS.size() and numbers.all(func(n): return n.is_visible_in_tree() and n.scale.x >= 1.0),
						family + " displays all five numbers on the actual release frame")
				var contacts := 0
				for sprite in art.sprites:
					if sprite.visible and sprite.texture == art._sheet("star_spark") and sprite.modulate.a > 0.0:
						contacts += 1
				check(contacts == OFFSETS.size() and stage.enemies.all(func(e): return e.hp < e.max_hp),
						family + " flashes on all five targets in the first damage frame")
				if family in ["crystal", "aether"]:
					check(art.state.get("source_body") == stage.player, family + " can recall to the moving caster")
			peak_visible = true
		if not output_dir.is_empty() and (keyframes.has(frame) or sequence and frame <= fps * 2):
			await capture_frame(family, frame)
	check(windup_visible and peak_visible, family + " renders textured buildup and release")
	check(max_sprites <= 3 + 2 * FUSION.MAX_IMPACT_POINTS, family + " limits the field effect and target accents")
	check(int(arrivals.get(event + "_windup", 0)) == 1 and int(arrivals.get(event, 0)) == 1 and max_release_nodes == 1, family + " five targets share one release")
	check(battle.beat == 1 and stage.enemies.all(func(e): return e.hp < e.max_hp), family + " hits all five at the same release")
	check(effects_for(PURE).is_empty(), family + " presentation ends")
	fx_layer.child_entered_tree.disconnect(on_added)
	await process_frame
	check(not is_instance_valid(buildup) and not is_instance_valid(blast), family + " frees both screen passes")

func capture_frame(family: String, frame: int) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if keyframes.has(frame) and family in FAMILIES:
		check(image.save_png(output_dir.path_join(family + "-" + keyframes[frame] + ".png")) == OK, family + " saves " + keyframes[frame])
	if sequence and frame <= fps * 2:
		var width := mini(900, image.get_width())
		var height := roundi(float(image.get_height()) * width / image.get_width())
		image.resize(width, height, Image.INTERPOLATE_BILINEAR)
		check(image.save_jpg(output_dir.path_join("%s-%03d.jpg" % [family, frame]), 0.91) == OK, "%s frame %d" % [family, frame])

func mixed_cases(family: String) -> void:
	for shape in ["41", "32", "311", "221", "2111"]:
		var key: String = family + "_" + shape
		if not prepare(key):
			return
		var battle = stage.quality_battle
		battle.advance(20.0, true)
		# A silent skill uses the first reserved fusion slot at 1.6s.
		if shape == "2111":
			battle.advance(1.61, true)
		var action: String = {"41":"boost","32":"relay_set","311":"domain_open","221":"joint_set","2111":"blend"}[shape]
		var found := effects_for(MIXED, "reaction_" + action)
		if check(found.size() == 1, key + " launches the expected reaction"):
			if sequence and not output_dir.is_empty():
				for frame in range(1, 4):
					tick_art(MIXED, 0.04)
					await capture_frame(key, frame)
			else:
				tick_art(MIXED, 0.12)
			check(found[0].art.state.get("shape") == shape and (textured(found[0]) or found[0].art.surfaces_used > 0), key + " draws textures for this configuration")
			check(not found[0].has_node("FieldAnimation"), key + " mixed resonance does not take over the screen")
			if family == "star" and not output_dir.is_empty():
				await process_frame
				await RenderingServer.frame_post_draw
				var path := output_dir.path_join("mixed-" + key + ".png")
				check(root.get_texture().get_image().save_png(path) == OK, key + " captures mixed at 120 ms")
			if sequence and not output_dir.is_empty():
				for frame in range(4, 26):
					tick_art(MIXED, 0.04)
					await capture_frame(key, frame)
		check(battle.window_left > 0 and effects_for(PURE).is_empty(), key + " enters its window")
		tick_art(MIXED, 3.0)

func check_preset_change() -> void:
	if not prepare("star_5"):
		return
	var battle = stage.quality_battle
	battle.preview_charge()
	var old: Dictionary = battle.windup_visual
	if not check(not old.is_empty(), "practice button starts the windup"):
		return
	var warning := effects_for(PURE, "ultimate_star_windup")
	if not check(warning.size() == 1, "practice button creates one buildup"):
		return
	var old_screen := warning[0].get_node_or_null("FieldAnimation/Frame")
	if not prepare("tide_5"):
		return
	tick_art(PURE, 1.0 / fps)
	check(old.get("finished", false) and effects_for(PURE).is_empty(), "changing preset retires the old windup")
	check(stage.quality_battle.elapsed == 0.0, "new preset starts with a fresh charge")
	await process_frame
	check(not is_instance_valid(old_screen), "preset change removes the screen animation")

func held_charge() -> void:
	if not prepare("crystal_5"):
		return
	for enemy in stage.enemies:
		enemy.invulnerable = true
	var battle = stage.quality_battle
	battle.advance(20.0, true)
	check(battle.beat == 0 and effects_for(PURE, "ultimate_crystal").is_empty(), "no release against only invulnerable targets")
	var charge: float = battle.elapsed
	paused = true
	stage.set_physics_process(true)
	await physics_frame
	await physics_frame
	stage.set_physics_process(false)
	paused = false
	check(is_equal_approx(charge, battle.elapsed) and battle.beat == 0, "paused stage holds the charged state")
	stage.enemies[0].invulnerable = false
	battle.advance(1.0 / fps, true)
	var pulse := effects_for(PURE, "ultimate_crystal")
	if not check(battle.beat == 1 and pulse.size() == 1, "a legal target releases stored charge exactly once"):
		return
	var blast := check_animation(pulse[0], "stored charge", false)
	if blast == null:
		return
	# Unlike the capture loop, this playback still processes on the scene clock.
	var material := blast.material as ShaderMaterial
	var beat: Variant = material.get_shader_parameter("beat")
	paused = true
	await process_frame
	await process_frame
	check(is_instance_valid(blast) and material.get_shader_parameter("beat") == beat, "pause freezes the field animation")
	paused = false

func formal_entry(stock: Array) -> void:
	var path := "user://resonance_visual_%d.cfg" % Time.get_ticks_usec()
	var cfg := ConfigFile.new()
	var profile := ProfileStore.new()
	profile.setup(cfg, path)
	var amounts := {}
	for id in stock:
		amounts[id] = 1
	cfg.set_value("quality_skills", "stock", amounts)
	if not check(profile.set_quality_loadout(stock) and profile.save_profile(), "isolated village loadout"):
		return
	# Enter the production field with the same stock and paid-entry transaction
	# as a village departure. Injection also covers the in-memory migration mode.
	var field = load("res://scenes/levels/greyford_01.tscn").instantiate()
	field.save_path = path
	field.save = cfg
	field.stage_active = false
	field.field_seed = 813598
	change_scene_to_node(field)
	await scene_changed
	stage = current_scene
	if not check(stage == field and field.startup_complete and field.quality_battle != null and field.quality_battle.planned == stock, "production field loaded all five departure skills"):
		return
	if not check(stage._commit_skill_departure(&"greyford_01", stock), "formal stock transaction accepted"):
		return
	stage.activate_stage()
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	await physics_frame
	await process_frame
	for level in range(2, 5):
		stage.xp = stage.xp_needed()
		stage._physics_process(0.016)
		stage._physics_process(stage.LEVEL_ALCHEMY_AUTO_DELAY)
		if not check(stage.skill_alchemy_open() and paused, "automatic rune reward at level %d" % level):
			return
		stage.quality_rune_panel._process(1.3)
		if not check(preload("res://tests/support/rune_draft_fixture.gd").equip_then_remove(stage.quality_rune_panel)
				and not paused and not stage.quality_battle.runes.has_pending(), "resume with unmodified ultimate"):
			return
	var target: Dictionary = stage.add_enemy_at(stage.enemy_config.row_for_kind(stage.FIELD_ENEMY.Kind.SLIME), stage.player.position + Vector2(67, 5), 20.0)
	var battle = stage.quality_battle
	var hp_before: float = target.hp
	if is_instance_valid(stage.hd_view):
		stage.hd_view.world_view.update_view(0)
	else:
		stage.camera.make_current()
		stage.update_camera(0)
		stage.camera.force_update_scroll()
	battle.advance(19.60 - battle.elapsed, true)
	check(effects_for(PURE, "ultimate_star_windup").size() == 1, "field buildup reaches the native renderer")
	battle.advance(0.40, true)
	var blasts := effects_for(PURE, "ultimate_star")
	if check(blasts.size() == 1, "field release reaches the same renderer as the arena"):
		tick_art(PURE, 0.12)
		check_animation(blasts[0], "field release", false)
		check(textured(blasts[0]) and target.hp < hp_before, "field impact has both PixelFX and damage")
		if not output_dir.is_empty():
			await process_frame
			await RenderingServer.frame_post_draw
			var screenshot := output_dir.path_join("field-star-hud.png")
			check(root.get_texture().get_image().save_png(screenshot) == OK, "capture field with battle HUD")

extends SceneTree

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const STEP := 1.0 / 60.0
const SIEVE := "sk_roasting_sieve"
const RUNE_FX := "quality_rune_fx"
var stage: Variant
var failures := 0
var checks := 0
var output := ""
var use_hd := false

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preview-dir="):
			output = arg.trim_prefix("--preview-dir=")
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	current_scene.get_node("Actions/SkillTest").pressed.emit()
	await scene_changed
	stage = current_scene
	_check(stage.startup_complete and stage.quality_battle != null, "official menu opens the quality stage")
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage._panel.hide()
	stage._build_panel.hide()
	use_hd = is_instance_valid(stage.hd_view)
	_check(output.is_empty() or use_hd,"image requests use the rendered HD view")
	for count in [0, 1, 4, 5]:
		await _check_sieve(count, false)
	await _check_sieve(5, true)
	if "--sieve-only" in OS.get_cmdline_user_args():
		print("SIEVE_PREVIEW checks=%d failures=%d hd=%s" % [checks, failures, use_hd])
		quit(1 if failures else 0)
		return
	var signatures := {}
	for id: String in CATALOG.NEW_IDS:
		_check(stage.configure_quality_test([id],[]), id + " configured")
		stage.prepare_quality_example(id)
		stage.test_basic_attack = false
		var before_hp := float(stage.hp)
		var target: Dictionary = stage.enemies[0]
		var before_pos := Vector2(target.body.position)
		var sample_time := 0.10
		if id == "sk_drip_weir" or id == "sk_pulse_bandage":
			sample_time = 0.76
		elif id == "sk_quartz_reed":
			sample_time = 0.35
		_step(roundi(sample_time / STEP))
		# Redraw the current cast phase while its combat state is live.
		await process_frame
		var fx := _effect(id, "cast")
		_check(fx != null, id + " projects its own cast")
		if fx:
			var art = fx.get("art")
			var signature := PackedStringArray()
			for sprite in art.sprites:
				if sprite.visible and sprite.texture:
					signature.append(sprite.texture.resource_path.get_file())
			_check(not signature.is_empty(), id + " visible PixelFX sprites")
			_check(not signatures.has(str(signature)), id + " uses a distinctive combination")
			signatures[str(signature)] = id
			if not output.is_empty() and use_hd:
				await RenderingServer.frame_post_draw
				_check(root.get_texture().get_image().save_png(output.path_join(id + ".png")) == OK,id + " captured")
			print("PREVIEW ",id," ",signature)
		_step(135)
		if id == "sk_dual_chamber_needle":
			var before_pickup := float(stage.hp)
			stage.player.position = target.body.position
			_step(1)
			_check(is_equal_approx(float(stage.hp) - before_pickup, 10.0), "needle pickup restores ten on actual contact")
		_check(stage.build_casts.keys() == [id] and stage.build_last_cast == id,id + " only this skill cast")
		if id in ["sk_dual_chamber_needle","sk_pulse_bandage"]:
			_check(float(stage.hp) > before_hp, id + " real healing")
		if id != "sk_pulse_bandage":
			_check(stage.build_hits > 0 and stage.build_damage > 0, id + " real hit")
		if id in ["sk_calcite_anvil","sk_siphon_tube"]:
			_check(before_pos.distance_to(target.body.position) > 10,id + " actual displacement")
		if id == "sk_roasting_sieve":
			_check(stage.build_hits == 4, "sieve actually hits four distinct targets")
		await process_frame
	_check(stage.configure_quality_test([],[]),"empty configuration")
	_step(390)
	_check(stage.build_casts.is_empty() and stage.build_damage == 0 and stage.quality_battle.groups.is_empty(),"empty arena does not silently equip a preset")
	stage.configure_quality_test(["sk_thunder_salt"],[])
	stage.prepare_quality_family("star")
	_step(60)
	var marked: Dictionary = stage.enemies[0]
	_check(marked.get("family_fire_mark",false) and marked.body.has_node("TraitOil"),"star mark attached to a living dummy")
	var neighbor: Dictionary = stage.enemies[1]
	var before := float(neighbor.hp)
	_step(195)
	_check(stage.build_dummy_kills >= 1 and float(neighbor.hp) < before,"marked enemy death and actual splash to neighbor")
	stage.configure_quality_test(["sk_mithril_drop"],[])
	stage.prepare_quality_family("tide")
	_step(68)
	_check(stage._test_pursuers.any(func(e): return e.get("family_tide_left",0.0) > 0.0),"tide slow visible on moving pursuer")
	stage.configure_quality_test(["sk_obsidian_blade"],[])
	stage.prepare_quality_family("crystal")
	_step(2)
	_check(stage.player.has_node("TraitCrystal"),"crystal actual cast grants shield")
	var repelled := false
	for frame in 170:
		var walker: Dictionary = stage._test_pursuers[0]
		var was := Vector2(walker.body.position)
		_step(1)
		if was.distance_to(walker.body.position) > 30:
			repelled = true
	_check(repelled,"crystal contact repels actual pursuer")
	stage.configure_quality_test(["sk_spirit_gel"],[])
	stage.prepare_quality_family("aether")
	var aether_before := float(stage.hp)
	_step(80)
	_check(stage.hp > aether_before,"aether damage restores actual health")
	print("QUALITY_PREVIEW eight_skills=%d checks=%d failures=%d hd=%s" % [CATALOG.NEW_IDS.size(),checks,failures,use_hd])
	quit(1 if failures else 0)

func _step(frames: int) -> void:
	for frame in frames:
		stage._physics_process(STEP)

func _check_sieve(count: int, focused: bool) -> void:
	var bindings := [{"host": SIEVE, "rune": "focus", "level": 1, "slot": 1}] if focused else []
	stage.set_test_dummy_count(5)
	_check(stage.configure_quality_test([SIEVE], bindings, 1), "sieve fixture equips on the first skill")
	stage.test_basic_attack = false
	var offsets := [Vector2(128, -63), Vector2(63, -42), Vector2(157, 6), Vector2(78, 63), Vector2(169, 74)]
	for i in stage.enemies.size():
		stage.enemies[i].body.position = stage.player.position + (offsets[i] if i < count else Vector2(1200 + 50 * i, 0))
	# Five eligible dummies force the sieve to skip the already marked one.
	if count == 5:
		stage.enemies[0].family_fire_mark = true
	var expected := 1 if focused else mini(4, count)
	var label := "focus" if focused else "base-%d" % count
	var art_id := RUNE_FX if focused else SIEVE
	var event := "focus" if focused else "cast"
	var impact := "focus_hit" if focused else "impact"
	var preview := count == 5 and not output.is_empty() and use_hd
	_step(2)
	if count == 0:
		_step(30)
		_check(stage.build_casts.is_empty() and _effect(SIEVE, "cast") == null and stage.build_hits == 0,
				"the sieve never appears or damages anything with no target in range")
		return
	var cast := _effect(art_id, event)
	_check(is_instance_valid(cast), label + " launches the correct renderer")
	if not cast:
		return
	# Freeze the render clock during captures so frame rate cannot skip the short windup.
	cast.set_process(false)
	cast.art.render(2 * STEP)
	if preview:
		await _sieve_frame("sieve-" + label + "-lift")
	if focused:
		cast.art.state.target_body.position += Vector2(9, 4)
	else:
		var moving: Node2D = cast.art.state.targets[0].body
		moving.position += Vector2(9, 4)
	var falling_frames := 7 if focused else 4
	_step(falling_frames)
	cast.art.render(falling_frames * STEP)
	_check(stage.build_hits == 0, label + " windup precedes all damage")
	var endpoints: Array = [cast.art.aim] if focused else cast.art.state.points.duplicate()
	_check(endpoints.size() == expected, label + " shows one destination per selected enemy")
	_check(cast.art.sprites.any(func(s): return s.visible and s.texture != null and s.region_rect.has_area()),
			label + " draws textured frames")
	_check(_sheet_count(cast.art, "roller_garnet") == expected, label + " draws one incandescent grain per destination")
	_check(_sheet_count(cast.art, "recipe_lamp_bowl") == 0 and _sheet_count(cast.art, "star_glyph") == 0,
			label + " never displays the old floating bowl or glyph")
	if preview:
		await _sieve_frame("sieve-" + label + "-fall")
	_step(10)
	cast.set_process(true)
	# Let the old sieve end before photographing the impact, as happens during play.
	cast._process(10 * STEP)
	var hit_nodes: Array[Node] = []
	var layer: Node = stage.hd_view.world_view.attack_effects if use_hd else stage.effects
	for node in layer.get_children():
		if node.get_meta("skill_id", "") == art_id and not node.is_queued_for_deletion() and node.art.event_name == impact:
			hit_nodes.append(node)
			node.set_process(false)
			node.art.render(0.06)
	var hurt: Array = stage.enemies.filter(func(e): return e.hp < e.max_hp)
	_check(hurt.size() == expected and stage.build_hits == expected, label + " each selected dummy is hit once")
	_check(hit_nodes.size() == expected, label + " creates one impact for each real hit")
	for target in hurt:
		_check(target.body.position in endpoints and hit_nodes.any(func(n): return n.art.aim == target.body.position),
				label + " falling sand and impact agree with the hurt dummy's current position")
	if count == 5:
		_check(stage.enemies[0].hp == stage.enemies[0].max_hp, label + " prefers unmarked targets")
	if preview:
		await _sieve_frame("sieve-" + label + "-impact")
	for node in hit_nodes:
		node.set_process(true)
	_step(20)
	_check(stage.build_hits == expected, label + " fading sparks cannot deal extra damage")

func _sieve_frame(label: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output.path_join(label + ".png")) == OK, label + " captured")

func _sheet_count(art, key: String) -> int:
	var texture: Texture2D = art.PALETTE.texture_for(art._sheet(key), art.id)
	return art.sprites.filter(func(sprite): return sprite.visible and sprite.texture == texture).size()

func _effect(id: String,event: String) -> Node:
	var parent: Node = stage.hd_view.world_view.attack_effects if use_hd else stage.effects
	for fx in parent.get_children():
		if fx.is_queued_for_deletion() or fx.get_meta("skill_id","") != id:
			continue
		if fx.get("art") != null and fx.art.event_name == event:
			return fx
	return null

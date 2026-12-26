extends SceneTree

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const STEP := 1.0 / 60.0
const SPARK := "sk_roasting_sieve"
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
	var crit_chance: float = stage.crit_chance
	stage.crit_chance = 0.0
	for count in [0, 1, 2, 4, 5]:
		await _check_spark(count, false)
	await _check_spark(5, true)
	stage.crit_chance = crit_chance
	if "--sieve-only" in OS.get_cmdline_user_args() or "--spark-only" in OS.get_cmdline_user_args():
		print("SPARK_PREVIEW checks=%d failures=%d hd=%s" % [checks, failures, use_hd])
		quit(1 if failures else 0)
		return
	var signatures := {}
	for id: String in CATALOG.NEW_IDS:
		_check(stage.configure_quality_test([id],[]), id + " configured")
		stage.prepare_quality_example(id)
		stage.test_basic_attack = false
		var before_hp := float(stage.hp)
		var launch: Vector2 = stage.player.position
		var target: Dictionary = stage.enemies[0]
		var before_pos := Vector2(target.body.position)
		var sample_time := 0.10
		if id == "sk_pulse_bandage":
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
			_check(launch.is_equal_approx(stage.player.position) and float(stage.hp) - before_hp >= 10.0,
					"the returning dose reaches a stationary player without walking to the target")
			_check(stage.build_hits >= 2, "needle has both outbound and returning contacts")
		_check(stage.build_casts.keys() == [id] and stage.build_last_cast == id,id + " only this skill cast")
		if id in ["sk_dual_chamber_needle","sk_pulse_bandage"]:
			_check(float(stage.hp) > before_hp, id + " real healing")
		if id != "sk_pulse_bandage":
			_check(stage.build_hits > 0 and stage.build_damage > 0, id + " real hit")
		if id in ["sk_calcite_anvil","sk_siphon_tube"]:
			_check(before_pos.distance_to(target.body.position) > 10,id + " actual displacement")
		if id == SPARK:
			_check(stage.build_hits == 4, "spark finishes all four hops")
		await process_frame
	_check(stage.configure_quality_test([],[]),"empty configuration")
	_step(390)
	_check(stage.build_casts.is_empty() and stage.build_damage == 0 and stage.quality_battle.recipe.is_empty(),"empty arena does not silently equip a preset")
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
	stage.configure_quality_test(["sk_crystal_growth"],[])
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
	print("QUALITY_PREVIEW skills=%d checks=%d failures=%d hd=%s" % [CATALOG.NEW_IDS.size(),checks,failures,use_hd])
	quit(1 if failures else 0)

func _step(frames: int) -> void:
	for frame in frames:
		stage._physics_process(STEP)

func _check_spark(count: int, focused: bool) -> void:
	var bindings := [{"host": SPARK, "rune": "focus", "level": 1, "slot": 1}] if focused else []
	stage.set_test_dummy_count(5)
	_check(stage.configure_quality_test([SPARK], bindings, 1), "spark fixture equips on the first skill")
	stage.test_basic_attack = false
	var offsets := [Vector2(146, -63), Vector2(63, -42), Vector2(222, 6), Vector2(78, 63), Vector2(249, 90)]
	for i in stage.enemies.size():
		var target: Dictionary = stage.enemies[i]
		target.body.position = stage.player.position + (offsets[i] if i < count else Vector2(1200 + 50 * i, 0))
		target.hp = 500.0
		target.max_hp = 500.0
	var label := "focus" if focused else "base-%d" % count
	var art_id := RUNE_FX if focused else SPARK
	var event := "focus" if focused else "cast"
	var impact := "focus_hit" if focused else "impact"
	var preview := count in [1,5] and not output.is_empty() and use_hd
	var layer: Node = stage.hd_view.world_view.attack_effects if use_hd else stage.effects
	_step(2)
	if count == 0:
		_step(30)
		_check(stage.build_casts.is_empty() and _effect(SPARK, "cast") == null and stage.build_hits == 0,
				"no spark without a reachable target")
		return
	var cast := _effect(art_id, event)
	_check(is_instance_valid(cast), label + " launches the correct renderer")
	if not cast:
		return
	cast.set_process(false)
	cast.art.render(2 * STEP)
	var moving: Node2D = stage.enemies[0 if count == 1 else 1].body
	moving.position += Vector2(9, 4)
	_step(4)
	cast.art.render(4 * STEP)
	_check(stage.build_hits == 0, label + " flight precedes damage")
	_check(_sheet_count(cast.art,"star_coal") == 1 and _sheet_count(cast.art,"star_trace") > 0,
			label + " one curved PixelFX trail and a single luminous head")
	_check(_sheet_count(cast.art,"star_glyph") == 0, label + " no ground sigil")
	if preview:
		await _spark_frame("spark-" + label + "-flight")
	var expected := 1 if focused else 4
	var hits := 0
	var hurt := {}
	for tick in 80:
		var victim: Node2D = moving if focused else cast.art.state.victim.body
		var target: Dictionary = stage.enemies.filter(func(e): return e.body == victim).front()
		var hp_before: float = target.hp
		_step(1)
		var active: bool = cast.art.render(STEP)
		if stage.build_hits == hits:
			if preview and hits == 1 and not focused and float(cast.art.state.phase) >= 0.42:
				await _spark_frame("spark-" + label + "-hop")
				preview = false
			continue
		hits += 1
		_check(stage.build_hits == hits and is_equal_approx(hp_before - float(target.hp), 40.0 * preload("res://scripts/skills/quality_rune_catalog.gd").param("focus","power",1) if focused else 10.0),
				label + " one payment per arrival")
		_check(hits > count or not hurt.has(victim),label + " prefer new targets")
		hurt[victim] = true
		var last: Node
		for node in layer.get_children():
			if not node.is_queued_for_deletion() and node.get_meta("skill_id", "") == art_id and node.art.event_name == impact:
				last = node
		_check(last != null and last.art.aim.is_equal_approx(victim.position),label + " impact follows the current victim")
		if last:
			last.art.render(0.0)
			_check(_sheet_count(last.art,"cast_glint") == 1 and _sheet_count(last.art,"star_burn") == 0
					and _sheet_count(last.art,"star_spark") == 0 and _sheet_count(last.art,"star_trace") == 0,
					label + " the hit flashes in place without its own directional tail")
		if hits == expected:
			break
		_check(active and cast.art.state.leg_start.is_equal_approx(victim.position),
				label + " the next hop starts at the last contact")
		_check(_sheet_count(cast.art,"star_trace") == 0 and _sheet_count(cast.art,"star_coal") == 0,
				label + " no stale trail or default-facing head before the next leg moves")
		if preview and hits == 1:
			await _spark_frame("spark-" + label + "-impact")
	cast.set_process(true)
	_step(20)
	_check(hits == expected and hurt.size() == mini(count,expected) and stage.build_hits == expected,
			label + " four distinct hits, returning to a surviving target only if needed")
	if preview:
		await _spark_frame("spark-" + label + "-impact")

func _spark_frame(label: String) -> void:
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

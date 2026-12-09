extends SceneTree

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const STEP := 1.0 / 60.0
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

func _effect(id: String,event: String) -> Node:
	var parent: Node = stage.hd_view.world_view.attack_effects if use_hd else stage.effects
	for fx in parent.get_children():
		if fx.is_queued_for_deletion() or fx.get_meta("skill_id","") != id:
			continue
		if fx.get("art") != null and fx.art.event_name == event:
			return fx
	return null

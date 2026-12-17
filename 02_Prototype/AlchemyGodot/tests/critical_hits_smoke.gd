extends SceneTree
## Isolated production hit path. Use --migration-test and optionally --capture-dir=...
const POP := preload("res://scripts/fx/combat_float_text.gd")
const SALT := "sk_thunder_salt"
var stage
var checks := 0
var failures := 0
var output := ""

func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir=") and DisplayServer.get_name() != "headless":
			output = arg.trim_prefix("--capture-dir=")
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("CRIT_FAIL ", label)

func numbers() -> Array:
	if is_instance_valid(stage.hd_view):
		return stage.hd_view.world_view.damage_numbers
	return stage._combat_popups

func matches_popup(label, message: String, tint: Color) -> bool:
	var ink: Color = label.modulate if label is Label3D else label.get_theme_color("font_color")
	var face: Font = label.font if label is Label3D else label.get_theme_font("font")
	return label.text == message and ink.is_equal_approx(tint) and face == POP.PIXEL_FONT.face()

func check_player_feedback() -> void:
	var host := "sk_dew_tonic"
	check(stage.configure_quality_test([host],[{"host":host,"rune":"store","slot":1,"level":1}]),"equip stored healing")
	stage.hp = stage.max_health()
	stage.player.dodge = 0.0
	await create_timer(0.70).timeout
	var runes = stage.quality_battle.runes
	var serial: int = runes.cast_started(host)
	check(stage.heal_player(5) == 0 and runes.on_heal(host,10.0,serial) == 0,"no restoration before the hit")
	stage.player.dodge = 0.1
	check(not stage.hurt(3),"dodge is not a block")
	stage.player.dodge = 0.0
	check(not stage.hurt(0),"zero damage does not produce a shield")
	check(numbers().filter(func(n):return is_instance_valid(n)).is_empty(),"no popup for dodge, storage or full HP")
	stage.quality_battle.effects.shield = 8
	check(stage.hurt(8) and numbers().size() == 1 and matches_popup(numbers()[0],POP.PIXEL_FONT.SHIELD,POP.GOLD),"exact absorption displays one shield, no zero")
	await create_timer(.08).timeout
	await shot("player_shield")
	await create_timer(.51).timeout
	check(numbers().filter(func(n):return is_instance_valid(n)).is_empty(),"shield fades quickly")
	stage.hurt_cooldown = 0
	stage.quality_battle.effects.shield = 2
	check(stage.hurt(8) and stage.hp == stage.max_health(),"partial shield and instant refill")
	check(numbers().size() == 2 and matches_popup(numbers()[0],"-6",POP.CORAL)
		and matches_popup(numbers()[1],"+6",POP.GRASS),"show the loss and restoration once each, no false shield")
	check(not stage.hurt(10) and numbers().size() == 2,"grace period is silent")
	await create_timer(.12).timeout
	await shot("player_hp")
	await create_timer(.53).timeout
	stage.resonance_settle_debt(3.5)
	check(numbers().size() == 1 and matches_popup(numbers()[0],"-3.5",POP.CORAL),"delayed loss retains fractions")
	check(stage.heal_player(20) == 3.5 and numbers().size() == 2 and matches_popup(numbers()[1],"+3.5",POP.GRASS),"overheal shows only the missing HP")
	stage.hp -= 10
	stage.FAMILY_HITS.resolve(stage,stage.enemies[0],{"attribute":stage.SKILLS.ATTRIBUTE_AETHER},10.0,true)
	check(numbers().size() == 3 and numbers()[2].text.begins_with("+"),"aether proc shows one heal")

func shot(title: String) -> void:
	if output.is_empty():
		return
	var path := output.path_join(title + ("_classic.png" if "--classic-art" in OS.get_cmdline_user_args() else "_hd.png"))
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, "saved " + title)

func equip(bindings := [], host := SALT) -> void:
	stage.set_test_dummy_count(3)
	check(stage.configure_quality_test([host],bindings), "equip test skills")
	var manager: SkillManager = stage.test_skills()
	manager.quality_context = stage.skill_action_context()
	manager.quality_origin = stage.player.position
	manager.quality_enemies = stage.enemies
	for i in stage.enemies.size():
		var target: Dictionary = stage.enemies[i]
		target.body.position = stage.player.position + Vector2(60+i*27,0)
		target.max_hp = 500.0
		target.hp = 500.0

func skill_hit(target: Dictionary, raw := 10.0, host := SALT) -> float:
	var manager: SkillManager = stage.test_skills()
	var runtime := manager.runtime_for(host)
	manager._begin_cast(runtime)
	return manager._hit(runtime,target,stage.damage_brew_enemy,1.0,0.0,0.0,true,raw)

func run() -> void:
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	current_scene.get_node("Actions/SkillTest").pressed.emit()
	await scene_changed
	stage = current_scene
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage._panel.hide()
	stage._build_panel.hide()
	equip()
	check(is_equal_approx(stage.critical_chance(),0.1) and is_equal_approx(stage.critical_multiplier(),1.5),"initial stats")
	check(stage._build_panel.critical_stats.text.contains("150%"),"training panel shows actual multiplier")
	var first: Dictionary = stage.enemies[0]
	var mid: Dictionary = stage.enemies[1]
	var last: Dictionary = stage.enemies[2]
	first.body.position = stage.player.position + Vector2(-127,-24)
	mid.body.position = stage.player.position + Vector2(64,-66)
	last.body.position = stage.player.position + Vector2(156,20)
	await process_frame
	await process_frame
	stage.crit_chance = 0.0
	check(skill_hit(first,32.0) == 32.0 and numbers().back().text == "32","large non-critical stays plain")
	stage.crit_chance = 1.0
	check(skill_hit(mid) == 15.0 and numbers().back().text == "15!","critical skill once")
	stage._apply_bolt_hit(last,4.0,{},false)
	check(last.hp == 494.0 and numbers().back().text == "6!","critical bolt once")
	check(not mid.has("_skill_critical") and not mid.has("_family_cast"),"no stale flags")
	check(is_equal_approx(stage.build_damage,53.0) and stage.build_hits == 3,"net damage counter")
	await shot("contact")
	await create_timer(0.17).timeout
	await shot("apex")
	await create_timer(0.20).timeout
	await shot("return")
	stage.crit_multiplier = 2.0
	check(skill_hit(mid) == 20.0,"multiplier configured")
	var effects = stage.quality_battle.effects
	var critical_stream: Dictionary = stage.critical_hits.capture()
	check(effects.world.pay_hit(mid,0.1,"共鸣",SALT,80.0) == 8.0 and numbers().back().text == "8","reaction uses the fixed budget even at 100% critical chance")
	check(critical_stream == stage.critical_hits.capture(),"reactions leave subsequent skill rolls untouched")
	check(stage.damage_enemy(mid,2.0) == 2.0 and numbers().back().text == "2","scripted receipt is not a new roll")
	stage.crit_multiplier = 1.0
	check(stage.strike_enemy(first,2.0) == 2.0 and numbers().back().text == "2!","roll independent of numeric threshold")
	stage.crit_multiplier = 2.0
	mid.hp = 1.0
	check(skill_hit(mid) == 1.0 and numbers().back().text == "1!","critical overkill is capped to HP")
	var previous := numbers().size()
	check(stage.strike_enemy(last,0.0) == 0.0 and numbers().size() == previous,"no zero damage labels")
	stage._show_restored_health(3.5,stage.player.position)
	check(numbers().back().text == "+3.5","healing keeps its sign and decimal")
	equip([{"host":SALT,"rune":"reserve_damage","slot":1,"level":1}])
	first = stage.enemies[0]
	check(skill_hit(first) == 20.0 and skill_hit(first) == 25.0,"banked damage does not crit twice")
	# Aether cannot independently detonate a fire mark on the overkill target.
	var needle := "sk_soul_needle"
	equip([{"host":needle,"rune":"overflow","slot":0,"level":1}],needle)
	first = stage.enemies[0]
	mid = stage.enemies[1]
	first.hp = 5.0
	var overkill := skill_hit(first,10.0,needle)
	stage.quality_battle.runes.tick(1.0/60.0,stage.player.position,stage.enemies)
	check(overkill == 5.0 and is_equal_approx(mid.hp,490.25),"critical overflow uses the uncapped excess once")
	stage.crit_chance = 0.1
	stage.critical_hits.start(932)
	var stream: Dictionary = stage.critical_hits.capture()
	var rng_state: int = stage.rng.state
	var seen := 0
	for i in 10000:
		if stage.roll_critical(10): seen += 1
	var end_state: Dictionary = stage.critical_hits.capture()
	check(seen >= 850 and seen <= 1150 and stage.rng.state == rng_state, "independent random stream")
	stage.critical_hits.restore(stream)
	for i in 10000: stage.roll_critical(10)
	check(end_state == stage.critical_hits.capture(),"reproducible after resume")
	stage.critical_hits.restore(null)
	check(end_state == stage.critical_hits.capture(),"legacy save has no crit state")
	await check_player_feedback()
	stage.queue_free()
	await process_frame
	await process_frame
	print("CRITICAL_HITS checks=%d failures=%d criticals=%d/10000" % [checks,failures,seen])
	quit(int(failures > 0))

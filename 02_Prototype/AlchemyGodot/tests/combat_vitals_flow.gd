extends "res://tests/apothecary_hud_flow.gd"
## Reuse the real departure and camera fixture, then publish the actual Boss room.
func run() -> void:
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--capture-dir="):
			folder = opt.trim_prefix("--capture-dir=").path_join("vitals")
	if not folder.is_empty() and not check(DisplayServer.get_name() != "headless" and DirAccess.make_dir_recursive_absolute(folder)==OK,"writable Windows capture folder"):
		quit(1)
		return
	if not await enter_field():
		quit(1)
		return
	hud = stage.get_node("Interface/CombatHUD")
	hud.set_process(false)
	var dash = stage.get_node("Interface/DashStamina")
	dash.set_process(false)
	var health = hud.get_node("Foot")
	mouse(Vector2(180,360))
	tick()
	dash._process(STEP)
	check(dash.visible and not hud.get_node("Boss").visible,"full charge is visible on an ordinary stage")
	check(health.is_visible_in_tree() and health.value==stage.max_health(),"full life on entry")
	await still("01-外围满状态")
	stage.player.hurt_sound.stream = null
	check(stage.hurt(27.0),"field damage")
	stage.player._spend_dash_stamina()
	stage.player._advance_dash_stamina(stage.player.dash_recovery*0.43)
	tick(0.13)
	dash._process(0.13)
	check(health.damage_trail_alpha>0.0 and health.value==stage.hp,"injury leaves a short trail")
	check(is_equal_approx(dash._fills[0],0.43),"cooldown value is the actual fraction")
	await still("02-受击与闪避")
	stage.hurt_cooldown = 0.0
	check(stage.hurt(35.0),"enter low life")
	tick(0.45)
	stage.player._advance_dash_stamina(1.0)
	dash._process(STEP)
	check(health._pulse_time>0 and dash._flash[0]>0 and dash._fills[0]==1.0,"low health and just recovered")
	await still("03-低血量与闪避就绪")
	stage.heal_player(18)
	stage.player.dash_capacity=3
	stage.player._spend_dash_stamina()
	stage.player._spend_dash_stamina()
	stage.player._advance_dash_stamina(stage.player.dash_recovery*0.54)
	tick(0.2)
	dash._process(0.2)
	check(health._pulse_time==0 and health.damage_trail_alpha==0 and health.value==stage.hp,"heal stops the warning and clears trail")
	check(dash._fills.size()==3 and dash._fills[0]==1.0 and dash._fills[1]==0.0 and is_equal_approx(dash._fills[2],0.54),"separate charged, spent and refilling slots")
	await still("04-多段闪避")
	stage.player.dash_capacity=1
	stage.player.restore_dash_stamina(0.0,[])
	stage.quality_battle.assay_ward = 8.0
	tick()
	check(hud.workshop_caption.is_visible_in_tree() and "滴试护膜" in hud.workshop_caption.text, "field effect remains available before portal")
	stage.portal_ready=true
	stage.player.position=stage.portal_position
	var hp: float = stage.hp
	await stage.enter_boss()
	stage=current_scene
	if not check(stage.stage_is_boss and is_instance_valid(stage.boss),"publish greyford boss"):
		quit(1)
		return
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	if stage.manor_intro:
		stage.manor_intro.skip() # The battle gauges are hidden during the entrance.
	hud=stage.get_node("Interface/CombatHUD")
	hud.set_process(false)
	await physics_frame
	await process_frame
	tick()
	var panel = hud.get_node("Boss")
	var bar = panel.get_node("Health")
	var percent = panel.get_node("Percentage")
	check(panel.visible and bar.boss_meter and bar.value==stage.boss.max_hp and percent.text=="100%","boss starts full")
	check(hud.get_node("Foot").value==hp and panel.get_node("Name").text==stage.boss.display_name,"wound survives the portal and name matches")
	check(bar.get_global_rect().get_center().x==hud.size.x*0.5 and not bar.get_global_rect().intersects(percent.get_global_rect()),"centered health track and clear percent")
	stage._physics_process(0.016)
	tick()
	await still("05-首领登场")
	var target: Dictionary = stage.boss.entry
	stage.boss.preparation=0
	stage.boss.mist_hunt = true
	stage.boss.quenched = true
	stage.quality_battle.assay_ward = 8.0
	stage.quality_battle.seal = 4.7
	stage.quality_battle.gate_brew = "reserve"
	dash=stage.get_node("Interface/DashStamina")
	dash.set_process(false)
	stage.player._spend_dash_stamina()
	stage.player._advance_dash_stamina(stage.player.dash_recovery*0.525)
	dash._process(STEP)
	# Keep the first attack off screen until the two gauges are checked.
	for host in STOCK:
		var runtime = stage.alchemy_system.skills.runtime_for(host)
		runtime.cooldown_total = runtime.cooldown()
		runtime.cooldown_left = runtime.cooldown_total * 0.25
	stage._physics_process(0.016)
	# Exercise fractional rounding without crossing the first 75% gate.
	stage.damage_enemy(target,stage.boss.max_hp*0.1801)
	tick(0.14)
	check(is_equal_approx(bar.value,target.hp) and percent.text=="82%" and bar.damage_trail_ratio>bar.shown_ratio,"fractional hit rounds percentage up and paints loss")
	_check_manor_hud("first attack")
	check(stage.boss.quenched and stage.quality_battle.seal == 4.7 and stage.quality_battle.gate_brew == "reserve",
		"hiding effect text preserves the effects")
	await still("06-首领受击")
	tick(0.35)
	check(is_zero_approx(bar.damage_trail_alpha) and is_equal_approx(bar.shown_ratio,target.hp/stage.boss.max_hp),"loss trail retires")
	if not folder.is_empty():
		await create_timer(1.0).timeout # Allow the floating hit number to clear.
	await still("07-首领战")
	check(bar.size==Vector2(386,11) and percent.position.x==401 and hud.get_node("Foot").size==Vector2(72,6),"reference gauge geometry")
	check(is_equal_approx(hp,32.0) and is_equal_approx(dash._fills[0],0.525),"reference player and dodge state")
	over(bar)
	tick()
	_check_manor_hud("hover HP")
	over(percent)
	tick()
	_check_manor_hud("hover percentage")
	mouse(Vector2(180,360))
	tick()
	_check_manor_hud("leave header")
	stage.damage_enemy(target,stage.boss.max_hp*0.2)
	stage._physics_process(0.016)
	tick()
	check(stage.boss.manor.duel_count==1 and percent.text=="75%" and is_equal_approx(bar.value,target.hp),"large hit stops the meter at the first gate")
	_check_manor_hud("first charge")
	preload("res://tests/support/manor_finish.gd").finish(stage, stage.boss.max_hp)
	tick()
	check(not panel.visible and not bar._initialized,"death immediately retires the presentation")
	await _wilds()
	print("COMBAT_VITALS checks=%d failures=%d display=%s"%[checks,failures,DisplayServer.get_name()])
	quit(0 if failures==0 else 1)

func _check_manor_hud(context: String) -> void:
	var hint = hud.get_node("Notice/Text")
	check(stage.boss.manor != null and not stage.boss.attack_hint().is_empty(), context + ": live mechanic")
	check(not hint.is_visible_in_tree() and hint.text.is_empty() and stage.hint.text.is_empty(), context + ": no advice or dodge prompt")
	check(not hud.workshop_caption.is_visible_in_tree() and hud.workshop_caption.text.is_empty(), context + ": no passive effect list")
	check(hud.get_node("Boss/Health").is_visible_in_tree() and hud.get_node("Top/Time").text.begins_with("首领 ")
		and hud.quality_meter.rack.is_visible_in_tree(), context + ": keep boss gauge, clock and skill rack")

func _wilds() -> void:
	var wilds = load("res://scenes/levels/greyford_wilds.tscn").instantiate()
	wilds.field_seed = 26
	wilds.save_path = "user://vitals-wilds-%s.cfg" % Time.get_ticks_usec()
	wilds.stage_active = false
	change_scene_to_node(wilds)
	await scene_changed
	stage = current_scene
	stage.activate_stage()
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	var gate := preload("res://tests/wilds_hunt_fixture.gd").visit(stage, Vector2i(4,0))
	if not check(not gate.is_empty(), "Wilds gate spawned"):
		return
	stage.player.position = gate.position
	if not check(stage.use_gate(gate), "Wilds in-place encounter"):
		return
	if stage.manor_intro:
		stage.manor_intro.skip()
	hud = stage.get_node("Interface/CombatHUD")
	stage.boss.preparation = 0.0
	tick() # The live clock takes its Boss mode from the published gauge.
	stage._physics_process(0.016)
	tick()
	_check_manor_hud("Wilds")
	check(stage.use_gate(stage._return_gate), "leave the chamber")
	tick()
	check(not hud.get_node("Boss").visible and hud.get_node("Notice").visible
		and not hud.get_node("Top/Time").text.begins_with("首领 "), "regular HUD restored on retreat")
	await process_frame
	stage.queue_free()
	await process_frame
	await process_frame

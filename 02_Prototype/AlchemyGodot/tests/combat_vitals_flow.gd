extends "res://tests/apothecary_hud_flow.gd"
## Reuse the real departure and camera fixture, then publish the actual Boss room.
func run() -> void:
	for opt in OS.get_cmdline_user_args():
		if opt.begins_with("--capture-dir="):
			folder = opt.trim_prefix("--capture-dir=").path_join("vitals")
	if not folder.is_empty() and not check(DisplayServer.get_name() != "headless" and DirAccess.make_dir_recursive_absolute(folder)==OK,"writable Windows capture folder"):
		quit(1)
		return
	_check_status_times()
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
	const EFFECTS := preload("res://ui/combat/battle_status.gd")
	var marks := {"family_burn_left":2.1,"family_tide_left":0.5,"fracture_left":1.2,"root_ember":1}
	var before := marks.duplicate()
	var icons: Array = EFFECTS.effects_on(marks)
	check(icons.size()==4 and icons[0].kind=="burn" and icons[0].id=="family_burn" and icons[0].left==2.1 and icons[0].total==3.0 and not icons[0].up, "existing burn and remaining time")
	check(icons[1].kind=="fracture" and icons[1].value=="" and icons[2].kind=="slow" and icons[2].id=="family_tide", "fracture and tide have no invented stacks")
	check(icons[3].kind=="damage" and icons[3].id=="root_ember" and not icons[3].up and icons[3].value=="1" and icons[3].left==0 and marks==before,"one-hit ember, no timer or mutation")
	for immune in ["boss","slow_immune","control_immune"]:
		var immune_target := {"family_tide_left":3.0}
		immune_target[immune]=true
		check(EFFECTS.effects_on(immune_target).is_empty(), "tide immunity "+immune)
	check(EFFECTS.effects_on({"family_burn_left":0.0,"fracture_left":0.0,"family_tide_left":0.0}).is_empty(), "expired effects leave no badge")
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
	stage.portal_ready=true
	stage.player.position=stage.portal_position
	var hp: float = stage.hp
	stage.enter_boss()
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
	var mechanism = hud.statuses.mechanism
	check(not hud.has_node("Notice"),"old bottom text overlay retired")
	var caption = mechanism.get_node("TaskTitle")
	var detail = mechanism.get_node("TaskDetail")
	var room = stage.boss.manor
	var cue: PackedStringArray = stage.boss.attack_hint().split(" · ")
	check(room != null and mechanism.is_visible_in_tree() and not hud.feedback.visible, "manor takes the task slot without a redundant prompt")
	check(caption.text == cue[0] and detail.text == cue[1] and not caption.text.contains("%"),"actual attack and counterplay stay on separate lines")
	var old_hint: String = stage.hint.text
	stage.hint.text = "这条旧普通教程不应在首领机制栏重复"
	tick()
	check(not hud.feedback.visible and mechanism.is_visible_in_tree(),"ordinary static hint does not interrupt the actual manor mechanic")
	stage.hint.text = old_hint
	stage.show_pickup_notice("药剂不足\n本次操作未成功")
	tick()
	check(hud.feedback.visible and hud.feedback._message=="药剂不足" and hud.feedback._subject.source=="本次操作未成功","explicit scene failure is not hidden with the passive boss hint")
	check(mechanism.is_visible_in_tree() and caption.text == cue[0],"explicit feedback preserves the real mechanic")
	hud.feedback.dismiss()
	tick()
	check(mechanism.content_origin == Vector2(32,hud.traveler_rect().end.y+16) and caption.get_global_rect().end.x < bar.get_global_rect().position.x,"mechanic clear of the health track and dodge meter")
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
	check(mechanism.is_visible_in_tree() and not hud.feedback.visible,"hover preserves the single mechanic panel")
	mouse(Vector2(180,360))
	tick()
	check(mechanism.is_visible_in_tree() and not hud.feedback.visible and caption.text == cue[0] and detail.text == cue[1],"leaving the header preserves the current manor warning")
	stage.damage_enemy(target,stage.boss.max_hp*0.2)
	stage._physics_process(0.016)
	tick()
	check(stage.boss.manor.duel_count==1 and percent.text=="75%" and is_equal_approx(bar.value,target.hp),"large hit stops the meter at the first gate")
	check(room.duel != null and caption.text == hud.statuses.DUEL.hud_state(room.duel).action and not hud.feedback.visible, "manor panel follows the active duel")
	preload("res://tests/support/manor_finish.gd").finish(stage, stage.boss.max_hp)
	tick()
	check(not panel.visible and not bar._initialized,"death immediately retires the presentation")
	print("COMBAT_VITALS checks=%d failures=%d display=%s"%[checks,failures,DisplayServer.get_name()])
	quit(0 if failures==0 else 1)


func _check_status_times() -> void:
	const STATUS := preload("res://ui/combat/battle_status.gd")
	const GROUND := preload("res://scripts/world_events/root_ground.gd")
	const TRAITS := preload("res://scripts/family_hit_traits.gd")
	for paired in [false,true]:
		var frozen := {"hp":5.0}
		var seconds := 3.0 if paired else 2.0
		check(GROUND.touch(frozen,true,paired),"actual frost contact")
		frozen.freeze_left -= .7
		var ice: Dictionary = STATUS.effects_on(frozen)[0]
		check(ice.kind=="ice" and ice.left==seconds-.7 and ice.total==seconds,"frost uses the applied ground duration")
		check(not GROUND.touch(frozen,true,not paired) and frozen.freeze_total==seconds,"rejected contact does not restart the clock")
	var foe := {"body":Node2D.new()}
	var manager := SkillManager.new()
	var skill := SkillRuntime.new()
	skill.skill_id = &"sk_mist_flask"
	manager.quality_slow(skill,{"power_factor":1.25},foe,.2,1.2)
	check(foe.slow_left==1.5 and STATUS.effects_on(foe)[0].total==1.5,"native slow uses the calculated result")
	foe.slow_left -= .5
	manager.quality_slow(skill,{},foe,.1,.4)
	check(foe.slow_left==1.0 and foe.slow_total==1.5,"shorter reapplication leaves the denominator intact")
	manager.quality_slow(skill,{},foe,.4,1.3)
	check(foe.slow_left==1.3 and foe.slow_total==1.3 and foe.slow_factor==.6,"real extension replaces the denominator only when it wins")
	TRAITS.slow(foe,2.0,.3)
	TRAITS.advance(foe,.2)
	check(STATUS.effects_on(foe)[0].total==2.0,"the winning tide timer carries its own span")
	TRAITS.apply_duration(foe,"root",.7*1.25)
	foe.root_left -= .1
	var bound: Dictionary = STATUS.effects_on(foe)[1]
	check(bound.kind=="bind" and bound.total==.875 and bound.left==.775,"scaled root has its own interval")
	TRAITS.burn(foe,1.2,8)
	TRAITS.fracture(foe,1.4,.3)
	TRAITS.advance(foe,.1)
	var marks := STATUS.effects_on(foe)
	check(marks[0].total==1.2 and marks[1].total==1.4,"short propagated traits use actual seconds")
	TRAITS.advance(foe,3.0)
	foe.root_left = 0.0
	foe.slow_left = 0.0
	check(STATUS.effects_on(foe).is_empty(),"expired intervals leave no icons")
	foe.body.free()
	var ev := preload("res://scripts/world_events/runtime.gd").new()
	ev.state = ev.State.ACTIVE
	ev.rush_until = ev.elapsed + ev.RUSH_SECONDS
	ev.elapsed += .5
	var host := {"player":{"walk_speed_scale":1.3},"world_events":ev,"quality_battle":null,"boss":null,"alchemy_system":{"skills":manager}}
	var rush: Dictionary = STATUS.hero_effects(host)[0]
	check(rush.left==2.0 and rush.total==2.5,"real time remaining on the player's rush")
	ev.elapsed = ev.rush_until
	check(STATUS.hero_effects(host)[0].total==0.0,"untimed speed does not invent a deadline")
	var gust := {"left":.55,"duration":.9}
	manager.offer_walk_bonus(.4,gust)
	manager.offer_walk_bonus(.2,{"left":.2,"duration":1.0})
	gust.left -= .25
	var skill_speed: Dictionary = STATUS.hero_effects(host)[0]
	check(is_equal_approx(skill_speed.left,.3) and skill_speed.total==.9,"the faster live cast owns the speed icon")
	manager.clear_active()
	host.player.walk_speed_scale = 1.0
	check(STATUS.hero_effects(host).is_empty(),"cleared speed disappears")

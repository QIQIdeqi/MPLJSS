extends "res://tests/apothecary_hud_flow.gd"

func press_at(pos: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	root.push_input(e, true)

func click(node: Control) -> void:
	var at := node.get_global_rect().get_center()
	press_at(at,true)
	press_at(at,false)

func check_critical_controls(gm, tab: Control) -> void:
	hud = stage.get_node("Interface/CombatHUD")
	hud.open_panel("pause")
	await process_frame
	if DisplayServer.get_name() != "headless":
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--capture-dir="):
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(arg.trim_prefix("--capture-dir=").path_join("critical_pause.png"))
	var line := hud.actions.get_node("CriticalStats") as Label
	check(line.is_visible_in_tree() and line.text.contains("暴击率 10%") and line.text.contains("暴击伤害为平时的 150%"), "pause shows base chance and total critical damage")
	click(tab)
	await process_frame
	var chance := gm._inputs.critical_chance as SpinBox
	var multiplier := gm._inputs.critical_multiplier as SpinBox
	chance.value = 100
	multiplier.value = 200
	check(is_equal_approx(stage.critical_chance(),0.1) and is_equal_approx(stage.critical_multiplier(),1.5), "unchecked controls keep base stats")
	click(gm._switches.critical_chance)
	click(gm._switches.critical_multiplier)
	gm._close()
	await process_frame
	await process_frame
	check(paused and line.text.contains("100%") and line.text.contains("200%"), "updating GM during pause refreshes both displayed stats")
	check(line.get_combined_minimum_size().x <= hud.actions.get_parent().size.x, "critical readout fits the pause sheet")
	hud.close_panel()
	var target: Dictionary = stage.enemies[0]
	var initial_hp: float = target.hp
	target.hp = 100.0
	check(stage.strike_enemy(target,2.0) == 4.0, "100% chance applies total multiplier once")
	chance.value = 0
	check(stage.strike_enemy(target,2.0) == 2.0, "0% chance keeps normal damage")
	target.hp = initial_hp
	gm._reset()
	check(chance.value == 10 and multiplier.value == 150 and is_equal_approx(stage.critical_chance(),0.1) and is_equal_approx(stage.critical_multiplier(),1.5), "reset restores critical controls and live stats")

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test") or not await enter_field():
		quit(1)
		return
	await process_frame
	var gm = stage.get_node_or_null("EditorGM")
	if not check(gm != null,"editor launch mounts panel"):
		quit(1)
		return
	var tab: Control = gm.get_node("GM")
	check(gm.walk_factor()==1 and gm.experience(1)==1 and not gm.protected_player() and gm.outgoing(1,4)==1, "default neutral")
	press_at(tab.get_global_rect().get_center(),true)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(-50,-100)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion,true)
	press_at(motion.position,false)
	check(not paused and tab.position == Vector2.ZERO,"drag clamps and does not click")
	# enter_field freezes the director before its first spawn. Supply the same
	# stationary combat target as the HUD fixture, independent of wave timing.
	if stage.enemies.is_empty():
		var dummy = stage.enemy_config.row_for_kind(stage.FIELD_ENEMY.Kind.SLIME)
		stage.add_enemy_at(dummy,stage.player.position+Vector2(90,0),500.0)
	if not check(not stage.enemies.is_empty(),"GM damage target"):
		quit(1)
		return
	await check_critical_controls(gm,tab)
	click(tab)
	await process_frame
	check(paused and gm._shade.visible,"click opens modal")
	for key in gm._inputs:
		gm._inputs[key].value = 3
	for key in gm._switches:
		click(gm._switches[key])
	check(gm.protected_player() and gm.walk_factor()==3 and gm.experience(1)==3,"toggle inputs")
	click(gm._switches.lethal)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc,true)
	check(not paused and not gm._shade.visible and not stage.skill_alchemy_open(),"Esc only closes modal")
	var was_hp: float = stage.hp
	check(not stage.hurt(1) and stage.hp==was_hp and stage.hurt_cooldown==0,"invincibility before hit")
	stage.resonance_settle_debt(2.0)
	check(stage.hp==was_hp,"invincibility also guards delayed resonance damage")
	var target: Dictionary = stage.enemies[0]
	check(stage.damage_enemy(target,1.0)==3.0,"actual damage")
	var before: int = stage.xp
	stage.add_pickup(stage.player.position,1)
	stage._update_loot(0.05)
	check(stage.xp==before+3,"orb XP")
	stage.player.locked = false
	Input.action_press("move_right")
	stage.player._physics_process(0.016)
	Input.action_release("move_right")
	check(is_equal_approx(stage.player.velocity.length(),stage.player.WALK_SPEED*3.0),"walk speed")
	var skills: SkillManager = stage.alchemy_system.skills
	var runtime: SkillRuntime = skills.runtimes[0]
	runtime.cooldown_left = 100.0
	var serial: int = skills.quality_sequence
	stage.advance_combat_skills(0.016,false)
	stage.advance_combat_skills(0.016,false)
	check(skills.quality_sequence>=serial+2,"normal cast scheduler ignores cooldown")
	gm._switches.lethal.button_pressed = true
	var kills: int = stage.kills
	stage.damage_enemy(target,0.0)
	check(stage.enemies.has(target),"zero damage not lethal")
	stage.damage_enemy(target,1)
	check(not stage.enemies.has(target) and stage.kills==kills+1,"kill accounting")
	gm._reset()
	runtime.cooldown_left = 100.0
	stage.advance_combat_skills(0.016,false)
	check(runtime.cooldown_left>99 and stage.hurt(1) and gm.walk_factor()==1 and gm.experience(1)==1 and gm.outgoing(1,4)==1,"reset restores normal play")
	change_scene_to_file("res://scenes/levels/greyford_wilds.tscn")
	await scene_changed
	await process_frame
	stage = current_scene
	gm = stage.get_node_or_null("EditorGM")
	if check(gm!=null and stage.startup_complete,"Wilds entry"):
		gm._switches.invincible.button_pressed = true
		check(not stage.hurt(1),"Wilds shares protection")
		gm._switches.lethal.button_pressed = true
		var row = stage.enemy_config.row_for_kind(stage.FIELD_ENEMY.Kind.SLIME)
		var enemy: Dictionary = stage.add_enemy_at(row,stage.player.position+Vector2(90,0),10.0)
		var count: int = stage.kills
		stage.damage_enemy(enemy,1)
		check(not enemy.is_empty() and not stage.enemies.has(enemy) and stage.kills==count+1,"Wilds kill accounting")
		gm._reset()
	current_scene.queue_free()
	await process_frame
	await process_frame
	print("EDITOR_GM ",checks-failures,"/",checks)
	quit(1 if failures else 0)

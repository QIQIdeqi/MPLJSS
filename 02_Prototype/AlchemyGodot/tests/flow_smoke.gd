extends SceneTree

const GATE := preload("res://tests/event_gate_fixture.gd")

func _initialize() -> void:
	run.call_deferred()

func require(ok: bool, message: String) -> bool:
	if not ok:
		push_error(message)
		quit(1)
	return ok

func capture(name: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"):
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var filename := ProjectSettings.globalize_path("res://Evidence/migration-" + name + ".png")
	get_root().get_texture().get_image().save_png(filename)

func action(name: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = name
	event.pressed = true
	return event

func run() -> void:
	var flow_save := "user://flow_smoke_campaign_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	var menu := (load("res://scenes/menu.tscn") as PackedScene).instantiate()
	menu.save_path = flow_save
	change_scene_to_node(menu)
	await scene_changed
	if not require(current_scene.name == &"MainMenu", "menu entry"): return
	await capture("menu")
	if not require(current_scene.enter_village(), "menu enters the registered village"): return
	var village := current_scene
	var before: Vector2 = village.camera.position
	Input.action_press(&"move_right")
	await create_timer(0.4).timeout
	Input.action_release(&"move_right")
	if not require(village.camera.position.x > before.x and village.camera.zoom.x > 1, "camera follows movement"): return
	await capture("village")
	# Bridge and cottage routes are covered with real movement by the V2
	# village smoke. This cross-scene fixture begins the gate test at its new
	# registered interaction point instead of using classic-map key timings.
	village.player.position = village.GATE
	# The separate town smoke covers dialogue submissions and story gates.
	if not require(village.story_quest.complete_avg_step("V01") and village.story_quest.complete_avg_step("V02"),
		"fixture seeds current AVG progress before fog gate"): return
	village.update_town(0.12)
	village._unhandled_input(action(&"interact"))
	if not require(village.entry_select_ui.visible, "fog gate opens entry preparation"): return
	village.entry_select_ui.select_level(&"greyford_01")
	village.entry_select_ui.confirm_button.pressed.emit()
	if not require(current_scene == village and village.entry_select_ui.skill_page.visible, "selecting a destination opens the loadout before entry"): return
	village.entry_select_ui.confirm_button.pressed.emit()
	var battle := current_scene
	if not require(battle.tiles.size() > 0 and battle.enemies.size() == battle.enemy_config.opening_count and battle.first_brew and battle.inventory == [1, 1, 1, 0, 0, 0], "generated battle and live teaching starter"): return
	await capture("battle")
	var brew = battle.brew
	brew.toggle()
	await capture("brew-input")
	var main_slot: Control = brew.get_node("Panel/MainSlot")
	var support_slot: Control = brew.get_node("Panel/SupportSlot")
	var main := {"material": 0, "is_support": false}
	var support := {"material": 1, "is_support": true}
	if not require(brew.visible and main_slot._can_drop_data(Vector2.ZERO, main) and not support_slot._can_drop_data(Vector2.ZERO, main), "drag role validation"): return
	main_slot._drop_data(Vector2.ZERO, main)
	support_slot._drop_data(Vector2.ZERO, support)
	var confirm: Button = brew.get_node("Panel/Confirm")
	confirm.pressed.emit()
	if not require(battle.inventory[0] == 1 and brew.phase == 1, "first confirm does not spend materials"): return
	brew.select_material(2, true)
	if not require(brew.phase == 0, "recipe change invalidates confirmation"): return
	support_slot._drop_data(Vector2.ZERO, support)
	confirm.pressed.emit()
	confirm.pressed.emit()
	if not require(battle.inventory[0] == 0 and battle.inventory[1] == 0 and brew.phase == 2 and brew.sparks.emitting and not brew.blocks_world(), "second confirm spends both ingredients and runs mobile particles"): return
	await capture("brew")
	await create_timer(2.65).timeout
	if not require(brew.phase == 3 and not brew.sparks.emitting and brew.blocks_world(), "brew result modal"): return
	confirm.pressed.emit()
	if not require(brew.pills.size() == 1 and brew.equipped.size() == 1 and not brew.visible and not battle.first_brew, "result acceptance equips pill"): return
	battle.add_pickup(battle.player.position, 0)
	battle.add_pickup(battle.player.position, 1)
	await physics_frame
	await physics_frame
	if not require(battle.coins == 1 and battle.xp == 1, "separate reward pickups"): return
	battle.first_brew = true
	battle.run_time = 600.0
	await physics_frame
	if not require(not battle.portal_ready, "waiting cannot open the portal"): return
	if not require(GATE.open(battle), "events open the portal without tutorial completion"): return
	battle.player.position = battle.portal_position
	battle._unhandled_input(action(&"interact"))
	if not require(battle.portal_dialog.visible, "confirm Boss entry"): return
	battle.portal_dialog.hide()
	if not require(not is_instance_valid(battle.boss) and battle.portal_ready, "cancel returns to field"): return
	battle._unhandled_input(action(&"interact"))
	var before_hp: float = battle.hp
	battle.portal_dialog.get_ok_button().pressed.emit()
	battle = current_scene
	brew = battle.brew
	if not require(is_instance_valid(battle.boss) and battle.stage_is_boss and battle.hp == before_hp and brew.equipped.size() == 1 and battle.boss.preparation > 0, "Boss preserves run state"): return
	brew.toggle()
	var preparation: float = battle.boss.preparation
	await create_timer(0.2).timeout
	if not require(battle.boss.preparation == preparation, "Boss preparation pauses for alchemy"): return
	brew.toggle()
	battle.boss.preparation = 0.0
	battle.boss.next_dash = false
	battle.boss.start_attack()
	battle.boss.elapsed = 1.24
	await physics_frame
	await physics_frame
	if not require(battle.boss.shots.size() == 5, "first five-shot wave"): return
	battle.boss.elapsed = 0.79
	await physics_frame
	await physics_frame
	if not require(battle.boss.wave == 2 and battle.boss.shots.size() == 10, "second five-shot wave"): return
	battle.boss.next_dash = true
	battle.boss.start_attack()
	await capture("boss")
	battle.boss.elapsed = 0.61
	await physics_frame
	await physics_frame
	if not require(battle.boss.locked, "dash aim locks"): return
	battle.boss.elapsed = 0.99
	await physics_frame
	await physics_frame
	if not require(battle.boss.phase == battle.boss.Phase.DASH, "dash starts"): return
	battle.damage_enemy(battle.boss.entry, battle.boss.MAX_HP)
	if not require(battle.boss_death != null and not battle.ended, "Boss death plays before settlement"): return
	await battle.boss_death.finished
	for i in 300:
		if battle.ended:
			break
		await physics_frame
	if not require(battle.ended and battle.save.get_value("village", "coins") == 1, "Boss victory settles coins"): return
	battle.player.position = battle.portal_position
	battle._unhandled_input(action(&"interact"))
	if not require(battle.victory_summary_open(), "return gate opens confirm"): return
	battle.battle_summary.return_requested.emit()
	if not require(current_scene.level_id == &"village_greyford", "confirm return to village"): return
	var no_tutorial_save := "user://flow_smoke_unused_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	var fresh_battle = load("res://scenes/levels/greyford_01.tscn").instantiate()
	fresh_battle.save_path = no_tutorial_save
	# The previous path has already played alchemy teaching. Isolate this second
	# campaign to verify the unfinished teaching path rather than replay it.
	change_scene_to_node(fresh_battle)
	await scene_changed
	var skipped := current_scene
	if not require(GATE.open(skipped), "events open the gate even without brewing"): return
	skipped.player.position = skipped.portal_position
	skipped._unhandled_input(action(&"interact"))
	skipped.portal_dialog.get_ok_button().pressed.emit()
	skipped = current_scene
	if not require(skipped.first_brew and skipped.brew.equipped.is_empty() and is_instance_valid(skipped.boss), "can enter Boss on a fresh run without brewing"): return
	print("ALCHEMY_GODOT_MIGRATION_PASS menu camera battle intro drag brew particles coins xp free_boss confirm cancel prep fan dash settlement")
	current_scene.music.stop()
	for file: String in [flow_save, no_tutorial_save]:
		for suffix: String in ["", ".tmp", ".bak"]:
			var path := ProjectSettings.globalize_path(file + suffix)
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
	await create_timer(0.15).timeout
	quit()

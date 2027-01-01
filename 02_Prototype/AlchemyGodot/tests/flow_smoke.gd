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
	if not require(await current_scene.enter_village(), "menu enters the registered village"): return
	var village := current_scene
	if not require(village.startup_complete and village.village_layout != null, "registered village is ready"): return
	village.player.position = village.GATE
	# The separate town smoke covers dialogue submissions and story gates.
	if not require(village.story_quest.complete_avg_step("V01") and village.story_quest.complete_avg_step("V02"),
		"fixture seeds current AVG progress before fog gate"): return
	village.update_town(0.12)
	village._activate_town_candidate()
	if not require(village.entry_select_ui.visible, "fog gate opens entry preparation"): return
	village.entry_select_ui.select_level(&"greyford_01")
	village.entry_select_ui.confirm_button.pressed.emit()
	if not require(current_scene == village and village.entry_select_ui.skill_page.visible, "selecting a destination opens the loadout before entry"): return
	village.entry_select_ui.confirm_button.pressed.emit()
	var battle := current_scene
	if not require(battle != village and battle.level_id == &"greyford_01" and battle.startup_complete and battle.is_campaign_stream(), "Greyford starts in the streamed campaign"): return
	var origin: Vector2i = battle.chunk_at(battle.player.position)
	if not require(battle.chunks.has(origin) and not battle.chunks[origin].grid.open.is_empty() and battle.lab_can_walk(battle.player.position), "streamed starter terrain is loaded and playable"): return
	# The V5 surface defers its first wave to the encounter clock. The old
	# tile generator and enemy_config.opening_count apply to classic maps.
	if not require(battle.route_flow_enabled and battle.encounter.flow.phase == 0.0, "fresh field waits for its opening wave"): return
	var planned: Array = battle.quality_battle.active.duplicate()
	if not require(not planned.is_empty() and planned.size() <= 5, "fresh campaign receives the selected loadout"): return
	await capture("battle")
	await create_timer(2.65).timeout
	var opening: Array = battle.encounter.owned_enemies.filter(func(e): return e.get("ambient_cycle", -1) == 0 and e.get("ambient_batch", -1) == 0)
	if not require(not opening.is_empty() and opening.all(func(e): return e in battle.enemies and is_instance_valid(e.body) and e.hp > 0), "opening wave arrives on the streamed map"): return
	battle.add_pickup(battle.player.position, 0)
	battle.add_pickup(battle.player.position, 1)
	await physics_frame
	await physics_frame
	if not require(battle.coins == 1 and battle.xp == 1, "separate reward pickups"): return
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
	if not require(is_instance_valid(battle.boss) and battle.stage_is_boss and battle.hp == before_hp
			and battle.quality_battle.active == planned and battle.boss.preparation > 0, "Boss preserves the prepared roster and health"): return
	battle.boss.preparation = 0.0
	if not require(battle.boss.display_name == "庄园主" and battle.boss.manor != null, "Greyford enters the granary"): return
	for i in 75:
		await physics_frame
		if not battle.boss.windup_snapshot().is_empty():
			break
	if not require(battle.boss.locked and battle.boss.manor.action == "lord", "first summon has a real windup"): return
	await capture("boss")
	for i in 120:
		await physics_frame
		if battle.boss.manor.members.size() == 6:
			break
	if not require(battle.enemies.size() == 7 and battle.boss.manor.members.size() == 6, "all six scarecrows join the battle"): return
	preload("res://tests/support/manor_finish.gd").finish(battle, battle.boss.max_hp)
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
	change_scene_to_node(fresh_battle)
	await scene_changed
	var skipped := current_scene
	if not require(GATE.open(skipped), "events open the gate even without brewing"): return
	skipped.player.position = skipped.portal_position
	skipped._unhandled_input(action(&"interact"))
	skipped.portal_dialog.get_ok_button().pressed.emit()
	skipped = current_scene
	if not require(is_instance_valid(skipped.boss) and skipped.quality_battle != null, "can enter Boss on a fresh run without brewing"): return
	print("ALCHEMY_GODOT_MIGRATION_PASS menu camera battle loadout coins xp free_boss confirm cancel prep granary summon settlement")
	current_scene.music.stop()
	for file: String in [flow_save, no_tutorial_save]:
		for suffix: String in ["", ".tmp", ".bak"]:
			var path := ProjectSettings.globalize_path(file + suffix)
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
	await create_timer(0.15).timeout
	quit()

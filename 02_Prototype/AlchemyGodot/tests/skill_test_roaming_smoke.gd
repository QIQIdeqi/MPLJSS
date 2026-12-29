extends SceneTree

const LOG := preload("res://tests/base_rune_matrix.gd").RuntimeErrors
const ENEMY := preload("res://scripts/field_enemy.gd")
const DUMMY := preload("res://scripts/skill_test_dummy.gd")
var checks := 0
var failures := 0
var stage
var panel

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		push_error(label)
		failures += 1

func select_mode(index: int) -> void:
	panel.arena_mode.select(index)
	panel.arena_mode.item_selected.emit(index)

func capture(file: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(file) == OK, "capture " + file)

func _run() -> void:
	var logger := LOG.new()
	OS.add_logger(logger)
	stage = load("res://scenes/skill_test_stage.tscn").instantiate()
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	await process_frame
	panel = stage._build_panel
	check(not stage.roaming and stage.enemies.size() == 3 and stage.enemies[0].body is DUMMY, "default dummies")
	var proof := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--proof-png="):
			proof = arg.trim_prefix("--proof-png=")
	if not proof.is_empty():
		await capture(proof.get_base_dir().path_join("dummies.png"))
	stage.damage_enemy(stage.enemies[0], 500.0)
	select_mode(1)
	check(stage.roaming and stage.enemies.size() == 24 and stage._reviving.is_empty(), "switch cancels dummy revival")
	check(not panel.target_count.visible and not panel.practice.fixture.visible, "hide dummy fixtures")
	check(stage.quality_battle.active == ["sk_fireball"] and stage.build_damage == 0.0, "reset counters, keep build")
	var first: Dictionary = stage.enemies[0]
	var start: Vector2 = first.body.position
	stage.practice_chase()
	check(stage._test_pursuers.is_empty(), "no pursuit")
	first.freeze_left = 1.0
	stage._herd.advance(stage, 0.1)
	check(first.body.position == start, "freeze stops roaming")
	panel.apply_draft()
	first = stage.enemies[0]
	var roster: Array = stage.enemies.duplicate()
	var positions: Array = roster.map(func(e): return e.body.position)
	for tick in 300:
		stage._herd.advance(stage, 1.0 / 60)
		stage._enemy_contacts.solve(stage, 1.0 / 60)
	var moved := 0
	for i in roster.size():
		var body: ENEMY = roster[i].body
		if body.position.distance_to(positions[i]) > 5.0:
			moved += 1
		check(stage._herd.bounds.has_point(body.position) and body.attack_action == &"idle", "stays inside, no attacks")
	check(moved >= 22, "whole crowd moves independently")
	var route: Vector2 = first.body.position
	panel.apply_draft()
	check(stage.enemies[0].body.position == start and first.body.parked, "replay resets positions and recycles bodies")
	stage.player.position += Vector2(250, -100)
	for tick in 300:
		stage._herd.advance(stage, 1.0 / 60)
		stage._enemy_contacts.solve(stage, 1.0 / 60)
	check(stage.enemies[0].body.position.is_equal_approx(route), "player cannot steer crowd")
	panel.apply_draft()
	var victim: Dictionary = stage.enemies[0]
	stage.damage_enemy(victim, 500.0)
	check(stage.enemies.size() == 23 and victim.body.dying, "kill triggers death animation")
	for tick in 60:
		stage._physics_process(1.0 / 60)
	check(stage.enemies.size() == 24 and victim.body.parked and stage.defeated_art.is_empty(), "death and automatic refill")
	check(stage.enemies.all(func(e): return e.body is ENEMY and e.hp > 0.0), "refill uses real monsters")
	panel.tabs.current_tab = 1
	panel.practice._toggle("quick")
	check(stage.quality_battle.runes.rank("sk_fireball","quick") == 1 and stage.enemies.size() == 24, "rune trial in crowd")
	panel.practice._compare()
	check(stage.quality_battle.runes.rank("sk_fireball","quick") == 0 and stage.enemies[0].body.position == start, "bare comparison")
	panel.practice._compare()
	panel.tabs.current_tab = 0
	for tick in 360:
		stage._physics_process(1.0 / 60)
	check(stage.build_hits > 0 and stage.hp == stage.MAX_HP, "combat hits moving monsters, no incoming damage")
	stage.damage_enemy(stage.enemies[0], 500.0)
	select_mode(0)
	check(stage._reviving.is_empty() and stage.defeated_art.is_empty(), "remove sleepers and death art")
	check(stage.enemies.size() == 3 and stage.enemies.all(func(e): return e.body is DUMMY), "switch restores dummy preset")
	check(panel.target_count.visible and panel.practice.fixture.visible, "dummy options restored")
	check(stage.quality_battle.runes.rank("sk_fireball","quick") == 1, "keep equipped rune")
	select_mode(1)
	panel.tabs.current_tab = 3
	check(stage.enemies.size() == 24 and stage._test_pursuers.is_empty(), "base rune examples respect crowd mode")
	if "--all-skills" in OS.get_cmdline_user_args():
		await all_skills()
	if not proof.is_empty():
		panel.tabs.current_tab = 0
		stage.set_physics_process(true)
		for i in 11:
			await physics_frame
		await capture(proof)
		panel.tabs.current_tab = 1
		for i in 106:
			await physics_frame
		await capture(proof.get_base_dir().path_join("runes.png"))
	stage.queue_free()
	await process_frame
	await process_frame
	print("SKILL_TEST_ROAMING checks=%d failures=%d engine_errors=%d" % [checks, failures, logger.errors])
	quit(1 if failures or logger.errors else 0)

func all_skills() -> void:
	var cast_count := 0
	for id: String in stage.BUILD_SKILLS.ids():
		check(stage.configure_quality_test([id], []), "load " + id)
		stage.test_basic_attack = false
		for i in 120:
			stage._physics_process(1.0 / 60)
		var did_cast: bool = stage.build_casts.has(id)
		check(did_cast, "first cast " + id)
		if did_cast:
			cast_count += 1
		check(stage.enemies.size() + stage._reviving.size() == stage._herd.COUNT, "count " + id)
		check(stage.enemies.all(func(e): return e.has("roam_slot") and e.body.attack_action == &"idle"), "passive " + id)
		await process_frame
	print("ROAMING all_skills=%d casts_in_first_2s=%d" % [stage.BUILD_SKILLS.ids().size(), cast_count])

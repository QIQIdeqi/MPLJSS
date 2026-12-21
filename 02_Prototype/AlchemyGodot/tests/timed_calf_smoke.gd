extends SceneTree
## --headless --script res://tests/timed_calf_smoke.gd -- --migration-test
## With a renderer, HD_FRAMES saves the HUD at full health, on hit and zoomed in.
const ENEMY := preload("res://scripts/field_enemy.gd")
const CHUNK := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const HEALTH := preload("res://ui/story_ui/player_health_hud.gd")
const VIEW := preload("res://scripts/hd_battle_view.gd")
const ART := preload("res://scripts/hd2d/art_direction.gd")
const DT := 1.0 / 60.0
var checks := 0
var failures := 0
var frames := ""

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("TIMED CALF " + detail)

func timed(field, period: int) -> Array:
	return field.enemies.filter(func(e: Dictionary) -> bool: return e.get("timed_elite_period", -1) == period)

func verify_spawn(field, period: int) -> void:
	var entries := timed(field, period)
	check(entries.size() == 1, "%s period %d exactly one elite" % [field.level_id, period])
	if entries.is_empty():
		return
	var e: Dictionary = entries[0]
	check(e.elite and e.expedition_elite and e.ordinary_spawn and e.body.species == ENEMY.Species.CALF,
		"ordinary elite stats, drops and calf actions")
	check(is_equal_approx(71.0 * e.body.art.scale.y, 1.50 * field.player.STANDING_HEIGHT * field.player.art.scale.y)
		and is_equal_approx(e.body.footprint_radius(), ENEMY.FOOT_RADIUS), "150% height with standard terrain clearance")
	check(e.hp == 100.0 and e.max_hp == 100.0, "fixed 100 HP after all regional modifiers")
	check(not e.has("world_event") and e.has("spawn_grace_left"), "safe arrival outside event quotas")
	check(e.body.position.distance_to(field.player.position) >= 132.0, "not on top of player")
	if field.has_method("lab_can_walk"):
		check(field.lab_can_walk(e.body.position, 10.0) and field.encounter.owned_enemies.has(e), "reachable resident")
	for i in 3:
		field._advance_ordinary_spawns(DT)
	check(timed(field, period).size() == 1, "no repeat while alive")

func capture(tag: String) -> void:
	if frames.is_empty():
		return
	await RenderingServer.frame_post_draw
	var mode := "hd" if ART.enabled() else "classic"
	var file := frames.path_join("timed-calf-%s-%s.png" % [mode, tag])
	check(root.get_texture().get_image().save_png(file) == OK, "saved " + file)

func verify_gauge(field) -> void:
	var hud = field.get_node("Interface/CombatHUD")
	var foot: HEALTH = hud.get_node("Foot")
	var bar := hud.get_node_or_null("TimedCalfHealth1") as HEALTH
	check(is_instance_valid(bar), "first timed calf has a player-style gauge")
	if not bar or timed(field, 1).is_empty():
		return
	var entry: Dictionary = timed(field, 1)[0]
	var body: ENEMY = entry.body
	hud.set_process(false)
	field.get_node("Interface").show()
	field.update_camera(0.0)
	field.camera.make_current()
	field.camera.force_update_scroll()
	# Stage the comparison on open ground, clear of the eastern tree and resource sign.
	body.position = field.player.position + Vector2(-80, -18)
	body.face_direction(Vector2.RIGHT)
	entry.spawn_grace_frame -= 1
	field.WORLD_EVENT_ARRIVAL.hold(entry, 1.0)
	hud._process(0.0)
	check(bar.is_visible_in_tree() and bar.size == foot.size and bar.material != foot.material
		and bar.mouse_filter == Control.MOUSE_FILTER_IGNORE and bar.get_theme_stylebox("fill") is StyleBoxEmpty,
		"player layout with independent material and no input interception")
	check(bar.max_value == 100.0 and bar.value == 100.0 and bar.shown_ratio == 1.0, "initial health")
	var before := bar.position
	body.position.x += 4000.0
	hud._process(DT)
	check(not bar.visible, "no floating gauge outside the camera")
	body.position = field.player.position + Vector2(-112, -18)
	hud._process(DT)
	check(bar.visible and bar.position.x < before.x and bar.get_rect().end.y < body.art.get_global_transform_with_canvas().origin.y,
		"canvas gauge follows movement above the calf")
	if not frames.is_empty():
		field.hd_view = VIEW.new()
		field.add_child(field.hd_view)
		field.hd_view.attach(field)
		field.hd_view.set_process(false)
		field.hd_view.world_view.preview_environment_paused = true
		await process_frame
		field.hd_view._process(0.0)
		hud._process(0.0)
		check(bar.visible, "projected gauge visible")
		await capture("full")
	var player_hp: float = foot.value
	field.damage_enemy(entry, 37.5)
	var hit_at: Vector2
	if is_instance_valid(field.hd_view):
		field.hd_view._process(0.0)
		var world = field.hd_view.world_view
		hit_at = world.camera.unproject_position(world.damage_numbers.back().global_position)
	else:
		var label: Label = field._combat_popups.back()
		hit_at = label.get_global_transform_with_canvas() * label.pivot_offset
	hud._process(0.045)
	check(hit_at.y < bar.position.y - bar.size.y, "floating damage clears the gauge")
	check(entry.hp == 62.5 and bar.value == entry.hp and bar.shown_ratio > 0.625 and bar.shown_ratio < 1.0
		and bar.damage_trail_alpha > 0.0 and foot.value == player_hp, "real hit animates only this gauge")
	await capture("hit")
	before = bar.position
	if is_instance_valid(field.hd_view):
		body.hurt_left = 0.0
		body.update_art()
		field.hd_view.world_view.world_zoom.amount = 1.0
		field.hd_view._process(0.0)
	else:
		field.camera.zoom *= 1.4
		field.camera.force_update_scroll()
	hud._process(0.5)
	check(bar.visible and bar.position != before and bar.size == foot.size and is_equal_approx(bar.shown_ratio, 0.625)
		and is_zero_approx(bar.damage_trail_alpha), "zoom reprojects the gauge and damage settles")
	await capture("zoom")
	field.ended = true
	hud._process(0.0)
	check(not bar.visible, "settlement hides the gauge")
	field.ended = false
	hud._process(0.0)
	check(bar.visible and bar.shown_ratio == 0.625, "returning HUD shows actual life")

func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	if DisplayServer.get_name() != "headless":
		frames = OS.get_environment("HD_FRAMES").replace("\\", "/")
		if not frames.is_empty() and (not frames.is_absolute_path() or DirAccess.make_dir_recursive_absolute(frames) != OK):
			push_error("Invalid HD_FRAMES")
			quit(2)
			return
	var levels: Array = CHUNK.REGIONS.keys()
	levels.append_array([&"greyford_wilds", &"patrol_c02"])
	for id: StringName in levels:
		var field = load("res://scenes/levels/%s.tscn" % id).instantiate()
		field.stage_active = false
		field.field_seed = 26
		field.save_path = "user://timed_calf_%s_%d.cfg" % [id,OS.get_process_id()]
		root.add_child(field)
		current_scene = field
		field.set_physics_process(false)
		field.player.set_physics_process(false)
		check(field.startup_complete, "load %s" % id)
		field.stage_active = true
		field.run_time = 180.0 - 2.0 * DT
		field._physics_process(DT)
		check(timed(field, 1).is_empty(), "no early elite")
		field.portal_dialog.show()
		var before: float = field.run_time
		field._physics_process(DT)
		check(field.run_time == before and timed(field, 1).is_empty(), "modal pauses the combat clock")
		field.portal_dialog.hide()
		field._physics_process(DT)
		verify_spawn(field, 1)
		if id == &"greyford_01":
			var state: Dictionary = field.capture_run()
			check(state.get("timed_elite_period") == 1, "checkpoint remembers the last spawn")
			var resumed = field.prepare_stage(id, state)
			check(is_instance_valid(resumed), "checkpoint reloads")
			if is_instance_valid(resumed):
				resumed._advance_timed_elite(DT)
				check(timed(resumed,1).is_empty() and not resumed.has_node("Interface/CombatHUD/TimedCalfHealth1"),
					"resume never repeats a paid interval or leaves an orphan gauge")
				resumed.queue_free()
			state.erase("timed_elite_period")
			state.run_time = 539.5
			var old = field.prepare_stage(id, state)
			check(is_instance_valid(old), "legacy checkpoint reloads")
			if is_instance_valid(old):
				old._advance_timed_elite(DT)
				check(timed(old,2).is_empty(), "old checkpoint has no historical debt")
				old.level = 12
				old.run_time = 540.0
				old._advance_timed_elite(DT)
				check(timed(old,3).size() == 1 and timed(old,3)[0].max_hp == 100.0
					and old.has_node("Interface/CombatHUD/TimedCalfHealth3"), "legacy resume at high level")
				old.queue_free()
			await verify_gauge(field)
		if id == &"greyford_wilds":
			var hud = field.get_node("Interface/CombatHUD")
			var bar := hud.get_node_or_null("TimedCalfHealth1") as HEALTH
			field.run_time = 360.0 - DT
			field._enter_chamber({"id":"test_rift","key":field.active_key,"style":0,"position":field.player.position,"label":"首领"})
			field._physics_process(DT)
			hud._process(0.0)
			check(bar and not bar.visible and bar.is_queued_for_deletion(), "retired surface calf leaves no gauge in chamber")
			check(field.run_time < 360.0 and timed(field,2).is_empty(), "no field timer or reinforcement in boss chamber")
			field._leave_chamber()
			var key := Vector2i.RIGHT
			var next: Dictionary = field._load_chunk(key)
			field.player.position = next.start
			field.encounter.sync_active_chunk(key)
			var pulse: String = field.encounter._pulse_ids[key]
			field.encounter._pulse_ids.erase(key)
			field.run_time = 360.0
			field._advance_timed_elite(DT)
			check(timed(field,2).is_empty() and field.capture_run().timed_elite_period == 1, "no safe spawn does not spend interval")
			field.encounter._pulse_ids[key] = pulse
			field.run_time += 0.5
			field._advance_timed_elite(0.5)
			verify_spawn(field,2)
			check(timed(field,2).size() == 1 and timed(field,2)[0].wilds_home_chunk == key, "spawn follows current chunk")
		else:
			field.run_time = 360.0 - DT
			field._physics_process(DT)
			verify_spawn(field, 2)
		if id == &"greyford_01" and not timed(field,1).is_empty():
			var hud = field.get_node("Interface/CombatHUD")
			var first := hud.get_node_or_null("TimedCalfHealth1") as HEALTH
			var second := hud.get_node_or_null("TimedCalfHealth2") as HEALTH
			hud._process(0.0)
			check(first and second and first.value == 62.5 and second.value == 100.0, "independent concurrent gauges")
			field.damage_enemy(timed(field,1)[0], 100.0)
			hud._process(0.0)
			check(first and not first.visible and first.is_queued_for_deletion() and second and not second.is_queued_for_deletion(),
				"death retires only the defeated calf's gauge")
			var group: Dictionary = field.encounter._groups[field.encounter._pulse_ids[field.active_key]]
			var common: Dictionary = field.encounter._spawn(group, field.player.position, ENEMY.Kind.SKELETON, false, false, 0)
			var elite: Dictionary = field.encounter._spawn(group, field.player.position, ENEMY.Kind.SKELETON, true, false, 1)
			hud._process(0.0)
			check(hud._timed_calves.size() == 1 and is_equal_approx(elite.max_hp, common.max_hp * ENEMY.ROAMING_ELITE_HP_SCALE),
				"untimed packs retain their original health multiplier and do not gain a gauge")
		print("TIMED CALF ", id, " ", checks-failures, "/", checks)
		current_scene = null
		field.queue_free()
		await process_frame
		await process_frame
	print("TIMED CALF checks=", checks, " failures=", failures)
	quit(1 if failures else 0)

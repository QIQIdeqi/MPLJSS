extends SceneTree
## Real casts and screenshots use the same menu, bindings, targets and simulation clock.

const STEP := 1.0 / 60.0
const CONTACT := "quality_contact_fx"
const RUNE := "quality_rune_fx"
const FLASK := "sk_blast_flask"
const LOADOUT := ["sk_fireball", FLASK, "sk_wave", "sk_ground_spike", "sk_soul_needle"]
const POSITIONS := [Vector2(104, 0), Vector2(117, 17), Vector2(133, -22),
		Vector2(153, 31), Vector2(167, -26)]

var stage
var layer: Node
var counts := {}
var output := ""
var motion_output := ""
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("IMPACT_FAIL ", label)
	return ok

func run() -> void:
	if not "--migration-test" in OS.get_cmdline_user_args():
		quit(2)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			output = arg.trim_prefix("--capture-dir=")
		if arg.begins_with("--motion-dir="):
			motion_output = arg.trim_prefix("--motion-dir=")
	if (not output.is_empty() or not motion_output.is_empty()) and DisplayServer.get_name() == "headless":
		quit(2)
		return
	change_scene_to_file("res://scenes/skill_test_stage.tscn")
	await scene_changed
	stage = current_scene
	stage.set_physics_process(false)
	stage.crit_chance = 0.0
	stage.player.set_physics_process(false)
	stage._build_panel.hide()
	layer = stage.hd_view.world_view.attack_effects if is_instance_valid(stage.hd_view) else stage.effects
	layer.child_entered_tree.connect(on_effect)
	for count in [1, 2, 3, 5]:
		review_contacts(count, false)
	review_contacts(1, true)
	review_payment()
	await review_optics()
	await review_joint_strike()
	await review_bolt(false)
	await review_bolt(true)
	await review_bolt(true,true)
	await review_loadout()
	await review_boss_warning()
	print("QUALITY_IMPACT_REVIEW checks=%d failures=%d display=%s" % [checks, failures, DisplayServer.get_name()])
	quit(1 if failures else 0)

func on_effect(node: Node) -> void:
	var id := str(node.get_meta("skill_id", ""))
	if id.is_empty():
		return
	var key := id + ":" + str(node.get_meta("event", ""))
	counts[key] = int(counts.get(key, 0)) + 1

func events(id: String, event: String) -> int:
	return counts.get(id + ":" + event, 0)

func bind_rune(host: String, rune: String, slot: int) -> Dictionary:
	return {"host":host, "rune":rune, "level":1, "slot":slot}

func setup_build(ids: Array, bindings: Array, eligible := 5) -> bool:
	stage.set_test_dummy_count(5)
	if not check(stage.configure_quality_test(ids, bindings), "legal five-slot build " + str(ids)):
		return false
	stage.test_basic_attack = false
	for i in stage.enemies.size():
		var offset: Vector2 = POSITIONS[i] if i < eligible else Vector2(1280 + 64 * i, 0)
		stage.enemies[i].body.position = stage.player.position + offset
	counts.clear()
	return true

func step(frames: int) -> void:
	for frame in frames:
		stage._physics_process(STEP)
		step_art()

func step_art() -> void:
	# Physics and the two render clocks must agree even while saving a frame to disk.
	for effect in layer.get_children():
		if effect.is_queued_for_deletion():
			continue
		if "paint" in effect:
			effect.paint.sample(STEP)
		elif "art" in effect and effect.has_method("_process"):
			effect.set_process(false)
			effect._process(STEP)

func capture(label: String) -> void:
	if output.is_empty():
		return
	await save_frame(output.path_join(label + ".png"))

func save_frame(filename: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(filename) == OK, filename + " image")

func live(id: String, event: String) -> Variant:
	for fx in layer.get_children():
		if not fx.is_queued_for_deletion() and fx.get_meta("skill_id","") == id and "art" in fx and fx.art.event_name == event:
			return fx.art
	return null

func review_contacts(count: int, lethal: bool) -> void:
	if not setup_build([FLASK], [], count):
		return
	if lethal:
		stage.enemies[0].hp = 1.0
	step(5)
	check(events(CONTACT, "release") == 1, "one hand glint for the actual cast")
	check(stage.build_hits == 0 and events(CONTACT, "touch") + events(CONTACT, "finish") + events(CONTACT, "cluster") == 0,
			"windup has no damage or result accent")
	step(52)
	check(stage.build_hits == count and stage.build_dummy_kills == int(lethal), "flask hits all targets inside the blast once")
	check(events(CONTACT, "touch") + events(CONTACT, "finish") + events(CONTACT, "cluster") == mini(count,4),
			"flask contacts respect the four-accent limit")
	check(events(CONTACT, "cluster") == int(count >= 3) and events(CONTACT, "finish") == int(lethal),
			"cluster and lethal accents respond to real hits: " + str(count))

func review_payment() -> void:
	if not setup_build([FLASK], []):
		return
	var manager: SkillManager = stage.test_skills()
	var rt := manager.runtime_for(FLASK)
	manager.quality_origin = stage.player.position
	manager._begin_cast(rt)
	var victim: Dictionary = stage.enemies[0]
	manager._hit(rt, victim, func(_e, _raw, _time, _slow, _color): return 0.0)
	check(events(CONTACT, "touch") == 0, "zero damage does not flash")
	for hit in 6:
		manager._hit(rt, victim, stage.damage_brew_enemy, 1.0, 0.0, 0.0, true, 1.0)
	check(events(CONTACT, "touch") == 1 and events(CONTACT, "cluster") == 0,
			"six same-frame hits on the same body only light it once")
	manager.combat_clock += 0.12
	manager._hit(rt, victim, stage.damage_brew_enemy, 1.0, 0.0, 0.0, true, 1.0)
	check(events(CONTACT, "touch") == 2, "the next pulse can flash the same target")
	manager._begin_cast(rt)
	stage.enemies[2].hp = 1.0
	for index in 4:
		manager._hit(rt, stage.enemies[index], stage.damage_brew_enemy, 1.0, 0.0, 0.0, true, 1.0)
	check(events(CONTACT, "finish") == 1 and events(CONTACT, "cluster") == 0 and events(CONTACT, "touch") == 5,
			"lethal third contact takes the sole accent and the fourth stays light")

func review_optics() -> void:
	for host in ["sk_iceland_prism", "sk_furnace_lens", "sk_soul_needle",
			"sk_quartz_reed"]:
		if not setup_build([host], [], 3):
			return
		for i in 3:
			stage.enemies[i].body.position = stage.player.position + [Vector2(108, 0), Vector2(185, -55), Vector2(201, 48)][i]
		for tick in range(1, 43):
			step(1)
			if not motion_output.is_empty() and tick % 2 == 0:
				await save_frame(motion_output.path_join("%s-%03d.png" % [host, tick / 2]))
			if tick in [6, 12, 17, 24]:
				await capture("%s-%03d" % [host, tick])
		check(events(CONTACT, "release") == 1, host + " has one launch")
		check(stage.build_hits > 0 and events(CONTACT, "touch") > 0, host + " pays and shows the first contact")

func review_joint_strike() -> void:
	var ids := ["sk_ground_spike", "sk_iceland_prism", "sk_fireball", FLASK, "sk_soul_needle"]
	if not setup_build(ids, [], 2):
		return
	var battle = stage.quality_battle
	for i in 2:
		stage.enemies[i].hp = 2000.0
		stage.enemies[i].max_hp = 2000.0
	check(battle.charge_practice(0), "activate joint strike")
	check(battle.effects.kind == "crystal_221", "crystal owns the tie")
	var setup = live("resonance_mixed_fx","reaction_joint_set")
	check(setup != null and setup.state.form == "point" and setup.state.points.size() == 2,
		"two pairs converge on the soul needle")
	var hit_tick := -1
	for tick in range(1, 52):
		battle.advance(STEP, true)
		step_art()
		if stage.enemies[0].hp < 2000.0 and hit_tick < 0:
			hit_tick = tick
			var hit = live("resonance_mixed_fx","reaction_joint_hit")
			check(hit != null and setup != null and hit.aim.is_equal_approx(setup.aim) and hit.cursor > 0,
				"joint strike pressure lands on the forecast point at the damage frame")
			check(is_equal_approx(float(stage.enemies[0].hp),float(stage.enemies[1].hp)),
				"both nearby targets receive the same single strike")
		if tick in [13, 24, 30]:
			await capture("crystal-joint-%03d" % tick)
		if not motion_output.is_empty() and tick % 2 == 0:
			await save_frame(motion_output.path_join("crystal-joint-%03d.png" % (tick / 2)))
	check(hit_tick in [24,25], "0.4 second lead-in, no early damage")
	check(int(counts.get("resonance_mixed_fx:reaction_joint_hit",0)) == 1, "one joint impact for both flanks")

func review_bolt(modified: bool, extended := false) -> void:
	var bindings := [bind_rune("magic_bolt", "split", 0), bind_rune("magic_bolt", "pierce", 1)] if modified else []
	if extended:
		bindings.append({"host":"magic_bolt", "rune":"cast_range", "level":2, "slot":2})
	if not setup_build([], bindings, 2):
		return
	for i in 2:
		# The rear dummy is beyond 148 px, within the 214.6 px extended range.
		stage.enemies[i].body.position = stage.player.position + Vector2(122 + i * 84, 0)
	stage.test_basic_attack = true
	step(5)
	stage.test_basic_attack = false
	var expected := 2 if modified else 1
	var label := "bolt-split-pierce" if modified else "bolt-base"
	if extended:
		label += "-range"
	check(stage.basic_projectiles.size() == expected and events(CONTACT, "bolt_flight") == expected,
			label + " has one renderer per actual projectile")
	check(stage.build_hits == 0 and events(CONTACT, "bolt_hit") == 0, label + " has no early hit")
	if modified and stage.basic_projectiles.size() == 2:
		check(stage.basic_projectiles[0].visual_branch == -stage.basic_projectiles[1].visual_branch
				and stage.basic_projectiles[0].visual_branch != 0, "split has two opposite visual offsets")
	await capture(label + "-flight")
	step(11)
	check(stage.enemies[0].hp < stage.enemies[0].max_hp and stage.enemies[1].hp == stage.enemies[1].max_hp,
			label + " front row hit before the rear")
	await capture(label + "-front")
	step(12)
	# The two native missiles mark their direct hits. The shared piercing
	# path marks its own rear contact exactly once, using the rune renderer.
	check((stage.enemies[1].hp < stage.enemies[1].max_hp) == extended, label + " range boundary")
	check(events(CONTACT, "bolt_hit") == expected and events(RUNE,"path_impact") == int(extended)
			and stage.build_hits == expected + int(extended), label + " one mark per real contact")
	await capture(label + "-rear")

func review_loadout() -> void:
	if not setup_build(LOADOUT, [bind_rune("sk_fireball","tracking",0), bind_rune("sk_soul_needle","link",0)]):
		return
	var warning_at: Vector2 = stage.player.position + Vector2(40,-22)
	# This is the actual enemy hazard used in field.gd: .32 s warning, then active spores.
	stage.fire_web(stage.actors.to_global(warning_at), Vector2.ZERO, stage.FIELD_ENEMY.Kind.MUSHROOM)
	var snapshots := [3, 9, 15, 21, 29, 42, 62]
	for tick in range(1, 91):
		step(1)
		if tick == 15:
			check(stage.spore_patches.size() == 1 and stage.spore_patches[0].next_hit > 0.0,
					"five-skill cast overlaps the real enemy windup before it arms")
		if tick in snapshots:
			await capture("five-casts-%03d" % tick)
		if not motion_output.is_empty() and tick % 2 == 0:
			await save_frame(motion_output.path_join("mix-%03d.png" % (tick / 2 - 1)))
	check(stage.build_casts.size() == 5 and stage.build_hits >= 5, "five hosts cast and damaging skills land")
	check(stage.spore_patches.size() == 1 and stage.spore_patches[0].remaining < 2.48, "enemy hazard became active")

func review_boss_warning() -> void:
	# The King uses the dash windup and has no adds to intercept fireballs.
	var loadout: Dictionary = stage.quality_battle.snapshot()
	var field = load("res://scenes/levels/capital_05.tscn").instantiate()
	field.stage_active = false
	field.field_seed = 120
	field.save_path = ""
	change_scene_to_node(field)
	await scene_changed
	var incoming: Dictionary = field.capture_run()
	incoming.quality_battle = loadout
	# All five hosts are live at entry. An invented level-up would open the
	# rune picker and freeze the telegraph before the first combat tick.
	incoming.level = loadout.rewarded_level
	incoming.skills = []
	var arena = load("res://scenes/levels/capital_05_boss.tscn").instantiate()
	arena.incoming_run = incoming
	arena.field_seed = incoming.stage_seed
	arena.stage_active = false
	arena.save_path = ""
	change_scene_to_node(arena)
	await scene_changed
	if not check(arena.startup_complete and arena.boss != null and arena.quality_battle.active.size() == 5,
			"actual boss scene received the five-skill build"):
		return
	if not check(not arena.quality_battle.runes.has_pending(), "no pending draft on the boss handoff"):
		return
	arena.activate_stage()
	arena.set_physics_process(false)
	arena.player.set_physics_process(false)
	stage = arena
	layer = arena.hd_view.world_view.attack_effects if is_instance_valid(arena.hd_view) else arena.effects
	layer.child_entered_tree.connect(on_effect)
	counts.clear()
	var boss = arena.boss
	boss.body.position = arena.player.position + Vector2(120, 0)
	boss.preparation = 0.0
	boss.phase = boss.Phase.AIM_DASH
	boss.locked = false
	boss.elapsed = 0.60
	for frame in 22:
		arena._physics_process(STEP)
		step_art()
		if frame in [7, 14, 19]:
			check(not boss.windup_snapshot().is_empty(), "boss aim stays locked while skills resolve")
			await capture("boss-windup-%02d" % (frame + 1))
	check(boss.entry.hp < boss.max_hp and not boss.windup_snapshot().is_empty(), "boss takes damage during a real telegraph")
	check(events(CONTACT,"touch") > 0, "native hit feedback remains visible during the boss telegraph")

extends SceneTree
## Real casts and screenshots use the same menu, bindings, targets and simulation clock.

const STEP := 1.0 / 60.0
const CONTACT := "quality_contact_fx"
const RUNE := "quality_rune_fx"
const SIEVE := "sk_roasting_sieve"
const WEIR := "sk_drip_weir"
const ANVIL := "sk_calcite_anvil"
const NEEDLE := "sk_dual_chamber_needle"
const LOADOUT := [WEIR, ANVIL, SIEVE, NEEDLE, "sk_tuning_fork"]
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
	change_scene_to_file("res://scenes/menu.tscn")
	await scene_changed
	current_scene.get_node("Actions/SkillTest").pressed.emit()
	await scene_changed
	stage = current_scene
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage._panel.hide()
	stage._build_panel.hide()
	layer = stage.hd_view.world_view.attack_effects if is_instance_valid(stage.hd_view) else stage.effects
	layer.child_entered_tree.connect(on_effect)
	for count in [2, 3, 5]:
		review_contacts(count, false)
	review_contacts(1, true)
	for enabled in [false, true]:
		await review_weir(enabled)
		await review_shove(enabled)
		await review_needle(enabled)
	await review_needle(true, 1)
	await review_bolt(false)
	await review_bolt(true)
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
		if not effect.is_queued_for_deletion() and "art" in effect and effect.has_method("_process"):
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
	if not setup_build([SIEVE], [], count):
		return
	if lethal:
		stage.enemies[0].hp = 1.0
	step(5)
	check(stage.build_hits == 0 and events(CONTACT, "finish") + events(CONTACT, "cluster") == 0,
			"windup has no damage or result accent")
	step(18)
	check(stage.build_hits == mini(4,count) and stage.build_dummy_kills == int(lethal), "sieve paid hits only")
	check(events(CONTACT, "cluster") == int(count >= 3) and events(CONTACT, "finish") == int(lethal),
			"two, three, four contacts and lethal single each respect the one-accent rule: " + str(count))

func review_weir(follows: bool) -> void:
	var runes := [bind_rune(WEIR, "follow", 1)] if follows else []
	if not setup_build([WEIR], runes, 2):
		return
	var label := "weir-follow" if follows else "weir-base"
	step(15)
	var cast = live(WEIR, "cast")
	if not check(cast != null, label + " begins"):
		return
	var original: Vector2 = cast.state.pos
	stage.player.position += Vector2(72, 0)
	step(20)
	var center: Vector2 = cast.state.pos
	check(center.is_equal_approx(stage.player.position if follows else original), label + " center after walking")
	check(stage.build_hits == 0, label + " water present before first pulse")
	await capture(label + "-quiet")
	step(28)
	check(stage.build_hits > 0 and events(WEIR, "impact") == 1, label + " first paid crest")
	await capture(label + "-crest")
	step(60)
	check(events(WEIR, "impact") == 2 and events(CONTACT,"cluster") == 0,
			label + " two damaging pulses against the same two bodies do not produce a crowd accent")

func review_shove(pins: bool) -> void:
	var runes := [bind_rune(ANVIL, "pin", 1)] if pins else []
	if not setup_build([ANVIL], runes):
		return
	var label := "anvil-pin" if pins else "anvil-base"
	var starts := {}
	for e in stage.enemies:
		starts[e.body.get_instance_id()] = e.body.position
	step(12)
	check(stage.build_hits == 0 and events(CONTACT, "displace") == 0, label + " holds the weight before impact")
	await capture(label + "-raised")
	step(9)
	var pushes := 0
	for e in stage.enemies:
		var origin: Vector2 = starts[e.body.get_instance_id()]
		if origin.distance_to(e.body.position) < 1.0:
			continue
		pushes += 1
		var found := false
		for fx in layer.get_children():
			if fx.get_meta("skill_id","") == CONTACT and not fx.is_queued_for_deletion() and fx.art.event_name == "displace":
				if fx.art.source.is_equal_approx(origin) and fx.art.aim.is_equal_approx(e.body.position):
					found = true
		check(found, label + " trail matches actual movement endpoints")
	check(pushes == 2 and events(CONTACT, "displace") == pushes, label + " only the two moved dummies leave a trail")
	check((events(RUNE, "pin") > 0) == pins, label + " locking art belongs to the rune")
	await capture(label + "-landed")

func review_needle(linked: bool, eligible := 2) -> void:
	var runes := [bind_rune(NEEDLE, "link", 0)] if linked else []
	if not setup_build([NEEDLE], runes, eligible):
		return
	var label := "needle-link" if linked else "needle-base"
	var link_expected := linked and eligible >= 2
	stage.enemies[0].body.position = stage.player.position + Vector2(104, -24)
	if eligible >= 2:
		stage.enemies[1].body.position = stage.player.position + Vector2(138, 59)
	# Full health makes optional aether life steal independent from the later pickup check.
	stage.hp = stage.MAX_HP
	var start_hp: float = stage.hp
	step(5)
	check(stage.build_hits == 0, label + " flight precedes contact")
	if eligible >= 2:
		await capture(label + "-flight")
	step(14)
	check(events(RUNE, "link_hit") == int(link_expected), label + " no transfer without a second legal target")
	check(stage.enemies.filter(func(e): return e.hp < e.max_hp).size() == (2 if link_expected else 1),
			label + " transfer matches the number of hurt dummies")
	check(stage.hp == start_hp and events(NEEDLE, "impact") == 1, label + " medicine left where the needle hit")
	if eligible >= 2:
		await capture(label + "-contact")
	stage.hp = start_hp - 20.0
	var before_pickup: float = stage.hp
	stage.player.position = stage.enemies[0].body.position
	step(1)
	check(is_equal_approx(stage.hp - before_pickup, 10.0) and events(NEEDLE, "impact") == 2,
			label + " only picking up the dose grants the ten health")
	if eligible >= 2:
		await capture(label + "-pickup")

func review_bolt(modified: bool) -> void:
	var bindings := [bind_rune("magic_bolt", "split", 0), bind_rune("magic_bolt", "pierce", 1)] if modified else []
	if not setup_build([], bindings, 2):
		return
	for i in 2:
		stage.enemies[i].body.position = stage.player.position + Vector2(122 + i * 68, 0)
	stage.test_basic_attack = true
	step(5)
	stage.test_basic_attack = false
	var expected := 2 if modified else 1
	var label := "bolt-split-pierce" if modified else "bolt-base"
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
	check((stage.enemies[1].hp < stage.enemies[1].max_hp) == modified and
			events(CONTACT, "bolt_hit") == (4 if modified else 1), label + " one mark per real contact")
	await capture(label + "-rear")

func review_loadout() -> void:
	if not setup_build(LOADOUT, [bind_rune(WEIR,"follow",1), bind_rune(ANVIL,"pin",1),
			bind_rune(NEEDLE,"link",0), bind_rune(SIEVE,"focus",1)]):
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
	check(stage.build_casts.size() == 5 and stage.build_hits >= 5, "all five hosts actually cast and deal damage")
	check(stage.spore_patches.size() == 1 and stage.spore_patches[0].remaining < 2.48, "enemy hazard became active")

func review_boss_warning() -> void:
	# Build a real handoff so the boss uses the same acquisition and combat rules as an expedition.
	var loadout: Dictionary = stage.quality_battle.snapshot()
	var field = load("res://scenes/levels/greyford_01.tscn").instantiate()
	field.stage_active = false
	field.field_seed = 120
	field.save_path = ""
	change_scene_to_node(field)
	await scene_changed
	var incoming: Dictionary = field.capture_run()
	incoming.quality_battle = loadout
	incoming.level = 4
	incoming.skills = []
	var arena = load("res://scenes/levels/greyford_01_boss.tscn").instantiate()
	arena.incoming_run = incoming
	arena.field_seed = incoming.stage_seed
	arena.stage_active = false
	arena.save_path = ""
	change_scene_to_node(arena)
	await scene_changed
	if not check(arena.startup_complete and arena.boss != null and arena.quality_battle.active.size() == 5,
			"actual boss scene received the five-skill build"):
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
	check(events(ANVIL, "impact") > 0 and events(CONTACT, "displace") == 0 and events(RUNE, "pin") == 0,
			"boss resists the anvil without a false slide or pin")

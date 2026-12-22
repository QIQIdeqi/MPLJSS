extends SceneTree
## Real terrain, F, altar channels, support charges and production actor AI.
const SCENE := "res://scenes/levels/greyford_wilds.tscn"
const C := preload("res://scripts/world_events/catalog.gd")
const GEN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const ENEMY := preload("res://scripts/field_enemy.gd")
const FAUNA := preload("res://scripts/field_fauna_art.gd")
const CURVE := preload("res://scripts/expedition_rebuild/pressure_v5.gd")
const ELITE := preload("res://scripts/expedition_rebuild/event_elite_v5.gd")
const LEGACY := preload("res://scripts/world_events/runtime.gd")
const KEYS := [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 2), Vector2i(2, -2), Vector2i(3, 2), Vector2i(-4, -2)]

var field
var event
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	field = (load(SCENE) as PackedScene).instantiate()
	field.stage_active = false
	field.field_seed = 26
	field.save_path = "user://wilds_event_elite_%d.cfg" % OS.get_process_id()
	root.add_child(field)
	current_scene = field
	check(field.startup_complete and field.profile_path().is_empty(), "real selectable Wilds and isolated save")
	if not field.startup_complete:
		quit(1)
		return
	field.set_physics_process(false)
	field.crit_chance = 0.0
	field.stage_active = true
	event = field.world_events
	check(is_equal_approx(LEGACY.new()._support_damage_per_stack(), .22), "legacy stacks are unchanged")
	var row = field.enemy_config.row_for_kind(ENEMY.Kind.SKELETON)
	var bounded_all_ranks := true
	for lv in range(1, 31):
		var normal_hp := float(field.enemy_config.ordinary_stats_for(row, lv).hp) * CURVE.common_hp_scale(row.kind, lv, false)
		var event_hp: float = field.enemy_config.event_stats_for(row, lv).hp
		var altar_hp := ELITE.health(event_hp, normal_hp, false)
		var leader_hp := ELITE.health(event_hp, normal_hp, true)
		for terrain_level: int in [1, lv, 30]:
			var area_modifier := CURVE.terrain_modifiers(terrain_level, lv).x
			var area_altar := ELITE.health_after_terrain(altar_hp * area_modifier, altar_hp, normal_hp)
			var area_leader := ELITE.health_after_terrain(leader_hp * area_modifier, leader_hp, normal_hp)
			var area_normal_hp := normal_hp * area_modifier
			bounded_all_ranks = bounded_all_ranks and area_altar >= 5.0 * area_normal_hp - 0.001 				and area_leader <= 10.0 * area_normal_hp + 0.001 and area_leader >= area_altar - 0.001
	check(bounded_all_ranks, "Lv1–30 keeps both leaders at 5–10× actual same-species ordinary Wilds health")
	field.level = 3
	var altar := find_altar()
	check(not altar.is_empty(), "seed has an actual reachable altar")
	if not altar.is_empty():
		press_f()
		check(event.state == event.State.ACTIVE and event.mobs("elite").is_empty(), "altar requires channels before summon")
		for target: Vector2 in event.targets.duplicate():
			field.player.position = target
			press_f()
			event.tick(3.01)
		var leaders: Array[Dictionary] = event.mobs("elite")
		check(leaders.size() == 1, "two satellite interactions actually summon the altar elite")
		if not leaders.is_empty():
			check(leaders[0].body.position.is_equal_approx(altar.position), "the altar elite summons at the ritual center")
			_verify_elite_bonus(leaders[0])
			await exercise(leaders[0], "altar")
		# Complete whichever branch got exercised, then leave that site.
		if event.state == event.State.ACTIVE:
			event.finish(true)
		field.player.position = altar.position
		event.tick(4.0)
	var key := GEN.major_key(26, Vector2i(1, 0))
	var terrain_level := CURVE.terrain_level(key)
	var rushed := CURVE.terrain_modifiers(terrain_level, 4)
	check(rushed.x > 2.0 and rushed.y > 1.3,
		"underleveled rush is deliberately outside the normal 5–10s elite target")
	field.level = terrain_level
	var chunk: Dictionary = field._load_chunk(key)
	var site: Dictionary = chunk.sites[0]
	field.player.position = site.position
	event.tick(0.0)
	check(event.kind == C.Kind.EMPOWERED and event.state == event.State.OFFERED, "real generated reinforcement territory")
	if event.kind == C.Kind.EMPOWERED and event.state == event.State.OFFERED:
		press_f()
		var leaders: Array[Dictionary] = event.mobs("elite")
		var ordinary: Array[Dictionary] = event.mobs("support")
		check(leaders.is_empty() and ordinary.size()>=6,"requires two real reserve squads first")
		for e:Dictionary in ordinary.duplicate():
			if e.event_sector in [0,1]: field.damage_enemy(e,99999)
		event.tick(.05)
		leaders=event.mobs("elite");ordinary=event.mobs("support")
		check(leaders.size() == 1 and ordinary.size() >= 2, "one true elite with the remaining reserves after interception")
		if not leaders.is_empty() and not ordinary.is_empty():
			var leader: Dictionary = leaders[0]
			var damage: float = leader.body.attack_damage_multiplier()
			check(not ordinary[0].has("event_hit_radius") and is_equal_approx(ordinary[0].body.footprint_radius(), 9.0),
				"support monsters keep ordinary size and collision")
			event.tick(event.support_charge_delay(true)+.05)
			event.tick(event.support_charge_delay(false)+.05)
			event.tick(event.support_charge_delay(false)+.05)
			check(event.buffs == 3 and is_equal_approx(leader.body.attack_damage_multiplier(), damage * 1.30),
				"3 real support charges cap attack at 6.5× ordinary")
			await exercise(leader, "empowered")
	print("WILDS EVENT ELITES %d/%d" % [checks - failures, checks])
	quit(0 if failures == 0 else 1)

func _verify_elite_bonus(base: Dictionary) -> void:
	var row = field.enemy_config.row_for_kind(base.body.kind)
	field.encounter.flow.sweep.locked = true
	var boosted: Dictionary = field.add_enemy_at(row,base.body.position,1.0,false,true)
	event._configure_event_member(boosted,row,"elite")
	check(is_equal_approx(boosted.hp,base.hp+50.0) and boosted.max_hp == boosted.hp, "50 after terrain and HP caps")
	check(not boosted.has("_first_hit_cap") and is_equal_approx(boosted.body.attack_damage_multiplier(),
		base.body.attack_damage_multiplier()), "no first hit guard or boosted attack on event elites")
	field.enemies.erase(boosted)
	boosted.body.queue_free()
	field.encounter.flow.sweep.locked = false


# Ordinary units and the calf have different frame margins. Recover each
# authored foot pivot in the rig's space, including the mirrored pose.
func card_feet(card: Sprite3D, species: int) -> Vector3:
	var anchor: Vector2 = FAUNA.OFFSETS[species]
	if card.flip_h:
		anchor.x = -anchor.x
	var foot := Vector3(card.offset.x - anchor.x, card.offset.y + anchor.y, 0.0)
	return card.transform * (foot * card.pixel_size)

func exercise(leader: Dictionary, label: String) -> void:
	var body: ENEMY = leader.body
	var at := body.position
	var row = field.enemy_config.row_for_kind(body.kind)
	var ordinary: Dictionary = field.add_enemy_at(row, at, 1.0, true)
	var baseline: ENEMY = ordinary.body
	var collider: CircleShape2D
	for child: Node in body.get_children():
		if child is CollisionShape2D:
			collider = child.shape as CircleShape2D
			break
	check(is_equal_approx(leader.hp, leader.max_hp) and leader.max_hp >= ordinary.hp * 5.0 and leader.max_hp <= ordinary.hp * 10.0,
		label + " real instance matches 5–10× ordinary HP at same rank/species")
	var calf_scale := Vector2.ONE * (FAUNA.PLAYER_HEIGHT * 1.50 / 71.0)
	check(body.scale.is_equal_approx(Vector2.ONE) and body.art.scale.is_equal_approx(calf_scale),
		label + " event calf is 150% of Lilita without scaling the physics body")
	var hd_rig: Node3D = load("res://scripts/hd_battle_world.gd").new()
	# The detached camera rig is not set up, so its two eagerly allocated
	# children are not yet parented. Fold them into the fixture's cleanup.
	hd_rig.add_child(hd_rig.attack_effects)
	hd_rig.add_child(hd_rig.combo_effects)
	var cards: Dictionary[int, bool] = {}
	var large_card: Sprite3D = hd_rig.update_card(body.art, at, cards)
	var normal_card: Sprite3D = hd_rig.update_card(baseline.art, at, cards)
	var ground: Vector3 = hd_rig.surface_at(at)
	check(body.species == FAUNA.Species.CALF and large_card.centered and normal_card.centered
		and is_equal_approx(large_card.pixel_size, calf_scale.y * hd_rig.UNITS_PER_PIXEL)
		and card_feet(large_card, body.species).is_equal_approx(ground)
		and card_feet(normal_card, baseline.species).is_equal_approx(ground),
		label + " HD calf uses the same height as the timed elite and keeps its foot pivot")
	hd_rig.free()
	check(leader.event_hit_radius == 27.0 and leader.event_foot_radius == 27.0 and body.footprint_radius() == 27.0
		and collider != null and collider.radius == 27.0 and field.lab_can_walk(at, 28.0),
		label + " is born on valid terrain for the actual collision/target footprint")
	var strikes: Array[float] = []
	var hit := func(damage: float, _aim: Vector2) -> void: strikes.append(damage)
	var target := Vector2.INF
	for i in 8:
		var p := body.global_position + Vector2.from_angle(i * TAU / 8.0) * 42.0
		if body.clear_path(p):
			target = p
			break
	check(target.is_finite(), label + " has a reachable melee lane")
	if target.is_finite():
		body.advance(.01, target, hit, Callable())
		check(not body.windup_snapshot().is_empty() and body.windup_snapshot().remaining > .70, label + " readable .713s windup")
		body.advance(.50, target, hit, Callable())
		check(strikes.is_empty(), label + " does not hit at the old .46s strike")
		body.advance(.24, target, hit, Callable())
		var ratio := 6.5 if label == "empowered" else 5.0
		check(strikes.size() == 1 and is_equal_approx(strikes[0], ENEMY.DAMAGE * baseline.attack_damage_multiplier() * ratio)
			and strikes[0] < field.max_health(), label + " actual melee strike at declared multiplier, not full-HP one-shot")
	body.show_hurt()
	baseline.show_hurt()
	check(body.art.scale.is_equal_approx(calf_scale), label + " maintains size in hurt pose")
	# Leave exactly the real spawned leader targeted. This controls distance
	# and movement, but actually launches the production bolts and starter
	# skill: no hand-entered offhand cadence or damage receipts for TTK.
	var hp_before: float = leader.hp
	field.damage_combat_action(leader, 42.0)
	check(field.enemies.has(leader) and leader.hp > leader.max_hp * .35,
		label + " survives even an immediate authored 42-damage area payload")
	leader.hp = hp_before
	var bystanders: Array[Dictionary] = []
	for candidate: Dictionary in field.enemies.duplicate():
		if not is_same(candidate, leader):
			bystanders.append(candidate)
			field.enemies.erase(candidate)
	var manager: SkillManager = field.alchemy_system.skills
	manager.clear_active()
	field.basic_projectiles.clear()
	field.until_attack = 0.0
	var starter: SkillRuntime = manager.runtime_for(&"sk_soul_needle")
	check(starter != null and manager.runtimes.size()==1, "formal fresh profile has exactly the starter quality skill")
	if starter != null:
		starter.cooldown_left = 0.0
		starter.config.needle_index = 0
	field.player.position = target
	var time := 0.0
	const STEP := 1.0 / 60.0
	while target.is_finite() and field.enemies.has(leader) and time < 12.0:
		field.advance_basic_projectiles(STEP)
		field.advance_combat_skills(STEP)
		time += STEP
	check(time >= 5.0 and time <= 10.0 and not field.enemies.has(leader),
		label + " real starter soul-needle/bolt rotation takes 5–10s against an isolated leader")
	for candidate: Dictionary in bystanders:
		if is_instance_valid(candidate.body) and not candidate.body.is_queued_for_deletion():
			field.enemies.append(candidate)
	baseline.play_death()
	check(body.art.scale.is_equal_approx(calf_scale), label + " maintains size in death pose")
	print("%s · Lv%d · HP %0.0f vs ordinary %0.1f · hit %.1f · actual-cast TTK %.2fs" % [
		label, field.level, hp_before, ordinary.max_hp, strikes[0] if strikes.size() == 1 else 0.0, time])
	field.enemies.erase(ordinary)
	baseline.queue_free()
	await process_frame

func find_altar() -> Dictionary:
	for key: Vector2i in KEYS:
		var chunk: Dictionary = field._load_chunk(key)
		for site: Dictionary in chunk.sites:
			field.player.position = site.position
			event.tick(0.0)
			if event.kind == C.Kind.ALTARS and event.state == event.State.OFFERED and event.center == site.position:
				return site
	return {}

func press_f() -> void:
	field._refresh_location()
	var input := InputEventAction.new()
	input.action = &"interact"
	input.pressed = true
	field._unhandled_input(input)

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

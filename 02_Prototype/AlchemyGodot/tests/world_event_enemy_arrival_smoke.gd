extends SceneTree
## Exercise the real field and optional event's spawn_group, including its AI
## clock, not a preview-only playback. Run with -- --migration-test.

const Catalog := preload("res://scripts/world_events/catalog.gd")
const Enemy := preload("res://scripts/field_enemy.gd")
const Arrival := preload("res://scripts/world_events/enemy_arrival_fx.gd")
const FIELD := "res://scenes/levels/trade_road_02.tscn"
const DT := 1.0 / 60.0

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(what)
	else:
		print("PASS ", what)

func begin_defense(field: Node2D, encounter) -> bool:
	# A V5 event needs a resolved socket with its real walk mask and spawn packs.
	var key: Vector2i = field.chunk_at(field.player.position)
	var candidates: Array = field.chunks[key].sites.duplicate(true)
	candidates.sort_custom(func(a, b): return a.radius > b.radius)
	for site: Dictionary in candidates:
		if site.get("major", false):
			continue
		site.id = "arrival_" + String(site.id)
		site.kind = Catalog.Kind.DEFEND
		encounter.retire_chunk(key)
		encounter.set_chunk_sites(key, [site])
		field.player.position = site.position
		field._refresh_location()
		encounter.tick(0.0)
		if encounter.state == encounter.State.OFFERED and encounter.kind == Catalog.Kind.DEFEND:
			encounter.start()
			return encounter.state == encounter.State.ACTIVE
	return false

func run() -> void:
	var field := (load(FIELD) as PackedScene).instantiate()
	field.field_seed = 194532
	field.stage_active = false
	field.save_path = "user://world_event_enemy_arrival_smoke_%s.cfg" % OS.get_process_id()
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.stage_active = true
	# Opening enemies already exist even when the test advances the field manually.
	for entry: Dictionary in field.enemies:
		entry.body.queue_free()
	field.enemies.clear()
	# This fixture isolates arrival actors. Prevent the shared pacing state
	# from shortening the spawn timer on its first level/recovery sync.
	field._pacing_level = field.level
	field._pacing_recovering = false
	field.until_spawn = 999.0
	field.until_attack = 1000.0
	# The starter now casts independently of the basic attack. Isolate
	# the arrival clock from both, and keep the explicit damage checks below.
	for skill in field.alchemy_system.skills.runtimes:
		skill.cooldown_left = 1000.0
	var encounter = field.world_events
	check(encounter != null and field.startup_complete, "real deterministic Trade Road loads")
	if encounter == null or not field.startup_complete:
		quit(1)
		return
	var started := begin_defense(field, encounter)
	check(started and not encounter.mobs("raider").is_empty(), "the actual defense event creates its opening raiders")
	if not started or encounter.mobs("raider").is_empty():
		quit(1)
		return
	# An even wave selects Trade Road's first roster entry (stone thrower).
	encounter.waves = 2
	var made: int = encounter.spawn_group(encounter.center, 1, "wave", 0)
	check(made == 1, "the actual event creates a player-targeting enemy")
	if made != 1:
		quit(1)
		return
	var raid: Dictionary = encounter.mobs("raider")[0]
	var threat: Dictionary = encounter.mobs("wave")[0]
	var raid_body: Enemy = raid.body
	var threat_body: Enemy = threat.body
	check(raid_body.species == Enemy.Species.MANTIS and threat_body.species == Enemy.Species.BIRD,
		"Trade Road uses a mantis for the objective and a basket bird for ranged attacks")
	# Keep the authored event center and cached reinforcements intact.
	raid_body.position = encounter.center - Vector2(12, 0)
	threat_body.position = encounter.center + Vector2(12, 0)
	var raid_origin := raid_body.position
	var threat_origin := threat_body.position
	var fx = raid.get("spawn_grace_fx")
	var hp: float = field.hp
	var objective: float = encounter.objective_hp
	check(raid.spawn_grace_left == Arrival.HOLD_SECONDS and raid.anchored and raid_body.art.modulate.a < 0.25
		and is_instance_valid(fx) and fx.get_parent() == raid_body, "grace starts with attached ink, a faint silhouette and knockback protection")
	field._physics_process(DT)
	check(raid.spawn_grace_left == Arrival.HOLD_SECONDS and fx.progress == 0.0, "spawn frame itself cannot steal a physics tick from the one-second grace")

	await physics_frame
	for i in 16:
		field._physics_process(DT)
	check(raid_body.art.modulate.a > 0.55 and raid_body.art.modulate.a < 1.0 and fx.progress > 0.2,
		"ink and sprite reveal advance together on the combat clock")
	var before_damage := float(raid.hp)
	var before_alpha := raid_body.art.modulate.a
	field.damage_enemy(raid, 1.0)
	check(float(raid.hp) < before_damage and is_equal_approx(raid_body.art.modulate.a, before_alpha),
		"arrival is damageable without flashing the sprite abruptly to full opacity")
	for i in range(16, 59):
		field._physics_process(DT)
	check(float(raid.spawn_grace_left) > 0.0 and raid_body.position.is_equal_approx(raid_origin)
		and threat_body.position.is_equal_approx(threat_origin) and raid_body.state == Enemy.State.CHASE
		and threat_body.state == Enemy.State.CHASE and raid.windup.is_empty() and threat.windup.is_empty() and field.web_shots.is_empty(),
		"even close to targets, event monsters cannot move, reserve attacks or fire during the first second")
	check(is_equal_approx(float(encounter.objective_hp), objective) and is_equal_approx(field.hp, hp),
		"neither player nor guard objective takes damage during grace")
	field._physics_process(DT)
	check(not raid.has("spawn_grace_left") and not raid.get("anchored", false)
		and is_equal_approx(raid_body.art.modulate.a, 1.0) and fx.is_queued_for_deletion(),
		"at one second the hold and displacement protection clear, opacity is full, and ink is retired")
	check(no_pre_grace_damage(field, encounter, raid_body, threat_body, hp, objective),
		"the final hold tick cannot spend an extra movement or damage step")
	field._physics_process(DT)
	check(raid_body.state == Enemy.State.WINDUP and raid_body.attack_action == &"slash"
		and threat_body.state == Enemy.State.WINDUP and threat_body.attack_action == &"throw",
		"mantis and bird begin their respective attacks on the first active tick")
	for i in 43:
		field._physics_process(DT)
	check(float(encounter.objective_hp) < objective and field.hp < hp,
		"the original raider and ordinary threat attacks deal damage after grace")

	# Another event mob may die before finishing its reveal, with normal event accounting.
	var tally := int(encounter.kill_count)
	made = encounter.spawn_group(encounter.center, 1, "wave", 0)
	check(made == 1, "a later event mob also receives arrival")
	if made != 1:
		quit(1)
		return
	var early: Dictionary = encounter.mobs("wave").back()
	var early_fx = early.spawn_grace_fx
	field.damage_enemy(early, 100000.0)
	check(not field.enemies.has(early) and int(encounter.kill_count) == tally + 1, "grace is not invulnerability; an early kill counts normally")
	check(early_fx.is_queued_for_deletion() and early.body.art.modulate.a < 0.25,
		"an early kill clears the pin mark and does not flash the unfinished silhouette white")
	var ordinary: Dictionary = field.add_enemy_at(field.enemy_config.row_for_kind(0), field.player.position + Vector2(25, 0))
	check(not ordinary.is_empty() and not ordinary.has("spawn_grace_left") and ordinary.body.art.modulate.a == 1.0,
		"ordinary spawn does not gain event ink, hold or opacity changes")
	current_scene = null
	field.queue_free()
	await create_timer(0.25).timeout
	print("WORLD_EVENT_ENEMY_ARRIVAL: %d checks, %d failed" % [checks, failures])
	quit(0 if failures == 0 else 1)

func no_pre_grace_damage(field: Node2D, encounter, raid: Enemy, threat: Enemy, hp: float, objective: float) -> bool:
	return raid.state == Enemy.State.CHASE and threat.state == Enemy.State.CHASE and is_equal_approx(field.hp, hp) \
		and is_equal_approx(float(encounter.objective_hp), objective)

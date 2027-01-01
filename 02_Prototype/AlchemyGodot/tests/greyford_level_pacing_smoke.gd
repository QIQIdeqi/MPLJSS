extends SceneTree

const CATALOG := preload("res://levels/catalog.tres")
const LEGACY := preload("res://tests/legacy_battle_fixture.gd")
const PRESSURE := preload("res://levels/ordinary_pressure.gd")
const FIRST_TABLE := preload("res://levels/first_level_enemies.tres")
const FIELD_ENEMY := preload("res://scripts/field_enemy.gd")
const WORKSHOP := preload("res://scripts/alchemy/quality_workshop.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_review.call_deferred()

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("GREYFORD_PACING_FAIL ", what)

func _review() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		printerr("Use --migration-test to isolate game profile")
		quit(1)
		return
	var regions := [&"greyford_01", &"trade_road_02", &"manor_03", &"pilgrimage_04", &"capital_05"]
	for id in regions:
		var table = CATALOG.find_level(id).enemy_config
		for grade in [1, 5, 10, 14, 30]:
			var active: Dictionary = table.plan(grade, 12.0)
			var relief: Dictionary = table.plan(grade, 20.1)
			_check(not active.recovering and relief.recovering and relief.capacity < active.capacity
				and relief.interval > active.interval and relief.attack_slots < active.attack_slots,
				"%s Lv%d pressure and recovery are distinguishable" % [id, grade])
			_check(table.plan(grade, 12.0 + 27.5 * 75) == active and table.plan(grade, 20.1 + 27.5 * 75) == relief,
				"waiting in either phase never increases baseline pressure")
	var fast := FIRST_TABLE.plan(10, 8.0)
	var start := FIRST_TABLE.plan(1, 8.0)
	_check(fast.batch > start.batch and fast.capacity > start.capacity and fast.interval < start.interval,
		"growth raises the next batch and cap and shortens refill time")
	var light := FIRST_TABLE.row_for_kind(FIELD_ENEMY.Kind.SLIME)
	var heavy := FIRST_TABLE.row_for_kind(FIELD_ENEMY.Kind.WOLF)
	for player_level in range(1, 15):
		for seconds in [10.0, 21.0]:
			var current := FIRST_TABLE.plan(player_level, seconds)
			var next := FIRST_TABLE.plan(player_level + 1, seconds)
			_check(next.capacity > current.capacity and next.interval < current.interval and next.batch >= current.batch,
				"capacity and refill rate grow from Lv2 until soft limits (%d, %.0fs)" % [player_level, seconds])
		_check(PRESSURE.xp_needed(player_level + 1) > PRESSURE.xp_needed(player_level)
			and PRESSURE.bolt_damage(player_level + 1) > PRESSURE.bolt_damage(player_level)
			and FIRST_TABLE.ordinary_stats_for(light, player_level + 1).hp > FIRST_TABLE.ordinary_stats_for(light, player_level).hp,
			"HP, XP and base bolt progress at every level including before five")
	_check(fast.batch == 5 and fast.capacity == 44 and fast.interval < 0.55, "Lv10 adds denser groups, higher cap and quicker refill")
	_check(FIRST_TABLE.plan(9, 8.0).ranged_slots == 1 and FIRST_TABLE.plan(10, 8.0).ranged_slots == 2
		and FIRST_TABLE.plan(10, 21.0).ranged_slots == 1, "ordinary ranged waves remain independently readable")
	_check(FIRST_TABLE.plan(200, 8.0).capacity == PRESSURE.HARD_CAP
		and FIRST_TABLE.plan(200, 8.0).attack_slots == 6, "endless play obeys safety ceilings")
	var light_ten := FIRST_TABLE.ordinary_stats_for(light, 10)
	var heavy_ten := FIRST_TABLE.ordinary_stats_for(heavy, 10)
	_check(ceili(light_ten.hp / PRESSURE.bolt_damage(10)) == 3 and heavy_ten.hp > light_ten.hp * 1.9,
		"light mobs stay sweepable, sturdy mobs get a bigger health increase")
	for player_level in [1, 3, 5, 8, 10, 14, 20, 30]:
		var active := FIRST_TABLE.plan(player_level, 0.0)
		var relief := FIRST_TABLE.plan(player_level, 20.1)
		print("ORDINARY_CURVE ", JSON.stringify({"level": player_level, "active": active, "relief": relief,
			"xp": PRESSURE.xp_needed(player_level), "bolt": PRESSURE.bolt_damage(player_level),
			"slime": FIRST_TABLE.ordinary_stats_for(light, player_level).hp, "wolf": FIRST_TABLE.ordinary_stats_for(heavy, player_level).hp}))
	# The unversioned checkpoint still uses this level-driven spawn curve.
	# Production V5 streams terrain before its first wave. Its real kill and
	# pickup path is exercised separately by tests/run_loot_field.gd.
	var field := LEGACY.make_legacy()
	field.field_seed = 440621
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.stage_active = true
	_check(field.startup_error.is_empty() and field.enemies.size() == FIRST_TABLE.opening_count, "legacy save opens on the table's configured pack")
	var opener := {}
	for entry: Dictionary in field.enemies:
		opener[entry.body.kind] = entry
		_check(entry.get("ordinary_spawn", false), "opening monsters use the level-driven path")
	_check(opener.has(FIELD_ENEMY.Kind.SLIME) and opener.has(FIELD_ENEMY.Kind.SKELETON), "both high-weight opening kinds appear")
	for kind: int in opener:
		var entry: Dictionary = opener[kind]
		field.launch_basic_projectile(entry)
		var bolt: float = field.basic_projectiles.back().damage
		_check(bolt == 3.0 and ceili(entry.hp / bolt) == 3, "real opening monster %d takes three unmodified bolts" % kind)
	field.basic_projectiles.clear()
	var material_drops_before: int = field.material_drops.size()
	var initial_mobs: Array = field.enemies.duplicate()
	for index in initial_mobs.size():
		var entry: Dictionary = initial_mobs[index]
		field.damage_enemy(entry, entry.hp)
		if index < 3:
			_check(field.material_drops.size() == material_drops_before, "early normal kill doesn't roll workshop materials")
	var coins: int = field.pickups.filter(func(item: Dictionary) -> bool: return item.kind == 0).size()
	var experience: int = field.pickups.filter(func(item: Dictionary) -> bool: return item.kind == 1).size()
	_check(field.paced_kills == 4 and coins == 1 and experience == 4, "XP stays on every kill and the opening pack drops one coin")
	_check(4 % FIRST_TABLE.normal_material_every == 0 and 3 % FIRST_TABLE.normal_material_every != 0
		and field.material_drops.size() == material_drops_before + 1, "fourth opening kill rolls one workshop material")
	var run_snapshot: Dictionary = field.capture_run()
	_check(int(run_snapshot.paced_kills) == 4, "ordinary reward count is kept in the run checkpoint")
	_check(run_snapshot.loot_budget == field.loot_budget.snapshot(), "remaining drop cadence survives the checkpoint")
	field.level = 1
	var event_row = FIRST_TABLE.row_for_kind(FIELD_ENEMY.Kind.SKELETON)
	field.run_time = 1.0
	var early_event: Dictionary = field.add_enemy_at(event_row, field.player.position, 2.5, false, true)
	field.run_time = 300.0
	var later_event: Dictionary = field.add_enemy_at(event_row, field.player.position, 2.5, false, true)
	_check(not early_event.has("ordinary_spawn") and is_equal_approx(early_event.hp, 30.0) and is_equal_approx(later_event.hp, early_event.hp),
		"event role multiplier is unchanged by simply waiting in real Greyford")
	field.level = 5
	var leveled_event: Dictionary = field.add_enemy_at(event_row, field.player.position, 2.5, false, true)
	_check(is_equal_approx(leveled_event.hp, 34.2) and early_event.hp == 30.0,
		"new Greyford event monsters receive light level growth without changing a living one")
	for event_entry: Dictionary in [early_event, later_event, leveled_event]:
		field.enemies.erase(event_entry)
		event_entry.body.queue_free()
	field.level = 1
	field.run_time = 12.0
	field.until_spawn = 0.0
	field._advance_ordinary_spawns(0.02)
	if field.enemies.is_empty():
		_check(false, "legacy director spawns its first wave")
		field.free()
		quit(1)
		return
	var old: Dictionary = field.enemies[0]
	var old_hp: float = old.hp
	field.level = 10
	field.until_spawn = 0.0
	field._advance_ordinary_spawns(0.02)
	_check(field.enemies.size() == 1 + fast.batch and old.hp == old_hp, "level 10 adds a five-mob batch without re-scaling the existing monster")
	field.run_time = 20.1
	var at := int(field.enemies.size())
	field._advance_ordinary_spawns(0.02)
	_check(field.enemies.size() == at, "recovery entry does not flush a pending burst")
	var budget := int(FIRST_TABLE.plan(10, 20.1).attack_slots)
	var attacks := 0
	# Radishes spend an attack slot immediately on contact, without windup.
	var contacts := [0]
	var on_hit := func(_amount: float, _direction: Vector2) -> void: contacts[0] += 1
	for entry: Dictionary in field.enemies:
		var body: Node2D = entry.body
		body.advance(0.01, body.global_position, on_hit, Callable(), 1.0, Vector2.INF, Callable(), field._reserve_paced_attack)
		if body.committing_attack():
			attacks += 1
	_check(attacks + contacts[0] == budget and not field._reserve_paced_attack(), "real enemies respect the recovery attack budget")
	for entry: Dictionary in field.enemies:
		entry.body.state = FIELD_ENEMY.State.CHASE
	field._refresh_ordinary_attack_budget(3, 1)
	_check(field._reserve_paced_attack(FIELD_ENEMY.Kind.SPIDER) and not field._reserve_paced_attack(FIELD_ENEMY.Kind.WATER_SPIRIT)
		and field._reserve_paced_attack(FIELD_ENEMY.Kind.SKELETON), "a ranged channel does not consume unused melee capacity")
	_check(field.xp_needed() == 87 and field.basic_bolt_damage() == 6.0, "real stage exposes the selected progression curve")
	_check_skill_drops(field)
	field.stage_is_boss = true
	field.level_id = &"greyford_01_boss"
	_check(field.basic_bolt_damage() == 6.0 and field.xp_needed() == PRESSURE.xp_needed(10),
		"same-run player curve survives Boss entry")
	field.free()
	await process_frame
	for id in regions.slice(1):
		var later := LEGACY.make_legacy(id)
		later.stage_active = false
		later.field_seed = 77
		root.add_child(later)
		current_scene = later
		later.set_physics_process(false)
		later.player.set_physics_process(false)
		_check(not later.enemies.is_empty() and later.enemies.all(func(entry: Dictionary) -> bool:
			return ceili(float(entry.max_hp) / later.basic_bolt_damage()) == 3), "%s authored opening is a three-bolt target" % id)
		for entry: Dictionary in later.enemies:
			entry.body.queue_free()
		later.enemies.clear()
		var regional = later.enemy_config
		var regional_row = regional.row_for_kind(FIELD_ENEMY.Kind.SKELETON)
		later.level = 10
		later.run_time = 12.0
		var first: Dictionary = later.add_enemy_at(regional_row, later.player.position)
		later.run_time += 75 * 27.5
		var late: Dictionary = later.add_enemy_at(regional_row, later.player.position)
		_check(first.max_hp == late.max_hp and first.body.damage_multiplier == late.body.damage_multiplier,
			"%s minutes do not change spawned health or damage at equal level" % id)
		later.enemies.clear()
		first.body.queue_free()
		late.body.queue_free()
		later.until_spawn = 0.0
		# The jump above exercises level scaling, not the separate timed calf.
		later._timed_elite_period = later._elapsed_elite_periods()
		later._advance_ordinary_spawns(0.02)
		_check(later.enemies.size() == fast.batch and later.enemies.all(func(entry: Dictionary) -> bool: return entry.get("ordinary_spawn", false)),
			"%s actual Lv10 pack uses the same curve" % id)
		_check(later.basic_bolt_damage() == 6.0 and later.xp_needed() == PRESSURE.xp_needed(10),
			"%s uses the same hero growth curve" % id)
		later.free()
		await process_frame
	print("GREYFORD_LEVEL_PACING_", "PASS" if failures == 0 else "FAIL", " checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)

func _check_skill_drops(field: Node2D) -> void:
	var ids := MATERIALS.ids()
	var weights := {}
	var units := 0
	for family: String in WORKSHOP.MAIN:
		for aux: String in WORKSHOP.AUX[family]:
			for ingredient: String in [WORKSHOP.MAIN[family], aux]:
				weights[ingredient] = int(weights.get(ingredient, 0)) + 1
				units += 1
	field.rng.seed = 1729
	for type: String in ["common", "elite", "boss"]:
		for mushroom: bool in [false, true]:
			var seen := {}
			var valid := true
			for i in 4096:
				var roll: Dictionary = field._roll_material_drops(type, mushroom)
				if roll.size() != 1:
					valid = false
					break
				var id: String = roll.keys()[0]
				if roll[id] != 1 or not ids.has(id):
					valid = false
					break
				seen[id] = int(seen.get(id, 0)) + 1
			_check(valid and seen.size() == ids.size(), "%s mushroom=%s can roll exactly one of every active material" % [type, mushroom])
			for id in ids:
				var mean := 4096.0 * int(weights.get(id,0)) / units
				_check(absf(float(seen.get(id, 0)) - mean) < 5.0 * sqrt(mean), "%s mushroom=%s demand-weighted skill ingredient %s" % [type, mushroom, id])

	var ledger: RunMaterialLedger = field.run_manager.ledger
	for row in FIRST_TABLE.rows:
		for elite: bool in [false, true]:
			# Move to a newly due slot. Repeated damage to the defeated
			# enemy must never emit a second physical item.
			field.run_time = field.loot_budget.next_material + 3.0
			var before: int = field.material_drops.size()
			var entry: Dictionary = field.add_enemy_at(row, field.player.position, 1.0, not elite, elite)
			entry.elite = elite
			field.damage_enemy(entry, 1.0)
			_check(field.material_drops.size() == before, "non-lethal hit leaves no material")
			field.damage_enemy(entry, entry.hp)
			field.damage_enemy(entry, 100.0)
			_check(field.material_drops.size() == before + 1, "%s elite=%s produces only one drop after repeated hits" % [row.display_name, elite])
	var expected := ledger.summary()
	for drop: Dictionary in field.material_drops:
		_check(ids.has(drop.material_id) and drop.amount == 1, "physical drops are single units from the material catalog")
		expected[drop.material_id] = int(expected.get(drop.material_id, 0)) + int(drop.amount)
	for drop: Dictionary in field.material_drops.duplicate():
		field.player.position = drop.sprite.position
		field._update_loot(0.016)
	field._update_loot(0.016)
	_check(field.material_drops.is_empty() and ledger.summary() == expected, "physical pickup credits exactly the material units on the ground once")

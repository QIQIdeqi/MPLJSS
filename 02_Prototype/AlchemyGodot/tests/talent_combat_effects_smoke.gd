extends SceneTree
## Run with -- --migration-test. All attacks use level-one skills on the production field.
const TALENTS := preload("res://scripts/talents/talent_service.gd")
const DATA := preload("res://data/skills/skill_data.gd")
const DROPS := preload("res://data/materials/drop_table.gd")
const STAGE_PATH := "res://scenes/levels/greyford_01.tscn"
const ITEM := preload("res://scripts/alchemy/workshop_combat.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("TALENT_COMBAT_FAIL ", label)

func _profile_effects(count: int) -> Dictionary:
	var profile := ProfileStore.new()
	profile.setup(ConfigFile.new())
	var talents := TALENTS.new(profile)
	var ranks := {}
	for route: StringName in [TALENTS.COMBAT, TALENTS.WORKSHOP]:
		var ids := talents.ordered_ids(route)
		for i in mini(count, ids.size()):
			ranks[String(ids[i])] = 1
	profile.save.set_value("talents", "ranks", ranks)
	return talents.run_effects()

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var zero := _profile_effects(0)
	var partial := _profile_effects(4)
	var full := _profile_effects(12)
	var field = (load(STAGE_PATH) as PackedScene).instantiate()
	field.field_seed = 77
	field.stage_active = false
	field.talent_effects = full.duplicate(true)
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	await physics_frame
	await physics_frame
	check(field.hp == 94 and field.max_health == 94, "fresh full-talent run starts at 94/94")
	for entry: Array in [[zero,76,200,0.8,0],[partial,82,210,0.72,1],[_profile_effects(8),88,220,0.64,2],[full,94,220,0.64,3]]:
		field.talent_effects = entry[0]
		field._apply_run_talents()
		var hero = field.player
		check(field.max_health == entry[1] and is_equal_approx(field.skill_action_context().walk_speed, entry[2]),
			"max life and skill-facing walk speed use the learned nodes: %d" % int(entry[1]))
		hero.restore_dash_stamina(0.0, [])
		hero._spend_dash_stamina()
		check(is_equal_approx(hero.cooldown, entry[3]) and not hero.has_dash_charge(), "spending one charge uses the effective recharge")
		hero._advance_dash_stamina(float(entry[3]) * 0.5)
		check(is_equal_approx(hero.dash_slot_fill(0), 0.5), "world stamina bar fills against the same duration")
		hero._advance_dash_stamina(float(entry[3]) * 0.5 + 0.001)
		check(hero.has_dash_charge() and hero.dash_stamina_full(), "refilled charge is available at the specified time")
		field.xp = 0
		field.xp_tenths = 0
		for i in 10:
			field.add_pickup(hero.position, 1)
		field._update_loot(0.01)
		check(field.xp == 10 + int(entry[4]) and field.xp_tenths == 0, "ten XP balls transfer exactly the aggregate talent amount")

	var hero_at: Vector2 = field.player.position
	var direction := Vector2.RIGHT
	for candidate: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
		if field._loot_path_clear(hero_at + candidate * 145.0, hero_at):
			direction = candidate
			break
	var at := hero_at + direction * 130.0
	var coin_count: int = field.coins
	field.talent_effects = partial
	field.add_pickup(at, 0)
	field._update_loot(0.025)
	check(field.pickups.size() == 1 and field.pickups[0].sprite.position == at, "one pickup node leaves a coin at 130 pixels in place")
	field.talent_effects = _profile_effects(5)
	for i in 45:
		field._update_loot(1.0 / 60.0)
	check(field.pickups.is_empty() and field.coins == coin_count + 1, "two pickup nodes collect the same coin at 130 pixels")
	field.talent_effects = full
	field._apply_run_talents()
	field.hp = 30.0
	field.xp = 0
	field.xp_tenths = 0
	field.add_pickup(hero_at, 1)
	field._update_loot(0.01)
	field.player._spend_dash_stamina()
	field.player._advance_dash_stamina(0.20)
	var state: Dictionary = field.capture_run()
	var boss = field.prepare_stage(&"greyford_01_boss", state)
	check(boss != null, "prepared boss stage accepts the talent checkpoint")
	if boss != null:
		boss.stage_active = true
		check(boss.hp == 30 and boss.max_health == 94 and boss.xp == 1 and boss.xp_tenths == 3,
			"boss handoff restores wounded life and fractional XP")
		var hud = boss.get_node("Interface/CombatHUD")
		hud._process(0.0)
		check(hud.get_node("Foot").max_value == 94 and is_equal_approx(boss.player.cooldown, 0.44),
			"foot HUD and partially refilled dodge use restored limits")
		check(is_equal_approx(boss.heal_player(100), 64.0) and boss.hp == 94, "healing stops at the run's actual maximum")
		boss.free()
	field.alchemy_system.skills.add_skill(&"sk_feather_draught")
	field.player.locked = false
	field.player.walked_this_frame = true
	field.advance_combat_skills(1.01, false)
	check(is_equal_approx(field.skill_action_context().walk_speed, 275.0), "level-one Feather Draught multiplies the true talent walk speed")
	field.player.walked_this_frame = false
	field.advance_combat_skills(2.01, false)
	check(is_equal_approx(field.skill_action_context().walk_speed, 220.0), "expired movement buff restores the talent-adjusted walk speed")
	_test_attacks(field, zero, partial, full, direction)
	_test_materials(field)
	_test_opening_roster(field, full)
	field.free()
	await process_frame
	print("TALENT_COMBAT_EFFECTS checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

func _test_opening_roster(field, effects: Dictionary) -> void:
	for row: Dictionary in DATA.ROWS:
		var choice := effects.duplicate(true)
		choice.opening_skill = row.id
		var fresh = field.prepare_stage(&"greyford_01", {}, choice)
		if fresh == null:
			check(false, "could not prepare a new run with " + str(row.id))
			continue
		var skills: SkillManager = fresh.alchemy_system.skills
		var starter := skills.runtime_for(StringName(row.id))
		check(fresh.level == 1 and fresh.skill_points == 0 and skills.runtimes.size() == 1
			and starter != null and starter.level == 1, "%s is equipped before the first level-up" % row.name)
		if starter != null and row.id == "sk_soul_needle":
			fresh.stage_active = true
			var target: Dictionary = fresh.add_enemy_at(fresh.enemy_config.row_for_kind(0),
				fresh.player.position + Vector2.RIGHT * 48.0)
			var original_hp := float(target.hp)
			for frame in 36:
				fresh.advance_combat_skills(1.0 / 60.0, false)
				if float(target.hp) < original_hp:
					break
			check(starter.cooldown_left > 0.0 and float(target.hp) < original_hp,
				"the equipped Soul Needle auto-casts and deals damage at zero skill points")
		fresh.free()

func _test_attacks(field, zero: Dictionary, partial: Dictionary, full: Dictionary, direction: Vector2) -> void:
	var hero_at: Vector2 = field.player.position
	for i in maxi(0, 2 - field.enemies.size()):
		field.add_enemy_at(field.enemy_config.row_for_kind(0), hero_at + direction * 40.0, 1.0)
	if field.enemies.size() < 2:
		check(false, "Greyford can spawn two targets for the attack tests")
		return
	for i in field.enemies.size():
		var target: Dictionary = field.enemies[i]
		target.body.position = hero_at + direction * (40.0 + 45.0 * i if i < 2 else 660.0 + i * 10.0)
		target.max_hp = 5000.0
	for tag: String in ["piercing_bolt","corrosive_pool","fusion_star","counter_bounce","mica_reserve","fixed_spark"]:
		var base := _sample_attacks(field, zero, tag)
		var intermediate := _sample_attacks(field, partial, tag)
		var raised := _sample_attacks(field, full, tag)
		var first_scale := 1.0 if tag == "fixed_spark" else 1.05
		var scale := 1.0 if tag == "fixed_spark" else 1.15
		check(base[0] > 0.0 and is_equal_approx(intermediate[0], base[0] * first_scale)
			and is_equal_approx(intermediate[1], base[1] * first_scale) and is_equal_approx(raised[0], base[0] * scale)
			and is_equal_approx(raised[1], base[1] * scale), "%s uses the correct damage source once (%s to %s)" % [tag, base, raised])
		if tag == "piercing_bolt":
			check(base[1] > 0.0 and is_equal_approx(base[1], base[0] * 0.7), "pierce rune continues through the lead enemy at its own original ratio")
		if tag == "counter_bounce":
			check(is_equal_approx(base[0], 24.0) and is_equal_approx(base[1], 15.6), "Thunder Coat counters its attacker, then bounces 65% onto its neighbour")
		if tag == "mica_reserve":
			check(is_equal_approx(base[0], 12.0), "a level-one mica shard reflects twice the six points absorbed")
		if tag == "fixed_spark":
			check(is_equal_approx(base[0], 12.0), "displayed fixed item damage is dealt verbatim")

func _sample_attacks(field, effects: Dictionary, tag: String) -> Array[float]:
	field.talent_effects = effects
	field._apply_run_talents()
	field.clear_combat_effects()
	field.rng.seed = 749
	var skills: SkillManager = field.alchemy_system.skills
	skills.clear()
	for target: Dictionary in field.enemies:
		target.hp = 5000.0
	var item := ITEM.new()
	item.equip({"piercing_bolt":"pierce", "counter_bounce":"bounce", "mica_reserve":"reserve", "fixed_spark":"spark"}.get(tag, "initial"))
	field.workshop_combat = item
	field.workshop_loadout.assign([item])
	field._update_workshop_modifiers()
	match tag:
		"piercing_bolt":
			field.launch_basic_projectile(field.enemies[0])
			for frame in 32:
				field.advance_basic_projectiles(1.0 / 60.0)
		"fixed_spark":
			item.advance(0.02,field,skills)
		"counter_bounce":
			for id in DATA.combo_by_id(&"combo_thunder_coat").parents:
				skills.add_skill(id)
			field.hp = field.max_health
			field.hurt_cooldown = 0.0
			field.hurt(10.0, Vector2.ZERO, field.enemies[0].body)
			for frame in 30:
				field.independent_guard.tick(1.0 / 60.0, field.player.position, field.enemies, field.skill_action_context())
		"mica_reserve":
			skills.add_skill(&"sk_mica_armor")
			field.advance_combat_skills(0.01, false)
			field.hp = field.max_health
			field.hurt_cooldown = 0.0
			field.hurt(10.0, Vector2.ZERO, field.enemies[0].body)
			check(is_equal_approx(field.hp, field.max_health - 4.0), "character attack bonuses do not change mica shield capacity")
			for frame in 30:
				field.advance_combat_skills(1.0 / 60.0, false)
		_:
			var ids: Array = DATA.combo_by_id(&"combo_hot_rivet").parents if tag == "fusion_star" else [&"sk_corrosive_flask"]
			for id in ids:
				skills.add_skill(id)
			for frame in 110:
				field.advance_combat_skills(1.0 / 60.0, false)
	return [5000.0 - float(field.enemies[0].hp), 5000.0 - float(field.enemies[1].hp)]

func _test_materials(field) -> void:
	var rng := RandomNumberGenerator.new()
	var valid := true
	var triggered := {}
	for scenario: Array in [[true,false,false],[false,false,false],[false,true,false],[false,false,true]]:
		var ordinary: bool = scenario[0]
		var elite: bool = scenario[1]
		var is_boss: bool = scenario[2]
		var table: Array = DROPS.for_enemy_type("boss" if is_boss else ("elite" if elite else "common")).duplicate()
		if not is_boss:
			table.append_array(DROPS.MUSHROOM_BONUS)
		for seed_value in 96:
			rng.seed = seed_value
			var expected := {}
			for entry: Dictionary in table:
				var eligible: bool = ordinary and entry.material_id != "poison_sac"
				var chance: float = float(entry.chance) * (1.30 if eligible else 1.0)
				var draw := rng.randf()
				if draw > chance:
					continue
				if eligible and draw > float(entry.chance):
					triggered[entry.material_id] = true
				expected[entry.material_id] = rng.randi_range(int(entry.min), int(entry.max))
				# The two position offsets share the field RNG with the drop table.
				if not is_boss:
					rng.randf_range(-6,6)
					rng.randf_range(-6,6)
			field.rng.seed = seed_value
			field.run_manager.ledger.materials.clear()
			field.drop_materials(field.player.position, elite, is_boss, true, ordinary)
			var actual := {}
			if is_boss:
				actual = field.run_manager.ledger.materials.duplicate()
			else:
				for drop: Dictionary in field.material_drops:
					actual[String(drop.material_id)] = int(drop.amount)
					drop.sprite.free()
				field.material_drops.clear()
			valid = valid and actual == expected
	check(valid, "seeded common drops use ×1.30 only on routine rows; mushroom bonus, event, elite and boss keep their rates")
	check(triggered.size() == 5, "the seeded sample exercised the extra-probability band for every routine material")

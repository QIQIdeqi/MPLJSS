extends SceneTree

const TABLE := preload("res://levels/enemy_wave_table.gd")
const ROW := preload("res://levels/enemy_spawn_row.gd")
const BOSS := preload("res://scripts/boss_arena.gd")
const IDS := ["greyford_01", "trade_road_02", "manor_03", "pilgrimage_04", "capital_05"]
var checks := 0
var failures: PackedStringArray = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures.append(label)
		push_error(label)

func run() -> void:
	var catalog = load("res://levels/catalog.tres")
	check(catalog != null, "catalog loads")
	if catalog == null:
		quit(1)
		return
	check(catalog.validation_errors().is_empty(), "catalog including Wilds validates")
	check(catalog.selectable_levels().filter(func(e): return not e.boss_level_id.is_empty()).size() == 5, "five original Boss-linked regions selectable from village")
	var seen_layouts := {}
	var seen_waves := {}
	for index in IDS.size():
		var definition = catalog.find_level(StringName(IDS[index]))
		var boss_definition = catalog.find_level(StringName(IDS[index] + "_boss"))
		check(definition != null and boss_definition != null, IDS[index] + " normal and Boss exist")
		if definition == null or boss_definition == null:
			continue
		check(definition.boss_level_id == boss_definition.level_id, IDS[index] + " links correct Boss")
		check(bool(definition.layout.infinite) and not bool(boss_definition.layout.infinite), IDS[index] + " unlimited normal / finite Boss")
		check(definition.layout.theme_id == StringName(IDS[index]) and boss_definition.layout.theme_id == StringName(IDS[index]), IDS[index] + " paired theme")
		check(boss_definition.boss_style == index, IDS[index] + " distinct Boss pattern")
		check(not seen_layouts.has(definition.layout.resource_path) and not seen_waves.has(definition.enemy_config.resource_path), IDS[index] + " independent edit resources")
		seen_layouts[definition.layout.resource_path] = true
		seen_waves[definition.enemy_config.resource_path] = true
		var waves: TABLE = definition.enemy_config
		check(waves.mix_levels[0] == 1 and waves.mix_levels[-1] == 14, IDS[index] + " level-based regional mix anchors")
		check(waves.plan(10, 300.0) == waves.plan(10, 300.0 + 27.5 * 21), IDS[index] + " no clock-based escalation")
		check(waves.plan(10, 20.0).capacity < waves.plan(10, 0.0).capacity, IDS[index] + " repeating recovery breathes")
		check(waves.plan(10, 0.0).interval < waves.plan(1, 0.0).interval, IDS[index] + " leveling raises refill rate")
		var kinds := []
		for row in waves.rows:
			if waves.weight(row, 0) > 0.0:
				kinds.append(row.kind)
		check(kinds.size() == (2 if index == 0 else 1), IDS[index] + " opening avoids all-monster mixture")
		if index == 0:
			check(kinds.has(4) and kinds.has(0) and not kinds.has(6), "first wave uses slime and skeleton")
		var row: ROW = waves.rows[0]
		var early: Dictionary = waves.ordinary_stats_for(row, 1)
		var late: Dictionary = waves.ordinary_stats_for(row, 14)
		check(early.hp > 2.0 and late.hp > early.hp, IDS[index] + " health scales beyond old fixed two")
		check(late.damage_multiplier >= early.damage_multiplier and late.speed_multiplier <= 1.2, IDS[index] + " difficulty retains readable movement")
		var actors := Node2D.new()
		root.add_child(actors)
		var boss := BOSS.new()
		root.add_child(boss)
		boss.setup(actors, true, boss_definition.layout.playable_bounds(), index, boss_definition.boss_name)
		check(boss.display_name == boss_definition.boss_name and boss.entry.hp == boss.max_hp, IDS[index] + " configured Boss title and health")
		if index == 0:
			check(boss.display_name == "庄园主" and boss.manor != null and boss.manor.action == "lord",
				"Greyford starts with the manor lord's summon")
		else:
			check(boss.manor == null, IDS[index] + " retains its independent attack pattern")
			_check_pattern(boss, actors, index)
		boss.sound.stop()
		boss.sound.stream = null
		boss.free()
		actors.free()
	# fire() starts a playback; stopped audio releases on the mix thread after the fixtures leave.
	await process_frame
	await process_frame
	await create_timer(0.25).timeout
	print(JSON.stringify({"suite":"five_region_encounters", "checks":checks, "failures":failures}))
	quit(0 if failures.is_empty() else 1)

func _check_pattern(boss: BOSS, actors: Node2D, index: int) -> void:
	var player := CharacterBody2D.new()
	actors.add_child(player)
	player.position = Vector2(640, 430)
	boss.target = player.position
	boss.preparation = 0.0
	var miss := func(_amount: float, _aim: Vector2) -> bool: return false
	var quiet := func(_at: Vector2, _tint: Color) -> void: pass
	match index:
		1:
			boss.elapsed = 1.24
			boss.advance(1.0 / 60.0, player, miss, quiet)
			check(boss.shots.size() == 5 and boss.phase == BOSS.Phase.SECOND_FAN, "web Boss fires the first five-shot fan")
			check(boss.zones.size() == 1, "web Boss adds delayed landing web")
			boss.elapsed = 0.79
			boss.advance(1.0 / 60.0, player, miss, quiet)
			check(boss.wave == 2 and boss.shots.size() == 10 and boss.phase == BOSS.Phase.RECOVER, "second five-shot fan before recovery")
		2:
			boss.fire()
			check(boss.zones.size() == 5, "spore Boss leaves one of six positions open")
		3:
			check(boss.phase == BOSS.Phase.AIM_DASH, "pilgrimage Boss opens with a dive")
		4:
			boss.elapsed = 0.61
			boss.advance(1.0 / 60.0, player, miss, quiet)
			check(boss.locked and not boss.windup_snapshot().is_empty(), "capital Boss locks its dash")
			boss.elapsed = 0.99
			boss.advance(1.0 / 60.0, player, miss, quiet)
			check(boss.phase == BOSS.Phase.DASH, "capital Boss starts its dash")
			boss.fire()
			check(boss.zones.size() == 2, "capital Boss leaves one of three sectors open")

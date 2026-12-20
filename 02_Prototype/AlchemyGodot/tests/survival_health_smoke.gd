extends SceneTree
const LEVELS := preload("res://levels/catalog.tres")
const GATE := preload("res://tests/event_gate_fixture.gd")
const LEGACY := preload("res://tests/legacy_battle_fixture.gd")
var total := 0
var fails := 0
func _initialize() -> void:
	run.call_deferred()
func expect(ok: bool, message: String) -> void:
	total += 1
	if not ok:
		fails += 1
		printerr("SURVIVAL_HP_FAIL ", message)
func stage(id: StringName, state := {}) -> Node2D:
	var field: Node2D = LEGACY.make_legacy(id) if id == &"greyford_01" and not state.is_empty() and not state.has("campaign_generator") else \
		(load(LEVELS.find_level(id).scene_path) as PackedScene).instantiate()
	field.incoming_run = state
	field.field_seed = 77
	field.stage_active = false
	field.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(field)
	current_scene = field
	field.stage_active = true
	return field
func clean(field: Node2D) -> void:
	for mob: Dictionary in field.enemies:
		mob.body.queue_free()
	field.enemies.clear()
	field.until_spawn = 999.0
func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(1)
		return
	var field := stage(&"greyford_01")
	clean(field)
	var cap: float = field.MAX_HP
	var bar := field.get_node("Interface/CombatHUD/Foot") as Range
	expect(cap == 76.0 and field.hp == cap and bar.max_value == cap, "onboarding and the actual combat HUD share the same new cap")
	var before := cap
	for i in 5:
		field.hurt_cooldown = 0.0
		field.hurt(9.0)
		before -= 9.0
		expect(is_equal_approx(field.hp, before) and not field.ended, "five base monster hits leave a recovery opportunity")
	field.add_pickup(field.player.position, 1)
	field.xp = 5
	field._physics_process(.016)
	field.get_node("Interface/CombatHUD")._process(0.2)
	expect(field.level == 2 and field.hp == cap and bar.value == cap and not paused, "real XP pickup restores both gameplay and displayed health")
	expect(field.skill_points == 0 and field.quality_battle.runes.pending_count() == 1, "one rune reward replaces the former skill point")
	expect(GATE.open(field), "can reach existing event Boss gate for handoff")
	var full := stage(&"greyford_01_boss", field.capture_run())
	expect(full.level == 2 and full.max_health() == field.max_health() and full.hp == field.hp and full.hp == cap,
		"full-health leveled campaign field and linked Boss use one cap, so arrival never clips health")
	full.free()
	current_scene = field
	field.hp = cap - 24.0
	var data: Dictionary = field.capture_run()
	var boss := stage(&"greyford_01_boss", data)
	expect(boss.hp == 52.0 and boss.stage_is_boss and boss.MAX_HP == cap, "entering the Boss preserves exact current health")
	boss.free()
	current_scene = field
	var versioned := data.duplicate(true)
	versioned.hp = 117.0
	var over_cap := stage(&"greyford_01", versioned)
	expect(over_cap.hp == cap and over_cap.has_method("is_campaign_stream"), "versioned V5 checkpoint rejects health above campaign cap")
	over_cap.free()
	var legacy := data.duplicate(true)
	legacy.erase("campaign_generator")
	legacy.hp = 117.0
	var recovered := stage(&"greyford_01", legacy)
	expect(recovered.hp == cap, "old checkpoint cannot place health above the new maximum")
	recovered.free()
	legacy.hp = 52.0
	recovered = stage(&"greyford_01", legacy)
	expect(recovered.hp == 52.0, "recovering a wounded checkpoint does not top it up")
	recovered.free()
	for definition in LEVELS.selectable_levels():
		if definition.boss_level_id.is_empty():
			continue # Self-contained Wilds arenas are covered by expedition_wilds_flow_smoke.
		boss = stage(definition.boss_level_id)
		var heavy: float = boss.boss.strongest_hit()
		var lethal := ceili(cap / heavy)
		for i in lethal - 1:
			boss.hurt_cooldown = 0.0
			boss.hurt(heavy, Vector2.ZERO, boss.boss.body)
		expect(lethal >= 3 and lethal <= 4 and is_equal_approx(boss.hp, cap - heavy * (lethal - 1)) and not boss.ended,
			String(definition.level_id) + " survives two to three heavy errors at full health")
		boss.hurt_cooldown = 0.0
		boss.hurt(heavy, Vector2.ZERO, boss.boss.body)
		expect(boss.hp == 0.0 and boss.ended, "the next heavy hit is lethal without mitigation")
		boss.free()
	field.free()
	await process_frame
	print("SURVIVAL_HP checks=%d failures=%d" % [total,fails])
	quit(int(fails > 0))

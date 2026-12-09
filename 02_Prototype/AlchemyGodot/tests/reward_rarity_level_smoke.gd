extends SceneTree
const VISUAL := preload("res://scripts/run/loot_visual.gd")
const GAIN := preload("res://scripts/fx/level_up_feedback.gd")
const MATERIALS := preload("res://data/materials/material_data.gd")
const FORGE := preload("res://scripts/alchemy/quality_workshop.gd")
const LEGACY_RUN := preload("res://tests/legacy_combo_checkpoint.gd")
var checks := 0
var failures := 0
func _initialize() -> void:
	run.call_deferred()
func expect(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("RARITY_LEVEL_FAIL ", label)
func check_material_grades() -> void:
	var coverage := {}
	for id in FORGE.SKILLS.ids():
		var recipe := FORGE.recipe(id)
		var quality := FORGE.SKILLS.quality(id)
		for material in [recipe.main, recipe.aux]:
			if not coverage.has(material):
				coverage[material] = {"common":0, "fine":0, "epic":0}
			coverage[material][quality] += 1
	var colors := {}
	for material_id in MATERIALS.ids():
		var mix: Dictionary = coverage.get(material_id, {})
		expect(not mix.is_empty(), "active material has skill recipes " + material_id)
		if mix.is_empty():
			continue
		var total: int = mix.common + mix.fine + mix.epic
		var expected := "common"
		if not FORGE.MAIN.values().has(material_id):
			if mix.epic * 2 >= total:
				expected = "epic"
			elif (mix.epic + mix.fine) * 2 >= total:
				expected = "fine"
		expect(MATERIALS.quality_of(material_id) == expected, "material grade follows recipe coverage " + material_id)
		expect(VISUAL.tier(material_id) == MATERIALS.by_id(material_id).tier, "event drop tier preserved " + material_id)
		expect(VISUAL.color(material_id) == MATERIALS.QUALITY_COLORS[expected], "ground halo matches inventory grade " + material_id)
		colors[VISUAL.color(material_id)] = true
	expect(colors.size() == 3 and MATERIALS.QUALITY_NAMES.has("legendary") and not colors.has(MATERIALS.QUALITY_COLORS.legendary),
		"three active grades and one reserved legendary grade")
	var common := VISUAL.material_sprite("dew", Color.WHITE).get_image().get_pixel(32, 8)
	var epic := VISUAL.material_sprite("mica_flake", Color.WHITE).get_image().get_pixel(32, 8)
	expect(epic.a > common.a + 0.08 and epic.r > epic.b, "epic material has a stronger gold halo in the baked texture")

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(1)
		return
	check_material_grades()
	var field := (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	field.incoming_run = LEGACY_RUN.create("historical_reward_level_check")
	field.stage_active = false
	field.field_seed = 77
	field.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(field)
	current_scene = field
	field.stage_active = true
	field.until_spawn = 999.0
	for mob in field.enemies:
		mob.body.queue_free()
	field.enemies.clear()
	var at: Vector2 = field.player.position
	field.spawn_material_drop(at + Vector2(190,0), "earth_core", 1, false)
	field.add_pickup(at + Vector2(200,0), 0)
	field.add_pickup(at + Vector2(215,0), 1)
	expect(field.material_drops[0].tier == 1 and field.pickups[0].tier == 0 and field.pickups[1].tier == 0,
		"real material, coin and XP use assigned grades")
	field.hp = 36.0
	field.xp = field.xp_needed() - 1
	field.add_pickup(at, 1)
	field._physics_process(1.0 / 60.0)
	expect(field.level == 2 and field.hp == field.MAX_HP and field.xp == 0, "actual XP pickup triggers one immediate full heal")
	expect(not field.skill_alchemy_open() and field.level_feedback.is_active() and field.skill_points == 1,
		"impact starts and grants a point without opening the skill panel")
	field._physics_process(0.09)
	expect(field.level_camera_shake().length() > 0.0 and field.level_camera_shake().length() <= GAIN.MAX_SHAKE_PIXELS + 0.01,
		"actual level-up produces bounded screen shake")
	field._physics_process(GAIN.DURATION)
	expect(field.skill_alchemy_open() and paused and field.level_camera_shake().is_zero_approx(),
		"automatic desk pauses after the independent level delay")
	field.toggle_skill_alchemy()
	await field.skill_alchemy_panel.closed
	field.hp = field.MAX_HP - 27.0
	var learnable := StringName(field.alchemy_system.upgrades._build_pool()[0].skill_id)
	field.alchemy_system.skills.add_skill(learnable)
	expect(field.spend_skill_point_upgrade(learnable) and field.hp == field.MAX_HP - 27.0 and field.level == 2,
		"clicking a skill upgrade spends one point but never heals a second time")
	field.queue_free()
	await process_frame
	print("RARITY_LEVEL checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

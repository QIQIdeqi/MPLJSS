extends SceneTree
const CATALOG := preload("res://levels/catalog.tres")
const BOSS := preload("res://scripts/boss_arena.gd")
const HP := [1150.0, 1250.0, 1350.0, 1450.0, 1600.0]
const IMPACT := [[30.0, 22.0, 0.0], [0.0, 20.0, 13.0], [0.0, 0.0, 21.0],
	[32.0, 0.0, 0.0], [34.0, 0.0, 22.0]]
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)

func new_stage(scene: String, incoming: Dictionary = {}) -> Node2D:
	var field := (load(scene) as PackedScene).instantiate()
	field.field_seed = 77
	field.incoming_run = incoming
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	return field

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var start := new_stage("res://scenes/levels/greyford_01.tscn")
	var builds: Array[StringName] = [&"sk_thunder_salt", &"sk_blast_flask", &"sk_crystal_growth", &"sk_mercury_ring"]
	for id in builds:
		start.alchemy_system.skills.add_skill(id)
	start.level = 10
	start.hp = 55.0
	var incoming: Dictionary = start.capture_run()
	start.queue_free()
	await process_frame
	for region in CATALOG.selectable_levels():
		var row := CATALOG.find_level(region.boss_level_id)
		var field := new_stage(row.scene_path, incoming)
		var arena = field.boss
		var style: int = row.boss_style
		expect(field.level == 10 and field.hp == 55.0 and field.alchemy_system.skills.runtimes.size() == 4,
			"actual Boss entry inherits the Lv.10 run, loadout and wounded HP")
		expect(arena.max_hp == HP[style] and arena.entry.hp == HP[style] and arena.entry.max_hp == HP[style],
			"Lv.10 baseline sets actual health, displayed maximum and damage denominator")
		expect(arena.strongest_hit() == IMPACT[style].max() and arena.strongest_hit() < field.MAX_HP * 0.5,
			"strongest attack never two-shots a full-health player")
		await physics_frame
		await physics_frame
		var registered: Array[float] = []
		var take := func(amount: float, _heading: Vector2) -> bool:
			registered.append(amount)
			return true
		var quiet := func(_at: Vector2, _tint: Color) -> void: pass
		arena.preparation = 0.0
		var origin: Vector2 = field.player.position
		if IMPACT[style][0] > 0.0:
			arena.body.position = origin
			arena.phase = BOSS.Phase.DASH
			arena.aim = Vector2.RIGHT
			arena.advance(1.0 / 60.0, field.player, take, quiet)
			expect(registered == [float(IMPACT[style][0])], "live dash collision dispatches the authored impact")
			registered.clear()
		if IMPACT[style][1] > 0.0:
			arena.phase = BOSS.Phase.RECOVER
			arena.elapsed = 0.0
			arena.shots.assign([{"point":origin, "direction":Vector2.RIGHT, "life":1.0, "fade":-1.0, "wave":1}])
			arena.advance(1.0 / 60.0, field.player, take, quiet)
			expect(registered == [float(IMPACT[style][1])], "live projectile collision dispatches the authored impact")
			registered.clear()
		if IMPACT[style][2] > 0.0:
			arena.phase = BOSS.Phase.RECOVER
			arena.elapsed = 0.0
			arena.zones.assign([{"position":origin, "radius":47.0, "remaining":0.9, "active_seconds":1.0, "next_hit":0.0}])
			arena.advance(1.0 / 60.0, field.player, take, quiet)
			expect(registered == [float(IMPACT[style][2])], "live ground hazard dispatches the authored impact")
		field.queue_free()
		await process_frame
	incoming.level = 16
	var carry := new_stage("res://scenes/levels/greyford_01_boss.tscn", incoming)
	expect(carry.level == 16 and carry.boss.max_hp == HP[0] and carry.basic_bolt_damage() > 6.0,
		"extra preparation keeps its advantage; Boss does not silently scale with entry level")
	carry.queue_free()
	await process_frame
	print("BOSS_LV10_BALANCE checks=%d failures=%d" % [checks, failures])
	quit(1 if failures else 0)

extends SceneTree

const STAGE := "res://scenes/skill_test_stage.tscn"
const DATA := preload("res://data/skills/skill_data.gd")
const RUNES := preload("res://data/alchemy_abilities/alchemy_ability_data.gd")
const CATALOG := preload("res://scripts/alchemy/workshop_catalog.gd")
const STEP := 1.0 / 60.0
const OFFSETS := [Vector2(64, 0), Vector2(97, 9), Vector2(140, 0), Vector2(75, -65), Vector2(82, 65)]

# Godot may continue after a script error in a signal, callback or draw method.
class RuntimeErrors extends Logger:
	var errors := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			errors += 1

var stage
var logger := RuntimeErrors.new()
var cases := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.add_logger(logger)
	var scene: Node = load(STAGE).instantiate()
	var combat: bool = scene.get("combat")
	scene.set_script(load("res://tests/rune_matrix_stage_fixture.gd"))
	scene.set("combat", combat)
	stage = scene
	stage.start_in_legacy_demo = true
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.crit_chance = 0.0
	stage.player.set_physics_process(false)
	var selector: OptionButton = stage.find_child("TestRune", true, false)
	if selector == null or selector.item_count != RUNES.ABILITIES.size() + 1 + CATALOG.GRADE_EFFECTS.size() * 2:
		printerr("Rune selector is missing options")
		quit(1)
		return
	var render := DisplayServer.get_name() != "headless"
	for rank in [1]:
		for row: Dictionary in DATA.ROWS:
			var id := StringName(row.id)
			var baseline: Array = []
			for index in selector.item_count:
				var key := String(selector.get_item_metadata(index))
				var item := CATALOG.item(key)
				var rune := String(item.get("base", "initial"))
				var errors_before := logger.errors
				stage.clear_test_skills()
				stage.player.position = stage.TEST_SPAWN
				stage.player.direction = Vector2.RIGHT
				stage.set_test_dummy_count(5)
				stage.set_test_half_health(true)
				selector.select(index)
				selector.item_selected.emit(index)
				stage.toggle_test_skill(id)
				stage.set_test_skill_level(id, rank)
				for i in OFFSETS.size():
					stage.enemies[i].body.position = stage.TEST_SPAWN + OFFSETS[i]
					stage.enemies[i].anchored = false
				stage.trace.clear()
				stage.hops.clear()
				var runtime: SkillRuntime = stage.test_skills().runtime_for(id)
				for frame in 156:
					_tick(id, frame)
					if render and frame % 12 == 0:
						await RenderingServer.frame_post_draw
				await process_frame
				_check(runtime.cooldown_total > 0.0 and not stage.trace.is_empty(), "%s/%s did not fire" % [id, rune])
				_check(stage.test_skills().ability_id == StringName(rune), "%s not equipped" % rune)
				if rune == RUNES.ABILITY_INITIAL:
					baseline = stage.trace.duplicate(true)
				elif not RUNES.supports(rune, id):
					_check(stage.trace == baseline, "%s unexpectedly changed %s" % [rune, id])
				else:
					_check(_modifier_seen(id, rune, item.get("effects", {})), "%s/%s missing modifier effect" % [id, key])
				if id == &"sk_thunder_salt" and rune == "burst":
					var bursts: Array = stage.trace.filter(func(e): return e[0] == "sk_alchemy_burst")
					var impacts: int = stage.trace.count([id, "impact", 0, runtime.radius_px()])
					_check(bursts.size() == impacts and not bursts.is_empty() and is_equal_approx(bursts[0][3], 54.0 * item.effects.radius_scale),
						"thunder salt burst count/radius")
					_check(stage.trace.any(func(e): return e[0] == "damage" and e[1] == 1), "burst missed adjacent dummy")
				_check(errors_before == logger.errors, "%s/%s emitted runtime errors" % [id, rune])
				cases += 1
	stage.queue_free()
	await process_frame
	await process_frame
	OS.remove_logger(logger)
	print("BASE_RUNE_MATRIX cases=%d failures=%d engine_errors=%d" % [cases, failed, logger.errors])
	quit(1 if failed or logger.errors else 0)

func _modifier_seen(id: StringName, rune: String, effects: Dictionary) -> bool:
	var events: Array = stage.trace
	match rune:
		"burst": return events.any(func(e): return e[0] == "sk_alchemy_burst")
		"bounce": return events.any(func(e): return e[0] == id and e[1] == "bounce_flight")
		"pierce": return events.any(func(e): return e[0] == id and e[1] == "pierce_start")
		"echo": return events.any(func(e): return e[0] == "sk_alchemy_echo" and e[1] == "mark_start")
		"reversal": return events.any(func(e): return e[0] == id and e[1] == "reversal")
		"reserve": return events.any(func(e): return e[0] == id and e[1] == "reserve_release")
		"split":
			if id == &"sk_mithril_drop":
				var hops: Array = stage.hops
				return hops.size() >= 2 and hops[0].from == hops[1].from and hops[0].target != hops[1].target
			var sides := {}
			for event: Array in events:
				if event[0] == id and event[2] != 0 and event[0] != "damage":
					sides[event[2]] = true
			return sides.size() == int(effects.rays)
	return false

func _tick(id: StringName, frame: int) -> void:
	if id == &"sk_mica_armor" and frame in [25, 70, 115]:
		stage.prepare_test_condition(id)
	var moving := id in [&"sk_fire_oil", &"sk_dew_tonic", &"sk_feather_draught"]
	stage.player.walked_this_frame = moving
	if moving:
		stage.player.position = stage.TEST_SPAWN + Vector2.RIGHT * minf(float(frame) * 1.2, 70.0)
	if id in [&"sk_wind_boots", &"sk_return_wind_powder"]:
		if frame == 0:
			stage.skill_mobility.choose_dodge(stage.player.position, Vector2.RIGHT, true, 88.2)
		elif frame == 11:
			stage.player.position += Vector2.RIGHT * 88.2
			stage.skill_mobility.on_dodge_finished(stage.player.position, Vector2.RIGHT)
		elif frame == 13 and id == &"sk_return_wind_powder":
			stage.skill_mobility.choose_dodge(stage.player.position, Vector2.LEFT, false, 88.2)
	stage._physics_process(STEP)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		printerr("BASE_RUNE_MATRIX FAIL ", message)

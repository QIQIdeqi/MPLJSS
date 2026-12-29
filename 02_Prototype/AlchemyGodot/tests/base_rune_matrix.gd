extends SceneTree

const STAGE := "res://scenes/skill_test_stage.tscn"
const RUNES := preload("res://scripts/skills/quality_rune_catalog.gd")
const STEP := 1.0 / 60.0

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
	stage = load(STAGE).instantiate()
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	stage.crit_chance = 0.0
	stage.open_quality_test(true)
	var panel = stage._build_panel
	var selector: OptionButton = panel.base_rune
	_check(selector.item_count == panel.BASE_RUNE_EXAMPLES.size(), "all numerical trials listed")
	for item in selector.item_count:
		selector.select(item)
		var key := String(selector.get_item_metadata(item))
		var host: String = panel.BASE_RUNE_EXAMPLES[key]
		for tier in 4:
			panel.base_tier.select(tier)
			panel.base_tier.item_selected.emit(tier)
			var m = stage.test_skills()
			var q = stage.quality_battle.runes
			var rt = m.runtime_for(host)
			var label := "%s %s %d" % [host,key,tier]
			_check(rt != null and q.rank(host,key) == tier, label+" equipped")
			if rt == null: continue
			_check(q.instances.size() == mini(tier,1), label+" clean comparison")
			if key == "quick":
				_check(is_equal_approx(q.cooldown_factor(host),RUNES.param(key,"cooldown",tier,1.0)), label+" cooldown")
			else:
				_check(is_equal_approx(m.stat_factor(rt,key),1.0+RUNES.stat_bonus(key,tier)), label+" bonus")
			for frame in 75:
				stage._physics_process(STEP)
			_check(stage.build_casts.has(host) == (key!="cast_range" or tier>0),label+" cast at configured range")
			_check(panel.base_details.text.contains(RUNES.NAMES[key]),label+" description")
			cases += 1
		await process_frame
	stage.free()
	await process_frame
	OS.remove_logger(logger)
	print("BASE_RUNE_MATRIX cases=%d failures=%d engine_errors=%d" % [cases, failed, logger.errors])
	quit(1 if failed or logger.errors else 0)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		printerr("BASE_RUNE_MATRIX FAIL ", message)

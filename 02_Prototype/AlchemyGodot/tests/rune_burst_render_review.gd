extends SceneTree

# Run with a rendering backend and --fixed-fps 60 -- --migration-test.
const STAGE := "res://scenes/skill_test_stage.tscn"
const CANVAS_AREA := preload("res://scripts/fx/skill_area_canvas.gd")
const STEP := 1.0 / 60.0

class RenderLog extends Logger:
	var faults: Array[String] = []

	func _log_error(method: String, file: String, line: int, code: String, rationale: String,
			_notify: bool, kind: int, _traces: Array[ScriptBacktrace]) -> void:
		if kind != Logger.ERROR_TYPE_WARNING:
			faults.append("%s:%d %s %s %s" % [file, line, method, code, rationale])

var render_log := RenderLog.new()
var stage
var checks: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test") or DisplayServer.get_name() == "headless":
		push_error("Burst render review requires a graphical backend and --migration-test")
		quit(1)
		return
	OS.add_logger(render_log)
	stage = load(STAGE).instantiate()
	stage.start_in_legacy_demo = true
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	var hd_view: Node = stage.hd_view
	await _trial(true, false, "burst", 81.0)
	await _trial(true, true, "burst~fine", 91.8)
	await _trial(true, true, "burst~superior", 108.0)
	stage.hd_view = null
	await _trial(false, false, "burst", 81.0)
	await _trial(false, true, "burst~fine", 91.8)
	await _trial(false, true, "burst~superior", 108.0)
	stage.hd_view = hd_view
	stage.queue_free()
	await process_frame
	OS.remove_logger(render_log)
	checks.append_array(render_log.faults)
	for fault in checks:
		printerr("BURST_RENDER_FAIL ", fault)
	print("BURST_RENDER failures=", checks.size())
	quit(0 if checks.is_empty() else 1)

func _trial(hd: bool, example: bool, key: String, radius: float) -> void:
	print("BURST_RENDER starting ", "HD" if hd else "2D", " rune=", key)
	stage.set_test_dummy_count(3)
	stage.clear_test_skills()
	var panel: Variant = stage.get_node("Interface/SkillTestPanel")
	var runes: OptionButton = panel._runes
	for index in runes.item_count:
		if runes.get_item_metadata(index) == key:
			runes.item_selected.emit(index)
	if example:
		panel._example.pressed.emit()
	else:
		panel._skill_toggles[&"sk_thunder_salt"].pressed.emit()
	var impact: Vector2 = stage.player.position + Vector2(100.0, 0.0)
	stage.enemies[0].body.position = impact
	stage.enemies[1].body.position = impact + Vector2(0.0, radius - 1.0)
	stage.enemies[2].body.position = impact + Vector2(0.0, -radius - 1.0)
	var saw_salt := false
	var saw_burst := false
	var hits := [false, false, false]
	var effects: Node = stage.hd_view.world_view.attack_effects if hd else stage.effects
	for frame in 70:
		stage._physics_process(STEP)
		for i in hits.size():
			hits[i] = hits[i] or stage.enemies[i].body._flash_left > 0.0
		await RenderingServer.frame_post_draw
		for node in effects.get_children():
			saw_burst = saw_burst or _is_burst(node, hd, radius)
			if hd:
				if node.get_meta("event", "") != "impact":
					continue
				saw_salt = saw_salt or node.get_meta("skill_id", "") == "sk_thunder_salt"
			else:
				if node.has_meta("skill_expansion_fx"):
					saw_salt = saw_salt or node.info.skill_id == "sk_thunder_salt" and node.info.event == "impact"
	if not (saw_salt and saw_burst):
		checks.append("HD=%s salt=%s burst=%s" % [hd, saw_salt, saw_burst])
	if hits != [true, true, false]:
		checks.append("Unexpected targets hit inside/outside the salt burst, HD=%s: %s" % [hd, hits])
	# Workshop procs use the same impact without a persistent projectile or zone.
	stage.workshop_combat._impact(stage, stage.player.position, 96.0, Color("#ffad4e"))
	await RenderingServer.frame_post_draw
	if not effects.get_children().any(func(node): return _is_burst(node, hd, 96.0)):
		checks.append("Missing stateless workshop burst, HD=%s" % hd)
	print("BURST_RENDER salt=", saw_salt, " burst=", saw_burst, " hits=", hits)

func _is_burst(node: Node, hd: bool, radius: float) -> bool:
	if hd:
		return node.get_meta("skill_id", "") == "sk_alchemy_burst" and node.get_meta("event", "") == "impact" \
			and node.floor_mat != null and is_equal_approx(node.world_radius, radius * 0.01)
	return node is CANVAS_AREA and is_equal_approx(node.radius, radius)

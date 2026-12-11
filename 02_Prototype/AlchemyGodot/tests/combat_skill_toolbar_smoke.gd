extends SceneTree
## PC toolbar integration: actual field, actual mouse and keyboard event routing.
const FIELD := "res://scenes/levels/greyford_01.tscn"
const LEGACY := preload("res://tests/legacy_combo_checkpoint.gd")
const FIRST := &"sk_blast_flask"
const SECOND := &"sk_gravity_stone"

var failures := 0
var checks := 0


func _initialize() -> void:
	run.call_deferred()


func check(result: bool, what: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error("TOOLBAR: " + what)


func tap(key: Key) -> void:
	var press := InputEventKey.new()
	press.physical_keycode = key
	press.keycode = key
	press.pressed = true
	Input.parse_input_event(press)
	await process_frame
	var release := press.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	await process_frame


func click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)
		await process_frame


func run() -> void:
	root.size = Vector2i(1280, 720)
	var scene = load(FIELD).instantiate()
	# Isolated save, unrelated to normal progress.
	scene.save_path = "user://combat-skill-toolbar-%d.cfg" % OS.get_process_id()
	scene.field_seed = 170414
	scene.incoming_run = LEGACY.create("legacy_toolbar")
	root.add_child(scene)
	current_scene = scene
	scene.set_physics_process(false)
	await process_frame
	var hud = scene.get_node("Interface/CombatHUD")
	var action: Button = hud.get_node("Bottom/Alchemy")
	var ready_rim: Panel = hud.skill_alchemy_ready_rim
	var keycap: Panel = action.get_node("Key")
	var normal_keycap := keycap.self_modulate
	var points: Label = hud.skill_point_caption
	var plus: Button = hud.skill_upgrade_buttons[0]
	var slot: Control = hud.get_node("Bottom/Slot0")
	var before := plus.get_global_rect()
	var target := slot.get_global_rect()
	check(scene.startup_complete, "real battle is loaded")
	var bottom: Control = hud.get_node("Bottom")
	var xp_track: Control = hud.get_node("Bottom/XPTrack")
	var xp_fill: ProgressBar = hud.get_node("Bottom/XP")
	var xp_text: Label = hud.get_node("Bottom/XPText")
	var normal: StyleBoxFlat = plus.get_theme_stylebox("normal") as StyleBoxFlat
	check(normal != null and normal.bg_color.a == 1.0 and plus.icon != null and plus.icon.get_size() == Vector2(15, 15) and plus.accessibility_name == "升级技能", "upgrade is a real styled Button with a bold plus")
	check(absf(before.get_center().x - target.get_center().x) < 0.2 and before.end.y + 3.0 < target.position.y, "upgrade target is centered and separated above the actual first slot")
	check(action.disabled and not plus.visible and not points.visible, "zero hides upgrade markers and the count and disables Q")
	check(not ready_rim.visible and ready_rim.mouse_filter == Control.MOUSE_FILTER_IGNORE and normal_keycap == Color.WHITE, "initial zero points keeps the decorative Q cue hidden and pass-through")
	check(absf(xp_track.offset_right - bottom.size.x) < 0.1 and absf(xp_fill.offset_right - (bottom.size.x - 3.0)) < 0.1 and absf(xp_text.offset_right - xp_track.offset_right) < 0.1, "original track, fill and numeric label run across the complete XP row")
	var xp_rect := xp_track.get_global_rect()
	var skills: SkillManager = scene.alchemy_system.skills
	check(skills.add_skill(FIRST), "first known skill fixture")
	check(skills.add_skill(SECOND), "second known skill fixture")
	var first: SkillRuntime = skills.runtime_for(FIRST)
	var second: SkillRuntime = skills.runtime_for(SECOND)
	first.level = UpgradeManager.MAX_SKILL_LEVEL - 1
	second.level = 1
	scene.skill_points = 2
	await process_frame
	check(not action.disabled and ready_rim.is_visible_in_tree() and keycap.self_modulate != normal_keycap, "positive points apply a visible gold rim and a gold Q keycap")
	var second_button: Button = hud.skill_upgrade_buttons[1]
	check(plus.visible and second_button.visible and not hud.skill_upgrade_buttons[2].visible, "only occupied eligible slots receive plus marks")
	var last: Control = hud.get_node("Bottom/Slot5")
	var row_center := (target.position.x + last.get_global_rect().end.x) / 2.0
	var count_rect := points.get_global_rect()
	check(points.visible and points.text == "技能点 ×2" and absf(count_rect.get_center().x - row_center) < 0.2 and count_rect.end.y < before.position.y, "yellow count is centered above the six skills and independent plus buttons")
	check(points.get_theme_color("font_color").g > points.get_theme_color("font_color").b and points.mouse_filter == Control.MOUSE_FILTER_IGNORE, "yellow count is not an interactive layer")
	check(hud.get_node("Notice").get_global_rect().end.y < count_rect.position.y and xp_track.get_global_rect() == xp_rect, "run hint goes above the new row while XP keeps its full width")
	hud.skill_upgrade_pulse = PI * 1.5
	hud._refresh_skill_point_readout()
	var quiet_alpha := points.modulate.a
	hud.skill_upgrade_pulse = PI / 2.0
	hud._refresh_skill_point_readout()
	check(quiet_alpha >= 0.79 and points.modulate.a > quiet_alpha + 0.1 and is_equal_approx(plus.modulate.a, 1.0), "caption gently pulses without flashing the hit targets")
	await click(Vector2((before.end.x + second_button.get_global_rect().position.x) / 2.0, before.get_center().y))
	await click(slot.get_global_rect().get_center())
	await click(count_rect.get_center())
	check(scene.skill_points == 2 and first.level == UpgradeManager.MAX_SKILL_LEVEL - 1 and second.level == 1, "clicking the gap, a slot or the yellow text cannot spend a point")
	await click(before.position + Vector2(2.0, 3.0))
	check(first.level == UpgradeManager.MAX_SKILL_LEVEL and second.level == 1 and scene.skill_points == 1, "click spends exactly one point on matching slot ID")
	check(not paused and not plus.visible and hud.get_node("Bottom/Level0").text == "Lv.%d" % first.level and points.visible and points.text == "技能点 ×1", "rank and point counter update immediately, no pause, no plus on capped skill")
	await tap(KEY_B)
	check(paused and hud.panel == "bag" and not scene.skill_alchemy_open(), "B still opens the existing bag")
	check(scene.skill_points == 1 and action.disabled and not ready_rim.visible and keycap.self_modulate == normal_keycap, "a blocking bag hides and resets the gold cue even with points")
	await tap(KEY_Q)
	check(hud.panel == "bag" and not scene.skill_alchemy_open(), "Q does not stack alchemy over an existing bag")
	await tap(KEY_ESCAPE)
	check(hud.panel.is_empty() and not paused, "Esc closes an existing bag as before")
	check(ready_rim.is_visible_in_tree() and keycap.self_modulate != normal_keycap, "gold cue returns when the bag closes and a point remains")
	await click(action.get_global_rect().get_center())
	check(scene.skill_alchemy_open() and paused and hud.panel.is_empty(), "mouse click on highlighted Q routes to skill alchemy without touching the bag")
	check(scene.skill_points == 1 and not ready_rim.visible and keycap.self_modulate == normal_keycap, "own open alchemy modal suppresses positive-point cue")
	await tap(KEY_B)
	check(scene.skill_alchemy_open() and hud.panel.is_empty(), "B is ignored under alchemy modal")
	check(scene.roll_skill_draft() and scene.skill_points == 0 and not scene.skill_draft.is_empty(), "one paid draft remains after point is consumed")
	await tap(KEY_ESCAPE)
	if scene.skill_alchemy_panel.is_closing():
		await scene.skill_alchemy_panel.closed
	await process_frame
	hud._process(0.0)
	check(not scene.skill_alchemy_open() and hud.panel.is_empty() and not paused, "Esc dismisses only the alchemy modal")
	check(not action.disabled and action.tooltip_text.contains("候选") and not hud.skill_upgrade_buttons[1].visible, "zero-point draft can reopen via Q but cannot offer a plus")
	check(not ready_rim.visible and keycap.self_modulate == normal_keycap, "paid draft at zero stays usable without the positive-point highlight")
	await tap(KEY_Q)
	check(scene.skill_alchemy_open() and scene.skill_points == 0 and not scene.skill_draft.is_empty(), "paid draft reopens without charging again")
	await tap(KEY_ESCAPE)
	if scene.skill_alchemy_panel.is_closing():
		await scene.skill_alchemy_panel.closed
	await process_frame
	scene.skill_draft.clear()
	await process_frame
	check(action.disabled and not points.visible, "no points and no pending draft disables Q and hides the count again")
	scene.skill_points = 1
	await process_frame
	check(ready_rim.visible and scene.spend_skill_point_upgrade(SECOND), "new point highlights again before spending it directly")
	await process_frame
	check(action.disabled and not ready_rim.visible and keycap.self_modulate == normal_keycap, "spending the final point outside the alchemy modal clears both accents immediately")
	check(is_equal_approx(hud.get_node("Notice").offset_top, hud.notice_default_y), "run hint returns to its original location at zero")
	current_scene = null
	scene.queue_free()
	await process_frame
	if failures == 0:
		print("COMBAT_SKILL_TOOLBAR_PASS checks=%d" % checks)
	quit(0 if failures == 0 else 1)

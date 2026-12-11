extends SceneTree
const GAIN := preload("res://scripts/fx/level_up_feedback.gd")
const GLINT := preload("res://ui/story_ui/q_level_glint.gd")
const LEGACY := preload("res://tests/legacy_combo_checkpoint.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func run() -> void:
	var field: Node2D = (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	field.field_seed = 77
	field.incoming_run = LEGACY.create("legacy_level_prompt")
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	var hud: Control = field.get_node("Interface/CombatHUD")
	hud.set_process(false)
	var flare: Control = hud.skill_alchemy_glint
	var fx = field.level_feedback
	field.until_spawn = 9999.0
	# The scene tree registers normal physics bodies before manually advancing.
	await physics_frame
	await physics_frame
	hud._process(0.0)
	var button := hud.get_node("Bottom/Alchemy") as Button
	var original := button.get_rect()
	check(not flare.visible and button.disabled, "no points means no attention effect")
	field.hp = 30.0
	field.xp = field.xp_needed()
	field._physics_process(1.0 / 60.0)
	hud._process(0.0)
	check(field.hp == field.MAX_HP and field.skill_points == 1 and field.level == 2 and not paused, "real level gain still heals and grants a point without opening a panel")
	check(flare.pending == false and flare.beat == 1 and flare.active_burst() and flare.mouse_filter == Control.MOUSE_FILTER_IGNORE and button.get_rect() == original,
		"one event burst starts at the enabled Q and does not change its hit area")
	check(fx.caption_lines() == PackedStringArray(["Lv.1 → Lv.2", "技能点 +1"]), "the entire caption contains only the level change and received points")
	hud._process(GLINT.BURST_SECONDS + 0.01)
	check(not flare.active_burst() and flare.visible and flare.beat == 1 and hud.skill_alchemy_ready_rim.visible, "the one-shot ends and leaves a recurring ready indicator")
	hud.skill_upgrade_pulse = PI * 0.5
	hud._process(0.0)
	var bright: float = hud.skill_alchemy_ready_rim.modulate.a
	hud.skill_upgrade_pulse = PI * 1.5
	hud._process(0.0)
	check(bright - hud.skill_alchemy_ready_rim.modulate.a >= 0.58 and flare.beat == 1, "idle blinking has visible contrast and never retriggers the burst")
	field._physics_process(0.99)
	var panel: Control = field.skill_alchemy_panel
	check(not panel.visible and not paused and fx.is_active(), "no automatic popup before one second")
	var saved: Dictionary = field.capture_run()
	check(saved.level_alchemy_pending and is_equal_approx(saved.level_alchemy_remaining, 0.01),
		"handoff captures the remaining delay instead of replaying a full second")
	field._physics_process(0.01)
	check(panel.visible and paused and is_equal_approx(fx.elapsed, 1.0) and fx.is_active(),
		"at one second the desk opens even though the caption is still active")
	field.toggle_skill_alchemy()
	check(panel.visible and panel.is_closing() and paused, "combat stays paused during the fold into Q")
	await panel.closed
	fx.advance(GAIN.CAPTION_HOLD_SECONDS - fx.elapsed - 0.01)
	check(fx.is_active() and not fx.is_ceremony_active() and is_equal_approx(fx.caption_strength(), 1.0) and field.level_camera_shake() == Vector2.ZERO,
		"caption still holds for three seconds of gameplay with no prolonged shake")
	fx.advance(0.04)
	check(fx.caption_strength() < 1.0 and fx.caption_strength() > 0.0, "caption fade timing is separate")
	fx.advance(GAIN.CAPTION_FADE_SECONDS)
	check(not fx.visible and not fx.is_active(), "caption cleanly retires after fade")

	field.xp = field.xp_needed() * 3
	field._physics_process(0.01)
	check(field.level == 3 and field.skill_points == 2 and not panel.visible, "buffered XP issues one level first")
	field._physics_process(0.99)
	check(field.level == 3 and field.skill_points == 2 and not panel.visible, "buffered XP does not outrun the first level delay")
	field._physics_process(0.01)
	check(panel.visible and paused and field.level == 3, "first gain opens once before the queued level")
	field.toggle_skill_alchemy()
	await panel.closed
	fx.advance(GAIN.CEREMONY_SECONDS - fx.elapsed)
	field._physics_process(0.01)
	hud._process(0.0)
	check(field.level == 4 and field.skill_points == 3 and not panel.visible,
		"next buffered level grants its point and begins a separate timer")
	check(fx.caption_lines() == PackedStringArray(["Lv.2 → Lv.4", "技能点 +2"]), "the existing short chained caption aggregates gains")
	field.skill_points = 0
	hud._process(0.0)
	check(not flare.visible and not flare.pending and not hud.skill_alchemy_ready_rim.visible, "zero points ends the burst and persistent blinking immediately")
	field.queue_free()
	await process_frame
	print("LEVEL_UP_Q_PROMPT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)

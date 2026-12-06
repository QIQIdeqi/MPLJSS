extends SceneTree
const GAIN := preload("res://scripts/fx/level_up_feedback.gd")
const GLINT := preload("res://ui/story_ui/q_level_glint.gd")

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
	fx.advance(GAIN.CAPTION_HOLD_SECONDS - 0.01)
	check(fx.is_active() and not fx.is_ceremony_active() and is_equal_approx(fx.caption_strength(), 1.0) and field.level_camera_shake() == Vector2.ZERO,
		"three-second text outlasts the unchanged short ceremony, with no prolonged shake")
	fx.advance(0.04)
	check(fx.caption_strength() < 1.0 and fx.caption_strength() > 0.0, "text starts fading only after three seconds")
	fx.advance(GAIN.CAPTION_FADE_SECONDS)
	check(not fx.visible and not fx.is_active(), "text cleanly retires after fade")
	field._physics_process(1.0 / 60.0)
	var panel: Control = field.skill_alchemy_panel
	check(panel.visible and paused, "completed feedback opens the desk automatically")
	field.level += 1
	field.skill_points += 1
	field.present_level_gain()
	hud._process(0.0)
	check(flare.pending and not flare.visible and flare.beat == 1, "a gain behind a modal is held, not drawn over it")
	field.toggle_skill_alchemy()
	check(panel.visible and panel.is_closing() and paused, "combat stays paused during the fold into Q")
	await panel.closed
	hud._process(0.0)
	check(flare.beat == 2 and flare.active_burst() and not flare.pending, "new gain plays once when Q becomes actionable")
	# Banked XP waits for the existing ceremony and its own modal; it is not lost.
	fx.advance(GAIN.CEREMONY_SECONDS)
	field.xp = field.xp_needed()
	field._physics_process(1.0 / 60.0)
	check(field.level == 3 and field.skill_points == 2 and not panel.visible, "extra XP does not cut off the current feedback")
	fx.advance(GAIN.DURATION)
	field._physics_process(1.0 / 60.0)
	check(panel.visible and paused and field.level == 3, "old gain opens exactly once before the next level")
	field.toggle_skill_alchemy()
	await panel.closed
	field._physics_process(1.0 / 60.0)
	hud._process(0.0)
	check(field.level == 4 and field.skill_points == 3 and flare.beat == 3 and not panel.visible,
		"next buffered level grants its point and begins a separate ceremony")
	check(fx.caption_lines() == PackedStringArray(["Lv.3 → Lv.4", "技能点 +1"]), "next level has its own caption")
	field.skill_points = 0
	hud._process(0.0)
	check(not flare.visible and not flare.pending and not hud.skill_alchemy_ready_rim.visible, "zero points ends the burst and persistent blinking immediately")
	field.queue_free()
	await process_frame
	print("LEVEL_UP_Q_PROMPT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)

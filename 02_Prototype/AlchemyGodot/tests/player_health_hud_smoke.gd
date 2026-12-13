extends SceneTree

const HEALTH := preload("res://ui/story_ui/player_health_hud.gd")
const METERS := preload("res://ui/story_ui/actor_meter_ink.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)

func run() -> void:
	var field = (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	field.field_seed = 77
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	await physics_frame
	await physics_frame
	var hud = field.get_node("Interface/CombatHUD")
	hud.set_process(false)
	var bar: HEALTH = hud.get_node("Foot")
	var stamina = field.get_node("Interface/DashStamina")
	stamina.set_process(false)
	hud._process(0.0)
	check(bar.visible and is_equal_approx(bar.max_value, field.MAX_HP) and is_equal_approx(bar.shown_ratio, 1.0),
		"the real combat HUD reads actual maximum and initially paints full HP")
	var at: Vector2 = field.project_dash_stamina_anchor()
	check(bar.position == (at + Vector2(-bar.size.x * 0.5, METERS.HEALTH_Y)).round() and bar.size.y == METERS.HEIGHT,
		"life gauge uses the centered foot projection and the shared height")
	check(bar.mouse_filter == Control.MOUSE_FILTER_IGNORE and bar.get_theme_stylebox("fill") is StyleBoxEmpty,
		"old stock fill is removed and the custom strip does not intercept gameplay input")
	# The dummy audio thread cannot flush one-shot playback before immediate scene teardown.
	field.player.hurt_sound.stream = null
	var damage := 26.5
	var wounded: float = field.MAX_HP - damage
	check(field.hurt(damage), "production damage path hits the player")
	hud._process(0.035)
	check(is_equal_approx(bar.value, wounded) and bar.shown_ratio < 1.0 and bar.shown_ratio > wounded / field.MAX_HP,
		"damage updates exact HP immediately while the red fill transitions quickly")
	check(bar.damage_trail_alpha > 0.5 and bar.damage_trail_ratio > bar.shown_ratio,
		"lost HP has a brief visible trail distinct from current HP")
	hud._process(0.10)
	check(is_equal_approx(bar.shown_ratio, wounded / field.MAX_HP) and bar.damage_trail_alpha > 0.0,
		"red depletion settles before the trailing accent finishes")
	hud._process(0.35)
	check(is_zero_approx(bar.damage_trail_alpha) and is_equal_approx(bar.shown_ratio, wounded / field.MAX_HP),
		"the trail retires without changing the value")
	check(field.heal_player(9.25) == 9.25, "production healing path restores actual HP")
	hud._process(0.035)
	check(is_equal_approx(bar.value, wounded + 9.25) and bar.shown_ratio > wounded / field.MAX_HP
		and bar.shown_ratio < (wounded + 9.25) / field.MAX_HP and is_zero_approx(bar.damage_trail_alpha),
		"healing animates into the authentic value without reusing damage trail")
	hud._process(0.2)
	check(is_equal_approx(bar.shown_ratio, (wounded + 9.25) / field.MAX_HP), "heal fill settles at exact HP")
	field.player._spend_dash_stamina()
	stamina._process(0.10)
	var cell := METERS.dash_slot(stamina._at,0,1)
	check(stamina.visible and cell.get_center().x == bar.get_rect().get_center().x
		and cell.position.y - 1.0 > bar.get_rect().end.y + METERS.TRIM
		and cell.size.x < bar.size.x,
		"teal dodge readout sits below health without touching the frame")
	field.ended = true
	hud._process(0.0)
	stamina._process(0.0)
	check(not bar.visible and not stamina.visible, "run ending retires both player gauges")
	field.ended = false
	hud._process(0.016)
	hud._process(0.016)
	check(bar.visible and is_equal_approx(bar.shown_ratio, bar.value / bar.max_value),
		"restoring HUD visibility shows actual HP without replaying an old animation")
	field.queue_free()
	await process_frame
	print("PLAYER_HEALTH_HUD checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)

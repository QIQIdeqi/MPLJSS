extends SceneTree

var field: Node2D
var hero: CharacterBody2D
var hud: Control
var checks := 0
var failures := 0
const DT := 1.0 / 60.0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func press_space() -> void:
	# Inject from idle, then service the physics frame the input is tagged for.
	# With a cold render cache the first press can arrive a tick later.
	await process_frame
	Input.action_press(&"move_right")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_SPACE
	key.physical_keycode = KEY_SPACE
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	for frame in 4:
		await physics_frame
		if Input.is_action_just_pressed(&"dodge"):
			break
	check(Input.is_action_just_pressed(&"dodge"), "Space reached the physics input frame")
	hero._physics_process(DT)
	Input.action_release(&"move_right")
	var release := key.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()

func till_still() -> void:
	for i in 13:
		hero._physics_process(DT)
		hud._process(DT)

func block(at: Vector2, dimensions: Vector2) -> StaticBody2D:
	field.add_block(at, dimensions)
	return field.blocks.back()

func reset(at: Vector2, slots := 1) -> void:
	hero.position = at
	hero.dash_capacity = slots
	hero.restore_dash_stamina(0.0, [])
	hero.dash_time_since_use = INF
	hero.dodge = 0.0
	hero.direction = Vector2.RIGHT
	field.update_camera(0.0)
	if is_instance_valid(field.hd_view):
		field.hd_view.world_view.update_view(0.0)

func run() -> void:
	field = (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	field.field_seed = 77
	root.add_child(field)
	current_scene = field
	hero = field.player
	hud = field.get_node("Interface/DashStamina")
	field.set_physics_process(false)
	hero.set_physics_process(false)
	hud.set_process(false)
	hero.locked = false
	var origin: Vector2 = hero.position
	reset(origin)
	hud._process(0.6)
	check(hero.dash_capacity == 1 and hero.has_dash_charge() and not hud.visible, "full stamina starts hidden, with one available charge")
	var length: float = hero.DODGE_SPEED * hero.DODGE_DURATION
	var wall := block(origin + Vector2(41, 0), Vector2(12, 120))
	await physics_frame
	await physics_frame
	check(hero.test_move(hero.global_transform, Vector2(length, 0)), "wall genuinely blocks ordinary motion")
	await press_space()
	hud._process(0.016)
	check(hero.dodge > 0.0 and hero.last_dash_slot == 0 and not hero.has_dash_charge() and hero._phase_endpoint.is_finite(),
		"real Space spends one charge and enables a phase only for a clear destination")
	check(hud.visible and hud._opacity > 0.0 and hud._opacity < 1.0 and is_equal_approx(hud._fills[0], 1.0),
		"first fade-in frame starts with a filled cell, not a disappearing slot")
	var arc_mid: Vector2 = hud._arc_point(0.0)
	var arc_top: Vector2 = hud._arc_point(-hud.ARC_HALF_SWEEP)
	var arc_bottom: Vector2 = hud._arc_point(hud.ARC_HALF_SWEEP)
	var foot: Vector2 = field.project_dash_stamina_anchor()
	check(arc_mid.x > foot.x + 35.0 and arc_mid.y < foot.y - 25.0
		and arc_mid.x > arc_top.x and arc_mid.x > arc_bottom.x
		and arc_top.y < arc_mid.y and arc_bottom.y > arc_mid.y,
		"stamina uses a gently outward-bowed arc beside the projected torso")
	hud._process(0.075)
	check(hud._fills[0] > 0.05 and hud._fills[0] < 0.95, "spending animates a fast, continuously shrinking fill")
	hud._process(0.075)
	check(hud._fills[0] <= 0.001 and hud.visible, "the drained cell remains visible as a track")
	till_still()
	check(hero.position.is_equal_approx(origin + Vector2(length, 0)) and hero.collision_mask == 1 and hero.dodge == 0.0,
		"clear endpoint phases through the wall without changing collision layers")
	check(hud._fills[0] > 0.0 and hud._fills[0] < 1.0, "the drained fill returns smoothly")
	var serial: int = hero.dash_use_id
	await press_space()
	check(hero.dash_use_id == serial, "attempting a dash at zero does not restart the visibility timer")
	await physics_frame
	hero._physics_process(0.61)
	hud._process(0.61)
	check(hero.has_dash_charge() and is_equal_approx(hud._fills[0], 1.0) and hud.visible, "default one cell refills at the existing cooldown and stays shown")
	hero.dash_time_since_use = 2.98
	hud._process(0.08)
	check(is_equal_approx(hud._opacity, 1.0), "full bar does not fade before three seconds since last successful dash")
	hero.dash_time_since_use = 3.0
	hud._process(0.1)
	check(hud.visible and hud._opacity > 0.0 and hud._opacity < 1.0, "full and idle beyond three seconds fades rather than jumps")
	hud._process(0.2)
	check(not hud.visible, "fade-out ends with no stamina UI")
	# Same obstacle + an endpoint only 9 pixels from a wall: center alone fits, feet do not.
	reset(origin)
	var endpoint_wall := block(origin + Vector2(length + 12, 0), Vector2(6, 120))
	await physics_frame
	await physics_frame
	await press_space()
	check(hero.dodge > 0.0 and not hero._phase_endpoint.is_finite(), "a landing too close to a solid is rejected using the actual feet")
	till_still()
	check(hero.position.x < origin.x + 23.0, "blocked destination keeps the dash on the original side of the first obstacle")
	check(hero.collision_mask == 1, "collision is intact after the fallback")
	endpoint_wall.queue_free()
	wall.queue_free()
	await process_frame
	await physics_frame
	reset(origin, 3)
	hud._process(0.3)
	check(hud._fills == PackedFloat32Array([1.0, 1.0, 1.0]), "UI expands from a single cell to three automatically")
	var top_slot: Vector2 = hud._cell_angles(2, 3)
	var middle_slot: Vector2 = hud._cell_angles(1, 3)
	var bottom_slot: Vector2 = hud._cell_angles(0, 3)
	check(top_slot.y < middle_slot.x and middle_slot.y < bottom_slot.x
		and top_slot.x >= -hud.ARC_HALF_SWEEP and bottom_slot.y <= hud.ARC_HALF_SWEEP + 0.00001,
		"multiple charges remain distinct, consume top-first, and fit the same arc")
	for i in 3:
		await press_space()
		check(hero.last_dash_slot == 2 - i, "consecutive valid dashes consume different available slots")
		till_still()
	check(not hero.has_dash_charge() and hero.dash_recharge_slots().size() == 3, "three slots deplete before first refill")
	hero._advance_dash_stamina(0.4)
	hud._process(0.17)
	check(hero.has_dash_charge() and hero.dash_recharge_slots().size() == 2 and hero.dash_slot_fill(2) == 1.0,
		"first exhausted slot recovers without jumping to a different slot")
	hero.dash_time_since_use = 4.0
	hud._process(0.26)
	check(hud.visible, "bar cannot fade while any slot is still recharging")
	var cooldown: float = hero.cooldown
	var slots: Array = hero.dash_recharge_slots()
	hero.restore_dash_stamina(0.0, [])
	hero.restore_dash_stamina(cooldown, slots)
	check(hero.dash_recharge_slots() == slots and is_equal_approx(hero.cooldown, cooldown), "handoff preserves partial multi-slot refill")
	check(not field._valid_dodge_destination(origin, origin + Vector2(9000, 0)), "an unloaded chunk is not a safe landing")
	field.queue_free()
	await process_frame
	print("DASH_STAMINA_SMOKE checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)

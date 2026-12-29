extends SceneTree

const METERS := preload("res://ui/story_ui/actor_meter_ink.gd")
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

func press_space(hold := false) -> void:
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
	if not hold:
		release_space()

func release_space() -> void:
	var release := InputEventKey.new()
	release.keycode = KEY_SPACE
	release.physical_keycode = KEY_SPACE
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
	hero.dodge = 0.0
	hero.direction = Vector2.RIGHT
	field.update_camera(0.0)
	if is_instance_valid(field.hd_view):
		field.hd_view.world_view.update_view(0.0)

func check_village() -> void:
	field = (load("res://scenes/levels/village_greyford.tscn") as PackedScene).instantiate()
	field.save_path = "user://qa_village_dash_%d.cfg" % Time.get_ticks_usec()
	root.add_child(field)
	current_scene = field
	hero = field.player
	field.set_physics_process(false)
	hero.set_physics_process(false)
	check(not field.has_node("Interface/DashStamina"), "no village stamina widget on entry")
	var landings: Array[Vector2] = []
	hero.dodge_finished.connect(func(at: Vector2, _heading: Vector2): landings.append(at))
	var ticks := ceili(hero.DODGE_DURATION / DT)
	var frames: Array[int] = []
	await press_space()
	for tick in ticks:
		if tick == 3:
			await press_space()
		elif tick > 0:
			await physics_frame
			hero._physics_process(DT)
		var frame := roundi(hero.art.region_rect.position.x / hero.FRAME_WIDTH)
		if frames.is_empty() or frames.back() != frame:
			frames.append(frame)
		check(hero.dash_use_id == 1 and hero.dodge > 0.0 and landings.is_empty(), "no interruption on tick %d" % tick)
	check(frames == [0, 1, 2, 3, 4, 5], "all six village frames play in order")
	check(hero.cooldown == 0.0 and hero.dash_recharge_slots().is_empty(), "no charge spent")
	await press_space(true)
	check(landings.size() == 1 and hero.dash_use_id == 2 and hero.art.region_rect.position.x == 0.0,
		"fresh press on the landing tick immediately starts frame zero")
	for tick in ticks + 2:
		await physics_frame
		hero._physics_process(DT)
	release_space()
	check(landings.size() == 2 and hero.dodge == 0.0 and hero.dash_use_id == 2, "holding does not repeat")
	hero.locked = true
	await press_space()
	check(hero.dash_use_id == 2, "village dialogue lock still blocks movement")
	check(not field.has_node("Interface/DashStamina"), "no stamina widget after consecutive dodges")
	field.queue_free()
	await process_frame

func run() -> void:
	await check_village()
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
	check(hero.dash_capacity == 1 and hero.has_dash_charge() and hud.visible and hud._fills[0]==1.0, "full stamina is visible on entry")
	var length: float = hero.DODGE_SPEED * hero.DODGE_DURATION
	var wall := block(origin + Vector2(41, 0), Vector2(12, 120))
	await physics_frame
	await physics_frame
	check(hero.test_move(hero.global_transform, Vector2(length, 0)), "wall genuinely blocks ordinary motion")
	await press_space()
	hud._process(0.016)
	check(hero.dodge > 0.0 and hero.last_dash_slot == 0 and not hero.has_dash_charge() and hero._phase_endpoint.is_finite(),
		"real Space spends one charge and enables a phase only for a clear destination")
	check(hud.visible and is_equal_approx(hud._fills[0],hero.dash_slot_fill(0)),
		"spending removes the ready signal in the very same frame")
	var bar: ProgressBar = field.get_node("Interface/CombatHUD/Foot")
	var slot := METERS.dash_slot(hud._at,0,1)
	check(slot.get_center().x == bar.get_rect().get_center().x and slot.position.y>bar.get_rect().end.y,
		"stamina is under the projected life gauge")
	hud._process(0.15)
	check(hud._fills[0] <= 0.001 and hud.visible, "UI time alone cannot refill the charge")
	till_still()
	check(hero.position.is_equal_approx(origin + Vector2(length, 0)) and hero.collision_mask == 1 and hero.dodge == 0.0,
		"clear endpoint phases through the wall without changing collision layers")
	check(hud._fills[0] > 0.0 and hud._fills[0] < 1.0, "the drained fill returns smoothly")
	var serial: int = hero.dash_use_id
	await press_space()
	check(hero.dash_use_id == serial, "a depleted charge cannot start another dash")
	await physics_frame
	hero._physics_process(0.61)
	hud._process(0.61)
	check(hero.has_dash_charge() and is_equal_approx(hud._fills[0], 1.0) and hud.visible, "default one cell refills at the existing cooldown and stays shown")
	check(hud._flash[0] > 0.0, "the recovered cell gives one ready flash")
	hud._process(0.27)
	check(hud.visible and is_zero_approx(hud._flash[0]), "the shimmer fades but battle stamina stays visible")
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
	for capacity in range(1,9):
		var first := METERS.dash_slot(hud._at,0,capacity)
		var last := METERS.dash_slot(hud._at,capacity-1,capacity)
		check(first.merge(last).size.x<=METERS.WIDTH and first.merge(last).get_center().x==hud._at.x, "centered strip for %d charges"%capacity)
		for i in range(1,capacity):
			var left := METERS.dash_slot(hud._at,i-1,capacity)
			var right := METERS.dash_slot(hud._at,i,capacity)
			check(left.end.x<right.position.x and right.size.x>=6.0,"visible gaps for %d charges"%capacity)
	for i in 3:
		await press_space()
		check(hero.last_dash_slot == 2 - i, "consecutive valid dashes consume different available slots")
		till_still()
	check(not hero.has_dash_charge() and hero.dash_recharge_slots().size() == 3, "three slots deplete before first refill")
	hero._advance_dash_stamina(0.4)
	hud._process(0.17)
	check(hero.has_dash_charge() and hero.dash_recharge_slots().size() == 2 and hero.dash_slot_fill(2) == 1.0,
		"first exhausted slot recovers without jumping to a different slot")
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

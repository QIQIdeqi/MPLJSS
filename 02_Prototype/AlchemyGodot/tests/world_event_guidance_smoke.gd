extends SceneTree
## Offers must stay readable before discovery without widening the F range.
const CATALOG := preload("res://levels/catalog.tres")
const FIXTURE := preload("res://tests/event_gate_fixture.gd")
const PLACEMENT := preload("res://scripts/world_events/placement.gd")
const GUIDE := preload("res://ui/story_ui/combat_target_guide.gd")
const DISPLAY := preload("res://scripts/world_events/presentation.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("WORLD_EVENT_GUIDANCE: " + message)

func _click(at: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.global_position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var entry := CATALOG.find_level(&"greyford_01")
	var field: Node2D = load(entry.scene_path).instantiate()
	field.field_seed = 77
	root.add_child(field)
	current_scene = field
	await process_frame
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	var hud: Control = field.get_node("Interface/CombatHUD")
	var event = field.world_events
	var display: Node2D = event.view
	var player: Vector2 = field.player.position
	var minimap: Control = hud.minimap
	var ink: Control = hud.minimap_event_ink
	hud.map_bounds = Rect2(player - Vector2(640, 360), Vector2(1280, 720))
	check(hud.world_event_minimap_marker().is_empty(), "no phantom minimap marker before an offer")
	check(ink.get_index() > hud.get_node("Right/MapFrame").get_index() and ink.get_rect() == minimap.get_rect(), "marker is drawn on a dedicated layer above the frame at the map coordinates")
	event.offer(player + Vector2(430, -30))
	check(not event.discovered and display.can_paint(), "undiscovered offered event paints beyond old 410 px limit")
	check(not hud.has_node("Right/MapEventStatus"), "minimap has no extra event text below it")
	check(is_zero_approx(hud.get_node("Right/ControlsLegend").position.y), "event leaves help keys in their original position")
	check(event.offer_caption() == "开启事件", "undiscovered offer does not reveal its type")
	var screen := Rect2(0, 0, 1280, 720)
	var near: Dictionary = display.offer_navigation(screen, Vector2(465, 385), event.offer_caption())
	check(not near.pinned and near.point == Vector2(465, 355), "visible event stays over the actual ground anchor")
	var far: Dictionary = display.offer_navigation(screen, Vector2(2200, -500), event.offer_caption())
	check(far.pinned and screen.has_point(far.point) and far.heading.x > 0 and far.heading.y < 0,
		"offscreen offer pins inside the viewport with northeast heading")
	display._process(0.0)
	check(display.guide.orbit.visible and not display.guide.button.visible, "distant event uses its arrow but cannot advertise F")
	var safe := GUIDE.safe_rect(screen)
	var separated := GUIDE.separate_pin(far.point, far.point, safe, 114.0)
	check(separated.distance_to(far.point) >= 113.0 and safe.grow(1).has_point(separated),
		"same-bearing event and door have separate badges on the same edge")
	var map: Dictionary = hud.world_event_minimap_marker()
	check(not map.is_empty() and not map.pinned and map.point.is_equal_approx(hud.map_point(event.center)),
		"map shows the true location inside its crop")
	check(not event.interact() and event.state == event.State.OFFERED, "F at long range does not start the event")
	event.offer(player + Vector2(820, -570))
	map = hud.world_event_minimap_marker()
	var origin: Vector2 = hud.map_point(player)
	var pin: Vector2 = map.point
	var bearing: Vector2 = hud.map_point(event.center) - origin
	check(map.pinned and Rect2(Vector2.ZERO, minimap.size).has_point(pin) and (pin - origin).normalized().dot(bearing.normalized()) > 0.999,
		"off-map indicator remains in frame and preserves the bearing")
	check(DISPLAY.pin_position(Vector2(-10, -10), Vector2(20, 20), Rect2(10, 10, 20, 20)).is_equal_approx(Vector2(10, 10)),
		"corner clipping keeps diagonal targets on the ray")
	for offset: Vector2 in [Vector2(1100, 900), Vector2(-1100, -900), Vector2(1100, -900), Vector2(-1100, 900)]:
		event.offer(player + offset)
		map = hud.world_event_minimap_marker()
		var arrow_safe := Rect2(Vector2.ONE, minimap.size - Vector2.ONE * 2.0)
		check(map.pinned and arrow_safe.has_point(map.point.round() + map.heading * 22.5),
			"arrow tip and stroke are not clipped for diagonal offset %s" % offset)
	event.offer(player + Vector2(630, 340))
	map = hud.world_event_minimap_marker()
	check(not map.pinned and map.displaced and map.target.is_equal_approx(hud.map_point(event.center)), "in-map corner uses a tether, not a false out-of-map arrow")
	event.offer(player)
	map = hud.world_event_minimap_marker()
	check(not map.pinned and map.displaced and map.target.is_equal_approx(origin) and map.point.distance_to(origin) >= 19.0, "event at the player still shows a distinct badge and exact position")
	var center := FIXTURE.clear_center(field, Vector2i(0, 0), PLACEMENT.INTERACT_ARENA)
	if not center.is_finite():
		center = FIXTURE.clear_center(field, Vector2i(1, 0), PLACEMENT.INTERACT_ARENA)
	check(center.is_finite(), "a valid spaced encounter fits the actual streamed map")
	if not center.is_finite():
		quit(1)
		return
	field.player.position = center
	field.update_camera(0.0)
	if is_instance_valid(field.hd_view):
		field.hd_view.world_view.update_view(0.0)
	event.offer(center)
	event.kind = event.C.Kind.INTERACT
	display._process(0.0)
	check(event.offer_caption() == "开启事件" and display.guide.button.visible and display.guide.button.action_text == "开启事件",
		"entering use radius exposes the same shared actionable F button")
	check(not display.guide.orbit.visible, "only the pointer hides when event is in the central half")
	_click(display.guide.button.get_global_rect().get_center())
	check(event.state == event.State.ACTIVE and event.interaction.is_empty(), "real shared button click opens the event immediately")
	event.targets.assign([center + Vector2(63, -7), center + Vector2(90, 120), center + Vector2(-120, 0)])
	event.done.assign([false, false, false])
	display._process(0.0)
	check(display.guide.button.action_text == "激活" and display.guide.button.visible,
		"near mechanism uses shared button and the current interaction point")
	check(event.interact() and not event.interaction.is_empty(), "F on the same mechanism still starts its own channel")
	var bar: Control = field.world_events.channel
	bar._process(0.0)
	check(bar.visible and bar._last_fraction == 0.0 and event.offer_caption().is_empty(),
		"HUD shows the fixed channel and removes the redundant F copy")
	event.tick(1.0)
	var before_hp: float = field.hp
	check(field.hurt(9.0, Vector2.LEFT) and field.hp < before_hp, "fixture applies actual combat damage")
	field.player.forced_motion = true
	field.player.position -= Vector2(150, 0)
	event.tick(1.0)
	check(event.interaction.elapsed == 2.0 and event.state == event.State.ACTIVE, "taking damage and knockback does not interrupt")
	check(event.interact() and event.interaction.elapsed == 2.0, "repeat F cannot reset the progress")
	field.player.forced_motion = false
	field.player.knockback_time = 0.0
	event.tick(1.0)
	bar._process(0.0)
	check(event.state == event.State.ACTIVE and event.interaction.is_empty() and event.done[0] and not bar.visible, "mechanism completes at three seconds and the bar clears")
	check(not hud.world_event_minimap_marker().is_empty(), "active event stays on the minimap")
	paused = true
	check(not display.can_paint(), "paused combat does not paint world offer hints over the modal")
	paused = false
	event.finish(false, "验证")
	check(hud.world_event_minimap_marker().is_empty(), "completed or failed events remove stale markers")
	field.player.position = center
	event.offer(center)
	event.kind = event.C.Kind.INTERACT
	event.interact()
	event.targets.assign([center])
	event.done.assign([false])
	event.interact()
	field.player.ordinary_motion = true
	event.tick(0.1)
	field.player.ordinary_motion = false
	check(event.state == event.State.ACTIVE and event.interaction.is_empty() and not event.done[0], "voluntary movement cancels without committing activation")
	event.offer(player)
	event.coord = Vector2i(5000, 5000)
	event.tick(0.0)
	check(event.state == event.State.NONE and hud.world_event_minimap_marker().is_empty(), "retired or unloaded offer removes both markers")
	field.queue_free()
	await process_frame
	print("WORLD_EVENT_GUIDANCE checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

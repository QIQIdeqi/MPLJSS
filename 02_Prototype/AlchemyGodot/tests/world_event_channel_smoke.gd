extends SceneTree
## Real battle scene and event runtime. Moving the camera must never move the selected world object.
const LEGACY := preload("res://tests/legacy_battle_fixture.gd")
const FIXTURE := preload("res://tests/event_gate_fixture.gd")
const PLACEMENT := preload("res://scripts/world_events/placement.gd")
const CHANNEL := preload("res://ui/story_ui/event_channel_hud.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("WORLD_EVENT_CHANNEL: " + detail)

func tap_event_key() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_F
	key.keycode = KEY_F
	key.pressed = true
	Input.parse_input_event(key)
	await process_frame
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	await process_frame

func pan_camera(field: Node2D, pixels: float) -> void:
	# Test the same projector as presentation.project(). The HD camera is
	# independent of the physics canvas, even for legacy saves.
	if is_instance_valid(field.hd_view):
		var world = field.hd_view.world_view
		world.camera.translate_object_local(Vector3.RIGHT * pixels * world.UNITS_PER_PIXEL)
	else:
		field.camera.position.x += pixels
		field.camera.force_update_scroll()

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	root.size = Vector2i(1280, 720)
	var field := LEGACY.make_legacy()
	field.field_seed = 77
	root.add_child(field)
	current_scene = field
	await process_frame
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	var event = field.world_events
	var display: Node2D = event.view
	var bar: Control = event.channel
	var home := Vector2.INF
	for chunk in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]:
		var candidate := FIXTURE.clear_center(field, chunk, PLACEMENT.INTERACT_ARENA)
		if candidate.is_finite() and not PLACEMENT.plan_sites(field, candidate, event.C.Kind.ALTARS).is_empty():
			home = candidate
			break
	expect(home.is_finite(), "fixture finds an actual multi-site location for both mechanisms and altars")
	if not home.is_finite():
		quit(1)
		return
	var offer := home
	field.player.position = home
	field.update_camera(0.0)
	event.offer(offer)
	event.kind = event.C.Kind.INTERACT
	expect(event.offer_caption() == "开启事件", "unopened event shows its generic prompt")
	await tap_event_key()
	bar._process(0.0)
	expect(event.state == event.State.ACTIVE and event.interaction.is_empty() and not bar.visible and event.offer_caption().is_empty(),
		"actual F opens the event immediately without a bar")
	event.targets.assign([offer, home + Vector2(150, 0), home + Vector2(-110, -10)])
	event.done.assign([false, false, false])
	await tap_event_key()
	bar._process(0.0)
	expect(event.interaction_point() == offer and bar.visible and not display.show_interaction_prompt(),
		"actual F on the mechanism chooses its world point and suppresses the duplicate prompt")
	expect(bar.target_marker == display.channel_marker(offer) and bar.channel_rect == CHANNEL.fixed_above(bar.target_marker), "bar is centered right above the projected target")
	expect(bar._last_fraction == 0.0 and bar._time_left == 3.0 and event.INTERACTION_SECONDS == 3.0, "timer starts at three seconds")
	var overlay := bar.get_parent() as CanvasLayer
	expect(overlay == field.get_node("Interface") and overlay.layer>0 and bar.z_index==CHANNEL.WORLD_UI_Z and bar.z_index<0 and display.world_ink != bar,
		"the anchored bar is on Interface above terrain and below HUD and modals")
	var anchor := Vector2(1030, 250)
	var fixed: Rect2 = CHANNEL.fixed_above(anchor)
	expect(fixed.has_area() and fixed.get_center().x == anchor.x and fixed.end.y == anchor.y - CHANNEL.TARGET_GAP,
		"interaction bar is always centered above the anchor, never shifted around other UI")
	paused = true
	bar._process(0.0)
	expect(bar.visible and is_zero_approx(bar._last_fraction), "pause preserves the active anchored bar at the current progress")
	paused = false
	event.tick(1.0)
	var hp: float = field.hp
	expect(field.hurt(8.0, Vector2.RIGHT) and field.hp < hp, "actual damage is applied while reading")
	# A one-frame stale movement sample must not cancel an active hit push.
	field.player.ordinary_motion = true
	field.player.position += Vector2(130, 0)
	var original_marker: Vector2 = bar.target_marker
	pan_camera(field, 130.0)
	event.tick(1.0)
	bar._process(0.0)
	expect(event.interaction_point() == offer and absf(bar._last_fraction - 2.0 / 3.0) < 0.01 and bar._time_left == 1.0, "damage and knockback do not cancel or change the selected object")
	expect(bar.visible and bar.target_marker == display.channel_marker(offer), "moving camera reprojects the original object while the bar remains attached")
	expect(bar.target_marker.x < original_marker.x - 10.0, "the active camera moves the projected interaction to the left")
	pan_camera(field, 2400.0)
	bar._process(0.0)
	expect(bar.visible and not bar.channel_rect.intersects(root.get_visible_rect()) and event.interaction_point() == offer,
		"offscreen movement clips the fixed bar naturally; it does not turn off, reset or leave a screen pin")
	pan_camera(field, -2530.0)
	bar._process(0.0)
	expect(bar.visible and bar.target_marker.distance_to(original_marker) < 1.0 and bar._time_left == 1.0,
		"panning back restores the same marker at the same progress")
	field.player.forced_motion = false
	field.player.knockback_time = 0.0
	field.player.position = home
	field.player.ordinary_motion = true
	event.tick(0.05)
	field.player.ordinary_motion = false
	bar._process(0.0)
	expect(not bar.visible and event.interaction_point() == Vector2.INF and event.state == event.State.ACTIVE and display.show_interaction_prompt() and not event.done[0], "voluntary movement cancels, restores prompt, and leaves mechanism available")

	for kind in [event.C.Kind.INTERACT, event.C.Kind.ALTARS]:
		event.offer(home)
		event.kind = kind
		event.start()
		var target: Vector2 = home + Vector2(-52, 29)
		event.targets.assign([home + Vector2(138, 0), target])
		event.done.assign([false, false])
		expect(display.show_interaction_prompt() and event.interact(), "mechanism or altar begins reading using the nearest interactable")
		bar._process(0.0)
		expect(event.interaction_point() == target and bar.visible and bar.target_marker == display.channel_marker(target) and not display.show_interaction_prompt(),
			"mechanism/altar does not use the event center or keep its duplicate F")
		event.tick(2.99)
		expect(not event.done[1] and event.interaction_point() == target, "channel does not complete before three seconds")
		event.tick(0.01)
		bar._process(0.0)
		expect(event.done == [false, true] and not bar.visible, "only the selected mechanism/altar completes, and its bar hides")

	event.offer(home)
	event.kind = event.C.Kind.RECOVER
	event.start()
	var token := home + Vector2(28, 21)
	var other := home + Vector2(121, -24)
	event.tokens.assign([home - Vector2(130, 10), token, other])
	field.player.ordinary_motion = true
	expect(event.interact() and event.interaction_point() == token, "recovery starts at exactly the selected pickup")
	event.tick(1.0/60)
	expect(not event.interaction.is_empty() and event.interaction.elapsed==0.0,"same-frame release keeps pickup, no free progress")
	event.tick(1.0/60)
	expect(event.interaction.is_empty(),"a second moving frame must still cancel")
	field.player.ordinary_motion = true
	expect(event.interact(),"F retry after key-up")
	event.tick(1.0/60)
	field.player.ordinary_motion = false
	event.tick(.08)
	expect(event.interaction_point()==token and is_equal_approx(event.interaction.elapsed,.08),"without pressing F again, reading begins at rest")
	bar._process(0.0)
	expect(bar.visible and bar.target_marker == display.channel_marker(token), "recovery bar is on its own object")
	event.tokens.remove_at(0)
	event.tick(event.INTERACTION_SECONDS + 0.01)
	expect(event.tokens == [other], "a changed token index cannot redirect completion to a different object")
	field.player.position = other
	expect(event.interact(), "remaining pickup can start its own channel")
	event.tokens.clear()
	bar._process(0.0)
	event.tick(0.1)
	expect(not bar.visible and event.interaction.is_empty(), "removed pickup clears all presentation and does not complete on the remaining index")
	current_scene = null
	field.queue_free()
	await process_frame
	print("WORLD_EVENT_CHANNEL checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))

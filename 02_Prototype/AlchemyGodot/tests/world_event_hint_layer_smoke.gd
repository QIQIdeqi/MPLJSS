extends SceneTree
## Headless covers production layer routing. A real display also checks pixels
## in the actual Greyford scene with tall, dense generated grass under the UI.
const FIXTURE := preload("res://tests/event_gate_fixture.gd")
const GRASS := preload("res://scripts/interactive_grass_field.gd")
const PLACEMENT := preload("res://scripts/world_events/placement.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("EVENT_HINT_LAYER: " + detail)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var rendered := DisplayServer.get_name() != "headless"
	var field := (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	field.field_seed = 77
	root.add_child(field)
	current_scene = field
	await process_frame
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	if not is_instance_valid(field.hd_view):
		field.hd_view = field.HD_BATTLE.new()
		field.add_child(field.hd_view)
		field.hd_view.attach(field)
	var world = field.hd_view.world_view
	var event = field.world_events
	var display = event.view
	var interface := field.get_node("Interface") as CanvasLayer
	expect(display.hint_ink.get_parent() == display and display.get_parent() == interface,
		"all floating event hints use the root Interface canvas outside the 3D viewport")
	expect(display.hint_ink.z_index < display.guide.z_index,
		"the F action and edge guide have priority over floating markers")
	var channel_layer := event.channel.get_parent() as CanvasLayer
	var combat_hud := interface.get_node("CombatHUD") as Control
	var alchemy := field.skill_alchemy_panel as Control
	expect(channel_layer == interface and interface.layer > 0,
		"channel progress uses the interface canvas above the scene")
	expect(event.channel.z_index < combat_hud.z_index and event.channel.z_index < alchemy.z_index,
		"channel draws below both the fixed HUD and the modal panel")
	var center := FIXTURE.clear_center(field, Vector2i.ZERO, PLACEMENT.INTERACT_ARENA)
	expect(center.is_finite(), "fixture has a valid world encounter near grass")
	if not center.is_finite():
		quit(1)
		return
	field.player.position = center + Vector2(-140.0, 25.0)
	field.update_camera(0.0)
	world.preview_environment_paused = true
	world.update_view(0.0)
	event.offer(center)
	event.kind = event.C.Kind.INTERACT
	display._process(0.0)
	var anchor: Vector2 = display._offer_badge()
	expect(anchor.is_finite() and not display.guide.button.visible, "far, local offer shows a projection badge without permitting F")
	expect(display.world_ink.get_parent() == field.hd_view.event_ground_capture
		and display.hint_ink.get_viewport() == root,
		"ground capture cannot collect the floating hint canvas")
	if rendered:
		await _frames()
	else:
		display._draw_world()
	var mesh := world.event_ring_geometry as MeshInstance3D
	expect(is_instance_valid(mesh) and mesh.visible and world.event_ring_material.depth_test == BaseMaterial3D.DEPTH_TEST_DEFAULT
		and world.event_ring_material.render_priority < world.ground_effect_overlay.mesh.material.render_priority,
		"the real XZ range remains depth-tested and below regular combat effects")
	if rendered:
		var without_grass := await _capture()
		var patch := GRASS.new()
		world.add_child(patch)
		var source: Vector3 = world.world_at(center)
		var bounds := Rect2(Vector2(source.x, source.z) - Vector2.ONE * 6.0, Vector2.ONE * 12.0)
		patch.configure(bounds, func(_at: Vector2) -> float: return 0.0, 1559, 32.0, 0.32)
		for i in 30:
			patch.update_actor(source, 0.0, 0.0, 0.0)
		var offer_over_grass := await _capture()
		var title_box := Rect2i(Vector2i((anchor - Vector2(42, 40)).round()), Vector2i(84, 24))
		var marker_box := Rect2i(Vector2i((anchor - Vector2(14, 14)).round()), Vector2i(28, 28))
		var title_px := _ink_count(offer_over_grass, title_box, display.GOLD)
		var marker_px := _ink_count(offer_over_grass, marker_box, display.GOLD)
		var grass_delta := _delta_count(without_grass, offer_over_grass, title_box.merge(marker_box))
		expect(grass_delta >= 60, "a thick, actually rendered meadow changes the projected text background")
		expect(title_px >= 30 and title_px >= _ink_count(without_grass, title_box, display.GOLD) * 0.82,
			"gold strokes in the offer title remain readable inside dense grass")
		expect(marker_px >= 35 and marker_px >= _ink_count(without_grass, marker_box, display.GOLD) * 0.82,
			"solid diamond outline survives the actual grass render")
		print("EVENT_HINT_LAYER offer title=%d diamond=%d grass_delta=%d" % [title_px, marker_px, grass_delta])
		_save("1-offer-dense-grass.png", offer_over_grass)

	field.player.position = center
	field.update_camera(0.0)
	world.update_view(0.0)
	display._process(0.0)
	expect(display.guide.button.visible and display.guide.button.action_text == "开启事件",
		"entering interaction range shows the existing contextual button")
	if rendered:
		_save("2-offer-F-dense-grass.png", await _capture())
	expect(event.interact() and event.state == event.State.ACTIVE, "interacting with the event itself is still instant")
	event.targets.assign([center + Vector2(58, 6), center + Vector2(150, -45), center + Vector2(-120, -30)])
	event.done.assign([false, false, false])
	display._process(0.0)
	if rendered:
		_save("3-targets-F-dense-grass.png", await _capture())
	expect(display.guide.button.visible and event.interact(), "numbered objective still exposes its genuine F action")
	display._process(0.0)
	event.channel._process(0.0)
	expect(not display.guide.button.visible and event.channel.visible
		and event.channel.target_marker == display.channel_marker(event.targets[0]) and event.channel.channel_rect.has_area(),
		"channel remains over the selected world marker with no duplicate F text")
	if rendered:
		var activated := await _capture()
		var target_box := Rect2i(Vector2i((event.channel.target_marker - Vector2(14, 14)).round()), Vector2i(28, 28))
		var channel_px := _ink_count(activated, Rect2i(event.channel.channel_rect), event.channel.PAPER)
		expect(_ink_count(activated, target_box, display.GOLD) >= 35 and channel_px >= 8,
			"both target number and seconds visibly render over the meadow")
		_save("4-target-channel-dense-grass.png", activated)
	event.interaction.elapsed = 1.0
	event.channel._process(0.0)
	var anchored_bar: Rect2 = event.channel.channel_rect
	field.skill_points = 1
	expect(field.toggle_skill_alchemy() and paused and alchemy.visible,
		"the real Q modal opens while the interaction is underway")
	event.channel._process(0.0)
	expect(event.channel.visible and event.channel.channel_rect == anchored_bar
		and is_equal_approx(event.channel._time_left,2.0) and event.channel.z_index < alchemy.z_index,
		"Q covers the anchored bar without clearing or resetting it")
	alchemy.close_immediately()
	await process_frame
	event.channel._process(0.0)
	expect(not paused and not alchemy.visible and event.channel.visible
		and event.channel.channel_rect == anchored_bar and is_equal_approx(event.channel._time_left,2.0),
		"closing Q brings back the same anchored progress")
	event.finish(false, "验证")
	display._process(0.0)
	event.channel._process(0.0)
	expect(not display.guide.button.visible and not event.channel.visible and not world.event_ground_active,
		"finishing removes actionable UI and the depth-tested range")
	field.queue_free()
	await process_frame
	print("EVENT_HINT_LAYER %d/%d checks pass (renderer=%s)" % [checks - failures, checks, DisplayServer.get_name()])
	quit(int(failures > 0))

func _frames() -> void:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw

func _capture() -> Image:
	await _frames()
	return root.get_texture().get_image()

func _ink_count(image: Image, bounds: Rect2i, color: Color) -> int:
	var hit := 0
	var area := bounds.intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var sample := image.get_pixel(x, y)
			if absf(sample.r - color.r) + absf(sample.g - color.g) + absf(sample.b - color.b) < 0.145:
				hit += 1
	return hit

func _delta_count(before: Image, after: Image, bounds: Rect2i) -> int:
	var hit := 0
	var area := bounds.intersection(Rect2i(Vector2i.ZERO, before.get_size()))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var a := before.get_pixel(x, y)
			var b := after.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.09:
				hit += 1
	return hit

func _save(name: String, image: Image) -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-dir="):
			image.save_png(argument.trim_prefix("--capture-dir=").path_join(name))

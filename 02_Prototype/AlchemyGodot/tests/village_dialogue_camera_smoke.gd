extends SceneTree
## Actual F-driven V01/V02 AVG, isolated progress. An optional directory after
## --migration-test saves matched pre-dialogue, dialogue, and return frames.
var checks := 0
var failures := 0
var field: Node2D
var rig: Node3D
var capture_dir := ""


func _initialize() -> void:
	run.call_deferred()


func expect(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("DIALOGUE CAMERA FAIL: " + description)
	else:
		print("DIALOGUE CAMERA PASS: ", description)


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func press(action: StringName) -> void:
	for held in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = held
		root.push_input(event)


func wheel(direction: MouseButton, steps := 1) -> void:
	for i in steps:
		var event := InputEventMouseButton.new()
		event.button_index = direction
		event.position = root.get_visible_rect().size * Vector2(0.50, 0.34)
		event.pressed = true
		event.factor = 1.0
		root.push_input(event)
		event.pressed = false
		root.push_input(event)


func shot(name: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	var world_viewport: SubViewport = rig.get_viewport()
	world_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	expect(root.get_texture().get_image().save_png(capture_dir.path_join(name + ".png")) == OK,
		"rendered capture " + name)
	world_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--migration-test"):
		quit(2)
		return
	for arg in args:
		if not arg.begins_with("--"):
			capture_dir = arg
	if not capture_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(capture_dir)
	field = load("res://scenes/levels/village_greyford.tscn").instantiate()
	root.add_child(field)
	# Keep the post-V02 camera observable without the first-time choice pausing it.
	field.save.set_value("trial", "starter", "sk_soul_needle")
	rig = field.village_view.world_view
	field.village_view.coordinates.hide()
	if not capture_dir.is_empty():
		rig.get_viewport().render_target_update_mode = SubViewport.UPDATE_DISABLED
	await frames(10)
	var door: Vector2 = field.cottage.DOOR
	field.player.position = door + Vector2.DOWN * 12.0
	await frames(7)
	field.player.position = door + Vector2.UP * 17.0
	await frames(23)
	expect(field.cottage.interior_t >= 0.99, "V01 cottage finished the normal doorway transition")
	await review_dialogue(&"V01", true)
	field.player.position = door + Vector2.UP * 18.0
	await frames(5)
	field.player.position = door + Vector2.DOWN * 24.0
	await frames(22)
	expect(field.cottage.interior_t == 0.0, "V02 uses the ordinary outdoor camera")
	var normal_distance: float = rig.camera_offset.length()
	wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await frames(33)
	expect(rig.camera_offset.length() > normal_distance + 0.10, "V02 begins from a user-selected zoom rather than the default")
	await review_dialogue(&"V02", false)
	field._show_town_reply("先整理一下药柜吧。", "", true)
	await frames(18)
	expect(field.active_dialogue != null and field.town_panel.visible and rig.dialogue_camera_amount == 0.0,
		"player monologue uses the same panel without inventing a second actor")
	press(&"ui_cancel")
	expect(field.active_dialogue == null and not field.player.locked, "monologue skip restores the world")
	var initial: Vector3 = rig.camera_offset
	wheel(MOUSE_BUTTON_WHEEL_UP)
	await frames(36)
	var closer: Vector3 = rig.camera_offset
	expect(closer.length() < initial.length() - 0.10 and closer.angle_to(initial) > 0.005,
		"ordinary village scroll changes both distance and pitch")
	wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await frames(36)
	expect(rig.camera_offset.distance_to(initial) < 0.015, "reverse scroll returns to the prior village pose")
	print("DIALOGUE CAMERA ", checks - failures, "/", checks, " pass")
	quit(1 if failures else 0)


func review_dialogue(id: StringName, skip: bool) -> void:
	var dialogue: Resource = field.town_dialogue_at(id)
	field.player.position = dialogue.location + Vector2(-37, 6)
	await frames(52)
	var baseline: Transform3D = rig.camera.transform
	var person: Sprite3D = rig.town_npc_cards[str(dialogue.npc_id)]
	var player: Sprite3D = rig.walker_card
	var middle := (player.global_position + person.global_position) * 0.5
	var distance: float = rig.camera.global_position.distance_to(middle)
	await shot("%s-before" % id)
	press(&"interact")
	expect(field.active_dialogue == dialogue and field.town_panel.visible, "%s F opens the full dialogue" % id)
	if field.active_dialogue == null:
		return
	await frames(8)
	expect(rig.dialogue_camera_amount > 0.03 and rig.dialogue_camera_amount < 0.70,
		"%s start transitions rather than jumping" % id)
	await frames(25)
	expect(is_equal_approx(rig.dialogue_camera_amount, 1.0), "%s converges on the two-shot" % id)
	expect(rig.camera.global_position.distance_to(middle) < distance * 0.84, "%s is a real dolly-in" % id)
	var screen_size: Vector2 = rig.camera.get_viewport().get_visible_rect().size
	var player_screen: Vector2 = rig.camera.unproject_position(player.global_position + Vector3.UP * 0.30) / screen_size
	var speaker_screen: Vector2 = rig.camera.unproject_position(person.global_position + Vector3.UP * 0.30) / screen_size
	expect(Rect2(0.12, 0.18, 0.76, 0.44).has_point(player_screen) and
		Rect2(0.12, 0.18, 0.76, 0.44).has_point(speaker_screen), "%s frames both above the bottom dialogue panel" % id)
	expect(absf(player_screen.x - speaker_screen.x) > 0.04, "%s silhouettes stay apart" % id)
	expect(rig.lens.dof_blur_far_enabled == (not skip), "%s keeps the appropriate indoor/outdoor lens" % id)
	await shot("%s-dialogue" % id)
	var baseline_offset: Vector3 = rig.camera_offset
	wheel(MOUSE_BUTTON_WHEEL_UP, 3)
	await frames(14)
	expect(rig.camera_offset.distance_to(baseline_offset) < 0.015,
		"%s scroll cannot change the saved world zoom behind the dialogue" % id)
	if dialogue.lines.size() > 1:
		press(&"interact")
		if field.town_page == 0:
			press(&"interact")
		await frames(3)
		expect(field.town_page == 1 and field.active_dialogue == dialogue and is_equal_approx(rig.dialogue_camera_amount, 1.0),
			"%s advancing the page does not restart the shot" % id)
		if not capture_dir.is_empty():
			await frames(26)
			field.town_panel.reveal_page()
			await shot("%s-pair" % id)
	if skip:
		var target: Vector2 = field.town_panel.skip.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.position = target
		motion.global_position = target
		root.push_input(motion, true)
		await process_frame
		for held in [true, false]:
			var mouse := InputEventMouseButton.new()
			mouse.button_index = MOUSE_BUTTON_LEFT
			mouse.position = target
			mouse.global_position = target
			mouse.pressed = held
			root.push_input(mouse, true)
			if held:
				expect(field.active_dialogue == dialogue and field.town_page == 1, "pressing Skip does not advance a line")
	else:
		for _press in dialogue.lines.size() * 2:
			if field.active_dialogue == null:
				break
			press(&"interact")
	expect(field.active_dialogue == null and not field.town_panel.visible, "%s ends via the real %s path" % [id, "skip" if skip else "completion"])
	wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await frames(8)
	expect(rig.dialogue_camera_amount < 0.98 and rig.dialogue_camera_amount > 0.16,
		"%s returns gradually after closing" % id)
	await frames(45)
	expect(rig.dialogue_camera_amount == 0.0 and rig.camera.transform.origin.distance_to(baseline.origin) < 0.05,
		"%s settles back at its original framing" % id)
	await shot("%s-return" % id)

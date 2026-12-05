extends SceneTree

var village: Node3D
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	create_timer(60.0).timeout.connect(func(): quit(1))
	village = load("res://scenes/village_v2_whitebox.tscn").instantiate()
	root.add_child(village)
	await frames(8)
	check_coordinates("spawn")
	var start: Vector3 = village.walker.global_position
	Input.action_press("move_right")
	await frames(12)
	Input.action_release("move_right")
	check(village.walker.global_position.x > start.x + 0.1, "walker moved")
	check_coordinates("moving")
	for key in [KEY_V, KEY_O, KEY_V, KEY_O]:
		var old_street: bool = village.street_mode
		var old_overlay: bool = village.reference.visible
		await press_key(key)
		check(village.street_mode != old_street if key == KEY_V else village.reference.visible != old_overlay, "toggle received")
		check_coordinates("key %s" % key)
	# A translated parent distinguishes world coordinates from local coordinates.
	village.position += Vector3(1.25, 0.5, -2.75)
	await frames(2)
	check_coordinates("translated world")
	village.position = Vector3.ZERO
	await press_key(KEY_R)
	check(village.walker.position.distance_to(village._spawn_position()) < 0.15, "R restores spawn")
	check_coordinates("reset")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(args[0]) == OK, "HUD rendered capture")
	print("COORDINATES_REVIEW failures=%d" % failures)
	quit(1 if failures else 0)


func check_coordinates(context: String) -> void:
	var label: Label = village.get_node("HUD/Coordinates")
	var p: Vector3 = village.walker.global_position
	check(label.is_visible_in_tree() and label.text == "World  X: %.2f   Z: %.2f   Y: %.2f" % [p.x, p.z, p.y], context + " " + label.text)


func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1


func frames(count: int) -> void:
	for i in range(count):
		await physics_frame
		await process_frame


func press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame
	event = InputEventKey.new()
	event.keycode = key
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await frames(2)

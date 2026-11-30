extends SceneTree

# Run with --fixed-fps 60 --script res://tests/acid_flask_ab_review.gd -- --migration-test.
# Add --frames=<absolute directory> after --migration-test to save the rendered comparison.
const STAGE := "res://scenes/skill_test_stage.tscn"
const HD_VIEW := preload("res://scripts/hd_battle_view.gd")
const STEP := 1.0 / 60.0
const ACID := "sk_corrosive_flask"

var stage
var world
var capture_dir := ""
var frame := 0
var hits: Array = []
var events: Array = []
var failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--migration-test"):
		push_error("Run the review with -- --migration-test")
		quit(1)
		return
	for arg in args:
		if arg.begins_with("--frames="):
			capture_dir = arg.trim_prefix("--frames=")
	if not capture_dir.is_empty() and (DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(capture_dir) != OK):
		push_error("Capturing requires a graphics renderer and a writable frames directory")
		quit(1)
		return
	var packed: PackedScene = load(STAGE)
	stage = packed.instantiate()
	stage.field_seed = 22147
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	if not is_instance_valid(stage.hd_view):
		stage.hd_view = HD_VIEW.new()
		stage.add_child(stage.hd_view)
		stage.hd_view.attach(stage)
	world = stage.hd_view.world_view
	world.attack_effects.child_entered_tree.connect(_observe)
	await process_frame
	var original := await _play(false, true)
	var baseline := await _play(false)
	var variant := await _play(true)
	_check(original == baseline, "Resizing PixelFX must preserve the original cast, hit timings and radius")
	_check(baseline == variant, "A and B must produce identical effect events, radius and hit feedback on the same frames")
	_check(not hits.is_empty(), "The replay must hit a practice target")
	print("ACID_AB_RESULT: %d damage numbers, %d skill events per throw" % [hits.size(), events.size()])
	await _test_split_and_exit()
	stage.queue_free()
	await process_frame
	quit(1 if failed else 0)

func _observe(node: Node) -> void:
	if node is Label3D:
		hits.append([frame, node.text, node.position])
	elif node.get_meta("skill_id", "") == ACID:
		events.append([frame, node.get_meta("event")])

func _play(use_3d: bool, original_pixelfx := false) -> Array:
	var replay := "B" if use_3d else "A"
	if original_pixelfx:
		replay = "Original"
	var button := stage.find_child("ReplayAcid" + replay, true, false) as Button
	if button == null or not button.is_visible_in_tree() or button.disabled:
		_check(false, "Missing or inaccessible replay button: " + replay)
		return []
	frame = 0
	hits.clear()
	events.clear()
	button.pressed.emit()
	var radius := 0.0
	var checked: Dictionary = {}
	var idle_frames := 0
	var light: OmniLight3D
	var previous_energy := 0.0
	var flashes: Array[int] = []
	for index in 360:
		frame = index + 1
		stage._physics_process(STEP)
		for fx in world.attack_effects.get_children():
			if fx.is_queued_for_deletion() or fx.get_meta("skill_id", "") != ACID:
				continue
			var event := str(fx.get_meta("event"))
			if checked.has(event):
				continue
			var liquid = fx.get_node_or_null("AcidLiquid3D")
			_check((liquid != null) == (use_3d and event in ["impact", "zone_start", "zone_tick"]), "Unexpected presentation for %s" % event)
			if event == "zone_start":
				radius = fx.state.radius
				_check(fx.has_node("PixelFXRangePool") == (replay == "A"), "Only the PixelFX range replay should create the ground atlas")
				if use_3d:
					_check(is_equal_approx(liquid.radius, radius * world.UNITS_PER_PIXEL), "3D pool must use the gameplay radius")
					light = liquid.get_node_or_null("AcidSpillLight") as OmniLight3D
					_check(is_instance_valid(light), "3D pool must light its surroundings")
			checked[event] = true
		if capture_dir.is_empty():
			await process_frame
		else:
			await RenderingServer.frame_post_draw
			if index % 4 == 0:
				_capture(replay, index)
		if is_instance_valid(light):
			if light.light_energy > previous_energy + 0.30:
				flashes.append(frame)
			previous_energy = light.light_energy
		if stage.acid_comparison.active.is_empty():
			idle_frames += 1
			if idle_frames > 38:
				break
	for event in ["flight", "impact", "zone_start", "zone_tick"]:
		_check(checked.has(event), "Missing acid event: " + event)
	if use_3d:
		var reactions := events.filter(func(e: Array) -> bool: return e[1] in ["impact", "zone_tick"])
		_check(flashes.size() == reactions.size(), "One flash expected at landing and at each real damage tick")
		for i in mini(flashes.size(), reactions.size()):
			_check(absi(flashes[i] - int(reactions[i][0])) <= 2, "The pool light must follow the combat event")
		_check(not is_instance_valid(light), "The local light must expire with the pool")
	_check(stage.acid_comparison.active.is_empty(), "One-shot replay must finish")
	_check(world.attack_effects.get_children().all(func(fx: Node) -> bool:
		return fx.is_queued_for_deletion() or fx.get_meta("skill_id", "") != ACID), "Visuals must expire after the pool")
	print("ACID_AB_%s: radius=%s events=%s hits=%s" % [replay, radius, events, hits])
	return [events.duplicate(true), hits.duplicate(true), radius]

func _test_split_and_exit() -> void:
	stage.toggle_test_skill(&"sk_corrosive_flask")
	stage.set_test_skill_level(&"sk_corrosive_flask", 4)
	stage.set_test_split(true)
	world.cycle_time = 38.0
	world.update_time_of_day(0.0)
	for use_3d in [true, false]:
		stage.replay_acid_comparison(use_3d)
		var sides: Array = []
		for state in stage.acid_comparison.active:
			sides.append(state.get("split_side", 0))
		sides.sort()
		_check(sides == [-1, 1] and stage.acid_comparison_level == 4, "Replay must preserve both branches and the equipped level")
		if use_3d:
			for i in 40:
				stage._physics_process(STEP)
				if capture_dir.is_empty():
					await process_frame
				else:
					await RenderingServer.frame_post_draw
					if i == 32:
						_capture("split_night", i)
			var colors: Array[Color] = []
			for fx in world.attack_effects.get_children():
				var light := fx.get_node_or_null("AcidLiquid3D/AcidSpillLight") as OmniLight3D
				if light:
					colors.append(light.light_color)
			_check(colors.size() == 2 and colors[0] != colors[1], "Split pools require two distinct light colors")
	var exit_button := stage.find_child("ExitAcidComparison", true, false) as Button
	_check(exit_button != null, "Missing exit button")
	if exit_button != null:
		exit_button.pressed.emit()
		_check(stage.acid_comparison == null and not stage.player.locked and stage.test_skills().has_skill(&"sk_corrosive_flask"),
			"Exiting mid-flight must restore controls and equipment")

func _capture(version: String, index: int) -> void:
	var image: Image = world.get_viewport().get_texture().get_image()
	var focus: Vector2 = stage.player.position + Vector2(85, 0)
	var center := Vector2i(world.screen_at(focus))
	var rect := Rect2i(center - Vector2i(246, 164), Vector2i(492, 296))
	_check(image.get_region(rect).save_png("%s/%s_%03d.png" % [capture_dir, version, index]) == OK, "Capture write failed")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("ACID_AB_FAIL: " + message)

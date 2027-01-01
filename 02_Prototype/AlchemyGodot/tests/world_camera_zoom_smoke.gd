extends SceneTree
const CAMERA_ZOOM := preload("res://scripts/world_camera_zoom.gd")
const OUTDOOR := preload("res://scripts/hd_outdoor_rig.gd")
const VIEW := preload("res://scripts/hd_battle_view.gd")
var checks := 0
var fails := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error("CAMERA FAIL " + label)
	else:
		print("ZOOM PASS ", label)

func wheel(button: MouseButton) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.factor = 1.0
	event.position = Vector2(460, 280)
	return event

func pitch(offset: Vector3) -> float:
	return atan2(offset.y, Vector2(offset.x, offset.z).length())

func view_pose(world) -> Vector3:
	return world.camera.position - world.battle_focus

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var model := CAMERA_ZOOM.new()
	var base := OUTDOOR.STREET_OFFSET
	model.advance(0.0, true)
	check(model.pose(base) == base, "neutral camera preserves exact old framing")
	for i in 30:
		model.wheel(wheel(MOUSE_BUTTON_WHEEL_UP))
	check(model.target == 1.0 and model.amount == 0.0, "scroll clamps without snapping the viewpoint")
	model.advance(1.0 / 60.0, true)
	check(model.amount > 0.1 and model.amount < 0.4, "first animation frame moves without a jump")
	model.advance(1.0, true)
	var near := model.pose(base)
	check(near.length() < base.length() * 0.73 and pitch(near) < pitch(base), "close endpoint shortens distance and lowers pitch")
	for i in 30:
		model.wheel(wheel(MOUSE_BUTTON_WHEEL_DOWN))
	model.advance(1.0, true)
	var far := model.pose(base)
	check(far.length() > base.length() * 1.20 and pitch(far) > pitch(base), "far endpoint widens and raises pitch")
	model.advance(0.0, false)
	check(not model.wheel(wheel(MOUSE_BUTTON_WHEEL_UP)) and model.target == -1.0, "disabled scroll leaves no latent target")

	var field = load("res://scenes/levels/greyford_01.tscn").instantiate()
	root.add_child(field)
	await physics_frame
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	if field.hd_view == null:
		field.hd_view = VIEW.new()
		field.add_child(field.hd_view)
		field.hd_view.attach(field)
	var view = field.hd_view
	view.set_process(false)
	var world = view.world_view
	world.update_view(0.0)
	var start := view_pose(world)
	var standard_fov: float = world.camera.fov
	for i in 5:
		root.push_input(wheel(MOUSE_BUTTON_WHEEL_UP), true)
	check(world.world_zoom.target >= 0.99 and view_pose(world).is_equal_approx(start), "real battle wheel selects close pose without an immediate snap")
	for i in 30:
		world.update_view(1.0 / 60.0)
	var close := view_pose(world)
	check(close.length() < start.length() * 0.73 and pitch(close) < pitch(start), "real C01 gameplay camera dollies and tilts")
	check(is_equal_approx(world.camera.fov, standard_fov), "scroll does not fake the change by altering FOV")
	field.portal_dialog.show()
	root.push_input(wheel(MOUSE_BUTTON_WHEEL_DOWN), true)
	check(world.world_zoom.target >= 0.99, "same-frame scroll with overlay open cannot change camera target")
	field.portal_dialog.hide()
	for i in 10:
		root.push_input(wheel(MOUSE_BUTTON_WHEEL_DOWN), true)
	for i in 30:
		world.update_view(1.0 / 60.0)
	var wide := view_pose(world)
	check(wide.length() > start.length() * 1.20 and pitch(wide) > pitch(start), "real C01 wide pose restores more terrain and pitch increases")
	# V5 paints a height mesh on each chunk, not the legacy single stream plane.
	var floor_mesh: MeshInstance3D = world.landscape.streamed_ground
	if field.has_method("build_authored_scenery") and field.has_method("chunk_at"):
		var chunk: Node3D = field._chunk_art.get(field.chunk_at(field.player.position))
		floor_mesh = chunk.get_node_or_null("ContinuousWalkMaskGround") if is_instance_valid(chunk) else null
	check(is_instance_valid(floor_mesh) and floor_mesh.is_visible_in_tree() and floor_mesh.mesh != null
			and world.camera.far >= 60.0, "streamed ground stays live at far pose")
	print("WORLD ZOOM %d/%d checks pass" % [checks - fails, checks])
	quit(1 if fails else 0)

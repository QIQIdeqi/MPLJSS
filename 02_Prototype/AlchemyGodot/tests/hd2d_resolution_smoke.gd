extends SceneTree
## Real window changes under the shipping canvas_items stretch policy.
## The viewport image changes size, but interaction/HUD points must not move.
const FRAME := preload("res://scripts/hd2d/world_frame.gd")
const QUALITY := preload("res://scripts/settings/quality_profile.gd")
const WINDOWS := [Vector2i(960,540), Vector2i(1024,768), Vector2i(1366,768),
		Vector2i(1680,900), Vector2i(1920,1080), Vector2i(3440,1440), Vector2i(1280,720)]
var failures := 0
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(pass_test: bool, what: String) -> void:
	checks += 1
	if not pass_test:
		failures += 1
		push_error("RESOLUTION " + what)


func _settle() -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw


func _run() -> void:
	if DisplayServer.get_name() == "headless" or "--migration-test" not in OS.get_cmdline_user_args():
		quit(2)
		return
	var menu = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	current_scene = menu
	await _settle()
	menu.get_node("Actions/Settings").grab_focus()
	await _settle()
	await _measure("title",menu.get_node("ArtDirection/Apothecary").get_child(0))
	if not await menu.enter_village():
		quit(1)
		return
	var village = current_scene
	var rig = village.village_view.world_view
	# The village layout moved. Use the same playable doorway as the flow review.
	village.player.position = village.cottage.DOOR + Vector2.UP * 30.0
	_check(not village.player.test_move(village.player.global_transform, Vector2.ZERO, null, .08, true),
		"apothecary test position is walkable")
	for i in 8:
		village.update_town(.12)
		rig.update_view(.12)
	await _settle()
	await _measure("interior",rig.get_viewport())
	_check(village.cottage.interior_t == 1.0, "in the apothecary")
	_check(village.village_view.mask_material.get_shader_parameter("viewport_size") == root.get_visible_rect().size, "cottage hull coordinates")
	for material: ShaderMaterial in rig.weather.cutaway_materials:
		_check(material.get_shader_parameter("shelter_extent") == root.get_visible_rect().size, "precipitation hull coordinates")
	village._ask_return_to_menu()
	await _settle()
	var popup: ConfirmationDialog = village.menu_confirm_dialog
	var shade := village.get_node("Interface/DialogShade") as ColorRect
	_check(shade.visible and shade.material == preload("res://ui/workshop_veil.tres") and popup.visible, "modal backing")
	popup.hide()
	await process_frame
	_check(not shade.visible, "dismissal")
	unload_current_scene()
	await _settle()
	for id in ["greyford_01", "greyford_wilds"]:
		var battle = load("res://scenes/levels/"+id+".tscn").instantiate()
		battle.field_seed = 26
		root.add_child(battle)
		current_scene = battle
		await _settle()
		var world = battle.hd_view.world_view
		var size: Vector2i = battle.hd_view.effects_capture.size
		await _measure(id,world.get_viewport())
		_check(battle.hd_view.effects_capture.size == size,"unchanged gameplay capture")
		unload_current_scene()
		await _settle()
	var end := Time.get_ticks_msec() + 190
	while Time.get_ticks_msec() < end:
		OS.delay_msec(4)
		await process_frame
	print("RESOLUTION checks=",checks," failures=",failures)
	quit(int(failures != 0))


func _measure(label: String, viewport: SubViewport) -> void:
	var frame := viewport.get_parent() as FRAME
	_check(frame != null, label+" world surface")
	var scene := current_scene
	var mode := scene.process_mode
	scene.process_mode = Node.PROCESS_MODE_DISABLED
	var camera := viewport.get_camera_3d()
	var logical := root.get_visible_rect().size
	var p := camera.to_global(Vector3(1.2,0.54,-4.2))
	var before := camera.unproject_position(p)
	var ray := camera.project_ray_normal(before)
	for dims: Vector2i in WINDOWS:
		root.size = dims
		await _settle()
		if label == "title":
			var actions: Control = scene.get_node("Actions")
			var box := actions.get_global_rect()
			var logo: Control = scene.get_node("ArtDirection/Wordmark")
			_check(not scene.has_node("ArtDirection/Bookmark/WorkshopNote") and actions.get_child_count() == 4,
				"only the trial controls")
			_check(Rect2(Vector2.ZERO,logical).encloses(box) and box.position.y > logo.get_global_rect().end.y
					and box.end.y < logical.y - 35. and box.end.x < logical.x * .46,
					"trial buttons miss notice, actor and logo")
		var rect := root.get_visible_rect().size
		var scale := root.get_stretch_transform().get_scale()
		var expected := Vector2i((rect * scale).round())
		var desc := "%s %s" % [label,dims]
		var actual := viewport.get_texture().get_size()
		_check(root.size == dims and Vector2i(actual) == expected, desc+" pixels %s expected %s" % [actual,expected])
		_check(viewport.get_visible_rect().size.is_equal_approx(logical),desc+" logical rectangle")
		_check(is_equal_approx(viewport.scaling_3d_scale,QUALITY.current().render_scale),desc+" render scale")
		_check(camera.unproject_position(p).distance_to(before) < .1, desc+" UI marker stays fixed")
		_check(camera.project_ray_normal(before).distance_to(ray) < .0002,desc+" pointer ray")
		_check((actual * frame.scale).distance_to(rect) < .1,desc+" no clipped or extended world")
		print("RESOLUTION ",label," ",dims," visible=",rect," texture=",actual," point=",camera.unproject_position(p))
	scene.process_mode = mode

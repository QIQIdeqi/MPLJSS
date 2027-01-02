extends SceneTree

const VIEW := preload("res://scripts/hd_village_view.gd")
# Two parallel passes behind the riverside cottage check the front wall and
# roof at different sight-line heights. Offsets are in V2 world metres.
const ROUTE := [
	Vector2(-1.85, -0.85), Vector2(-0.65, -0.85), Vector2(0.40, -0.85),
	Vector2(1.50, -0.85), Vector2(1.50, -1.55), Vector2(-0.15, -1.55),
	Vector2(-1.85, -1.55), Vector2(-2.0, -0.85),
]
const FPS := 24

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--migration-test"):
		args.remove_at(args.find("--migration-test"))
	if args.size() != 2 or args[1] not in ["street", "overview"]:
		printerr("Expected output directory and street/overview")
		quit(1)
		return
	var output := args[0]
	var capture := DisplayServer.get_name() != "headless"
	var field = load("res://scenes/village.tscn").instantiate()
	field.save_path = output.path_join("facet_review_fixture.cfg")
	root.add_child(field)
	await physics_frame
	if field.village_view == null:
		field.village_view = VIEW.new()
		field.add_child(field.village_view)
		field.village_view.attach(field)
	field.set_process(false)
	field.set_physics_process(false)
	field.player.set_process(false)
	field.player.set_physics_process(false)
	field.village_view.set_process(false)
	field.get_node("Interface").hide()
	var town = field.village_view.world_view
	town.street_view = args[1] == "street"
	var parent: Node3D = town.scenery.full_layout.get_node("RiversideHouse")
	var projected := parent.get_node("VoxelLandmark") as Node3D
	var house := projected.get_node("riverside") as MeshInstance3D
	var crest := projected.get_node("LintelCrest") as MeshInstance3D
	var anchor: Vector3 = town.mapping.anchors["RiversideHouse"]
	var route := PackedVector2Array()
	for offset: Vector2 in ROUTE:
		route.append(town.mapping.to_pixel(anchor + Vector3(offset.x, 0, offset.y)))
	field.player.position = route[0]
	await physics_frame

	var groups: Array = town.scenery.projected_scenery.mesh_groups.filter(func(group): return group.anchor == projected)
	if groups.size() != 1 or parent.has_node("Card") or not house.global_position.is_equal_approx(anchor):
		push_error("Expected one solid riverside house at the surveyed anchor")
		quit(1)
		return
	var contact := parent.get_node("ContactShadow") as MeshInstance3D
	if not town.sun.shadow_enabled or not town.atmosphere.fog_enabled or not town.camera.attributes.dof_blur_far_enabled:
		printerr("Native sun shadows, fog or lens disabled")
		quit(1)
		return
	var saw_wall := false
	var saw_roof := false
	var synchronous := true
	var collision_count := 0
	town.cycle_time = 0.0
	town.update_view(0.0)
	for segment in range(route.size() - 1):
		var start := route[segment]
		var target := route[segment + 1]
		for frame in range(36):
			var point := start.lerp(target, float(frame + 1) / 36.0)
			if field.player.move_and_collide(point - field.player.position) != null:
				collision_count += 1
			town.update_view(1.0 / FPS)
			var shared: float = groups[0].group_fade.coverage
			var wall := opacity(house)
			var roof := opacity(crest)
			synchronous = synchronous and is_equal_approx(wall, shared) and is_equal_approx(roof, shared)
			saw_wall = saw_wall or wall < 1.0
			saw_roof = saw_roof or roof < 1.0
			if capture:
				await RenderingServer.frame_post_draw
		if capture and segment in [0, 2, 4]:
			var file := output.path_join("%s_route_%d.png" % [args[1], segment])
			if town.get_viewport().get_texture().get_image().save_png(file) != OK:
				quit(1)
				return

	# Keep the same final pose and weather while the native daylight rig advances.
	for index in range(73):
		town.cycle_time = lerpf(0.0, 22.0, float(index) / 72.0)
		town.update_time_of_day(0.0)
		if capture:
			await RenderingServer.frame_post_draw
		if capture and index in [0, 72]:
			var light := "day" if index == 0 else "dusk"
			var file := output.path_join("%s_%s.png" % [args[1], light])
			if town.get_viewport().get_texture().get_image().save_png(file) != OK:
				quit(1)
				return
	print("NATIVE_FACETS mode=", args[1], " road_collisions=", collision_count,
		" endpoint_error=", field.player.position.distance_to(route[-1]),
		" wall_fade=", saw_wall, " roof_fade=", saw_roof,
		" sync=", synchronous, " shadow=", town.sun.shadow_enabled, " lens=", town.camera.attributes.dof_blur_far_enabled)
	var pass_check: bool = collision_count == 0 and field.player.position.distance_to(route[-1]) < 1.0
	pass_check = pass_check and is_instance_valid(contact) and contact.is_visible_in_tree() and synchronous
	if town.street_view:
		pass_check = pass_check and saw_wall and saw_roof
	quit(0 if pass_check else 1)


func opacity(model: MeshInstance3D) -> float:
	var mat := model.material_override as ShaderMaterial
	return float(mat.get_shader_parameter("card_opacity")) if mat.shader == preload("res://scripts/hd2d/voxel.gd").FADE else 1.

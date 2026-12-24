extends "res://tools/greyford/walk_routes.gd"

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--legacy-calibration"):
		await super.run()
		return
	args.remove_at(args.find("--legacy-calibration"))
	var shot_view: Viewport = root
	if not args.is_empty():
		var offscreen := SubViewport.new()
		offscreen.size = Vector2i(1880,837)
		offscreen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(offscreen)
		var display := TextureRect.new()
		display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		display.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		display.texture = offscreen.get_texture()
		root.add_child(display)
		shot_view = offscreen
	var village = load("res://scenes/village_v2_whitebox.tscn").instantiate()
	shot_view.add_child(village)
	await physics_frame
	var full = village.full_layout
	if full == null:
		quit(1)
		return
	if not check_landmark_art(full) or not full.has_node("WellPlazaRoad") or not full.has_node("WellStonePaving"):
		quit(1)
		return
	var output := ""
	if not args.is_empty():
		output = args[0]
		village.street_mode = false
		village._apply_camera_immediate()
		village._update_controls()
		await process_frame
		await RenderingServer.frame_post_draw
		if shot_view.get_texture().get_image().save_png(output.path_join("full_whitebox.png")) != OK:
			quit(1)
			return
		village.reference.visible = true
		await process_frame
		await RenderingServer.frame_post_draw
		if shot_view.get_texture().get_image().save_png(output.path_join("full_overlay.png")) != OK:
			quit(1)
			return
		village.reference.visible = false
		village.street_mode = true
		village._update_controls()

	var plaza := PackedVector3Array([
		Vector3(1.00, 0, 0.79), Vector3(2.05, 0, 1.65), Vector3(3.80, 0, 0.65),
		Vector3(2.90, 0, 1.85), Vector3(3.40, 0, 2.72), Vector3(4.52, 0, 3.63),
		Vector3(3.40, 0, 2.72), Vector3(2.55, 0, 3.29), Vector3(1.45, 0, 3.12),
		Vector3(1.30, 0, 2.11), Vector3(2.05, 0, 1.65),
	])
	place(village, plaza[0])
	var plaza_ok: bool = await calibration_walk(village, plaza, "well_plaza", shot_view, output)
	plaza.reverse()
	place(village, plaza[0])
	var reverse_ok: bool = await calibration_walk(village, plaza, "well_plaza_reverse", shot_view, "")
	var south: Dictionary = full.layout.bridges[1]
	var north_mouth: Vector3 = full.vec(south.b)
	var south_mouth: Vector3 = full.vec(south.a)
	place(village, Vector3(1.45, 0, 3.12))
	var bridge_ok: bool = await calibration_walk(village, PackedVector3Array([
		Vector3(1.45, 0, 3.12), north_mouth, south_mouth, north_mouth, Vector3(1.45, 0, 3.12),
	]), "well_plaza_bridge", shot_view, output)

	var route: PackedVector3Array = full.points(full.layout.loop)
	place(village,route[0])
	var success: bool = await calibration_walk(village,route,"bridge_loop",shot_view,output)
	var stairs: Array = full.layout.stairs
	var steps := PackedVector3Array()
	for row: Dictionary in stairs:
		var line: PackedVector2Array = full.get_node(NodePath(row.id)).get_meta(&"stair_centerline_xz")
		var leg := PackedVector3Array()
		for i in line.size():
			var height := lerpf(row.a[1], row.b[1], float(i) / (line.size() - 1))
			leg.append(Vector3(line[i].x, height, line[i].y))
		if not steps.is_empty():
			leg.reverse()
		steps.append_array(leg)
	place(village,steps[0])
	var stairs_ok: bool = await calibration_walk(village,steps,"alchemy_stairs",shot_view,output)
	if not output.is_empty():
		var camera := village.camera as Camera3D
		var barn := full.get_node("Granary") as Node3D
		for x in [-2.8,2.8]:
			village.street_mode = false
			var target := barn.position + Vector3.UP*0.9
			camera.position = target+Vector3(x,2.90,6.24)
			camera.look_at(target,Vector3.UP)
			await process_frame
			await RenderingServer.frame_post_draw
			var side := "left" if x < 0 else "right"
			if shot_view.get_texture().get_image().save_png(output.path_join("granary_%s.png" % side)) != OK:
				quit(1)
				return
	print("FULL_VILLAGE loop=",success," stairs=",stairs_ok," plaza=",plaza_ok and reverse_ok and bridge_ok," facets=",full.landmark_facets.size())
	quit(0 if success and stairs_ok and plaza_ok and reverse_ok and bridge_ok and full.landmark_facets.size() == 3 else 1)

func check_landmark_art(full: Node3D) -> bool:
	var checked := 0
	for row: Dictionary in full.layout.buildings:
		if row.asset.begins_with("parallax/"):
			push_error("Landmark still uses a rough cutout: " + row.id)
			return false
		if row.asset not in ["barn", "smith"] and row.id != "SWCornerHouse":
			var landmark_card := full.get_node(NodePath(row.id + "/Card")) as Sprite3D
			if landmark_card == null or landmark_card.texture == null:
				push_error("Missing landmark sprite: " + row.id)
				return false
	for facet: Node3D in full.landmark_facets:
		if facet.get_parent().name == "SWCornerHouse":
			if facet.layers.is_empty() or not facet.has_node("Foundation"):
				push_error("Missing southwest corner facets or foundation")
				return false
			continue
		if facet.layers.size() != 8:
			push_error("Missing facet layers: " + str(facet.get_parent().name))
			return false
		var barn := facet.get_parent().name == "Granary"
		var width := 3.30 if barn else 2.75
		for edge in [-1.0, 1.0]:
			for y in [0.05, 0.40, 0.80]:
				var x: float = edge * width * 0.49
				if not facet.hit(facet.layers[0],Vector3(x,y,3),Vector3(x,y,0)):
					push_error("Transparent gap at facade corner: " + str(facet.get_parent().name))
					return false
				checked += 1
	print("LANDMARK_ART_PASS corner_samples=",checked)
	return checked == 12

func place(village,position: Vector3) -> void:
	village.walker.position = position + Vector3.UP*0.10
	village.walker.velocity = Vector3.ZERO
	village.walker.reset_physics_interpolation()
	village._apply_camera_immediate()

func calibration_walk(village,path: PackedVector3Array,label: String,shot: Viewport,output: String) -> bool:
	for i in range(1,path.size()):
		var goal := path[i]
		var reached := false
		var evidence := ""
		if label == "bridge_loop" and i in [1,12]:
			evidence = "west_bridge.png" if i == 1 else "south_bridge.png"
		elif label == "alchemy_stairs" and i in [1,path.size()-1]:
			evidence = "west_stair.png" if i == 1 else "east_stair.png"
		elif label == "well_plaza" and i in [2,5,9]:
			evidence = "well_plaza_street_%d.png" % i
		elif label == "well_plaza_bridge" and i == 1:
			evidence = "well_plaza_bridge.png"
		for frame in range(300):
			var current: Vector3 = village.walker.position
			var delta := Vector2(goal.x-current.x,goal.z-current.z)
			if delta.length() < 0.09:
				reached = absf(goal.y-current.y) < 0.18
				break
			if not output.is_empty() and not evidence.is_empty() and delta.length() < path[i-1].distance_to(goal)*0.55:
				await RenderingServer.frame_post_draw
				if shot.get_texture().get_image().save_png(output.path_join(evidence)) != OK:
					return false
				evidence = ""
			var direction := delta.normalized()
			axis("move_right","move_left",direction.x)
			axis("move_down","move_up",direction.y)
			await physics_frame
		axis("move_right","move_left",0)
		axis("move_down","move_up",0)
		if not reached:
			print("ROUTE_FAIL ",label," leg=",i," got=",village.walker.position," expected=",goal)
			var hit: KinematicCollision3D = village.walker.get_last_slide_collision()
			if hit != null and hit.get_collider() is Node:
				print("Last contact: ", hit.get_collider().get_path(), " normal=", hit.get_normal())
			return false
	print("ROUTE_PASS ",label," legs=",path.size()-1)
	return true

func axis(positive: String,negative: String,strength: float) -> void:
	Input.action_release(positive)
	Input.action_release(negative)
	if absf(strength)>0.001:
		Input.action_press(positive if strength>0 else negative,absf(strength))

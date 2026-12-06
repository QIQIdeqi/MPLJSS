extends SceneTree

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS ", message)
	else:
		failures += 1
		push_error("FAIL " + message)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field = load("res://scenes/village.tscn").instantiate()
	field.save_path = "user://test_river_house_facets_%d.cfg" % OS.get_process_id()
	root.add_child(field)
	await physics_frame
	var rig = field.village_view.world_view
	var scenery = rig.scenery
	check(scenery.riverside_facets.size() == 2, "only the two requested house cards are replaced")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 47.0
	for id: String in ["FishingHut", "RiversideHouse"]:
		var shell: Node3D = scenery.riverside_facets.get(id)
		if shell == null:
			check(false, id + " has a projected shell")
			continue
		var card: Sprite3D = shell.original_card
		var parent := shell.get_parent()
		check(shell.visible and not card.visible and shell.position.is_equal_approx(card.position),
				id + " preserves the illustrated anchor without duplicate art")
		check(parent.get_node_or_null("Footprint") is StaticBody3D and
				(id != "FishingHut" or parent.get_node_or_null("Landing") is StaticBody3D),
				id + " keeps its collision footprint and existing access")
		var left: PackedVector3Array = shell.contours.LeftWall
		var right: PackedVector3Array = shell.contours.RightWall
		var roof: PackedVector3Array = shell.contours.PaintedRoof
		check(roof.has(left[0]) and roof.has(right[0]) and roof.has(right[right.size() - 3]),
				id + " wall and roof vertices coincide at the shared eaves")
		var depth_min := INF
		var depth_max := -INF
		for point: Vector3 in roof:
			depth_min = minf(depth_min, point.z)
			depth_max = maxf(depth_max, point.z)
		check(depth_max - depth_min >= 0.20, id + " roof is not a plane at a single depth")
		var foot := shell.global_position
		var near_eave := shell.to_global(right[0])
		var opposite_eave := shell.to_global(left[0])
		var widths: Array[float] = []
		for shift in [-1.3, 1.3]:
			var eye := foot + Vector3(shift, 2.90, 6.24)
			camera.look_at_from_position(eye, eye - Vector3(0, 2.90, 6.24))
			widths.append(camera.unproject_position(near_eave).x - camera.unproject_position(opposite_eave).x)
		check(absf(widths[0] - widths[1]) > 1.0, id + " eave width changes across a horizontal camera sweep")
		check_whole_house_fade(shell, id)
		scenery.set_snow_cover(0.6)
		var mask := (shell.get_node("PaintedRoof") as MeshInstance3D).material_override as ShaderMaterial
		check(is_equal_approx(mask.get_shader_parameter("snow_cover"), 0.6) and
				mask.get_shader_parameter("snow_mask_texture") != null,
				id + " keeps the roof-only snow mask")
	check_mill_and_wheel(scenery.full_layout.get_node("Watermill/WatermillFacets"))
	for model: Node3D in scenery.full_layout.landmark_facets:
		if model.get_parent().name == &"SWCornerHouse":
			check_corner(model, scenery.riverside_facets["FishingHut"])
			break
	quit(1 if failures else 0)



func check_corner(model: Node3D, another_house: Node3D) -> void:
	var foot := model.global_position
	var eye := foot + Vector3(0.25, 2.9, 6.24)
	var behind := foot + Vector3(0.25, 0, -1.3)
	model.update_fade(eye, behind, 0.05)
	check(model.building_occluded and model.layers.size() == 23 and faces_at(model, 0.6),
			"corner house including all foundation faces fades in sync")
	check(faces_at(another_house, 1.0), "another house holds an independent visibility state")
	var shadows := model.find_children("StableShadow*", "MeshInstance3D", true, false)
	check(not shadows.is_empty() and shadows.all(func(proxy: MeshInstance3D):
			return proxy.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and \
					proxy.get_instance_shader_parameter("card_opacity") == null),
			"render-only shadow proxies remain outside the fade group")
	model.update_fade(eye, foot + Vector3(0, 0, 6), 0.2)
	check(faces_at(model, 1.0), "whole corner house restores together")


func check_mill_and_wheel(mill: Node3D) -> void:
	var origin := mill.global_position
	var eye := origin + Vector3(0.4, 2.90, 6.24)
	var found := false
	for ix in range(-16, 17):
		if found:
			break
		for iz in range(-30, -1):
			var feet := origin + Vector3(ix * 0.09, 0.0, iz * 0.09)
			if mill.extra_occluder_blocks(eye, feet + Vector3.UP * 0.67) or \
					mill.extra_occluder_blocks(eye, feet + Vector3.UP * 0.43):
				mill.update_fade(eye, feet, 0.5)
				found = mill.building_occluded
				if found:
					break
	check(found and faces_at(mill, 0.25), "waterwheel ray fades the mill facade and roof as one")
	var pieces: Array[Node] = mill.wheel.find_children("*", "MeshInstance3D", true, false)
	check(not pieces.is_empty() and pieces.all(func(piece: MeshInstance3D):
			return is_equal_approx(piece.get_instance_shader_parameter("card_opacity"), 0.25)),
			"all waterwheel visual parts fade with the mill")
	mill.update_fade(eye, origin + Vector3(0, 0, 6), 0.3)
	check(faces_at(mill, 1.0) and pieces.all(func(piece: MeshInstance3D):
			return is_equal_approx(piece.get_instance_shader_parameter("card_opacity"), 1.0)),
			"all mill and wheel parts restore together")


func check_whole_house_fade(shell: Node3D, id: String) -> void:
	var eye := shell.global_position + Vector3(0.4, 2.90, 6.24)
	var origin := shell.to_local(eye)
	var single_faces := {}
	for ix in range(-17, 18):
		for iz in range(-28, 5):
			var feet := shell.global_position + Vector3(ix * 0.09, 0.0, iz * 0.09)
			var local_head := shell.to_local(feet + Vector3.UP * 0.67)
			var local_chest := shell.to_local(feet + Vector3.UP * 0.43)
			var hits := []
			for layer: Dictionary in shell.layers:
				if shell.hit(layer, origin, local_head) or shell.hit(layer, origin, local_chest):
					hits.append(layer.node.name)
			if hits.size() == 1:
				single_faces[hits[0]] = feet
	check(single_faces.has(&"PaintedRoof") and
			(single_faces.has(&"LeftWall") or single_faces.has(&"RightWall")),
			id + " route includes isolated roof and wall occlusions")
	if single_faces.is_empty():
		return
	var path := single_faces.values()
	shell.update_fade(eye, path[0], 0.05)
	check(faces_at(shell, 0.60), id + " one occluding face starts all three fades together")
	for feet: Vector3 in path:
		shell.update_fade(eye, feet, 0.05)
	check(faces_at(shell, 0.25), id + " moving between occluding faces does not reveal one piece")
	var clear_feet := shell.global_position + Vector3(0, 0, 3.5)
	shell.update_fade(eye, clear_feet, 0.10)
	check(faces_at(shell, 0.70), id + " clearing the view restores all faces on the same frame")
	shell.update_fade(eye, clear_feet, 0.10)
	check(faces_at(shell, 1.0), id + " finishes fully visible")


func faces_at(shell: Node3D, expected: float) -> bool:
	if not is_equal_approx(shell.object_fade.coverage, expected):
		return false
	for layer: Dictionary in shell.layers:
		if not is_equal_approx(layer.node.get_instance_shader_parameter("card_opacity"), expected):
			return false
	return true

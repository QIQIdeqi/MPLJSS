extends SceneTree

const VIEW := preload("res://scripts/hd_village_view.gd")

var failures := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS ", msg)
	else:
		failures += 1
		printerr("FAIL ", msg)

func _initialize() -> void:
	call_deferred("_run")

func _sample_mask(img: Image, uv: Vector2) -> float:
	var x := clampi(int(uv.x * img.get_width()), 0, img.get_width() - 1)
	var y := clampi(int(uv.y * img.get_height()), 0, img.get_height() - 1)
	return img.get_pixel(x, y).r

func _collect_visible_meshes(root_node: Node, out: Array[MeshInstance3D]) -> void:
	if root_node is MeshInstance3D and root_node.visible:
		out.append(root_node)
	for child: Node in root_node.get_children():
		_collect_visible_meshes(child, out)

func _run() -> void:
	var scene := load("res://scenes/village.tscn") as PackedScene
	var village := scene.instantiate()
	root.add_child(village)
	await process_frame
	await process_frame

	if village.village_view == null:
		village.village_view = VIEW.new()
		village.add_child(village.village_view)
		village.village_view.attach(village)
	village.village_view.set_process(false)
	var hd: Node3D = village.village_view.world_view

	var yard := hd.get_node_or_null("GreyfordV2/FullVillage/Granary")
	_check(yard != null, "WarehouseYard exists")
	var wh: HdVillageWarehouse3D = hd.get_node_or_null("GreyfordV2/FullVillage/Granary/Warehouse3D")
	_check(wh != null, "Warehouse3D exists and is HdVillageWarehouse3D")
	_check(hd.warehouse_3d == wh, "hd_village.warehouse_3d references Warehouse3D")

	# 1. Scoped legacy removal check (WarehouseYard only; no SideLeanTo)
	_check(yard.get_node_or_null("Warehouse") == null, "Legacy Warehouse Sprite3D card removed")
	var leftover_volumes := 0
	for child: Node in yard.get_children():
		if child.name == "BuildingVolume" or child.get_node_or_null("BuildingVolume") != null:
			leftover_volumes += 1
	_check(leftover_volumes == 0, "Zero legacy BuildingVolume nodes in WarehouseYard")
	_check(wh.get_node_or_null("SideLeanTo") == null, "East SideLeanTo removed")
	_check(wh.get_node_or_null("CargoRecess") != null and wh.get_node_or_null("HoistArm") != null,
		"CargoRecess and HoistArm nodes exist")
	_check(wh.shadow_proxy != null and wh.shadow_proxy.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
		"ShadowProxy is SHADOWS_ONLY")
	_check(hd.local_lights.size() == 8, "Global 8-lamp budget preserved")

	# 2. Always-visible children excluded from part_boxes
	var fixed_meshes: Array[MeshInstance3D] = []
	_collect_visible_meshes(wh.cargo_recess_root, fixed_meshes)
	_collect_visible_meshes(wh.hoist_arm_root, fixed_meshes)
	fixed_meshes.append(wh.base_mesh)
	_check(fixed_meshes.size() >= 3, "Collected all visible CargoRecess, HoistArm and Base meshes")
	for fm: MeshInstance3D in fixed_meshes:
		var in_boxes := false
		for entry: Dictionary in wh.part_boxes:
			if entry["mesh"] == fm:
				in_boxes = true
		_check(not in_boxes, fm.name + " excluded from occlusion part_boxes")

	# 3. Shader & snow_mask parameters (threshold 0.38, eave shadow disabled)
	var mat := wh.warehouse_material
	_check(hd.scenery.snowy_materials.has(mat), "warehouse_material registered in snow_materials")
	_check(int(mat.get_shader_parameter("surface_kind")) == 7, "surface_kind == 7")
	_check(is_equal_approx(float(mat.get_shader_parameter("snow_slope_threshold")), 0.38), "snow_slope_threshold == 0.38")
	_check(float(mat.get_shader_parameter("shadow_floor")) >= 0.52, "shadow_floor >= 0.52")
	_check(is_equal_approx(float(mat.get_shader_parameter("ambient_wood_floor")), 0.0), "ambient_wood_floor == 0.0")
	_check(mat.get_shader_parameter("eave_shadow_y_band") == Vector2.ZERO, "eave_shadow_y_band disabled")
	_check(mat.get_shader_parameter("eave_shadow_xz_rect") == Vector4.ZERO, "eave_shadow_xz_rect disabled")
	_check(mat.get_shader_parameter("snow_mask_texture") != null, "snow_mask_texture bound")

	# 4. Exhaustive top-surface CW winding + world normal >= 0.51 + per-component snow_mask UV verification
	var mask_img := Image.new()
	var mask_ok := mask_img.load(ProjectSettings.globalize_path(wh.SNOW_MASK_PNG_PATH)) == OK
	_check(mask_ok, "warehouse_3d_snow_mask.png readable")
	if mask_ok:
		var faces: Dictionary = wh.manifest_data.get("faces", {})
		for white_face: String in ["roof_front", "roof_back", "hoist_beam_top", "stone_base"]:
			var uv := Vector2(float(faces[white_face]["uv_center"][0]), float(faces[white_face]["uv_center"][1]))
			_check(_sample_mask(mask_img, uv) >= 0.99, "snow_mask " + white_face + " samples WHITE (>=0.99)")
		for black_face: String in ["cargo_sacks", "recess_wall", "hoist_sack", "timber_underside", "door_plank"]:
			var uv := Vector2(float(faces[black_face]["uv_center"][0]), float(faces[black_face]["uv_center"][1]))
			_check(_sample_mask(mask_img, uv) <= 0.01, "snow_mask " + black_face + " samples BLACK (<=0.01)")

		# Exhaustively verify ALL triangles of both roof top surfaces (no normal.y>0.9 filter shortcut!)
		for roof_m: MeshInstance3D in [wh.roof_front_mesh, wh.roof_back_mesh]:
			var top_vcount := int(wh.roof_top_vertex_counts.get(roof_m.name, 0))
			_check(top_vcount > 0 and top_vcount % 3 == 0, roof_m.name + " explicit top vertex count=" + str(top_vcount))
			var arr := roof_m.mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var tri_pass := 0
			for i in range(0, top_vcount, 3):
				var v0 := verts[i]
				var v1 := verts[i + 1]
				var v2 := verts[i + 2]
				var geo_n := (v2 - v0).cross(v1 - v0)
				_check(geo_n.length() > 1e-5, "%s top tri %d non-degenerate" % [roof_m.name, i / 3])
				_check(geo_n.dot(norms[i]) > 0.0, "%s top tri %d has Godot CW front-facing winding" % [roof_m.name, i / 3])
				# Match MODEL_NORMAL_MATRIX when the reference footprint scales
				# the building's width, depth, and height independently.
				var world_n := (roof_m.global_basis.inverse().transposed() * norms[i]).normalized()
				var e1 := roof_m.to_global(verts[i + 1]) - roof_m.to_global(verts[i])
				var e2 := roof_m.to_global(verts[i + 2]) - roof_m.to_global(verts[i])
				var slope_y := e2.cross(e1).normalized().y
				_check(is_equal_approx(slope_y, world_n.y) and slope_y >= 0.51, "%s top tri %d slope.y=%.3f shader normal.y=%.3f >= 0.51" % [roof_m.name, i / 3, slope_y, world_n.y])
				var tri_uv := (uvs[i] + uvs[i + 1] + uvs[i + 2]) / 3.0
				_check(_sample_mask(mask_img, tri_uv) >= 0.99, "%s top tri %d actual UV samples WHITE" % [roof_m.name, i / 3])
				tri_pass += 1
			_check(tri_pass == top_vcount / 3, roof_m.name + " all top triangles verified")

	# 5. Isolated doorway ray, selective single-part occlusion & recovery checks
	var cam: Camera3D = hd.camera
	var body_h: float = 0.73 * hd.walker_card.scale.y

	# 5a. Clear south road in front of warehouse (745, 255) -> no occlusion
	village.player.position = hd.mapping.to_pixel(yard.global_position + Vector3(0, 0, 2.30))
	hd.update_view(0.0)
	_check(not wh.is_occluding_target(cam.global_position, hd.walker_card.global_position, body_h),
		"Clear road in front of Granary does not trigger Warehouse3D occlusion")

	# 5b. Isolated doorway center ray (clears roof & back wall) must NOT hit FrontLeft/FrontRight/FrontLintel
	var eye_door := wh.to_global(Vector3(0.0, 0.45, wh.front_z + 0.85))
	var feet_door := wh.to_global(Vector3(0.0, 0.0, wh.front_z - 0.18))
	var door_hits := wh.get_occluding_part_names(eye_door, feet_door, 0.60)
	_check(not door_hits.has("FrontLeftWallMesh") and not door_hits.has("FrontRightWallMesh") and not door_hits.has("FrontLintelMesh"),
		"Isolated doorway center ray clears left/right/lintel boxes: " + str(door_hits))

	# 5c. Finite-segment check: stops in front of warehouse -> must NOT hit
	var feet_front := wh.to_global(Vector3(0.0, 0.0, wh.front_z + 0.65))
	var eye_front := wh.to_global(Vector3(0.0, 0.85, wh.front_z + 2.40))
	_check(not wh.is_occluding_target(eye_front, feet_front, body_h),
		"Finite segment stops before warehouse and does not falsely hit")

	# 5d. Selective single-part hit: pierces ONLY LeftWallMesh -> only LeftWallMesh fades, CargoRecess/HoistArm/Base stay 1.0
	var eye_left := wh.to_global(Vector3(-1.45, 0.65, (wh.front_z + wh.back_z) * 0.5))
	var feet_left := wh.to_global(Vector3(-0.20, 0.0, (wh.front_z + wh.back_z) * 0.5))
	var left_hits := wh.get_occluding_part_names(eye_left, feet_left, 0.80)
	_check(left_hits.has("LeftWallMesh") and not left_hits.has("RightWallMesh") and not left_hits.has("BackWallMesh"),
		"Left-side ray selectively hits LeftWallMesh: " + str(left_hits))
	for _i in 30:
		wh.update_occlusion(eye_left, feet_left, 0.80, 0.05)
	_check(absf(wh.get_part_opacity("LeftWallMesh") - 0.25) < 0.01, "LeftWallMesh fades to 0.25")
	_check(absf(wh.get_part_opacity("RightWallMesh") - 1.0) < 0.01, "Un-hit RightWallMesh stays 1.0")
	_check(absf(wh.get_part_opacity("BackWallMesh") - 1.0) < 0.01, "Un-hit BackWallMesh stays 1.0")
	for fm: MeshInstance3D in fixed_meshes:
		_check(absf(float(fm.get_instance_shader_parameter("card_opacity")) - 1.0) < 0.01,
			fm.name + " remains 1.0 during selective occlusion")

	# 5e. Real camera behind warehouse triggers occlusion, CargoRecess/HoistArm/Base stay 1.0, then recovers to 1.0
	var behind_world := wh.to_global(Vector3(-0.15, 0.0, wh.back_z - 0.35))
	village.player.position = hd.mapping.to_pixel(behind_world)
	hd.update_view(0.0)
	var behind_hits := wh.get_occluding_part_names(cam.global_position, hd.walker_card.global_position, body_h)
	_check(behind_hits.size() >= 1, "Real camera behind warehouse triggers occlusion: " + str(behind_hits))
	for _i in 30:
		hd.update_view(0.05)
	for hit_name: String in behind_hits:
		_check(absf(wh.get_part_opacity(hit_name) - 0.25) < 0.01, "Hit part " + hit_name + " converges to 0.25")
	for fm: MeshInstance3D in fixed_meshes:
		_check(absf(float(fm.get_instance_shader_parameter("card_opacity")) - 1.0) < 0.01,
			fm.name + " remains 1.0 under real camera occlusion")

	village.player.position = hd.mapping.to_pixel(yard.global_position + Vector3(0, 0, 2.30))
	for _i in 40:
		hd.update_view(0.05)
	for m: MeshInstance3D in wh.occluder_meshes:
		_check(absf(wh.get_part_opacity(m.name) - 1.0) < 0.01, m.name + " recovers to 1.0 after leaving")

	village.queue_free()
	await process_frame
	await process_frame
	print("WAREHOUSE3D_SMOKE_DONE failures=", failures)
	quit(0 if failures == 0 else 1)

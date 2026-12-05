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

	var yard := hd.get_node_or_null("GreyfordV2/FullVillage/Smithy")
	_check(yard != null, "WorkshopYard exists")
	var ws: HdVillageWorkshop3D = hd.get_node_or_null("GreyfordV2/FullVillage/Smithy/Workshop3D")
	_check(ws != null, "Workshop3D node exists and is HdVillageWorkshop3D")
	_check(hd.workshop_3d == ws, "hd_village.workshop_3d references Workshop3D")

	# 1. Legacy card / BuildingVolume / awning彻底阻断校验
	_check(yard.get_node_or_null("Workshop") == null, "Legacy Workshop Sprite3D card removed")
	var leftover_volumes := 0
	for child: Node in yard.get_children():
		if child.get_node_or_null("BuildingVolume") != null or child.name == "BuildingVolume":
			leftover_volumes += 1
	_check(leftover_volumes == 0, "Zero legacy BuildingVolume nodes in WorkshopYard")
	_check(ws.get_node_or_null("Eave") == null and ws.get_node_or_null("EaveContactShadow") == null,
		"No shop cloth awning or EaveContactShadow on Workshop3D")

	# 2. Four independent occluder meshes + always-visible interior/base/chimney + ShadowProxy
	_check(ws.occluder_meshes.size() == 4, "Exactly 4 independent occluder meshes")
	_check(ws.part_boxes.size() == 4, "Exactly 4 occlusion boxes (roof slopes + back/left walls only)")
	for m: MeshInstance3D in [ws.roof_front_mesh, ws.roof_back_mesh, ws.back_wall_mesh, ws.left_wall_mesh]:
		_check(m != null and m.material_override == ws.workshop_material, m.name + " shares workshop_material")
		_check(m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, m.name + " cast_shadow OFF")
	for fixed_m: MeshInstance3D in [ws.base_mesh, ws.chimney_mesh, ws.interior_mesh]:
		_check(fixed_m != null and fixed_m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			fixed_m.name + " exists with cast_shadow OFF")
		var in_boxes := false
		for entry: Dictionary in ws.part_boxes:
			if entry["mesh"] == fixed_m:
				in_boxes = true
		_check(not in_boxes, fixed_m.name + " excluded from occlusion part_boxes")
	_check(ws.shadow_proxy != null and ws.shadow_proxy.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
		"ShadowProxy is SHADOWS_ONLY")

	# 3. Dual UNSHADED hanging lantern cores + single centered OmniLight preserving index 3
	_check(ws.lantern_cores.size() == 2, "Exactly 2 hanging lantern cores under eaves")
	for core: MeshInstance3D in ws.lantern_cores:
		var cmat := core.material_override as StandardMaterial3D
		_check(cmat != null and cmat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED,
			core.get_parent().name + " core is UNSHADED")
		_check(not (core.material_override is ShaderMaterial), core.get_parent().name + " excluded from snow_materials")
	_check(hd.local_lights.size() == 8, "local_lights count preserved at 8 (no double-lighting)")
	var forge_lights := 0
	for lamp: OmniLight3D in hd.local_lights:
		if lamp.global_position.distance_to(ws.get_light_world_position()) < 0.02:
			forge_lights += 1
	_check(forge_lights == 1, "Exactly one TOD lamp at the forge anchor")

	# 4. Shader & snow_mask UV sampling verification
	var mat := ws.workshop_material
	_check(hd.scenery.snowy_materials.has(mat), "workshop_material registered in snow_materials")
	_check(int(mat.get_shader_parameter("surface_kind")) == 7, "surface_kind == 7")
	_check(is_equal_approx(float(mat.get_shader_parameter("snow_slope_threshold")), 0.45), "snow_slope_threshold == 0.45")
	_check(float(mat.get_shader_parameter("shadow_floor")) >= 0.52, "shadow_floor >= 0.52")
	_check(is_equal_approx(float(mat.get_shader_parameter("ambient_wood_floor")), 0.0), "ambient_wood_floor == 0.0")
	_check(mat.get_shader_parameter("eave_shadow_y_band") == Vector2.ZERO, "eave_shadow_y_band disabled (Vector2.ZERO)")
	_check(mat.get_shader_parameter("eave_shadow_xz_rect") == Vector4.ZERO, "eave_shadow_xz_rect disabled (Vector4.ZERO)")
	_check(mat.get_shader_parameter("snow_mask_texture") != null, "snow_mask_texture bound")

	var mask_img := Image.new()
	var mask_ok := mask_img.load(ProjectSettings.globalize_path(ws.SNOW_MASK_PNG_PATH)) == OK
	_check(mask_ok, "workshop_3d_snow_mask.png readable")
	if mask_ok:
		var faces: Dictionary = ws.manifest_data.get("faces", {})
		var rf_uv := Vector2(float(faces["roof_front"]["uv_center"][0]), float(faces["roof_front"]["uv_center"][1]))
		var rb_uv := Vector2(float(faces["roof_back"]["uv_center"][0]), float(faces["roof_back"]["uv_center"][1]))
		var wb_uv := Vector2(float(faces["workbench_top"]["uv_center"][0]), float(faces["workbench_top"]["uv_center"][1]))
		var sign_uv := Vector2(float(faces["hanging_sign"]["uv_center"][0]), float(faces["hanging_sign"]["uv_center"][1]))
		var shelf_uv := Vector2(float(faces["shelf_bottles"]["uv_center"][0]), float(faces["shelf_bottles"]["uv_center"][1]))
		_check(_sample_mask(mask_img, rf_uv) >= 0.99, "snow_mask roof_front UV samples WHITE (>=0.99)")
		_check(_sample_mask(mask_img, rb_uv) >= 0.99, "snow_mask roof_back UV samples WHITE (>=0.99)")
		_check(_sample_mask(mask_img, wb_uv) <= 0.01, "snow_mask workbench_top UV samples BLACK (<=0.01)")
		_check(_sample_mask(mask_img, sign_uv) <= 0.01, "snow_mask hanging_sign UV samples BLACK (<=0.01)")
		_check(_sample_mask(mask_img, shelf_uv) <= 0.01, "snow_mask shelf_bottles UV samples BLACK (<=0.01)")

		# Also verify actual mesh UVs and Godot CW front-facing winding on both roof slopes (prevents flipped-normal snow miss)
		for roof_m: MeshInstance3D in [ws.roof_front_mesh, ws.roof_back_mesh]:
			var roof_arrays := roof_m.mesh.surface_get_arrays(0)
			var roof_verts: PackedVector3Array = roof_arrays[Mesh.ARRAY_VERTEX]
			var roof_uvs: PackedVector2Array = roof_arrays[Mesh.ARRAY_TEX_UV]
			var roof_norms: PackedVector3Array = roof_arrays[Mesh.ARRAY_NORMAL]
			var top_ok := false
			for i in range(0, roof_verts.size(), 3):
				if roof_norms[i].y > 0.9:
					var geo_n := (roof_verts[i + 2] - roof_verts[i]).cross(roof_verts[i + 1] - roof_verts[i])
					_check(geo_n.dot(roof_norms[i]) > 0.0, roof_m.name + " top face has CW front-facing winding")
					_check(_sample_mask(mask_img, roof_uvs[i]) >= 0.99, roof_m.name + " actual top vertex UV samples WHITE")
					top_ok = true
					break
			_check(top_ok, roof_m.name + " top surface normal & winding verified")

	# 5. Per-part independent occlusion & finite-segment boundary tests
	var cam: Camera3D = hd.camera
	var body_h: float = 0.73 * hd.walker_card.scale.y

	# 5a. Clear south road point (965, 345) -> zero occlusion
	village.player.position = hd.mapping.to_pixel(yard.global_position + Vector3(0, 0, 2.30))
	hd.update_view(0.0)
	_check(not ws.is_occluding_target(cam.global_position, hd.walker_card.global_position, body_h),
		"Clear road south of Smithy does not trigger Workshop3D occlusion")
	for m: MeshInstance3D in ws.occluder_meshes:
		_check(is_equal_approx(ws.get_part_opacity(m.name), 1.0), m.name + " opacity stays 1.0 on south road")

	# 5b. Finite-segment check: ray extension hits shed, but finite eye->feet stops in front of shed -> MUST NOT hit
	var feet_clear := ws.to_global(Vector3(0.0, 0.0, 0.85))
	var eye_clear := ws.to_global(Vector3(0.0, 0.70, 2.60))
	_check(not ws.is_occluding_target(eye_clear, feet_clear, body_h),
		"Finite segment stops before shed and does not falsely hit back/roof")

	# 5c. Selective single-part hit: sightline pierces ONLY LeftWallMesh -> only LeftWallMesh fades, others remain 1.0
	var eye_left := ws.to_global(Vector3(-1.35, 0.55, -0.35))
	var feet_left := ws.to_global(Vector3(-0.15, 0.0, -0.35))
	var left_hits := ws.get_occluding_part_names(eye_left, feet_left, 0.80)
	_check(left_hits.has("LeftWallMesh") and not left_hits.has("BackWallMesh") and not left_hits.has("RoofFrontMesh"),
		"Left-side ray selectively hits LeftWallMesh without hitting BackWall/RoofFront: " + str(left_hits))
	for _i in 30:
		ws.update_occlusion(eye_left, feet_left, 0.80, 0.05)
	_check(absf(ws.get_part_opacity("LeftWallMesh") - 0.25) < 0.01, "LeftWallMesh fades to 0.25")
	_check(absf(float(ws.left_wall_mesh.get_instance_shader_parameter("card_opacity")) - 0.25) < 0.01,
		"LeftWallMesh instance card_opacity == 0.25")
	_check(absf(ws.get_part_opacity("BackWallMesh") - 1.0) < 0.01, "Un-hit BackWallMesh stays 1.0")
	_check(absf(ws.get_part_opacity("RoofFrontMesh") - 1.0) < 0.01, "Un-hit RoofFrontMesh stays 1.0")
	for fixed_m: MeshInstance3D in [ws.interior_mesh, ws.base_mesh, ws.chimney_mesh]:
		_check(absf(float(fixed_m.get_instance_shader_parameter("card_opacity")) - 1.0) < 0.01,
			fixed_m.name + " stays 1.0 while occluder fades")

	# 5d. Roof overhang hit while standing deep inside/behind shed under real camera
	var behind_world := ws.to_global(Vector3(-0.10, 0.0, -1.25))
	var behind_px: Vector2 = hd.mapping.to_pixel(behind_world)
	village.player.position = behind_px
	hd.update_view(0.0)
	var behind_hits := ws.get_occluding_part_names(cam.global_position, hd.walker_card.global_position, body_h)
	_check(behind_hits.size() >= 1, "Real camera behind shed triggers occlusion: " + str(behind_hits))
	for _i in 30:
		hd.update_view(0.05)
	for hit_name: String in behind_hits:
		_check(absf(ws.get_part_opacity(hit_name) - 0.25) < 0.01, "Hit part " + hit_name + " converges to 0.25")
	_check(absf(float(ws.interior_mesh.get_instance_shader_parameter("card_opacity")) - 1.0) < 0.01,
		"InteriorMesh remains opaque 1.0 when real camera triggers roof/wall fade")

	# 5e. Leave occlusion zone back to south road -> all 4 parts smoothly recover to 1.0
	village.player.position = hd.mapping.to_pixel(yard.global_position + Vector3(0, 0, 2.30))
	for _i in 40:
		hd.update_view(0.05)
	for m: MeshInstance3D in ws.occluder_meshes:
		_check(absf(ws.get_part_opacity(m.name) - 1.0) < 0.01, m.name + " recovers to 1.0 after leaving")

	village.queue_free()
	await process_frame
	await process_frame
	print("WORKSHOP3D_SMOKE_DONE failures=", failures)
	quit(0 if failures == 0 else 1)

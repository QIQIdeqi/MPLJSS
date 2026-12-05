extends SceneTree

const VIEW := preload("res://scripts/hd_village_view.gd")
const WELL := preload("res://scripts/hd_village_well3d.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS ", message)
	else:
		failures += 1
		printerr("FAIL ", message)

func _run() -> void:
	create_timer(15.0).timeout.connect(func() -> void:
		printerr("FAIL well3d smoke timed out")
		quit(1)
	)
	var scene := load("res://scenes/village.tscn") as PackedScene
	var village := scene.instantiate()
	root.add_child(village)
	await process_frame
	if village.village_view == null:
		village.village_view = VIEW.new()
		village.add_child(village.village_view)
		village.village_view.attach(village)
	village.village_view.set_process(false)
	var hd: Node3D = village.village_view.world_view
	var well := hd.get_node_or_null("GreyfordV2/FullVillage/Well/Well3D") as WELL
	_check(well != null, "village.tscn builds the production well at its V2 landmark")
	if well == null:
		quit(1)
		return
	if _verify_well(village, hd, well) != true:
		_check(false, "well verification did not finish")
	await physics_frame
	if _verify_collision(village) != true:
		_check(false, "physics verification did not finish")
	village.queue_free()
	await process_frame
	await process_frame
	print("WELL3D_SMOKE_DONE failures=", failures)
	quit(0 if failures == 0 else 1)

func _verify_well(village: Node2D, hd: Node3D, well: WELL) -> bool:
	_check(hd.well_3d == well and well.get_parent().get_node_or_null("Card") == null,
		"Well3D replaces legacy well card and BuildingVolume")
	var anchor: Vector3 = hd.mapping.anchors["Well"]
	_check(well.global_position.is_equal_approx(anchor), "well stands at the reference plaza anchor")
	var frame := well.get_node("TimberFrame")
	var rim: MeshInstance3D = well.get_node("StoneRim")
	var water: MeshInstance3D = well.get_node("WaterPlane")
	var bucket: MeshInstance3D = frame.get_node("Bucket")
	var roof := frame.get_node("Canopy")
	var collision: CollisionPolygon2D = village.get_node("WalkBoundaries/V2Collision/WellRim")
	var bounds := rim.get_aabb()
	_check(is_equal_approx(bounds.size.x, 0.58), "rim outer width is 0.58u")
	var rim_vertices: PackedVector3Array = rim.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var inside := true
	var north_bank := PackedVector2Array()
	for point: Array in hd.mapping.layout.paths.north_bank:
		north_bank.append(Vector2(point[0], point[2]))
	north_bank.append(Vector2(34, -11.9))
	north_bank.append(Vector2(-35, -11.9))
	var clear_of_river := true
	for v in rim_vertices:
		var p := rim.to_global(v)
		var pixel: Vector2 = hd.mapping.to_pixel(p)
		inside = inside and Geometry2D.is_point_in_polygon(collision.to_local(pixel), collision.polygon)
		clear_of_river = clear_of_river and Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), north_bank)
	_check(inside and not collision.disabled, "all rim vertices stay inside active WellRim collision")
	_check(clear_of_river, "stonework stays outside the river corridor")

	var highest := 0.0
	var shadows_off := true
	for slope: MeshInstance3D in roof.get_children():
		shadows_off = shadows_off and slope.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var vertices: PackedVector3Array = slope.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for v in vertices:
			highest = maxf(highest, slope.to_global(v).y - well.global_position.y)
	_check(is_equal_approx(highest, 1.02), "canopy reaches the 1.02u reference height")
	_check(shadows_off, "all canopy parts have shadow casting off")

	var material := well.snow_material
	_check(hd.scenery.snowy_materials.has(material) and is_equal_approx(
		float(material.get_shader_parameter("shadow_floor")), 0.55), "snow list and 0.55 shadow floor")
	_check(water.material_override is StandardMaterial3D
		and water.position.y < WELL.RIM_HEIGHT, "water is recessed and uses a separate snow-free material")
	var atlas := WELL.ATLAS.get_image()
	_check(atlas.has_mipmaps(), "well atlas has imported mipmaps")
	var mask := WELL.SNOW_MASK.get_image()
	for mesh: MeshInstance3D in [rim, roof.get_node("NorthSlope"), roof.get_node("SouthSlope"), roof.get_node("RidgeCap")]:
		_verify_snow_faces(mesh, mask, float(material.get_shader_parameter("snow_slope_threshold")))
	_verify_snow_faces(bucket, mask, 0.45, false)
	hd.weather.snow_cover = 1.0
	hd.update_view(0.0)
	_check(is_equal_approx(float(material.get_shader_parameter("snow_cover")), 1.0), "village weather drives full snow")
	hd.weather.snow_cover = 0.0
	hd.update_view(0.0)
	_check(is_zero_approx(float(material.get_shader_parameter("snow_cover"))), "village weather clears snow")

	hd.street_view = true
	var behind := _find_occluded_point(village, hd, well, collision)
	_check(behind != Vector2.ZERO, "street camera fades a well part from walkable ground")
	if behind != Vector2.ZERO:
		print("Well occlusion from walkable pixel ", behind)
		_check(_opacity(rim) == 1.0 and _opacity(bucket) == 1.0, "rim and bucket remain visible behind canopy")
	village.player.position = hd.mapping.to_pixel(anchor + Vector3(0.75, 0, 0.75))
	for i in 25:
		hd.update_view(0.05)
	var recovered := true
	for mesh in well.occluders:
		recovered = recovered and _opacity(mesh) == 1.0
	_check(recovered, "all faded parts recover on leaving the well")
	var post: MeshInstance3D = frame.get_node("LeftPost")
	var eye := post.to_global(Vector3(0, 0, 0.3))
	var feet := post.to_global(Vector3(0, -0.27, -0.3))
	well.update_occlusion(eye, feet, 0.50, 0.0)
	var selective := is_equal_approx(_opacity(post), WELL.FADED_OPACITY)
	for mesh in well.occluders:
		if mesh != post:
			selective = selective and _opacity(mesh) == 1.0
	_check(selective, "a ray through only LeftPost fades only that post")
	well.update_occlusion(eye, post.to_global(Vector3(0, -0.27, 0.15)), 0.50, 0.0)
	_check(_opacity(post) == 1.0, "a segment ending before the post leaves it opaque")
	return true

func _opacity(mesh: MeshInstance3D) -> float:
	return float(mesh.get_instance_shader_parameter("card_opacity"))

func _find_occluded_point(village: Node2D, hd: Node3D, well: WELL,
		collision: CollisionPolygon2D) -> Vector2:
	var center: Vector2 = hd.mapping.to_pixel(well.global_position)
	for dy in range(-116, -25, 4):
		for dx in range(-32, 33, 4):
			var pixel := center + Vector2(dx, dy)
			if Geometry2D.is_point_in_polygon(collision.to_local(pixel), collision.polygon):
				continue
			village.player.position = pixel
			hd.update_view(0.0)
			for mesh in well.occluders:
				if _opacity(mesh) < 1.0:
					return pixel
	return Vector2.ZERO

func _verify_snow_faces(mesh: MeshInstance3D, mask: Image, threshold: float, should_snow := true) -> void:
	var arrays := mesh.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var top_count := 0
	var valid := true
	for i in range(0, vertices.size(), 3):
		var winding := (vertices[i + 2] - vertices[i]).cross(vertices[i + 1] - vertices[i])
		valid = valid and winding.dot(normals[i]) > 0.0
		var top := normals[i].y > 0.9
		var expected := 1.0 if top and should_snow else 0.0
		for sample in [uvs[i], uvs[i + 1], uvs[i + 2], (uvs[i] + uvs[i + 1] + uvs[i + 2]) / 3.0]:
			var p := Vector2i(sample * Vector2(mask.get_size()))
			valid = valid and is_equal_approx(mask.get_pixelv(p).r, expected)
		if top:
			top_count += 1
			if should_snow:
				valid = valid and (mesh.global_basis * normals[i]).normalized().y >= threshold + 0.13
	_check(top_count > 0 and valid, String(mesh.name) + " CW winding, snow slope and actual UV samples")

func _verify_collision(village: Node2D) -> bool:
	var space := village.get_world_2d().direct_space_state
	var center: Vector2 = village.village_layout.to_pixel(village.village_layout.anchors["Well"])
	var query := PhysicsRayQueryParameters2D.create(center + Vector2(0, 53), center)
	query.exclude = [village.player.get_rid()]
	var hit := space.intersect_ray(query)
	var boundaries: StaticBody2D = village.get_node("WalkBoundaries/V2Collision")
	var expected := boundaries.get_node("WellRim")
	_check(not hit.is_empty() and hit["collider"] == boundaries
		and boundaries.shape_owner_get_owner(boundaries.shape_find_owner(hit["shape"])) == expected,
		"2D movement ray hits the V2 well rim")
	return true

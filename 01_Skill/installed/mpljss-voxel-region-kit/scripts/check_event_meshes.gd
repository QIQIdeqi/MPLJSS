extends SceneTree
## Run against project content; tests finite geometry, foot origin, bbox, topology and the shared shader's channel contract.
func _initialize() -> void:
	var failures := 0
	for id in ["greyford_01", "trade_road_02", "manor_03", "pilgrimage_04", "capital_05"]:
		var mesh := load("res://art/hd2d/models/campaign_v5/" + id + "/event.res") as ArrayMesh
		if mesh == null or mesh.get_surface_count() != 1:
			push_error(id + ": missing mesh/surface")
			failures += 1
			continue
		var a := mesh.get_aabb()
		var arrays := mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var fmt := mesh.surface_get_format(0)
		var ok := a.is_finite() and absf(a.position.y) < 0.002 and a.size.y >= 0.49 and a.size.y <= 1.001 and a.size.x <= .701 and a.size.z <= .701 and a.size.z > .15
		ok = ok and (fmt & Mesh.ARRAY_FORMAT_CUSTOM0) != 0 and vertices.size() > 0 and normals.size() == vertices.size() and colors.size() == vertices.size() and indices.size() % 3 == 0
		ok = ok and mesh.has_meta("event_focus") and mesh.has_meta("voxel_count")
		for i in indices:
			if i < 0 or i >= vertices.size():
				ok = false
				break
		if not ok:
			push_error(id + ": invalid authored asset "+str(a))
			failures += 1
		else:
			print(id, " dimensions_m=", a.size, " triangles=", indices.size()/3)
	print("WORLD_EVENT_SITE_NATIVE ", "PASS" if failures == 0 else "FAIL")
	quit(int(failures > 0))

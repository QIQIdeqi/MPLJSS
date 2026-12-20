extends SceneTree
func _initialize():
	var ids := ["greyford_01","trade_road_02","manor_03","pilgrimage_04","capital_05"]
	var roles := ["landmark","boundary","verge"]
	var total := 0
	for id:String in ids:
		for role:String in roles:
			var path := "res://art/hd2d/models/campaign_v5/%s/%s.res" % [id,role]
			var mesh := load(path) as ArrayMesh
			if mesh == null or mesh.get_surface_count()!=1 or mesh.surface_get_array_index_len(0)<6 or not mesh.has_meta("solid_cells"):
				push_error(path); quit(1);return
			var a := mesh.get_aabb()
			if absf(a.position.y)>.001 or not a.has_volume():
				push_error("Bad bounds: "+path);quit(2);return
			print(id,"/",role," bounds=",a.size," tris=",mesh.surface_get_array_index_len(0)/3," solid=",int(mesh.get_meta("voxel_count")));total+=1
	print("CAMPAIGN_NATIVE_READBACK_PASS ",total)
	quit()

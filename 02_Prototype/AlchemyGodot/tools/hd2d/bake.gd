extends SceneTree
## Convert the offline modeller's streams to native compressed ArrayMeshes.
## Shared shader overrides are assigned at instantiation, never copied to disk.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		push_error("Pass the path to the temporary bake directory after --")
		quit(2)
		return
	var dir: String = args[0]
	var catalog = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("catalog.json")))
	if not catalog is Dictionary or catalog.is_empty():
		quit(2)
		return
	for id: String in catalog:
		if ".." in id or id.is_absolute_path() or not _convert(dir, id, catalog[id]):
			push_error("Invalid model: " + id)
			quit(1)
			return
	print("HD2D_MESH_BAKE_PASS ", catalog.size())
	quit()


func _convert(dir: String, id: String, spec: Dictionary) -> bool:
	var stream := FileAccess.open(dir.path_join(id + ".meshdata"), FileAccess.READ)
	if stream == null:
		return false
	var faces := stream.get_32()
	var cells := stream.get_32()
	if faces < 1 or cells < 1 or stream.get_length() != 8 + faces * 248:
		return false
	var size: Array = spec.get("bounds", [])
	var origin: Array = spec.get("grid_origin", [])
	if size.size() != 3 or origin.size() != 3 or spec.get("unit", 0) <= 0:
		return false
	var dims := Vector3i(size[0], size[1], size[2])
	var bits := FileAccess.get_file_as_bytes(dir.path_join(id + ".cells"))
	if dims[dims.min_axis_index()] <= 0 or bits.size() != (dims.x * dims.y * dims.z + 7) >> 3:
		return false
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = stream.get_buffer(faces * 48).to_vector3_array()
	data[Mesh.ARRAY_NORMAL] = stream.get_buffer(faces * 48).to_vector3_array()
	data[Mesh.ARRAY_COLOR] = stream.get_buffer(faces * 64).to_color_array()
	data[Mesh.ARRAY_TEX_UV] = stream.get_buffer(faces * 32).to_vector2_array()
	data[Mesh.ARRAY_CUSTOM0] = stream.get_buffer(faces * 32)
	data[Mesh.ARRAY_INDEX] = stream.get_buffer(faces * 24).to_int32_array()
	var mesh := ArrayMesh.new()
	mesh.resource_name = id
	mesh.set_meta("voxel_count", cells)
	mesh.set_meta("grid_size", dims)
	mesh.set_meta("grid_origin", Vector3(origin[0], origin[1], origin[2]))
	mesh.set_meta("grid_unit", float(spec.unit))
	mesh.set_meta("solid_cells", bits)
	for socket: String in spec.get("sockets", {}):
		var point: Array = spec.sockets[socket]
		if point.size() != 3:
			return false
		mesh.set_meta(socket, Vector3(point[0], point[1], point[2]))
	var channels := Mesh.ARRAY_CUSTOM_RGBA_HALF << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {}, channels)
	if spec.get("shadow_quads", 0) > 0:
		var caster := _caster(dir.path_join(id + ".caster"), int(spec.shadow_quads))
		if caster == null:
			return false
		mesh.set_meta("shadow_shell", caster)
	var path := "res://art/hd2d/models/%s.res" % id
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	return mesh.get_surface_count() == 1 and ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS) == OK


func _caster(path: String, faces: int) -> ArrayMesh:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return null
	var count := file.get_32()
	if count < 3 or file.get_32() != faces or file.get_length() != 8 + count * 12 + faces * 24:
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(count * 12).to_vector3_array()
	arrays[Mesh.ARRAY_INDEX] = file.get_buffer(faces * 24).to_int32_array()
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result if result.get_surface_count() == 1 else null

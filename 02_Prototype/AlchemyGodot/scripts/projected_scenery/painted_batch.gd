extends RefCounted
## Facets authored in source pixels; a single visual, shadow and alpha-aware
## occluder per object. Never create a physics body or recut the source image.
var texture: Texture2D
var _points := PackedVector3Array()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()


func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		uv_a: Vector2, uv_b: Vector2, uv_c: Vector2, uv_d: Vector2) -> void:
	var i := _points.size()
	_points.append_array([a,b,c,d])
	var size := texture.get_size()
	_uv.append_array([uv_a/size,uv_b/size,uv_c/size,uv_d/size])
	_indices.append_array([i,i+1,i+2,i,i+2,i+3])


func patch(a: Vector3, b: Vector3, c: Vector3, d: Vector3, rect: Rect2) -> void:
	face(a,b,c,d,rect.position,Vector2(rect.end.x,rect.position.y),
			rect.end,Vector2(rect.position.x,rect.end.y))


func recipe() -> Dictionary:
	if _points.is_empty():
		return {}
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_INDEX] = _indices
	# The highlights are drawn into the source. Don't light adjacent slices
	# as different shiny blocks or break the ink at a shared edge.
	var normals := PackedVector3Array()
	normals.resize(_points.size())
	normals.fill(Vector3.BACK)
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return {"mesh":mesh, "vertices":_points, "uvs":_uv, "indices":_indices,
		"depth":mesh.get_aabb().size.z}

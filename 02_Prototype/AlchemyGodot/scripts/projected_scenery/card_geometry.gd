extends RefCounted
## Reference sprite -> connected UV mesh. Cached by the appearance/transform
## parameters, not by world position. Geometry is never rebuilt per frame.

const PROFILE := preload("res://scripts/projected_scenery/profile.gd")
const REFERENCE_RAY := Vector3(0, 2.90 / 6.24, 1)
const MAX_MESH_CACHE := 192

var _meshes: Dictionary = {}
var _images: Dictionary[Texture2D, Image] = {}


func image_for(texture: Texture2D) -> Image:
	if not _images.has(texture):
		var bitmap := texture.get_image()
		if bitmap.is_compressed():
			bitmap.decompress()
		_images[texture] = bitmap
	return _images[texture]


func build(source: Sprite3D, profile: StringName) -> Dictionary:
	var bitmap := image_for(source.texture)
	var size := Vector2(bitmap.get_size())
	var used := Rect2(bitmap.get_used_rect())
	if not used.has_area():
		return {}
	var shape: Vector3 = PROFILE.SIZES[profile]
	var axes := source.transform.basis
	var key := [size, used, source.pixel_size, source.offset, source.flip_h, source.flip_v, source.centered, axes, profile]
	if _meshes.has(key):
		return _meshes[key]
	var ray := axes.inverse() * REFERENCE_RAY
	var extent := minf(0.70, used.size.y * source.pixel_size * axes.y.length() * shape.z)
	var steps_x := int(shape.x)
	var steps_y := int(shape.y)
	# Author geometry over the actual ink bounds, preserving exact source UVs,
	# foot registration and horizontal mirroring.
	var rect := used
	if source.flip_h:
		rect.position.x = size.x - used.end.x
	if source.flip_v:
		rect.position.y = size.y - used.end.y
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for row in range(steps_y + 1):
		for col in range(steps_x + 1):
			var p := Vector2(float(col) / steps_x, float(row) / steps_y)
			var px := rect.position + rect.size * p
			var zero := size * 0.5 if source.centered else Vector2(0.0, size.y)
			var bitmap_xy := Vector3((px.x - zero.x + source.offset.x) * source.pixel_size,
					(zero.y - px.y + source.offset.y) * source.pixel_size, 0)
			vertices.append(bitmap_xy + ray * extent * PROFILE.depth(profile, p))
			uvs.append(Vector2(1.0 - px.x / size.x if source.flip_h else px.x / size.x,
					1.0 - px.y / size.y if source.flip_v else px.y / size.y))
			if col > 0 and row > 0:
				var d := row * (steps_x + 1) + col
				var a := d - steps_x - 2
				var b := a + 1
				var c := d - 1
				indices.append_array([a, b, d, a, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	# Preserve the flat illustration's shading; the geometry supplies depth,
	# not a new PBR lighting treatment.
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.BACK)
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var data := {"mesh": mesh, "vertices": vertices, "uvs": uvs, "indices": indices, "depth": extent}
	if _meshes.size() < MAX_MESH_CACHE:
		_meshes[key] = data
	return data

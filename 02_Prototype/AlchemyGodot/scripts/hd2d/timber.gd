extends RefCounted
## Shared construction tools for moving wooden parts and the village joinery.
## Units are metres. Alpha encodes the material in the project's voxel shader.
const VOX := preload("res://scripts/hd2d/voxel.gd")
static var _meshes: Dictionary[StringName, ArrayMesh] = {}


static func _surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	return st


static func box(st: SurfaceTool, center: Vector3, span: Vector3, tone: Color,
		turn := 0.0, axis := Vector3.BACK, metal := false, luminous := false) -> void:
	var basis := Basis(axis, turn)
	var color := Color(tone, 1.0 if luminous else (1.0 / 3.0 if metal else 0.0))
	for face in [[0,2,3,1], [4,5,7,6], [0,4,6,2], [1,3,7,5], [2,6,7,3], [0,1,5,4]]:
		var points: Array[Vector3] = []
		for index: int in face:
			points.append(Vector3(index & 1, (index >> 1) & 1, (index >> 2) & 1) * span)
		var normal := (points[1]-points[0]).cross(points[2]-points[0]).normalized()
		var u := (normal.abs().max_axis_index() + 1) % 3
		var v := (u + 1) % 3
		var n := basis * normal
		for i: int in [0,2,1,0,3,2]:
			var q := points[i]
			st.set_color(color)
			st.set_normal(n)
			st.set_uv(Vector2(1.0 if q.y > 0.0 else 0.82, maxf(n.y, 0.0)))
			st.set_custom(0, Color(q[u], q[v], span[u]-q[u], span[v]-q[v]))
			st.add_vertex(center + basis * (q - span * 0.5))


## Bake each rigid moving part once, independently of its pose and owner.
static func mesh_for(id: StringName, build: Callable) -> ArrayMesh:
	if not _meshes.has(id):
		var st := _surface()
		build.call(st)
		st.index()
		_meshes[id] = st.commit()
	return _meshes[id]


static func piece(parent: Node3D, id: StringName, build: Callable, at := Vector3.ZERO) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.name = id
	model.mesh = mesh_for(id, build)
	model.material_override = VOX.material()
	model.position = at
	parent.add_child(model, true)
	return model

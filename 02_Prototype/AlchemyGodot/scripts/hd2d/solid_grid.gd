extends RefCounted
## Exact, local-space grid traversal for opaque voxel pieces. The mask shares
## the mesh's PackedByteArray. It never participates in gameplay collision.

var _cells: PackedByteArray
var _size: Vector3i
var _origin: Vector3
var _scale: float


func _init(mesh: Mesh) -> void:
	_cells = mesh.get_meta("solid_cells")
	_size = mesh.get_meta("grid_size")
	_origin = mesh.get_meta("grid_origin")
	_scale = 1.0 / float(mesh.get_meta("grid_unit"))


## The caller has already clipped the beginning to the local bounding box.
func blocks(entry: Vector3, target: Vector3) -> bool:
	var start := ((entry - _origin) * _scale).clamp(Vector3.ZERO, Vector3(_size))
	var direction := (target - entry) * _scale
	var step := Vector3i(direction.sign())
	var cell := Vector3i(start).min(_size - Vector3i.ONE)
	var next := Vector3(INF, INF, INF)
	var stride := next
	for axis in 3:
		if step[axis] != 0:
			var face := cell[axis] + int(step[axis] > 0)
			next[axis] = (float(face) - start[axis]) / direction[axis]
			stride[axis] = absf(1.0 / direction[axis])
	# The flattening order is x, y, z, low bit first within each byte.
	var pitch := Vector3i(_size.y * _size.z, _size.z, 1)
	var index := cell.x * pitch.x + cell.y * pitch.y + cell.z
	while true:
		if _cells[index >> 3] & (1 << (index & 7)):
			return true
		var axis := next.min_axis_index()
		if next[axis] > 1.0:
			return false
		cell[axis] += step[axis]
		if cell[axis] < 0 or cell[axis] >= _size[axis]:
			return false
		index += step[axis] * pitch[axis]
		next[axis] += stride[axis]
	return false

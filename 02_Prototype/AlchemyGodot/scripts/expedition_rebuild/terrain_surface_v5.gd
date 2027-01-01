extends RefCounted
## Shared height contract between terrain art, projections and interaction.
## Samples in logical XZ pixels. The authored grid stores cell-center heights.
const MAX_RELIEF_PX := 112.0
const CLIFF := 3

# Mounted grids are immutable until the chunk retires. Validate once and
# share the packed heights. Only cliff-adjacent samples and borders need the general sampler.
var _grid: Dictionary
var _origin: Vector2
var _heights: PackedFloat32Array
var _cliffs: PackedByteArray
var _cell: float
var _last: Vector2i

func _init(grid: Dictionary) -> void:
	_grid = grid
	var heights: PackedFloat32Array = grid.height_px
	var size: Vector2i = grid.size
	_cell = grid.cell_size
	if size.x < 2 or size.y < 2 or heights.size() != size.x * size.y or _cell <= 0.0:
		return
	if grid.has("height_tags") and grid.height_tags.size() == heights.size() and grid.height_tags.has(CLIFF):
		_cliffs = grid.height_tags
	_heights = heights
	_origin = grid.origin
	_last = size - Vector2i.ONE

# The field entry point already rejects non-finite coordinates.
func sample(world: Vector2) -> float:
	if _heights.is_empty():
		return sample_grid(_grid, world)
	var q := (world - _origin) / _cell - Vector2(0.5, 0.5)
	var r := Vector2i(q.floor())
	if r.x < 0 or r.y < 0 or r.x >= _last.x or r.y >= _last.y:
		return sample_grid(_grid, world)
	var width := _last.x + 1
	var a := r.x + r.y * width
	var c := a + width
	# The root is one of these four cells. A cliff elsewhere in the
	# chunk cannot affect this sample. Keep exact edge handling below.
	if not _cliffs.is_empty() and (_cliffs[a] == CLIFF or _cliffs[a+1] == CLIFF \
			or _cliffs[c] == CLIFF or _cliffs[c+1] == CLIFF):
		return sample_grid(_grid, world)
	var f := q - Vector2(r)
	return lerpf(lerpf(_heights[a], _heights[a+1], f.x), lerpf(_heights[c], _heights[c+1], f.x), f.y)


static func sample_grid(grid: Dictionary, world: Vector2, keep_step := true) -> float:
	if not grid.has("height_px") or not world.is_finite():
		return 0.0
	var heights: PackedFloat32Array = grid.height_px
	if heights.is_empty():
		return 0.0
	var size: Vector2i = grid.size
	var cell: float = grid.cell_size
	if size.x < 1 or size.y < 1 or heights.size() != size.x * size.y or cell <= 0.0:
		return 0.0
	var local: Vector2 = (world - grid.origin) / cell
	var q := (local - Vector2(0.5,0.5)).clamp(Vector2.ZERO, Vector2(size-Vector2i.ONE))
	var r := Vector2i(q.floor())
	var end := (r + Vector2i.ONE).min(size-Vector2i.ONE)
	var f := q - Vector2(r)
	var a := r.x + r.y * size.x
	var b := end.x + r.y * size.x
	var c := r.x + end.y * size.x
	var d := end.x + end.y * size.x
	var top_left := heights[a]
	var top_right := heights[b]
	var low_left := heights[c]
	var low_right := heights[d]
	# A flat patch needs neither a cliff correction nor interpolation.
	# The clamped root always lies among the four corner samples.
	if top_left == top_right and top_left == low_left and top_left == low_right:
		return top_left
	if keep_step and grid.has("height_tags"):
		var tags: PackedByteArray = grid.height_tags
		if tags.size() == heights.size():
			# Preserve sharp cliffs at the original root cell. Neighbour values
			# already loaded above are also used on the continuous path.
			var current := Vector2i(local.floor()).clamp(Vector2i.ZERO,size-Vector2i.ONE)
			var root := current.x + current.y * size.x
			var h := heights[root]
			var cliff := tags[root] == CLIFF
			if (cliff or tags[a] == CLIFF) and absf(h-top_left) > 18.0:
				top_left = h
			if (cliff or tags[b] == CLIFF) and absf(h-top_right) > 18.0:
				top_right = h
			if (cliff or tags[c] == CLIFF) and absf(h-low_left) > 18.0:
				low_left = h
			if (cliff or tags[d] == CLIFF) and absf(h-low_right) > 18.0:
				low_right = h
	return lerpf(lerpf(top_left,top_right,f.x),lerpf(low_left,low_right,f.x),f.y)

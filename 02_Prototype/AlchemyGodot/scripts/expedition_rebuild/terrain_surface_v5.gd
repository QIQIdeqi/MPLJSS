extends RefCounted
## Shared height contract between terrain art, projections and interaction.
## Samples in logical XZ pixels. The authored grid stores cell-center heights.
const MAX_RELIEF_PX := 112.0
const CLIFF := 3

static func sample_grid(grid: Dictionary, world: Vector2, keep_step := true) -> float:
	var heights: PackedFloat32Array = grid.get("height_px", PackedFloat32Array())
	if heights.is_empty() or not world.is_finite():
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
	var tags: PackedByteArray = grid.get("height_tags", PackedByteArray())
	var current := Vector2i(local.floor()).clamp(Vector2i.ZERO,size-Vector2i.ONE)
	var root := current.x + current.y*size.x
	var discontinuity := keep_step and tags.size() == heights.size()
	var top_left := _height(heights,tags,root,r.x+r.y*size.x,discontinuity)
	var top_right := _height(heights,tags,root,end.x+r.y*size.x,discontinuity)
	var low_left := _height(heights,tags,root,r.x+end.y*size.x,discontinuity)
	var low_right := _height(heights,tags,root,end.x+end.y*size.x,discontinuity)
	return lerpf(lerpf(top_left,top_right,f.x),lerpf(low_left,low_right,f.x),f.y)

static func _height(heights: PackedFloat32Array, tags: PackedByteArray, root: int, at: int, keep_step: bool) -> float:
	if keep_step and (tags[root] == CLIFF or tags[at] == CLIFF) and absf(heights[root]-heights[at]) > 18.0:
		return heights[root]
	return heights[at]

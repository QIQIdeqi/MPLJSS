extends RefCounted
## Navigation has no SceneTree/physics/rendering dependencies. The building
## thread owns these grids until it hands them to the main-thread chase loop.

static func build(space: RefCounted, radius: float, solids: Array[Rect2] = []) -> AStarGrid2D:
	var finder := AStarGrid2D.new()
	finder.region = Rect2i(Vector2i.ZERO, space.dims)
	finder.cell_size = Vector2.ONE * float(space.cell)
	finder.offset = space.origin + Vector2.ONE * float(space.cell) * 0.5
	finder.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	finder.update()
	if radius <= float(space.cell) * .5:
		# A circle this small stays within its center tile, so collision's
		# existing solid-rectangle decomposition gives the identical mask.
		if solids.is_empty():
			solids = space.solid_rectangles(false)
		for r: Rect2 in solids:
			finder.fill_solid_region(Rect2i(Vector2i(((r.position - Vector2(space.origin)) / float(space.cell)).round()), Vector2i((r.size / float(space.cell)).round())))
		return finder

	# A radius of 28 in 24px cells intersects precisely the nine adjacent
	# cells at a cell center. Retain the exact geometry for other radii.
	var span := float(space.cell)
	var adjacent_only := radius > span * sqrt(.5) and radius <= span * 1.5
	var cells: PackedByteArray = space.cells
	var w: int = space.dims.x
	var h: int = space.dims.y
	# Fill runs, rather than issuing one native call per blocked tile.
	for y in h:
		var start := -1
		for x in range(w + 1):
			var solid := false
			if x < w:
				if adjacent_only:
					# Wider actors cannot enter the unloaded neighbour's edge.
					if x == 0 or x == w - 1 or y == 0 or y == h - 1:
						solid = true
					else:
						var i := y * w + x
						solid = (cells[i - w - 1] & cells[i - w] & cells[i - w + 1] \
							& cells[i - 1] & cells[i] & cells[i + 1] \
							& cells[i + w - 1] & cells[i + w] & cells[i + w + 1]) == 0
				else:
					solid = not space.clear_at(space.cell_center(Vector2i(x, y)), radius)
			if solid and start < 0:
				start = x
			elif not solid and start >= 0:
				finder.fill_solid_region(Rect2i(start, y, x - start, 1))
				start = -1
	return finder

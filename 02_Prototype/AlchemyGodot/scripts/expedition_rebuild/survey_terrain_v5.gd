extends RefCounted
## One cached texel per collision cell; no neighbour loads or gameplay RNG.
## The same immutable page is sampled by the compact HUD and the full survey.
const INK := Color("#111e1c")
const RIM := Color("#e5d7a7")
const MOUTH := Color("#9f9e69")
const TRAIL := Color("#c7ac73")
const WAY := Color("#c0955b")
const WATER := Color("#285565")
const COPSE := Color("#233f32")
const SLATE := Color("#404940")
const EARTH := Color("#543e2b")


static func capture(chunk: Dictionary, ground: Color) -> Dictionary:
	var grid: Dictionary = chunk.get("grid", {})
	var n: Vector2i = grid.get("size", Vector2i.ZERO)
	var cell := float(grid.get("cell_size", 24.0))
	var origin: Vector2 = grid.get("origin", Vector2.ZERO)
	var mask: PackedByteArray = grid.get("open", PackedByteArray())
	if n.x < 1 or n.y < 1 or mask.size() != n.x*n.y or cell <= 0.0:
		return {}
	var image := raster(chunk,ground,mask,n,origin,cell)
	return {
		"picture": ImageTexture.create_from_image(image),
		"world": Rect2(origin, Vector2(n)*cell),
		"label": String(chunk.get("label","封闭试炼场")),
		"landmarks": chunk.get("terrain_marks", []),
		"edges": contours(mask,n)
	}


static func raster(chunk: Dictionary, ground: Color, mask: PackedByteArray, n: Vector2i, origin: Vector2, cell: float) -> Image:
	var image := Image.create_empty(n.x,n.y,false,Image.FORMAT_RGBA8)
	var tint := ground.lightened(0.08)
	var variation := FastNoiseLite.new()
	variation.seed = int(chunk.get("seed",0))
	variation.frequency = 0.32
	variation.fractal_octaves = 2
	var offset := origin / cell
	for y in n.y:
		for x in n.x:
			var i := x + y*n.x
			# No tile backdrop: fade blocked cells to the map base over two
			# texels. Open approaches, including unseen exits, stay opaque.
			var lit := (y > 0 and mask[i-n.x]) or (x > 0 and mask[i-1])
			var shadow := (y+1 < n.y and mask[i+n.x]) or (x+1 < n.x and mask[i+1])
			var alpha := 1.0
			if not mask[i] and not lit and not shadow:
				var near_x := (x > 1 and mask[i-2]) or (x+2 < n.x and mask[i+2])
				var near_y := (y > 1 and mask[i-2*n.x]) or (y+2 < n.y and mask[i+2*n.x])
				if not near_x and not near_y:
					continue
				alpha = 0.42
			var grain := variation.get_noise_2d(offset.x + x, offset.y + y)
			# A short palette in coherent patches, not independent pixel noise.
			var step := roundf(grain * 4.0)
			var color: Color
			if mask[i]:
				color = tint * (1.0 + step * 0.027)
			else:
				var face := 1.24 if lit else (0.80 if shadow else 1.0)
				color = SLATE.lerp(ground,0.15) * (face + step*0.028)
			color.a = alpha
			image.set_pixel(x,y,color)
	_features(image,chunk,mask,origin,cell)
	_paths(image,chunk,mask,origin,cell)
	_relief_tint(image,chunk.get("grid",{}),mask)
	_mouths(image,chunk,mask)
	return image


static func _relief_tint(image: Image, grid: Dictionary, mask: PackedByteArray) -> void:
	var height_px: PackedFloat32Array = grid.get("height_px",PackedFloat32Array())
	if height_px.is_empty() or height_px.size() != mask.size():
		return
	var stride := image.get_width()
	for i in height_px.size():
		if not mask[i]:
			continue
		var h := height_px[i]
		# Discrete shades read as relief without creating new paths or
		# competing with the existing high-contrast marker silhouettes.
		var step := roundf(h / 18.0)
		if step == 0:
			continue
		var p := Vector2i(i%stride,int(i/stride))
		var color := image.get_pixelv(p)
		var tint := color.lightened(minf(step*.035,.16)) if step > 0.0 \
			else color.darkened(minf(-step*.045,.11))
		image.set_pixelv(p,tint)


static func _features(image: Image, chunk: Dictionary, mask: PackedByteArray, origin: Vector2, cell: float) -> void:
	var n := image.get_size()
	for mark: Dictionary in chunk.get("terrain_marks",[]):
		var water: bool = mark.kind in ["river","stream","water","watercourse"]
		var trees: bool = mark.kind in ["giant_tree","giant_oak","forest","woods","tree_island"]
		if not water and not trees:
			continue
		var area: Rect2 = mark.bounds
		if not area.has_area():
			continue
		var start := Vector2i(((area.position-origin)/cell).floor()).max(Vector2i.ZERO)
		var end := Vector2i(((area.end-origin)/cell).ceil()).min(n)
		for y in range(start.y,end.y):
			for x in range(start.x,end.x):
				if mask[x+y*n.x]:
					continue
				var radial := ((Vector2(x+0.5,y+0.5)*cell+origin-area.get_center())/(area.size*0.5)).length_squared()
				if radial > 1.1:
					continue
				var color := WATER if water else COPSE
				var base := image.get_pixel(x,y)
				var shade := base.g
				color = color.lightened(maxf(0.0,shade-0.21)*0.75)
				color.a = base.a
				image.set_pixel(x,y,color)
	for prop: Dictionary in chunk.get("dressing_props",[]):
		var footprint: Rect2i = Rect2i(Vector2i.ZERO,n).intersection(prop.cells)
		for y in range(footprint.position.y,footprint.end.y):
			for x in range(footprint.position.x,footprint.end.x):
				if not mask[x+y*n.x]:
					image.set_pixel(x,y,Color(EARTH,image.get_pixel(x,y).a))


static func _paths(image: Image, chunk: Dictionary, mask: PackedByteArray, origin: Vector2, cell: float) -> void:
	var n := image.get_size()
	for path: Dictionary in chunk.get("paths",[]):
		var points: PackedVector2Array = path.points
		var widths: PackedFloat32Array = path.get("widths",PackedFloat32Array())
		var crossing: bool = path.get("kind","") == "causeway"
		for j in range(points.size()-1):
			var a := (points[j]-origin)/cell
			var b := (points[j+1]-origin)/cell
			var radius := clampf(widths[j]*0.125/cell,0.8,2.3) if j < widths.size() else 0.8
			var start := Vector2i((a.min(b)-Vector2.ONE*radius).floor()).max(Vector2i.ZERO)
			var end := Vector2i((a.max(b)+Vector2.ONE*radius).ceil()).min(n)
			for y in range(start.y,end.y):
				for x in range(start.x,end.x):
					if not mask[x+y*n.x]:
						continue
					var p := Vector2(x+0.5,y+0.5)
					var closest := Geometry2D.get_closest_point_to_segment(p,a,b)
					if p.distance_squared_to(closest) <= radius*radius:
						image.set_pixel(x,y,WAY if crossing else TRAIL)


static func _mouths(image: Image, chunk: Dictionary, mask: PackedByteArray) -> void:
	# The contract is shared by both signed chunks, even if the neighbour
	# has never been visited. Only tint the local, genuinely open approach.
	var n := image.get_size()
	var seams: Dictionary = chunk.get("seams",{})
	for direction: Vector2i in seams:
		var seam: Dictionary = seams[direction]
		var center: Vector2i = seam.cell
		var half := int(seam.width_cells) >> 1
		var side := Vector2i(-direction.y,direction.x)
		for depth in 7:
			for t in range(-half,half+1):
				var q := center + side*t - direction*depth
				if not Rect2i(Vector2i.ZERO,n).has_point(q) or not mask[q.x+q.y*n.x]:
					continue
				image.set_pixelv(q,image.get_pixelv(q).lerp(MOUTH,1.0-smoothstep(0.0,7.0,depth)))


static func contours(mask: PackedByteArray, n: Vector2i) -> Array[PackedVector2Array]:
	# Four inward-facing batches. Merge touching collinear edges only when
	# the walkable side agrees. No synthetic wall at the outside of a chunk:
	# both boundary rows are identical by terrain_chunk_v5._enforce_apertures.
	var runs: Array[PackedVector2Array] = [PackedVector2Array(),PackedVector2Array(),
			PackedVector2Array(),PackedVector2Array()]
	for axis in 2:
		var across := 1 if axis == 0 else n.x
		var along := n.x if axis == 0 else 1
		var span := n.y if axis == 0 else n.x
		for boundary in range(1,n[axis]):
			var previous := 0
			var start := 0
			for t in span+1:
				var i := boundary*across + t*along
				var side := int(mask[i] != 0)-int(mask[i-across] != 0) if t < span else 0
				if side == previous:
					continue
				if previous:
					var index := axis*2 + int(previous > 0)
					runs[index].append(Vector2(boundary,start) if axis == 0 else Vector2(start,boundary))
					runs[index].append(Vector2(boundary,t) if axis == 0 else Vector2(t,boundary))
				previous = side
				start = t
	return runs


static func draw_edges(canvas: Control, edges: Array, crop: Rect2, target: Rect2) -> void:
	var ratio := target.size / crop.size
	var scale := minf(ratio.x,ratio.y)
	var transform := Transform2D(Vector2.RIGHT*ratio.x, Vector2.DOWN*ratio.y,target.position - crop.position*ratio)
	var stroke := clampf(scale * 0.49, 0.7, 2.25)
	var lip := clampf(scale * 0.21, 0.43, 1.05)
	var inside := PackedVector2Array()
	var outline := PackedVector2Array()
	for k in edges.size():
		var segments: PackedVector2Array = edges[k]
		var shift: Vector2 = [Vector2.LEFT,Vector2.RIGHT,Vector2.UP,Vector2.DOWN][k] * (stroke+lip)*0.5
		for i in range(0,segments.size(),2):
			var a := segments[i].max(crop.position)
			var b := segments[i+1].min(crop.end)
			if a.x > b.x or a.y > b.y or a == b:
				continue
			a = transform * a
			b = transform * b
			outline.append(a)
			outline.append(b)
			if scale >= 1.9:
				inside.append((a+shift).clamp(target.position,target.end))
				inside.append((b+shift).clamp(target.position,target.end))
	if not inside.is_empty():
		canvas.draw_multiline(inside, RIM, lip)
	if not outline.is_empty():
		canvas.draw_multiline(outline, INK, stroke)

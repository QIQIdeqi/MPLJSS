extends RefCounted
## A small world-space coverage map softens stone/earth boundaries in pigment
## only. It is generated from the live cut polygons, including survey edits.
## No overlay meshes, transparency, readbacks or per-frame texture updates.
const DENSITY := 16
const SIZE := Vector2i(48, 32) * DENSITY
enum Layer { ROAD, EAVE, DRIFT }


static func bind(full: Node3D, materials: Array, landmarks: Dictionary) -> void:
	# One mipmapped read: earth, paving, eave shelter, wall drift.
	var colors := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	colors.fill(Color(0, 0, 0, 0))
	for tile: Node in full.get_children():
		if not tile.has_meta("paving_cells") or not tile.has_meta("high_gate_floor"):
			continue
		if tile.name == &"QuietGarden":
			continue
		var tint := Color(Color.GREEN if tile.get_meta("paving_stone") else Color.RED, 0.0)
		for polygon: PackedVector2Array in tile.get_meta("paving_cells"):
			_paint(colors, polygon, Layer.ROAD, tint)
	for id in landmarks:
		if id in ["Well", "Runegate"]:
			continue
		# Project the main shell in its own orientation, excluding signs and rotors.
		var largest := 0.0
		var roof := PackedVector2Array()
		for mesh: MeshInstance3D in landmarks[id].find_children("*", "MeshInstance3D", true, false):
			var box := mesh.get_aabb()
			if not mesh.is_visible_in_tree() or box.size.x * box.size.z <= largest or box.size.y < .8:
				continue
			largest = box.size.x * box.size.z
			roof.clear()
			for corner in [0, 1, 5, 4]:
				var p := full.to_local(mesh.to_global(box.get_endpoint(corner)))
				roof.append(Vector2(p.x, p.z))
		if not roof.is_empty():
			_paint(colors, roof, Layer.EAVE)
	for wall: Dictionary in full.layout.get("walls", []) + full.layout.get("masonry", []):
		var path: PackedVector3Array = full.points(wall.points)
		for i in range(1, path.size()):
			var a := Vector2(path[i-1].x, path[i-1].z)
			var b := Vector2(path[i].x, path[i].z)
			var side := a.direction_to(b).orthogonal() * .32
			_paint(colors, PackedVector2Array([a-side,b-side,b+side,a+side]), Layer.DRIFT)
	colors.generate_mipmaps()
	var map := ImageTexture.create_from_image(colors)
	var targets := PackedVector2Array()
	for row: Dictionary in full.layout.props:
		if str(row.model).trim_prefix("greyford/").begins_with("straw_"):
			targets.append(Vector2(row.at[0], row.at[2]))
	var center: Vector3 = full.get_node("Well").position
	for mat: ShaderMaterial in materials:
		mat.set_shader_parameter("street_coverage", map)
		mat.set_shader_parameter("street_span", Vector2(SIZE) / DENSITY)
		mat.set_shader_parameter("well_center", Vector2(center.x, center.z))
		if targets.size() == 3:
			mat.set_shader_parameter("drill_targets", targets)
			mat.set_shader_parameter("practice_marks", true)


static func _paint(image: Image, polygon: PackedVector2Array, layer: Layer, tint := Color.BLACK) -> void:
	var outline := PackedVector2Array()
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for p in polygon:
		outline.append(p * DENSITY + Vector2(SIZE)*.5)
		bounds = bounds.expand(p)
	var y0 := maxi(0, floori(bounds.position.y * DENSITY + SIZE.y*.5))
	var y1 := mini(SIZE.y, ceili(bounds.end.y * DENSITY + SIZE.y*.5))
	for y in range(y0, y1):
		var hits := PackedFloat32Array()
		for i in outline.size():
			var a := outline[i-1]
			var b := outline[i]
			if (a.y <= y+.5) != (b.y <= y+.5):
				hits.append(lerpf(a.x,b.x,inverse_lerp(a.y,b.y,y+.5)))
		hits.sort()
		for i in range(1, hits.size(), 2):
			var left := maxi(0, roundi(hits[i-1]))
			var right := mini(SIZE.x, roundi(hits[i]))
			if layer != Layer.ROAD:
				for x in range(left, right):
					var pixel := image.get_pixel(x, y)
					if layer == Layer.EAVE:
						pixel.b = 1.0
					else:
						pixel.a = 1.0
					image.set_pixel(x, y, pixel)
			elif right > left:
				image.fill_rect(Rect2i(left, y, right-left, 1), tint)

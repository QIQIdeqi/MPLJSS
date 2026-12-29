extends RefCounted
## A small world-space coverage map softens stone/earth boundaries in pigment
## only. It is generated from the live cut polygons, including survey edits.
## No overlay meshes, transparency, readbacks or per-frame texture updates.
const DENSITY := 16
const SIZE := Vector2i(48, 32) * DENSITY


static func bind(full: Node3D, materials: Array) -> void:
	var colors := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RG8)
	for tile: Node in full.get_children():
		if not tile.has_meta("paving_cells") or not tile.has_meta("high_gate_floor"):
			continue
		if tile.name == &"QuietGarden":
			continue
		var tint := Color.GREEN if tile.get_meta("paving_stone") else Color.RED
		for polygon: PackedVector2Array in tile.get_meta("paving_cells"):
			_paint(colors, polygon, tint)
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


static func _paint(image: Image, polygon: PackedVector2Array, tint: Color) -> void:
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
			if right > left:
				image.fill_rect(Rect2i(left, y, right-left, 1), tint)

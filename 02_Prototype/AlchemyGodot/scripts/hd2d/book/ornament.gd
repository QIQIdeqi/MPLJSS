extends RefCounted
## Cut brass tips, chased leaves and a recessed pause medallion. All
## decoration is rendered in the existing controls' local drawing space.
const F := preload("res://scripts/hd2d/folio.gd")
const LOW := Color("#563a26")
const COPPER := Color("#996334")
const METAL := Color("#d3a456")
const LIT := Color("#ffecac")


static func draw_clasps(sheet: Control) -> void:
	var area := Rect2(Vector2.ZERO, sheet.size)
	sheet.draw_rect(area.grow(-3.5), Color("#76452687"), false)
	sheet.draw_rect(area.grow(-4.5), Color("#ffefb886"), false)
	for x: int in [1, -1]:
		for y: int in [1, -1]:
			var p := Vector2(0 if x > 0 else sheet.size.x, 0 if y > 0 else sheet.size.y)
			sheet.draw_set_transform(p, 0.0, Vector2(x, y))
			_tip(sheet)
			_vine(sheet)
			sheet.draw_set_transform(p, PI / 2.0, Vector2(y, -x))
			_vine(sheet)
	sheet.draw_set_transform(Vector2.ZERO)


static func _tip(sheet: Control) -> void:
	var cut := PackedVector2Array([Vector2.ZERO, Vector2(43,0), Vector2(43,7), Vector2(31,7),
		Vector2(27,11), Vector2(23,11), Vector2(11,23), Vector2(11,27),
		Vector2(7,31), Vector2(7,43), Vector2(0,43)])
	var shadow := Transform2D(0.0, Vector2(1,2))
	sheet.draw_colored_polygon(shadow * cut, Color("#42251565"))
	sheet.draw_colored_polygon(cut, COPPER)
	sheet.draw_polyline(cut, LOW, 2)
	sheet.draw_polyline(PackedVector2Array([Vector2(40,2),Vector2(2,2),Vector2(2,40)]), LIT, 2)
	sheet.draw_polyline(PackedVector2Array([Vector2(25,7),Vector2(7,7),Vector2(7,25)]), METAL, 5)
	var pin := Vector2(11,11)
	F.diamond(sheet, pin, 10, LOW)
	F.diamond(sheet, pin, 8, METAL)
	F.diamond(sheet, pin, 6, Color("#423029"))
	F.diamond(sheet, pin, 3, LIT)
	for axis in [Vector2.RIGHT, Vector2.DOWN]:
		var rivet: Vector2 = pin + axis * 11 - Vector2(axis.y, axis.x) * 4
		F.diamond(sheet, rivet, 3, LOW)
		F.diamond(sheet, rivet - Vector2(0,1), 2, LIT)


static func _vine(sheet: Control) -> void:
	# Mirror the same cut-out on both legs of the corner.
	sheet.draw_line(Vector2(31,4), Vector2(93,4), COPPER, 2)
	sheet.draw_line(Vector2(33,3), Vector2(82,3), LIT)
	var leaf := PackedVector2Array([Vector2(27,6),Vector2(34,12),Vector2(44,13),
		Vector2(50,11),Vector2(41,10),Vector2(37,6)])
	sheet.draw_colored_polygon(leaf, METAL)
	sheet.draw_polyline(leaf, LOW)
	sheet.draw_line(Vector2(35,9), Vector2(45,12), LIT)
	for p: Vector2 in [Vector2(54,5), Vector2(75,4)]:
		F.diamond(sheet, p, 4, LOW)
		F.diamond(sheet, p, 3, METAL)
		F.diamond(sheet, p, 1.5, LIT)


static func draw_dialog(node: Control, paused: bool) -> void:
	var area := Rect2(Vector2.ZERO, node.size).grow(24)
	var rim := F.box(Color("#24150f"), F.BRASS, 9)
	rim.shadow_size = 16
	rim.shadow_color = Color("#160805aa")
	node.draw_style_box(rim, area)
	node.draw_style_box(F.box(Color.TRANSPARENT, Color("#584d3f"), 5), area.grow(-6))
	F.corners(node, -15.0, 31.0)
	for y: float in [area.position.y + 6, area.end.y - 6]:
		var centre := Vector2(node.size.x * 0.5, y)
		node.draw_line(centre - Vector2(75,0), centre + Vector2(75,0), F.BRASS)
		F.diamond(node, centre, 11, F.DEEP)
		F.diamond(node, centre, 7, F.GOLD)
		F.diamond(node, centre, 5, F.DEEP)
		F.diamond(node, centre, 2, F.GOLD)
	if not paused:
		return
	var seal := Vector2(node.size.x * 0.5, 50)
	node.draw_circle(seal, 38, F.INK)
	node.draw_arc(seal, 38, 0.0, TAU, 96, F.LINE, 1.5, true)
	node.draw_arc(seal, 34, 0.0, TAU, 96, F.BRASS, 1.0, true)
	for axis: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		F.diamond(node, seal + axis * 38, 4, F.GOLD)
		if axis.x != 0:
			node.draw_line(seal + axis * 48, seal + axis * 163, F.LINE)
			node.draw_line(seal + axis * 55, seal + axis * 96, F.BRASS)
			for r: int in [54, 67, 80]:
				var point := seal + axis * r
				for side: int in [-1,1]:
					var v := Vector2(0, side)
					node.draw_colored_polygon(PackedVector2Array([point, point + axis * 6 + v * 6,
						point + axis * 15 + v * 8, point + axis * 9 + v * 2]), F.BRASS)
			F.diamond(node, seal + axis * 115, 3, F.GOLD)

extends RefCounted
## The chart frame owns no exploration state. Coordinates, terrain and
## marker hit areas stay in the survey's unscaled local drawing space.
const F := preload("res://scripts/hd2d/folio.gd")
const RELIEF := preload("res://scripts/hd2d/cartography/relief.gd")
const LEGEND := [
	["player","莉莉塔"], ["event","世界事件"], ["objective","事件目标"],
	["boss_gate","首领门"], ["elite","首领与精英"], ["collect","重要素材"], ["return_gate","离开首领房"],
]
const LINE := Color("#455052")
const DIM := Color("#acbcbf")
const SURFACE := Color("#102631")


static func frame(size: Vector2) -> Rect2:
	var edge := clampf(roundf(size.y * 0.05), 12, 45)
	var padding := 14 if size.x < 860 else 24
	var rail := clampf(roundf(size.x * 0.17), 184, 238)
	var top := 58 if size.y < 640 else 78
	var bottom := 43 if size.y < 640 else 54
	return Rect2(Vector2.ZERO, size).grow(-edge).grow_individual(
			-padding - rail, -top, -padding, -bottom)


static func draw_page(chart: Control, font: Font, close: String) -> Rect2:
	var size := chart.size
	var plate := frame(size)
	var edge := clampf(roundf(size.y * 0.05), 12, 45)
	var outer := Rect2(Vector2.ZERO, size).grow(-edge)
	var narrow := size.x < 860
	var pad := 14 if narrow else 24
	var x0 := outer.position.x + pad
	var x1 := outer.end.x - pad
	var header_y := roundf((outer.position.y + plate.position.y) * 0.5) + 1
	var footer_y := roundf((outer.end.y + plate.end.y) * 0.5)
	var display := F.display_font()
	chart.draw_rect(Rect2(Vector2.ZERO, size), Color("#040f1eda"))
	chart.draw_style_box(F.box(Color("#0a1c29fb"), F.BRASS, 9), outer)
	chart.draw_style_box(F.box(Color.TRANSPARENT, Color("#594934"), 5), outer.grow(-6))
	F.corners(chart, edge + 10, 25)
	_compass(chart, Vector2(x0 + 20, header_y), 18 if size.y < 640 else 22)
	chart.draw_string(display, Vector2(x0 + 54, header_y + 9), "实地通行图",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 24 if narrow else 29, F.PAPER)
	var key_width := font.get_string_size(close, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 28
	var keycap := Rect2(x1 - key_width, header_y - 15, key_width, 31)
	chart.draw_style_box(F.box(F.INK, F.LINE, 4), keycap)
	chart.draw_string(font, keycap.position + Vector2(0, 21), close,
		HORIZONTAL_ALIGNMENT_CENTER, key_width, 16, F.GOLD)
	if not narrow:
		var nameplate := Vector2(x0 + 226, header_y)
		F.diamond(chart, nameplate, 4, F.BRASS)
		chart.draw_string(display, nameplate + Vector2(17, 6), chart.hud_region(),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 20, F.MINT)
	var field: Node2D = chart.field
	var feet: Vector2 = field.player.position
	var coords := "X  %d     Y  %d" % [roundi(feet.x), roundi(feet.y)]
	var key: Vector2i = field.active_key
	var sector := "地块  %d, %d" % [key.x, key.y]
	var legend := "地图种子  #%d" % field.field_seed
	chart.draw_string(font, Vector2(x0, footer_y + 5), sector, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DIM)
	chart.draw_string(font, Vector2(plate.position.x, footer_y + 5), coords, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DIM)
	chart.draw_string(font, Vector2(x1 - 228, footer_y + 5), legend, HORIZONTAL_ALIGNMENT_RIGHT, 228, 14, DIM)
	# Keep the entire legend clear of the optional debug tab on the left.
	var key_x := maxf(x0, 84.0)
	_key(chart, font, Rect2(key_x, plate.position.y, plate.position.x - key_x - 18, plate.size.y))
	chart.draw_style_box(F.box(SURFACE, F.LINE, 3), plate.grow(2))
	_grid(chart, plate)
	return plate


static func _key(chart: Control, font: Font, area: Rect2) -> void:
	var small := area.size.y < 420 or area.size.x < 136
	var x := area.position.x
	var y := area.position.y
	chart.draw_string(F.display_font(), Vector2(x + 5, y + 22), "地标", HORIZONTAL_ALIGNMENT_LEFT,
			-1, 19, F.GOLD)
	chart.draw_line(Vector2(x + 58, y + 15), Vector2(area.end.x - 3, y + 15), LINE)
	var row := clampf(floorf((area.size.y - 108.0) / LEGEND.size()), 24.0, 58.0)
	var icon := 20 if small else 26
	for i: int in LEGEND.size():
		var cy := y + 39 + row * (i + 0.5)
		var at := Vector2(x + 16, cy).round()
		chart._draw_icon(chart, LEGEND[i][0], Rect2(at - Vector2.ONE * (icon / 2.0), Vector2.ONE * icon), F.GOLD)
		chart.draw_string(font, at + Vector2(24, 6), LEGEND[i][1],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14 if small else 16, F.PAPER)
	if area.size.y < 296:
		return
	y = area.end.y - 38
	chart.draw_line(Vector2(x + 4, y - 17), Vector2(area.end.x, y - 17), LINE)
	for i in 12:
		var width := (area.size.x - 4) / 12.0
		var tint := RELIEF.LOW.lerp(RELIEF.HIGH, float(i) / 11)
		chart.draw_rect(Rect2(x + 4 + width * i, y, width - 1, 6), tint)
	chart.draw_string(font, Vector2(x + 4, y + 30), "低地", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DIM)
	chart.draw_string(font, Vector2(area.end.x - 36, y + 30), "高地", HORIZONTAL_ALIGNMENT_RIGHT, 36, 14, DIM)


static func _compass(chart: Control, p: Vector2, r: float) -> void:
	chart.draw_arc(p, r * 0.81, 0.0, TAU, 60, F.BRASS, 1.5, true)
	chart.draw_arc(p, r * 0.68, 0.0, TAU, 60, F.LINE, 1.0, true)
	for i in 8:
		var axis := Vector2.UP.rotated(i * PI * 0.25)
		var wing := axis.orthogonal() * (3.5 if i % 2 == 0 else 2.0)
		var tip := p + axis * (r if i % 2 == 0 else r * 0.62)
		chart.draw_colored_polygon(PackedVector2Array([p - wing, p, tip]), F.BRASS)
		chart.draw_colored_polygon(PackedVector2Array([p + wing, p, tip]), F.MINT if i == 0 else F.GOLD)
	F.diamond(chart, p, 4, F.DEEP)
	F.diamond(chart, p, 2, F.GOLD)


static func _grid(chart: Control, plate: Rect2) -> void:
	var step := clampf(roundf(plate.size.y / 9), 32, 84)
	# Faint dividers engraved into the chart table, always below the survey.
	var center := plate.get_center()
	var radius := minf(plate.size.x, plate.size.y) * 0.46
	var rim := Color("#6a959647")
	chart.draw_arc(center, radius, 0.0, TAU, 128, rim, 1.0, true)
	chart.draw_arc(center, radius - 8, 0.0, TAU, 128, Color("#6a959622"), 1.0, true)
	for i in 48:
		var direction := Vector2.UP.rotated(TAU * i / 48)
		var tick := direction * (10 if i % 6 == 0 else 4)
		var tip := center + direction * radius
		chart.draw_line(tip - tick, tip, rim, 1.0, true)
	for axis in 2:
		var span := plate.size[axis] / step
		for i in range(-floori(span / 2), floori(span / 2) + 1):
			var a := plate.position
			var b := plate.end
			a[axis] = plate.get_center()[axis] + i * step
			b[axis] = a[axis]
			chart.draw_line(a, b, Color("#54727e42"))
			var tick := a.direction_to(b) * (7 if i % 3 == 0 else 4)
			chart.draw_line(a, a + tick, F.LINE)
			chart.draw_line(b, b - tick, F.LINE)

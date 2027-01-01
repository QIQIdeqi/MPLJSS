extends RefCounted
## 村庄、药瓶选择和设置共用的 1280 × 720 版面。无随机状态、无每帧动画。
const F := preload("res://scripts/hd2d/folio.gd")
const SPACE := Vector2(1280, 720)
const IVORY := Color("#fff7e3")
const SOFT := Color("#dbd0c4")
const GOLD := Color("#ffd68d")
const LINE := Color("#d5ae7452")
const INK := Color("#18131df2")

static func fit(root: Control, area: Vector2) -> void:
	root.size = SPACE
	root.scale = Vector2.ONE * maxf(0.01, minf(area.x / SPACE.x, area.y / SPACE.y))
	root.position = ((area - SPACE * root.scale) * 0.5).round()


static func shade(node: Control, rect: Rect2, left: Color, right: Color) -> void:
	node.draw_polygon(PackedVector2Array([rect.position, rect.position + Vector2(rect.size.x, 0),
		rect.end, rect.end - Vector2(rect.size.x, 0)]), PackedColorArray([left, right, right, left]))


static func rail(node: Control, x: float, top := 102.0, bottom := 646.0) -> void:
	var pos := Vector2(x, (top + bottom) * 0.5)
	node.draw_line(Vector2(x, top), Vector2(x, bottom), LINE, 1)
	F.diamond(node, pos, 6, F.BRASS)
	F.diamond(node, pos, 5, INK)
	F.diamond(node, pos, 2, F.HONEY)


static func ring(node: Control, pos: Vector2, radius: float, tint: Color, bright: bool) -> void:
	var ink := Color(tint, 0.80 if bright else 0.45)
	for fraction: float in [0.71, 0.92, 1.0]:
		node.draw_arc(pos, radius * fraction, 0, TAU, 96, Color(ink, ink.a * 0.68), 1.0, true)
	for i in 48:
		var axis := Vector2.UP.rotated(TAU * i / 48)
		node.draw_line(pos + axis * radius * 0.94, pos + axis * radius * (1.0 if i % 2 == 0 else 0.97), ink, 1, true)
		if i % 12 == 0:
			var jewel := pos + axis * radius
			F.diamond(node, jewel, 4.2, ink)
			F.diamond(node, jewel, 3, INK)
			F.diamond(node, jewel, 1.4, tint)
		if i % 8 == 0:
			node.draw_line(pos + axis * radius * 0.85, pos + axis.rotated(TAU / 3.0) * radius * 0.85, Color(ink, ink.a * 0.35), 1, true)


static func title(node: Control, text: String, x: float, y: float, px := 29) -> void:
	var font := node.get_theme_default_font()
	var w := ceilf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) * 0.5
	for sign_x in [-1, 1]:
		var center := Vector2(x + sign_x * (w + 24), y)
		F.diamond(node, center, 3.0, GOLD)
		node.draw_line(center + Vector2(9 * sign_x, 0), center + Vector2(90 * sign_x, 0), LINE)
	node.draw_string(font, Vector2(x - w, y + px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, IVORY)


static func heading(node: Control, text: String) -> void:
	node.draw_string(node.get_theme_default_font(), Vector2(40, 48), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, IVORY)
	node.draw_line(Vector2(38, 68), Vector2(1242, 68), LINE)

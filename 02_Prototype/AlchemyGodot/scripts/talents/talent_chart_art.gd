extends RefCounted

const TALENTS := preload("res://scripts/talents/talent_service.gd")
const AMBER := Color("#edb574")
const MINT := Color("#82d7be")
const BRASS := Color("#e8c98b")
const SEAL_INK := Color("#9aaea7")
const WELL := Color("#142a28")
const LEGEND := ["已学习", "可学习", "金币不足", "前置锁定"]

# Each stroke uses the same 16-unit engraver's grid. The little seals can also
# be used at larger scale in the inspection panel.
const GLYPHS := {
	&"root":[[Vector2(-3,-7),Vector2(3,-7)],[Vector2(-2,-7),Vector2(-2,-2),Vector2(-6,4),Vector2(-5,6),Vector2(5,6),Vector2(6,4),Vector2(2,-2),Vector2(2,-7)],
		[Vector2(-4,2),Vector2(0,3),Vector2(4,2)]],
	&"sealed":[[Vector2(-4,0),Vector2(-4,-3),Vector2(-2,-6),Vector2(2,-6),Vector2(4,-3),Vector2(4,0)],
		[Vector2(-5,0),Vector2(5,0),Vector2(5,6),Vector2(-5,6),Vector2(-5,0)],[Vector2(0,2),Vector2(0,4)]],
	&"combat_hp":[[Vector2(0,6),Vector2(-6,0),Vector2(-6,-3),Vector2(-3,-5),Vector2(0,-3),Vector2(3,-5),Vector2(6,-3),Vector2(6,0),Vector2(0,6)]],
	&"combat_move":[[Vector2(-5,-5),Vector2(0,0),Vector2(-5,5)],[Vector2(0,-5),Vector2(5,0),Vector2(0,5)]],
	&"combat_attack":[[Vector2(-5,6),Vector2(5,-6),Vector2(4,-1),Vector2(-2,4)],[Vector2(-5,1),Vector2(0,5)]],
	&"combat_specialization":[[Vector2(0,-7),Vector2(2,-2),Vector2(7,0),Vector2(2,2),Vector2(0,7),Vector2(-2,2),Vector2(-7,0),Vector2(-2,-2),Vector2(0,-7)]],
	&"combat_opening_pick":[[Vector2(-6,4),Vector2(-3,-6),Vector2(3,-6),Vector2(3,-4)],[Vector2(-2,5),Vector2(0,-3),Vector2(6,-2),Vector2(4,6),Vector2(-2,5)]],
	&"combat_reroll":[[Vector2(-6,-1),Vector2(-3,-5),Vector2(2,-5),Vector2(6,-1),Vector2(6,-5)],
		[Vector2(6,1),Vector2(3,5),Vector2(-2,5),Vector2(-6,1),Vector2(-6,5)]],
	&"combat_skill_form":[[Vector2(-5,-5),Vector2(5,-5),Vector2(5,1),Vector2(0,7),Vector2(-5,1),Vector2(-5,-5)],[Vector2(0,-3),Vector2(0,3)]],
	&"workshop_pickup":[[Vector2(-6,-5),Vector2(-6,1),Vector2(-3,5),Vector2(3,5),Vector2(6,1),Vector2(6,-5)],
		[Vector2(-6,-3),Vector2(-2,-3),Vector2(-2,0),Vector2(0,2),Vector2(2,0),Vector2(2,-3),Vector2(6,-3)]],
	&"workshop_xp":[[Vector2(0,-7),Vector2(5,0),Vector2(0,7),Vector2(-5,0),Vector2(0,-7)],[Vector2(-4,0),Vector2(4,0)]],
	&"workshop_dodge":[[Vector2(-6,3),Vector2(-2,0),Vector2(5,-6),Vector2(2,1),Vector2(5,1),Vector2(-3,6)]],
	&"workshop_material_drop":[[Vector2(-6,0),Vector2(0,-7),Vector2(1,1),Vector2(-2,5),Vector2(-6,0)],
		[Vector2(2,-2),Vector2(6,-4),Vector2(5,4),Vector2(0,7)]],
	&"workshop_success_rate":[[Vector2(-2,6),Vector2(-6,2),Vector2(-5,-3),Vector2(-2,-1),Vector2(1,-7),Vector2(5,-2),Vector2(6,2),Vector2(2,6)],
		[Vector2(-2,5),Vector2(1,1),Vector2(2,5)]],
	&"workshop_input_capacity":[[Vector2(-3,-6),Vector2(3,-6),Vector2(2,-3),Vector2(5,0),Vector2(5,5),Vector2(-5,5),Vector2(-5,0),Vector2(-2,-3),Vector2(-3,-6)],
		[Vector2(-4,1),Vector2(4,1)]],
	&"workshop_exchange":[[Vector2(-6,-2),Vector2(6,-2),Vector2(3,-5)],[Vector2(6,2),Vector2(-6,2),Vector2(-3,5)]],
}


static func glyph(canvas: CanvasItem, center: Vector2, id: StringName, radius: float, tint: Color) -> void:
	var key := StringName(String(id).trim_suffix("_1").trim_suffix("_2").trim_suffix("_3"))
	for stroke: Array in GLYPHS.get(key, []):
		var points := PackedVector2Array()
		for point: Vector2 in stroke:
			points.append(center + point * (radius / 8.0))
		canvas.draw_polyline(points, tint, maxf(1.35, 0.145 * radius), true)


static func _polygon(center: Vector2, radius: float, sides: int, angle := -PI * 0.5) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in sides:
		points.append(center + Vector2.from_angle(angle + TAU * float(i) / sides) * radius)
	return points


static func _medallion(canvas: CanvasItem, center: Vector2, radius: float, sides: int, face: Color, rim: Color, width := 1.5) -> void:
	var outline := _polygon(center, radius, sides)
	canvas.draw_colored_polygon(outline, face)
	outline.append(outline[0])
	canvas.draw_polyline(outline, rim, width, true)


static func _radial_ticks(canvas: CanvasItem, center: Vector2, radius: float, count: int, color: Color, major: int) -> void:
	for i in count:
		var axis := Vector2.from_angle(TAU * float(i) / count)
		var length := 6.0 if i % major == 0 else 2.5
		canvas.draw_line(center + axis * (radius - length), center + axis * radius, color, 1.0, true)


static func draw_plate(canvas: CanvasItem, center: Vector2) -> void:
	var ruled := Color("#30433b")
	var ink := Color("#344a40")
	# A single engraved instrument plate. Its graduations sit below the bright
	# node tracks and leave the annotation and legend areas clear.
	canvas.draw_arc(center, 85.0, 0.0, TAU, 128, ink, 1.0, true)
	canvas.draw_arc(center, 153.0, 0.0, TAU, 144, ruled, 1.0, true)
	canvas.draw_arc(center, 213.0, 0.0, TAU, 180, ink, 1.0, true)
	_radial_ticks(canvas, center, 214.0, 120, ink.lightened(0.07), 5)
	var rim := _polygon(center, 153.0, 3, PI * 0.5)
	for i in 3:
		var axis := PI * 0.5 + TAU * i / 3.0
		canvas.draw_line(rim[i], rim[(i + 1) % 3], ruled, 1.0, true)
		canvas.draw_arc(center, 221.0, axis - 0.56, axis + 0.56, 48, ruled, 1.0, true)
	for sign_x: float in [-1.0, 1.0]:
		var inner := center + Vector2(88 * sign_x, 0)
		var outer := center + Vector2(420 * sign_x, 0)
		canvas.draw_dashed_line(inner, outer, ruled, 1.0, 3.0)
		for i in 8:
			var tick := inner.lerp(outer, float(i + 1) / 8.0)
			canvas.draw_line(tick + Vector2.UP * 3, tick + Vector2.DOWN * 3, ink, 1.0)
		var header := Vector2(15 if sign_x < 0 else 885, 14)
		_medallion(canvas, header, 5.5, 4, WELL, AMBER if sign_x < 0 else MINT)
		canvas.draw_line(header + Vector2(0, 15), header + Vector2(0, 22), ink, 1.0)
	canvas.draw_line(Vector2(23, 569), Vector2(877, 569), ruled, 1.0)


static func draw_node(canvas: CanvasItem, center: Vector2, id: StringName, data: Dictionary, tint: Color,
		selected: bool, hovered: bool) -> void:
	if id == TALENTS.ROOT_ID:
		canvas.draw_circle(center, 39, WELL, true, -1, true)
		canvas.draw_circle(center, 39, BRASS.darkened(0.26), false, 1.0, true)
		_radial_ticks(canvas, center, 36, 36, BRASS.darkened(0.35), 3)
		_medallion(canvas, center, 28, 6, Color("#283a30"), BRASS, 2.0)
		_medallion(canvas, center, 24, 6, WELL, BRASS.darkened(0.47), 1.0)
		glyph(canvas, center, id, 18, BRASS)
		if selected or hovered:
			_cursor(canvas, center, 41, BRASS)
		return
	if id == TALENTS.SEALED_ID:
		_medallion(canvas, center, 23, 6, WELL, SEAL_INK.darkened(0.35))
		glyph(canvas, center, id, 12, SEAL_INK)
		if selected or hovered:
			_cursor(canvas, center, 24, SEAL_INK)
		return

	var learned: bool = data.rank > 0
	var available: bool = data.status == TALENTS.STATUS_READY
	var poor: bool = data.status == TALENTS.STATUS_NO_GOLD
	var large: bool = data.large
	var radius := 22.0 if large else 13.5
	var rim := tint if learned or available else tint.lerp(Color("#5e7268"), 0.62 if poor else 0.74)
	var face := tint.darkened(0.15) if learned else WELL
	if hovered and not learned:
		face = face.lerp(tint, 0.18)
	var glyph_color := Color("#172b27") if learned else rim.lightened(0.16)
	if large:
		_medallion(canvas, center, radius, 6, face, rim, 2.0)
		var inner := _polygon(center, radius - 4, 6)
		inner.append(inner[0])
		canvas.draw_polyline(inner, (WELL if learned else rim).lerp(face, 0.5), 1.0, true)
	else:
		canvas.draw_circle(center, radius, face, true, -1.0, true)
		canvas.draw_circle(center, radius, rim, false, 1.7, true)
	glyph(canvas, center, id, 11.8 if large else 8.7, glyph_color)
	if available:
		canvas.draw_arc(center, radius + 3, -2.65, -0.49, 24, tint, 1.6, true)
	elif poor:
		# The bar beneath an open cell means the coin requirement is pending.
		canvas.draw_line(center + Vector2(-5, radius + 3), center + Vector2(5, radius + 3), BRASS, 2.0)
	if int(data.max_rank) > 1:
		for slot in int(data.max_rank):
			var offset := (float(slot) - (int(data.max_rank) - 1) / 2.0) * 5.8
			var bead := center + Vector2(offset, 14.5)
			canvas.draw_circle(bead, 1.65, glyph_color if slot < int(data.rank) else glyph_color.darkened(0.45))
	if selected or hovered:
		_cursor(canvas, center, radius + 3.5, BRASS if selected else tint)


static func _cursor(canvas: CanvasItem, center: Vector2, radius: float, tint: Color) -> void:
	for i in 4:
		var angle := i * PI * 0.5
		canvas.draw_arc(center, radius + 3.5, angle - 0.22, angle + 0.22, 8, tint, 2.0, true)


static func legend_x(index: int) -> float:
	return [170.0, 311.0, 452.0, 610.0][index]


static func draw_legend(canvas: CanvasItem) -> void:
	for i in LEGEND.size():
		var point := Vector2(legend_x(i), 596)
		canvas.draw_circle(point, 6.5, MINT if i == 0 else WELL, true, -1, true)
		canvas.draw_circle(point, 6.5, SEAL_INK.darkened(0.25) if i >= 2 else MINT, false, 1.5, true)
		if i == 1:
			canvas.draw_arc(point, 9.5, -2.65, -0.49, 16, MINT, 1.5, true)
		elif i == 2:
			canvas.draw_line(point + Vector2(-4, 9), point + Vector2(4, 9), BRASS, 1.5)

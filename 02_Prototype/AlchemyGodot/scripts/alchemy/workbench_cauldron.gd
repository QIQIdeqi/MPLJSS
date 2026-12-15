extends Control
## The two ingredient colors and the short firing animation mirror the live furnace.
const ART := preload("res://scripts/hd2d/alchemy_art.gd")
const WICK := preload("res://art/vfx/family/starfire/star_wick.png")
const SPARK := preload("res://art/vfx/family/starfire/star_spark.png")
const RING := preload("res://art/vfx/family/starfire/furnace.png")
const INK := Color("#22473c")
const PALE := Color("#edebda")
const GRID := Color("#c8ccb7")
var active_color := Color("#c28645")
var second_color := Color("#d99c4b")
var state := "idle"
var outcome := ""
var phase := 0.0
var reduced := false
var filled := 0
var result: Texture2D
var _illustrated := ART.enabled()
var _clock := 0.0
var _frame := 0

func _ready() -> void:
	set_process(_illustrated)
	if _illustrated:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _process(delta: float) -> void:
	# The short result burst uses the original transaction's clock. Idle
	# effects are independent and never run behind hidden tabs or low-flash.
	if reduced or not is_visible_in_tree():
		return
	_clock = fposmod(_clock + delta, 12.0)
	var tick := floori(_clock * 12.0)
	if tick != _frame:
		_frame = tick
		queue_redraw()

func _draw() -> void:
	if _illustrated:
		_draw_furnace()
		return
	var scale_factor := minf(size.y / 145.0, size.x / 410.0)
	if scale_factor <= 0:
		return
	var center := size * 0.5
	draw_line(Vector2(6, center.y + 2), Vector2(center.x - 104 * scale_factor, center.y + 2), GRID, 1)
	draw_line(Vector2(center.x + 104 * scale_factor, center.y + 2), Vector2(size.x - 6, center.y + 2), GRID, 1)
	draw_set_transform(center, 0, Vector2.ONE * scale_factor)
	var body := PackedVector2Array([Vector2(-40,-11),Vector2(-50,2),Vector2(-51,21),Vector2(-42,35),Vector2(-25,43),Vector2(25,43),Vector2(42,35),Vector2(51,21),Vector2(50,2),Vector2(40,-11)])
	draw_colored_polygon(body, Color("#dae1cd"))
	draw_polyline(body, INK, 3, true)
	for sign_x in [-1, 1]:
		var sx := float(sign_x)
		draw_arc(Vector2(sx * 47, 5), 10, -PI, PI, 32, INK, 2.5, true)
		draw_line(Vector2(sx * 26,41), Vector2(sx * 30,50), INK, 3, true)
	draw_line(Vector2(-56,51), Vector2(56,51), GRID, 1, true)
	var liquid := PackedVector2Array()
	for i in range(65):
		var angle := TAU * i / 64.0
		var crest := sin(5.0 * angle + phase * 4.0) * (0.8 if filled == 2 else 0.0)
		liquid.append(Vector2(43 * cos(angle), -11 + 7.5 * sin(angle) + crest))
	draw_colored_polygon(liquid, active_color if filled > 0 else PALE)
	draw_polyline(liquid, INK, 2.0, true)
	if filled > 1:
		draw_line(Vector2(-17,-10), Vector2(18,-11), second_color, 2, true)
	var failed := state == "show" and outcome == "failure"
	var badge_color := Color("#565c54") if failed else INK
	draw_arc(Vector2(0,19), 15, -PI, PI, 32, badge_color, 2, true)
	var gem := PackedVector2Array([Vector2(0,7),Vector2(7,19),Vector2(0,29),Vector2(-7,19),Vector2(0,7)])
	draw_polyline(gem, badge_color, 2, true)
	if failed:
		draw_polyline(PackedVector2Array([Vector2(-10,8),Vector2(2,15),Vector2(-2,22),Vector2(10,27)]), badge_color, 3, true)
	if state == "show":
		var tint := Color("#625f6d") if failed else Color("#e1bc70")
		for i in range(5):
			var t := i / 5.0 if reduced else fmod(phase * 0.9 + i * 0.21,1.0)
			var pos := Vector2((i - 2) * 10 + sin(t * 5 + i) * 3, -20.0 - t * 35.0)
			draw_arc(pos,2.6 + t * (4.0 if failed else 2.0),-PI,PI,16,Color(tint,0.82 - 0.48 * t),1.7,true)

func _draw_furnace() -> void:
	if size.x < 2 or size.y < 2:
		return
	var box := Rect2(Vector2.ZERO, size)
	draw_texture_rect(ART.sheet("bench"), box, false)
	var tick := 0 if reduced else _frame
	var step := 0.0 if reduced else tick * TAU / 48.0
	var diameter := roundf(minf(size.x * 0.40, size.y * 0.83))
	var top := Vector2(size.x * 0.5 - diameter * 0.5, size.y * 0.865 - diameter).round()
	var vessel := Rect2(top, Vector2.ONE * diameter)
	var base := top + diameter * Vector2(0.5, 0.90)
	var mouth := top + diameter * Vector2(0.5, 0.20)
	var reveal := state == "show"
	var success := reveal and outcome == "success"
	var time := clampf(phase / 0.85, 0.0, 1.0)
	draw_set_transform(base, 0.0, Vector2(1.0, 0.21))
	draw_circle(Vector2.ZERO, diameter * 0.51, Color("#03060884"))
	draw_set_transform(Vector2.ZERO)
	if success and not reduced:
		_fx(RING, Vector2i(96, 96), floori(time * 23.0), base - Vector2(0, diameter * 0.095),
			diameter * Vector2(1.68, 1.0), Color(1, 0.85, 0.55, 0.68))
	draw_texture_rect(ART.sheet("furnace"), vessel, false)
	# Two small wicks sit just inside the bronze firebox, with the front
	# foot between them. Never draw a bright burst over the result label.
	for i in 2:
		var anchor := top + diameter * Vector2(0.38 if i == 0 else 0.61, 0.817)
		_fx(WICK, Vector2i(70, 84), (tick + 11 * i) % 24, anchor,
			diameter * Vector2(0.19, 0.21), Color(1.0, 0.72, 0.37, 0.86 if filled or reveal else 0.49))
	if filled:
		_liquid(mouth, diameter, step, active_color, 0)
		_liquid(mouth, diameter, step, second_color, 1)
	if reveal and result:
		var t := 1.0 if reduced else smoothstep(0.0, 0.48, time)
		var at := mouth + Vector2(0, lerpf(0.09, -0.044, t) * diameter)
		if not reduced and success:
			_fx(SPARK, Vector2i(75, 56), floori(time * 23.0),
				at - Vector2(diameter * 0.12, 0), diameter * Vector2(0.65, 0.46), Color.WHITE)
		var extent := Vector2.ONE * roundf(diameter * lerpf(0.16, 0.39, t))
		draw_texture_rect(result, Rect2((at - extent * 0.5).round(), extent), false)
	draw_rect(box, Color(ART.FOLIO.LINE, 0.93), false)

func _fx(sheet: Texture2D, frame: Vector2i, index: int, center: Vector2, extent: Vector2, tint: Color) -> void:
	var columns := sheet.get_width() / frame.x
	var cell := Vector2i(index % columns, index / columns) * frame
	draw_texture_rect_region(sheet, Rect2((center - extent * 0.5).round(), extent.round()), Rect2i(cell, frame), tint)

func _liquid(mouth: Vector2, diameter: float, rotation_step: float, tint: Color, slot: int) -> void:
	if tint.a == 0.0:
		return
	# The ingredient colors meet in a pair of rotating crescent highlights.
	for j in 16:
		var angle := rotation_step + slot * PI + j * 0.154
		var strength := float(j + 1) / 16.0
		var p := mouth + Vector2(cos(angle) * 0.223, sin(angle) * 0.048) * diameter
		draw_rect(Rect2(p.round(), Vector2(4, 2)), Color(tint, strength))
	for i in 3:
		var t := fposmod(rotation_step * 0.37 + slot * 0.24 + i * 0.33, 1.0)
		var x := (i + 1) * (0.072 if slot else -0.072) + 0.023 * sin(TAU * t)
		var p := (mouth + Vector2(x, 0.01 - t * 0.17) * diameter).round()
		draw_circle(p, 2.0 + i, Color(tint, 0.87 - 0.55 * t))
		draw_rect(Rect2(p - Vector2.ONE * 2, Vector2.ONE * 2), Color(1, 1, 1, 1.0 - t))

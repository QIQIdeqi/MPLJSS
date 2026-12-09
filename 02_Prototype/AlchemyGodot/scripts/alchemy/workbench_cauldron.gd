extends Control
## The two ingredient colors and the short firing animation mirror the live furnace.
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

func _draw() -> void:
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

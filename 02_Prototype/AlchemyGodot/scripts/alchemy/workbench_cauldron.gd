extends Control
## Flat kettle illustration. Pressure windows sit on the rim, alongside the liquid.
const INK := Color("#22473c")
const PALE := Color("#edebda")
const GRID := Color("#c8ccb7")
var active_color := Color("#c28645")
var second_color := Color("#d99c4b")
var residue_color := Color.TRANSPARENT
var tier_colors := [Color("#759084"), Color("#527e9c"), Color("#b29452")]
var state := "idle"
var outcome := ""
var phase := 0.0
var held := 0.0
var reduced := false
var volatile_mix := false
var unlock := 0
var risky := false
var pressure_enabled := false
var tier := -1
var count := 0
var filled := 0

func _draw() -> void:
	var scale_factor := minf(size.y / 145.0, size.x / 410.0)
	if scale_factor <= 0:
		return
	var center := size * 0.5
	draw_line(Vector2(6, center.y + 2), Vector2(center.x - 104 * scale_factor, center.y + 2), GRID, 1)
	draw_line(Vector2(center.x + 104 * scale_factor, center.y + 2), Vector2(size.x - 6, center.y + 2), GRID, 1)
	var tremor := 0.0
	if not reduced and state == "hold" and volatile_mix:
		tremor = sin(phase * 28.0) * (1.1 + 2.0 * held)
	draw_set_transform(center + Vector2(tremor, 0), 0, Vector2.ONE * scale_factor)
	var body := PackedVector2Array([Vector2(-40,-11),Vector2(-50,2),Vector2(-51,21),Vector2(-42,35),Vector2(-25,43),Vector2(25,43),Vector2(42,35),Vector2(51,21),Vector2(50,2),Vector2(40,-11)])
	draw_colored_polygon(body, Color("#dae1cd"))
	draw_polyline(body, INK, 3, true)
	for sign_x in [-1, 1]:
		var sx := float(sign_x)
		draw_arc(Vector2(sx * 47, 5), 10, -PI, PI, 32, INK, 2.5, true)
		draw_line(Vector2(sx * 26,41),Vector2(sx * 30,50),INK,3,true)
	draw_line(Vector2(-56,51),Vector2(56,51),GRID,1,true)
	var liquid := PackedVector2Array()
	var wave := (1.8 if volatile_mix else 0.8) if filled == 2 else 0.0
	for i in range(65):
		var a := TAU * i / 64.0
		var crest := sin(5.0*a + phase*4.0) if not volatile_mix else absf(sin(7.0*a + phase*8.0))*2.0 - 1.0
		liquid.append(Vector2(43*cos(a),-11+7.5*sin(a)+crest*wave))
	draw_colored_polygon(liquid, active_color if filled > 0 else PALE)
	draw_polyline(liquid, INK, 2.0, true)
	if filled > 1:
		draw_line(Vector2(-17, -10),Vector2(18,-11),second_color,2,true)
	if residue_color.a > 0:
		draw_arc(Vector2(0,4),37,0.35,1.0,14,residue_color,4,true)
	# The firing mark remains legible when highlights and motion are disabled.
	var badge_color := INK
	if state == "show" and outcome == "flawed":
		badge_color = Color("#744478")
	if state == "show" and outcome == "slag":
		badge_color = Color("#565c54")
	draw_arc(Vector2(0,19),15,-PI,PI,32,badge_color,2,true)
	var gem := PackedVector2Array([Vector2(0,7),Vector2(7,19),Vector2(0,29),Vector2(-7,19),Vector2(0,7)])
	draw_polyline(gem, badge_color, 2, true)
	if state == "show" and outcome in ["flawed","slag"]:
		draw_polyline(PackedVector2Array([Vector2(-10,8),Vector2(2,15),Vector2(-2,22),Vector2(10,27)]),badge_color,3,true)
	if tier >= 0 and risky:
		for i in range(3):
			draw_circle(Vector2(-7+i*7,38),2.2,tier_colors[tier] if i < count else GRID)
	if state in ["hold","lock"] and pressure_enabled:
		_rim_window(0.0,1.0,GRID,2)
		if unlock >= 1:
			_rim_window(0.4,0.6,Color("#728d43"),4)
		if unlock >= 2:
			_rim_window(1.15/1.5,1.45/1.5,Color("#aa732d"),4)
			_rim_window(1.45/1.5,1.0,Color("#a24c46"),5)
		var angle := lerpf(-2.70,-0.44,held)
		draw_circle(Vector2(0,3) + Vector2.from_angle(angle)*66,4.0,INK)
	if state in ["hold","lock","show"]:
		var smoke := state == "show" and outcome in ["flawed","slag"]
		var tint := Color("#625f6d") if smoke else (Color("#a97127") if state == "show" else second_color)
		for i in range(5):
			var t := fmod(phase*0.9+i*0.21,1.0) if not reduced else i/5.0
			var pos := Vector2((i-2)*10 + sin(t*5+i)*3, -20.0-t*35.0)
			draw_arc(pos,2.6+t*(4.0 if smoke else 2.0),-PI,PI,16,Color(tint,0.82-0.48*t),1.7,true)
	if state == "lock" or state == "hold":
		var lift := 5.0 if reduced else 5.0 + sin(phase*7.0)*2.0
		draw_line(Vector2(-27,-21-lift),Vector2(27,-21-lift),INK,2.0,true)
		draw_arc(Vector2(0,-21-lift),5,-PI,0.0,12,INK,2.0,true)
	if state == "show" and outcome == "quench":
		var edge := Color("#b68038",1.0 if reduced else 0.4+0.6*absf(sin(phase*9.0)))
		draw_arc(Vector2.ZERO,58,-0.15,PI+0.15,40,edge,2,true)

func _rim_window(a: float, b: float, color: Color, width: float) -> void:
	draw_arc(Vector2(0,3),66,lerpf(-2.70,-0.44,a),lerpf(-2.70,-0.44,b),32,color,width,true)

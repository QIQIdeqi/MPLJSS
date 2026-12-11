@tool
extends Control
## Shared metal, walnut and leather for the instruments mounted around the field.

enum Face { CLOCK, COUNTER, MAP, KEYS }
const RAIL := preload("res://art/ui/combat/apothecary/rail.png")
const LEATHER := preload("res://art/ui/combat/panel_grain.png")
const INK := Color("#271d15")
const STITCH := Color("#937951")
const BRASS := Color("#ad8750")
const POLISH := Color("#e4c896")
const GAIN_TIME := 0.28

@export var face := Face.CLOCK:
	set(value):
		face = value
		queue_redraw()

var last_amount := -1
var highlight := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)

func set_amount(value: int) -> void:
	if value == last_amount:
		return
	if last_amount >= 0 and value > last_amount:
		highlight = 1.0
		set_process(true)
		queue_redraw()
	elif highlight > 0.0:
		highlight = 0.0
		set_process(false)
		queue_redraw()
	last_amount = value

func _process(delta: float) -> void:
	highlight = maxf(highlight - delta / GAIN_TIME, 0.0)
	queue_redraw()
	if highlight <= 0.0:
		set_process(false)

func _draw() -> void:
	if size.x < 10.0 or size.y < 10.0:
		return
	var rect := Rect2(Vector2.ZERO, size)
	match face:
		Face.MAP:
			_draw_map_rim(rect)
		Face.KEYS:
			_draw_key_wallet(rect)
		Face.CLOCK, Face.COUNTER:
			_draw_readout(rect)

func _draw_readout(rect: Rect2) -> void:
	draw_texture_rect(RAIL, rect, false)
	var inset := rect.grow_individual(-10.0, -4.0, -10.0, -5.0)
	_draw_hide(inset)
	var center := Vector2(21.5 if face == Face.COUNTER else 27.5, floorf(size.y * 0.5))
	draw_circle(center + Vector2.DOWN, 14.2, INK, true, -1.0, true)
	draw_circle(center, 13.8, BRASS, true, -1.0, true)
	draw_circle(center, 12.1, Color("#3c3025"), true, -1.0, true)
	draw_arc(center, 12.8, -2.9, -0.65, 14, POLISH, 1.0, true)
	if face == Face.CLOCK:
		draw_set_transform(center)
		draw_polyline(PackedVector2Array([Vector2(-5,-7),Vector2(-4,-4),Vector2(3,3),Vector2(4,7)]), POLISH, 1.0, true)
		draw_polyline(PackedVector2Array([Vector2(5,-7),Vector2(4,-4),Vector2(-3,3),Vector2(-4,7)]), POLISH, 1.0, true)
		draw_rect(Rect2(-6,-8,12,2), BRASS)
		draw_rect(Rect2(-6,6,12,2), BRASS)
		draw_colored_polygon(PackedVector2Array([Vector2(-3,5),Vector2(0,2),Vector2(3,5)]), POLISH)
		draw_set_transform(Vector2.ZERO)
	elif highlight > 0.0:
		draw_arc(center, 14.0 + (1.0-highlight)*1.8, -PI, PI, 32, Color(POLISH, highlight), 1.5, true)
		draw_line(Vector2(40, size.y-8), Vector2(size.x-17, size.y-8), Color(POLISH, 0.8*highlight), 1.0)

func _draw_hide(rect: Rect2) -> void:
	draw_rect(rect, INK)
	draw_texture_rect(LEATHER, rect.grow(-1.0), true, Color("#e5cbb4"))
	draw_rect(rect.grow(-1.0), Color("#bc94634d"), false, 1.0)

func _draw_key_wallet(rect: Rect2) -> void:
	_draw_hide(rect.grow_individual(-2, -3, -2, -3))
	draw_texture_rect(RAIL, Rect2(0,0,size.x,9), false)
	draw_texture_rect(RAIL, Rect2(0,size.y-9,size.x,9), false)
	for x: float in [5.5, size.x-5.5]:
		draw_dashed_line(Vector2(x,10), Vector2(x,size.y-10), STITCH, 1.0, 2.2, true)
	for y in range(36, int(size.y)-14, 30):
		draw_line(Vector2(10,y+0.5),Vector2(size.x-10,y+0.5),Color("#a78c6141"))

func _draw_map_rim(rect: Rect2) -> void:
	# The 8 px bezel leaves the live map and its projected marker layer clear.
	const BAND := 7.0
	var length := size.x
	var height := size.y
	draw_texture_rect(RAIL, Rect2(0,0,length,BAND), false)
	draw_texture_rect(RAIL, Rect2(0,height-BAND,length,BAND), false)
	for edge: float in [BAND, length]:
		draw_set_transform(Vector2(edge,0), PI * 0.5)
		draw_texture_rect(RAIL, Rect2(0,0,height,BAND), false)
	draw_set_transform(Vector2.ZERO)
	draw_rect(rect.grow(-7.5), INK, false, 1.0)
	draw_rect(rect.grow(-6.5), BRASS, false, 1.0)
	for x in range(19, int(length)-18, 9):
		var tick := 3 if (x - 19) % 27 == 0 else 1
		draw_line(Vector2(x,6),Vector2(x,6-tick),POLISH)
	var corners := PackedVector2Array([Vector2.ZERO, Vector2(length, 0), size, Vector2(0, height)])
	for i in 4:
		draw_set_transform(corners[i], i * PI * 0.5)
		draw_colored_polygon(PackedVector2Array([Vector2(0,2),Vector2(2,0),Vector2(17,0),Vector2(13,4),Vector2(5,4),Vector2(4,5),Vector2(4,13),Vector2(0,17)]), BRASS)
		draw_line(Vector2(3,1),Vector2(15,1),POLISH)
		draw_circle(Vector2(3,3),1.2,INK)
	draw_set_transform(Vector2.ZERO)

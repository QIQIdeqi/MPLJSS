@tool
extends Control
## Shared brass and glass accents anchored to the live battle labels and map.
enum Face { CLOCK, COUNTER, MAP, KEYS, LENS, BOSS, BOSS_SHADE }
const LIGHT := preload("res://ui/combat/apothecary_light.gd")
const RAIL := preload("res://art/ui/combat/apothecary/rail.png")
const LEATHER := preload("res://art/ui/combat/panel_grain.png")
const INK := Color("#271d15")
const STITCH := Color("#937951")
const POLISH := Color("#e4c896")
const GAIN_TIME := 0.28

@export var face := Face.CLOCK:
	set(value):
		face = value
		queue_redraw()

var last_amount := -1
var highlight := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS if face == Face.BOSS_SHADE else Control.MOUSE_FILTER_IGNORE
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
	match face:
		Face.MAP:
			_draw_map_rim()
		Face.LENS:
			# This item masks the terrain child. The compass is a separate layer.
			draw_circle(size * 0.5, minf(size.x, size.y) * 0.5, Color.WHITE, true, -1.0, true)
		Face.KEYS:
			_draw_key_wallet(Rect2(Vector2.ZERO, size))
		Face.CLOCK:
			_draw_location()
		Face.COUNTER:
			if highlight > 0.0:
				var at := size * 0.5
				LIGHT.halo(self, at, 22.0, Color(POLISH, highlight * 0.52))
				draw_arc(at, 11.0 + (1.0 - highlight) * 4.0, -PI, PI, 32, Color(POLISH, highlight), 1.3, true)
		Face.BOSS:
			_draw_boss_frame()
		Face.BOSS_SHADE:
			LIGHT.halo(self, Vector2(size.x * 0.5, -107), 357, Color(0.075,0.094,0.075,0.65))

func _draw_boss_frame() -> void:
	for i in range(1, 4):
		var x := size.x * i * 0.25
		draw_line(Vector2(x, 1), Vector2(x, size.y - 1), Color("#382b22"), 2.0, true)
	for x in [0.0, size.x]:
		var p := Vector2(x, 5)
		var u := Vector2(4, 0)
		var v := Vector2(0, 6.4)
		var jewel := PackedVector2Array([p-v, p+u, p+v, p-u])
		draw_colored_polygon(jewel, Color("#f4d592"))
		jewel.append(p-v)
		draw_polyline(jewel, Color("#5b422a"), 0.9, true)

func _draw_location() -> void:
	const GOLD := Color("#f3d496")
	const CENTER := Vector2(44, 40)
	LIGHT.halo(self, Vector2(45, 12), 250.0, Color("#0b181691"))
	LIGHT.halo(self, Vector2(size.x - 170.0, 14), 229.0, Color("#0b18147a"))
	for radius: float in [16.0, 11.8]:
		draw_arc(CENTER, radius, 0.0, TAU, 64, GOLD, 1.0, true)
	draw_polyline(PackedVector2Array([Vector2(44,21),Vector2(58,48),Vector2(30,48),Vector2(44,21)]), GOLD, 1.3, true)
	draw_line(Vector2(44,20), Vector2(44,60), GOLD, 1.0, true)
	draw_line(Vector2(26,40), Vector2(62,40), GOLD, 1.0, true)
	LIGHT.diamond(self, CENTER, 4.6, INK)
	LIGHT.diamond(self, CENTER, 3.5, GOLD)
	var divider := size.x - 92.0
	draw_line(Vector2(divider,27), Vector2(divider,48), Color("#bca67e"), 1.0)
	var line := PackedVector2Array([Vector2(27,63),Vector2(size.x * 0.62,63),Vector2(size.x,63)])
	draw_polyline_colors(line, PackedColorArray([Color("#d9c38c"),Color("#ae9a6c"),Color("#e1c79600")]), 1.0, true)
	LIGHT.diamond(self, Vector2(27,63), 2.7, Color("#f5d78a"))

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

static func draw_contact(view: Control, at: Vector2, boss: bool) -> void:
	var r := 4.0 if boss else 2.3
	view.draw_circle(at, r + 0.65, Color("#502d28"))
	view.draw_circle(at, r, Color("#ec8a6d"))

static func edge_safe(frame: Rect2, at: Vector2) -> Vector2:
	var radial := at - frame.get_center()
	return frame.get_center() + radial.limit_length(minf(frame.size.x, frame.size.y) * 0.5 - 7.0)

static func draw_player(view: Control, at: Vector2, direction: Vector2) -> void:
	var heading := direction.normalized() if not direction.is_zero_approx() else Vector2.UP
	var wing := heading.orthogonal() * 6.4
	var base := at - heading * 6.0
	var tip := at + heading * 9.0
	var arrow := PackedVector2Array([tip, base + wing, at - heading * 3.5, base - wing])
	view.draw_colored_polygon(arrow, Color("#fff3ce"))
	arrow.append(tip)
	view.draw_polyline(arrow, Color("#1c3831"), 1.3, true)

# Preserve the full finite page including the player indicator at the corners.
static func page_frame(extent: Vector2, page: Vector2) -> Rect2:
	var scale_to_fit := maxf(1.0, minf(extent.x, extent.y) - 22.0) / maxf(page.length(), 1.0)
	var fit := page * scale_to_fit
	return Rect2((extent - fit) * 0.5, fit)

func _draw_map_rim() -> void:
	var center := size * 0.5
	var radius := minf(center.x, center.y)
	draw_arc(center, radius + 0.5, 0, TAU, 150, Color("#201c15"), 2.0, true)
	draw_arc(center, radius - 4.4, 0, TAU, 150, Color("#111f1d"), 9.4, true)
	draw_arc(center, radius - 2.0, 0, TAU, 150, Color("#d3b578"), 1.5, true)
	draw_arc(center, radius - 8.4, 0, TAU, 150, Color("#837157"), 1.2, true)
	for i in 48:
		var axis := Vector2.from_angle(i * TAU / 48.0)
		var major := i % 3 == 0
		draw_line(center + axis * (radius - 7.5), center + axis * (radius - (4.0 if major else 6.0)),
			Color("#cfb47d") if major else Color("#907e5b"), 1.0, true)
	for i in 4:
		var at := center + Vector2.from_angle(i * TAU / 4.0) * (radius - 2.0)
		LIGHT.diamond(self, at, 4.6, INK)
		LIGHT.diamond(self, at, 3.4, Color("#ead098"))
	var north := center + Vector2.UP * (radius - 3.0)
	LIGHT.diamond(self, north, 10.0, Color("#b89c64"))
	LIGHT.diamond(self, north, 8.8, Color("#19221e"))
	draw_string(get_theme_default_font(), north + Vector2(-10, 4), "N", HORIZONTAL_ALIGNMENT_CENTER, 20, 12, Color("#fff3ce"))

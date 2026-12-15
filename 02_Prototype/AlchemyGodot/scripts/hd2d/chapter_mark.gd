extends Control
## Composited under the original black-to-scene handoff. No extra waits and
## no invented loading percentage. Also used for a cold Continue entry.
const F := preload("res://scripts/hd2d/folio.gd")
const ROSE := preload("res://art/hd2d/ui/emblem.png")
var _time := 0.0
var _black: ColorRect


func _ready() -> void:
	_black = get_parent() as ColorRect
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _process(delta: float) -> void:
	_time += minf(delta,.06)
	modulate.a = smoothstep(.25,1.,_black.color.a)
	queue_redraw()


func _draw() -> void:
	var p := (size * .5).round()
	var c := p - Vector2(0,24)
	draw_rect(Rect2(Vector2.ZERO, size), Color("#08151e"))
	for i in 32:
		draw_circle(c, 300 - i * 7.5, Color(F.TEAL,.024), true, -1, true)
	draw_arc(c, 80, 0, TAU, 92, F.LINE, 1, true)
	draw_arc(c, 76, -.8, 3.94, 68, Color(F.BRASS, .5), 1, true)
	for i in 24:
		var ray := Vector2.from_angle(i * TAU / 24.)
		if i % 6 == 0:
			F.diamond(self,c+ray*80,5,F.GOLD)
			F.diamond(self,c+ray*80,2.5,F.INK)
		else:
			draw_line(c + ray * 80, c + ray * (87.0 if i % 3 == 0 else 83.0), F.BRASS, 1, true)
	for i in 4:
		var angle := _time * 1.35 + i * PI * .5
		draw_arc(c, 89, angle-.44, angle, 21, F.BRASS, 1.5, true)
		F.diamond(self, c + Vector2.from_angle(angle) * 89, 3, F.PAPER)
	draw_texture_rect(ROSE,Rect2(c - Vector2(55,55), Vector2(110,110)),false)
	var y := c.y + 128.0
	draw_string(F.display_font(), Vector2(p.x - 140,y + 8), "格雷弗德村庄", HORIZONTAL_ALIGNMENT_CENTER, 280, 24, F.PAPER)
	for dir in [-1,1]:
		var point := Vector2(p.x + dir * 92, y)
		draw_line(point,point + Vector2(dir * 72, 0), F.LINE, 1.0)
		F.diamond(self,point,3.0,F.GOLD)

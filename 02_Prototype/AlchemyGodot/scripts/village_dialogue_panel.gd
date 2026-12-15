extends Control

const ART := preload("res://scripts/hd2d/art_direction.gd")
const F := preload("res://scripts/hd2d/folio.gd")
const FACES := {"莉莉塔": 0, "队长": 1, "村民": 2, "旧书": 3, "拉结尔": 3}
const GLOW := [Color("#713447"), Color("#714a30"), Color("#57623d"), Color("#573962")]
const SIDE := 120

@onready var speaker: Label = $Lines/Speaker
@onready var line: Label = $Lines/Line
var _portraits: Texture2D
var _face := -1


func _ready() -> void:
	hide()
	if not ART.enabled():
		return
	_portraits = load("res://art/hd2d/ui/dialogue.png")
	texture_filter = TEXTURE_FILTER_NEAREST
	$Background.hide()
	offset_left = -438
	offset_right = 438
	offset_top = -188
	offset_bottom = -34
	$Lines.offset_top = 19
	$Lines.offset_right = -33
	$Lines.offset_bottom = -17
	$Lines.add_theme_constant_override("separation", 5)
	speaker.add_theme_font_override("font", F.display_font())
	speaker.add_theme_font_size_override("font_size", 22)
	speaker.add_theme_color_override("font_color", F.GOLD)
	line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	line.add_theme_color_override("font_color", F.PAPER)
	line.add_theme_font_size_override("font_size", 19)
	$Lines/Controls.add_theme_color_override("font_color", F.MUTED)
	$Lines/Controls.add_theme_font_size_override("font_size", 15)


func show_page(who: String, words: String) -> void:
	speaker.text = who
	line.text = words
	if _portraits:
		_face = FACES.get(who, -1)
		$Lines.offset_left = 174 if _face >= 0 else 34
		queue_redraw()
	show()


func _draw() -> void:
	if not _portraits:
		return
	F.draw_frame(self)
	if _face < 0:
		return
	var y := roundf((size.y - SIDE) * .5)
	var center := Vector2(84, y + 60)
	for i: int in 15:
		draw_circle(center, 59 - i * 3, Color(GLOW[_face], .13))
	draw_arc(center, 55, PI * .79, PI * 2.21, 48, F.LINE, 1.0, true)
	F.diamond(self, center + Vector2(0, -55), 4, F.GOLD)
	var atlas_origin := Vector2(_face % 2, _face / 2) * SIDE
	draw_texture_rect_region(_portraits, Rect2(24, y, SIDE, SIDE), Rect2(atlas_origin, Vector2.ONE * SIDE))
	draw_line(Vector2(31, y + 117), Vector2(137, y + 117), F.BRASS)
	var mark := Vector2(152, center.y)
	draw_line(Vector2(mark.x, 26), Vector2(mark.x, size.y - 26), F.LINE)
	F.diamond(self, mark, 8, F.DEEP)
	F.diamond(self, mark, 5, F.BRASS)
	F.diamond(self, mark, 2, F.PAPER)

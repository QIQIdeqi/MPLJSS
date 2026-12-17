extends RefCounted
## A 版数字字模。两种画面共用一张小位图，边缘留墨，避免动态描边填平 8 和 9 的内孔。
const MARKS := {
	"0": "011110/110011/110011/110011/110011/110011/110011/011110",
	"1": "00110/01110/11110/00110/00110/00110/00110/11111",
	"2": "011110/110011/000011/000110/001100/011000/110000/111111",
	"3": "011110/110011/000011/001110/000011/000011/110011/011110",
	"4": "000110/001110/011110/110110/110110/111111/000110/000110",
	"5": "111111/110000/110000/111110/000011/000011/110011/011110",
	"6": "001110/011000/110000/111110/110011/110011/110011/011110",
	"7": "111111/110011/000011/000110/000110/001100/001100/001100",
	"8": "011110/110011/110011/011110/110011/110011/110011/011110",
	"9": "011110/110011/110011/110011/011111/000011/000110/011100",
	"!": "11/11/11/11/11/00/11/11",
	"+": "000000/000000/001100/111111/111111/001100/000000/000000",
	"-": "00000/00000/00000/11111/11111/00000/00000/00000",
	"<": "00000/00011/00110/01100/01100/00110/00011/00000",
	".": "00/00/00/00/00/00/11/11",
}
const SHIELD := "\uE000"
# Half of the pointed rim, inset and central diamond. Mirror around the vertical axis.
const SHIELD_HALF := [
	"......##", "....##GG", "..##GGGG", "##GGGGss",
	"#GGGssbb", "#Gssbbbb", "#GsbbbbG", "#GsbbbGG",
	"#GsbbGGG", "#GsbbbGG", ".#GsbbbG", ".#Gsbbbb",
	".#GGsbbb", "..#GGsbb", "...#GGss", "....#GGG",
	".....##G", ".......#",
]
const DOT := 4
const HEIGHT := 11 * DOT
const STRIDE := 10 * DOT
static var _font: FontFile

static func face() -> FontFile:
	if _font != null:
		return _font
	var font := FontFile.new()
	font.fixed_size = HEIGHT
	font.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.generate_mipmaps = false
	font.set_cache_ascent(0, HEIGHT, 9 * DOT)
	font.set_cache_descent(0, HEIGHT, 2 * DOT)
	var texture := Image.create_empty(STRIDE * (MARKS.size()+1), HEIGHT + 2, false, Image.FORMAT_RGBA8)
	var origin := Vector2i(1,1)
	for symbol: String in MARKS:
		var rows: PackedStringArray = MARKS[symbol].split("/")
		var width := (rows[0].length() + 2) * DOT
		for border in [true,false]:
			for y in rows.size():
				for x in rows[y].length():
					if rows[y][x] != "1":
						continue
					var point := origin + Vector2i(x+1,y+1) * DOT
					if border:
						texture.fill_rect(Rect2i(point-Vector2i(3,3),Vector2i(10,12)),Color("251b22"))
					else:
						texture.fill_rect(Rect2i(point,Vector2i(DOT,DOT)),Color("dbd1cf") if y == 7 else Color.WHITE)
		_register(font,symbol,origin,width)
		origin.x += STRIDE
	var palette := {"#":Color("221922"), "G":Color.WHITE, "s":Color("be8748"), "b":Color("493639")}
	for y in SHIELD_HALF.size():
		for x in 8:
			var mark: String = SHIELD_HALF[y][x]
			if mark != ".":
				for column in [x,15-x]:
					var corner := origin + Vector2i(DOT+column*2,DOT+y*2)
					texture.fill_rect(Rect2i(corner,Vector2i(2,2)),palette[mark])
	_register(font,SHIELD,origin,STRIDE)
	font.set_texture_image(0, Vector2i(HEIGHT, 0), 0, texture)
	_font = font
	return _font

static func _register(font: FontFile, symbol: String, origin: Vector2i, width: int) -> void:
	var glyph := symbol.unicode_at(0)
	var size := Vector2i(HEIGHT, 0)
	font.set_glyph_advance(0, HEIGHT, glyph, Vector2(width-DOT,0))
	font.set_glyph_offset(0, size, glyph, Vector2(-DOT*0.5,-9*DOT))
	font.set_glyph_size(0, size, glyph, Vector2(width,HEIGHT))
	font.set_glyph_uv_rect(0, size, glyph, Rect2(origin,Vector2(width,HEIGHT)))
	font.set_glyph_texture_idx(0, size, glyph, 0)

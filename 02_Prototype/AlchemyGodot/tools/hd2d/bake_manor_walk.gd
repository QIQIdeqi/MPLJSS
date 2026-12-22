extends SceneTree
## Bake the landlord's gait from the standing key of his summons animation.
## Run offline via Godot --headless --path . --script res://tools/hd2d/bake_manor_walk.gd
## Optional source and output paths after --. Only walk.png ships as animation data.
const BASE := "res://art/manor/actors/"
const CELL := Vector2i(208,208)
const FOOT := Vector2(104,198)
const PIVOT := Vector2(165,220)
const FRAMES := 12
const BODY := [Vector2(0,0),Vector2(-2,1),Vector2(-4,-1),Vector2(-4,-4),Vector2(-3,-3),Vector2(-2,-1)]
const STEP := [Vector2(-3,0),Vector2(-4,-3),Vector2(-5,-9),Vector2(-2,-14),Vector2(3,-10),Vector2(7,-4)]
const PLANT := [6,5,3,1,-1,-2]
const CANE_LIFT := [0,-2,-6,-9,-7,-3,0,0,0,0,0,0]
const TILT := [0.0,-0.10,-0.18,-0.21,-0.13,-0.04,0.0,0.0,0.0,0.0,0.0,0.0]
var parts: Array[Image] = []
var atlas := Image.create(CELL.x * 4,CELL.y * 3,false,Image.FORMAT_RGBA8)
var at := Vector2.ZERO

enum Part { COAT, HAT, LEFT, RIGHT, CANE_ARM, EYE_ARM, TAIL_L, TAIL_R }

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var src := Image.load_from_file(args[0] if args.size() > 0 else BASE + "lord.png")
	if src == null:
		quit(1)
		return
	_split(src)
	for i in FRAMES:
		_frame(i)
	quit(atlas.save_png(args[1] if args.size() > 1 else BASE + "walk.png"))

func _split(src: Image) -> void:
	for _i in Part.size():
		parts.append(Image.create(260,222,false,Image.FORMAT_RGBA8))
	for y in range(36,220):
		for x in range(86,254):
			var color := src.get_pixel(x,y)
			if color.a < 0.25:
				continue
			var part := Part.COAT
			if (x < 116 and y >= 165) or (y >= 134 + maxf(0,(x-119)*0.5) and x <= 140 and y <= 286 - x):
				part = Part.CANE_ARM
			elif y < 123 and (x < 203 or y < 95 or x + y < 311):
				part = Part.HAT
			elif x >= 201 and y < 162 and (x + y >= 338 or x >= 204 and y >= 97):
				part = Part.EYE_ARM
			elif y >= 186 and x >= 136 and x < 165 and y >= minf(193.0,186.0 + (x-144) * 0.42):
				part = Part.LEFT
			elif y >= 207 and x >= 124 and x < 165:
				part = Part.LEFT
			elif y >= 186 and x >= 165 and x < 194 and y >= minf(193.0,186.0 + (188-x) * 0.42):
				part = Part.RIGHT
			elif y >= 207 and x >= 165 and x < 205:
				part = Part.RIGHT
			elif y >= 174 and x < 136:
				part = Part.TAIL_L
			elif y >= 174 and x >= 194:
				part = Part.TAIL_R
			parts[part].set_pixel(x,y,color)

func _part(part: int, pivot: Vector2, delta: Vector2, tilt: float = 0.0, light: float = 1.0) -> void:
	var img := parts[part]
	var bounds := img.get_used_rect().grow(14)
	var transform := Transform2D(tilt,Vector2.ZERO).inverse()
	for y in range(bounds.position.y,bounds.end.y):
		for x in range(bounds.position.x,bounds.end.x):
			var coord := Vector2(x,y)
			var src := Vector2i((pivot + transform * (coord-pivot)).round())
			if src.x < 0 or src.x >= img.get_width() or src.y < 0 or src.y >= img.get_height():
				continue
			var c := img.get_pixelv(src)
			if c.a <= 0.05:
				continue
			var p := Vector2i((coord+at+delta).round())
			if light != 1.0:
				c = Color(c.r * light,c.g * light,c.b * light,c.a)
			if c.a < 0.99:
				c = atlas.get_pixelv(p).blend(c)
			atlas.set_pixelv(p,c)

func _frame(i: int) -> void:
	at = Vector2(i%4,i/4)*Vector2(CELL) + FOOT - PIVOT
	var n := i % 6
	var rtl := i >= 6
	var side := -1.0 if rtl else 1.0
	var body := Vector2(side * BODY[n].x,BODY[n].y)
	var tilt: float = side * [0.0,-0.014,-0.04,-0.06,-0.045,-0.02][n]
	var plant := Vector2(side*PLANT[n],0)
	var step := Vector2(side*STEP[n].x,STEP[n].y)
	var knee: float = side * [0.0,-0.06,-0.13,-0.09,0.05,0.1][n]
	# Occluded shoulder lining and seam allowance.
	atlas.fill_rect(Rect2i(Vector2i(at + body) + Vector2i(122,136),Vector2i(20,21)),Color("#58203b"))
	atlas.fill_rect(Rect2i(Vector2i(at + body) + Vector2i(113,143),Vector2i(17,24)),Color("#351423"))
	atlas.fill_rect(Rect2i(Vector2i(at + body) + Vector2i(135,121),Vector2i(61,7)),Color("#33121c"))
	atlas.fill_rect(Rect2i(Vector2i(at + body) + Vector2i(193,129),Vector2i(15,14)),Color("#4a1829"))
	atlas.fill_rect(Rect2i(Vector2i(at + body) + Vector2i(139,184),Vector2i(56,14)),Color("#301020"))
	# Rear coat shadow below the skirt covers the exposed inside seam.
	atlas.fill_rect(Rect2i(Vector2i(at + body) + Vector2i(124,171),Vector2i(89,16)),Color("#351623"))
	_part(Part.TAIL_L,Vector2(132,172),body,tilt*2.0)
	_part(Part.TAIL_R,Vector2(201,172),body,tilt*2.0)
	_part(Part.LEFT if rtl else Part.RIGHT,Vector2(146 if rtl else 182,202),step,knee,0.92)
	_part(Part.RIGHT if rtl else Part.LEFT,Vector2(182 if rtl else 146,202),plant)
	_part(Part.COAT,Vector2(165,184),body)
	_part(Part.HAT,Vector2(165,123),body,tilt*0.48)
	_part(Part.CANE_ARM,Vector2(124,149),Vector2(body.x, CANE_LIFT[i] * 0.8 + body.y * 0.35),TILT[i])
	_part(Part.EYE_ARM,Vector2(203,134),body,-tilt*1.4)

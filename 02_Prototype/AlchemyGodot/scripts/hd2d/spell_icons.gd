extends RefCounted
## The same recipe mark is used in the workshop, loadout and combat HUD.
## The caller still owns discovery, sealed slots and the independent magic bolt.

const DIRECTION := preload("res://scripts/hd2d/art_direction.gd")
const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const GLYPHS := preload("res://art/ui/combat/apothecary/glyphs.svg")
const FLASKS := preload("res://art/ui/workshop/flasks.png")
const FAMILIES := ["star", "tide", "crystal", "aether"]
const COLUMNS := 12
const CELL := 48
const VIAL := 160
const RESTAMP := [&"sk_carbon_paper", &"sk_roasting_sieve", &"sk_condensing_tube", &"sk_flow_baffle", &"sk_wash_bottle", &"sk_siphon_tube",
	&"sk_frost_powder", &"sk_rift_wedge", &"sk_quartz_reed", &"sk_iceland_prism", &"sk_calcite_anvil"]
static var _sheet: Texture2D
static var _cache: Dictionary[StringName, Texture2D] = {}
static var _flasks: Dictionary[StringName, Texture2D] = {}
static var _glass: Image
static var _reflection: Texture2D
static var _bottles: Image


static func texture(id: StringName, fallback: Texture2D = null) -> Texture2D:
	return glyph(id, fallback) if DIRECTION.enabled() else fallback


static func _cell(id: StringName) -> Vector2i:
	return Vector2i(CATALOG.recipe_index(id) - 1, FAMILIES.find(CATALOG.family(id)))


static func glyph(id: StringName, fallback: Texture2D = null) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var cell := _cell(id)
	if cell.y < 0 or cell.x < 0 or cell.x >= COLUMNS:
		return fallback
	if not _sheet:
		_sheet = _stamp_sheet()
	var side := _sheet.get_width() / COLUMNS
	var icon := AtlasTexture.new()
	icon.atlas = _sheet
	icon.region = Rect2i(cell * side, Vector2i.ONE * side)
	icon.filter_clip = true
	_cache[id] = icon
	return icon


static func _stamp_sheet() -> Texture2D:
	# A single satin highlight on the original cream strokes, with the dark ink
	# kept intact. Fit the marks inside the old 48 px folio margins.
	const PALE := Color("fffbe6")
	const AMBER := Color("efb566")
	const SEPIA := Color("432b1a")
	const SHADOW := Color("251711")
	var src := GLYPHS.get_image()
	if not src or src.get_width() < COLUMNS:
		return GLYPHS
	var size := src.get_width() / COLUMNS
	var sheet := Image.create_empty(CELL * COLUMNS, CELL * FAMILIES.size(), false, Image.FORMAT_RGBA8)
	for row in FAMILIES.size():
		for col in COLUMNS:
			var cell := Vector2i(col, row)
			var mark := src.get_region(Rect2i(cell * size, Vector2i.ONE * size))
			mark.resize(CELL - 4, CELL - 4, Image.INTERPOLATE_CUBIC)
			for y in mark.get_height():
				for x in mark.get_width():
					var sample := mark.get_pixel(x, y)
					if sample.a < .46:
						continue
					var slope := (x * .34 + y * .66) / CELL
					var paper := PALE.lerp(AMBER, smoothstep(.29, .9, slope))
					var ink := SEPIA.lerp(SHADOW, slope)
					var color := ink.lerp(paper, smoothstep(.31, .82, sample.r))
					sheet.set_pixel(cell.x * CELL + 2 + x, cell.y * CELL + 2 + y, color)
	sheet.fix_alpha_edges()
	return ImageTexture.create_from_image(sheet)


static func flask(id: StringName) -> Texture2D:
	if _flasks.has(id):
		return _flasks[id]
	var cell := _cell(id)
	if cell.y < 0 or cell.x < 0 or cell.x >= COLUMNS:
		return null
	if not _bottles:
		_bottles = FLASKS.get_image()
	if not _bottles or _bottles.get_width() < COLUMNS * VIAL:
		if id in RESTAMP:
			return glyph(id)
		var fallback := AtlasTexture.new()
		fallback.atlas = FLASKS
		fallback.region = Rect2i(cell * VIAL, Vector2i.ONE * VIAL)
		fallback.filter_clip = true
		_flasks[id] = fallback
		return fallback
	var piece := _bottles.get_region(Rect2i(cell * VIAL, Vector2i.ONE * VIAL))
	if piece.get_format() != Image.FORMAT_RGBA8:
		piece.convert(Image.FORMAT_RGBA8)
	if id in RESTAMP:
		# The old print occupies x=58..101, y=87..128. Recover the liquid
		# from the clean strip beside it, then apply the same glyph as the HUD.
		for y in range(86,130):
			piece.fill_rect(Rect2i(57,y,46,1),piece.get_pixel(103,y))
		var mark := glyph(id).get_image()
		mark.resize(64,64,Image.INTERPOLATE_CUBIC)
		piece.blend_rect(mark,Rect2i(0,0,64,64),Vector2i(48,74))
	piece.blend_rect(_glass_light(), Rect2i(0, 0, VIAL, VIAL), Vector2i.ZERO)
	piece.generate_mipmaps()
	var result := ImageTexture.create_from_image(piece)
	_flasks[id] = result
	return result


static func reflection() -> Texture2D:
	if not _reflection:
		_reflection = ImageTexture.create_from_image(_glass_light())
	return _reflection


static func _glass_light() -> Image:
	const GLINT := Color("fff8d7")
	const SHADE := Color("1f1235")
	if _glass:
		return _glass
	# One transparent glass pass for both the printed bottles and the live,
	# animated liquid. Keep the centre clear so the mark is readable at 32 px.
	_glass = Image.create_empty(VIAL, VIAL, false, Image.FORMAT_RGBA8)
	for y in range(53, 144):
		var radius := minf(58.0, 10.0 + .61 * (y - 52))
		for x in range(20, 137):
			var u := (x - 78.0) / radius
			if absf(u) >= 1.0:
				continue
			var hit := 1.0 - smoothstep(.035, .14, absf(u + .77))
			var key := hit * (1.0 - smoothstep(76.0, 118.0, y)) * .49
			var rim := .25 * smoothstep(.86, .99, u) * smoothstep(84.0, 124.0, y)
			var foot := .20 * smoothstep(131.0, 141.0, y) * (1.0 - u * u)
			var shade := .28 * smoothstep(.30, .80, u) * (1.0 - smoothstep(.80, .96, u))
			var power := key + rim + foot - shade
			_glass.set_pixel(x, y, Color(GLINT if power > 0.0 else SHADE, absf(power)))
	return _glass

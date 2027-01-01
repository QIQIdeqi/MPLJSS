extends RefCounted
## The same recipe mark is used in the workshop, loadout and combat HUD.
## The caller still owns discovery, sealed slots and the independent magic bolt.

const CATALOG := preload("res://scripts/skills/quality_skill_catalog.gd")
const GLYPHS := preload("res://art/ui/combat/apothecary/glyphs.svg")
const FLASKS := preload("res://art/ui/workshop/flasks.png")
const FAMILIES := ["star", "tide", "crystal", "aether"]
const COLUMNS := 5
const FORMS := 10
const CELL := 48
const ORIGINS := {"":"基础", "shape":"形体", "mechanism":"机制", "trigger":"触发"}
const IVORY := Color("fff3d5")
const INK := Color("321f19")
static var _badges: Dictionary[String,Texture2D] = {}
const VIAL := 160
static var _sheet: Texture2D
static var _cache: Dictionary[StringName, Texture2D] = {}
static var _flasks: Dictionary[StringName, Texture2D] = {}
static var _glass: Image
static var _reflection: Texture2D
static var _bottles: Image


static func texture(id: StringName, fallback: Texture2D = null) -> Texture2D:
	return glyph(id, fallback)


static func _cell(id: StringName) -> Vector2i:
	return Vector2i(CATALOG.recipe_index(id) - 1, FAMILIES.find(CATALOG.family(id)))


# Reuse an existing recipe stamp. This is the same 48 px product mark
# used on the vial, in the gate loadout, and in combat.
static func marked(action: String, tint: Color, contact := "native") -> Texture2D:
	var stamp := glyph(action)
	if stamp == null:
		return null
	var img := stamp.get_image()
	if img == null or img.get_size() != Vector2i(CELL,CELL):
		return null
	img = img.duplicate()
	for y in CELL:
		for x in CELL:
			var ink := img.get_pixel(x,y)
			if ink.a > 0.0:
				img.set_pixel(x,y,ink * tint)
	# A small glint in the open corner leaves the potion seal unobstructed.
	for y in range(-4,5):
		for x in range(-4,5):
			var d := absi(x) + absi(y)
			if d <= 4:
				img.set_pixel(41+x,6+y, INK if d == 4 else (IVORY * tint if x == 0 or y == 0 or d < 3 else Color("ce9045")))
	# A directional barb or a short cool stroke reads separately from
	# the lower potion seal. Never alter the source atlas or normal glyph.
	if contact.contains("push") or contact.contains("pull"):
		var side := 1 if contact.contains("push") else -1
		var move_y := 21 if contact.begins_with("slow_") else 15
		for y in range(-3,4):
			var x := 41+(2-absi(y))*side
			for u in range(-2,3):
				img.set_pixel(x+u,move_y+y,INK if absi(u)==2 else IVORY*tint)
	if contact.contains("slow"):
		var height := 21 if contact.ends_with("_slow") else 15
		for x in range(37,46):
			for y in range(-1,2):
				img.set_pixel(x,height+y,Color("97e8df") if y==0 and x>37 and x<45 else INK)
	if contact.contains("heal"):
		var center := 23 if contact.ends_with("_heal") else 15
		for x in range(-4,5):
			for y in range(-4,5):
				if mini(absi(x),absi(y))<=1:
					img.set_pixel(41+x,center+y,Color("aaf7c2") if (x==0 or y==0) and maxi(absi(x),absi(y))<=3 else INK)
	return ImageTexture.create_from_image(img)

static func glyph(id: StringName, fallback: Texture2D = null) -> Texture2D:
	if String(id).begins_with("pr1_"):
		var row := CATALOG.tuning(id)
		if row.is_empty():
			return null
		if not _cache.has(id):
			if _cache.size() >= 264:
				_cache.erase(_cache.keys()[0])
			_cache[id] = marked(row.origin_action,row.fx_tint,row.get("contact","native"))
		return _cache[id]
	if _cache.has(id):
		return _cache[id]
	var cell := _cell(id)
	if cell.y < 0 or cell.x < 0 or cell.x >= COLUMNS:
		return fallback
	if not _sheet:
		_sheet = _stamp_sheet()
	var variant := (CATALOG.number(id) - 1) % FORMS
	var tile := Vector2i(variant, cell.x + cell.y * COLUMNS)
	var icon := AtlasTexture.new()
	icon.atlas = _sheet
	icon.region = Rect2i(tile * CELL, Vector2i.ONE * CELL)
	icon.filter_clip = true
	_cache[id] = icon
	return icon


# Keep category marks legible at menu size, independently of the family colour.
# The three notches on a variant distinguish the rolls within the same potion.
static func badge(kind: String) -> Texture2D:
	if not ORIGINS.has(kind):
		return null
	if not _badges.has(kind):
		_badges[kind] = ImageTexture.create_from_image(_seal(kind))
	return _badges[kind]

static func origin(id: String) -> String:
	if not CATALOG.known(id):
		return ""
	var kind := CATALOG.potion(id)
	var family: String = CATALOG.FAMILY_NAMES[CATALOG.family(id)]
	if kind.is_empty():
		return family + "　基础技能"
	return "%s　%s药剂　源自%s" % [family,ORIGINS[kind],CATALOG.title(CATALOG.base_id(id))]

static func _seal(kind: String, cuts := 0) -> Image:
	var stamp := Image.create_empty(20,20,false,Image.FORMAT_RGBA8)
	for y in 20:
		for x in 20:
			var pt := Vector2(x-9.5,y-9.5)
			var edge := pt.length()-8.0
			match kind:
				"": # The original drop of liquid.
					edge = Vector2(pt.x,pt.y-2).length()-6.4 if pt.y >= -1.0 else (absf(pt.x)-.72*(pt.y+9.0))*.81
				"mechanism":
					edge = (absf(pt.x)+absf(pt.y)-9.1)*.71
				"trigger":
					edge = maxf(pt.y-7,absf(pt.x)-.55*pt.y-5.2)
			if edge <= 1.0:
				stamp.set_pixel(x,y,IVORY if edge <= 0.0 and edge > -2.1 else INK)
	if kind == "":
		stamp.fill_rect(Rect2i(7,11,2,3),IVORY)
	else:
		for i in cuts:
			var left := 9+(i*2-cuts+1)*2
			stamp.fill_rect(Rect2i(left,11 if kind=="trigger" else 8,2,3 if kind=="trigger" else 4),IVORY)
	return stamp

static func _stamp_sheet() -> Texture2D:
	var src := GLYPHS.get_image()
	var size := src.get_width() / COLUMNS
	var sheet := Image.create_empty(CELL * FORMS, CELL * COLUMNS * FAMILIES.size(),false,Image.FORMAT_RGBA8)
	var seals := []
	for n in FORMS:
		var skill_id := CATALOG.from_number(n+1)
		seals.append(_seal(CATALOG.potion(skill_id), 0 if n==0 else 1+(n-1)%3))
	for index in COLUMNS * FAMILIES.size():
		var cell := Vector2i(index % COLUMNS,index / COLUMNS)
		var mark := src.get_region(Rect2i(cell * size, Vector2i.ONE * size))
		mark.resize(38,38,Image.INTERPOLATE_CUBIC)
		for n in FORMS:
			var pos := Vector2i(n*CELL,index*CELL)
			sheet.blit_rect(mark,Rect2i(Vector2i.ZERO,mark.get_size()),pos+Vector2i(2,2))
			sheet.blend_rect(seals[n],Rect2i(0,0,20,20),pos+Vector2i(27,27))
	sheet.fix_alpha_edges()
	return ImageTexture.create_from_image(sheet)


static func flask(id: StringName) -> Texture2D:
	if String(id).begins_with("pr1_") and not CATALOG.known(id):
		return null
	if _flasks.has(id):
		return _flasks[id]
	var product := compose_flask(id,glyph(id))
	if product == null:
		return null if String(id).begins_with("pr1_") else glyph(id)
	if _flasks.size() >= 264:
		_flasks.erase(_flasks.keys()[0])
	_flasks[id] = product
	return product

# In the headless renderer get_image() may return the live backing image.
# Only the copy printed on the vial is 64px. The 48px inventory stamp and
# all references to its cached texture must stay byte-identical.
static func vial_stamp(stamp: Texture2D) -> Image:
	if stamp == null:
		return null
	var mark := stamp.get_image()
	if mark == null or mark.is_empty():
		return null
	var print_copy: Image = mark.duplicate()
	print_copy.resize(64,64,Image.INTERPOLATE_CUBIC)
	return print_copy


# Same recipe art and seal placement before and after publication.
static func compose_flask(id: StringName, stamp: Texture2D) -> Texture2D:
	var cell := _cell(id)
	if cell.y < 0 or cell.x < 0 or cell.x >= COLUMNS or stamp == null:
		return null
	if not _bottles:
		_bottles = FLASKS.get_image()
	if not _bottles or _bottles.get_width() < COLUMNS * VIAL or _bottles.get_height() < (cell.y+1) * VIAL:
		return null
	var piece := _bottles.get_region(Rect2i(cell * VIAL, Vector2i.ONE * VIAL))
	if piece.get_format() != Image.FORMAT_RGBA8:
		piece.convert(Image.FORMAT_RGBA8)
	# Sample the clean edge of each row, preserving the liquid's vertical lighting.
	for y in range(86,130):
		piece.fill_rect(Rect2i(57,y,46,1),piece.get_pixel(103,y))
	var mark := vial_stamp(stamp)
	if mark == null:
		return null
	piece.blend_rect(mark,Rect2i(0,0,64,64),Vector2i(48,74))
	piece.blend_rect(_glass_light(), Rect2i(0, 0, VIAL, VIAL), Vector2i.ZERO)
	piece.generate_mipmaps()
	return ImageTexture.create_from_image(piece)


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


# Contrast on the dark folio. The original glyph and its potion mark stay intact.
static func family_ink(id: String) -> Color:
	const INKS := {
		"star": Color("#ffae73"), "tide": Color("#91e3c8"),
		"crystal": Color("#a2d8ff"), "aether": Color("#dfb6ff"),
	}
	return INKS.get(CATALOG.family(id), IVORY)


static func draw_seal(control: Control, id: String, center: Vector2, diameter: float) -> void:
	const FILLS := {
		"star": Color("#8d381e"), "tide": Color("#17655c"),
		"crystal": Color("#34598d"), "aether": Color("#68428c"),
	}
	var mark := glyph(id)
	if not mark:
		return
	var radius := diameter * 0.455
	var extent := Vector2.ONE * diameter * 0.70
	control.draw_circle(center, radius, FILLS.get(CATALOG.family(id), INK), true, -1, true)
	control.draw_circle(center, radius, Color("#edbf78"), false, maxf(1.0, diameter * 0.036), true)
	control.draw_texture_rect(mark, Rect2(center - extent * 0.5, extent), false)
